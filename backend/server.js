require('dotenv').config();
const express = require('express');
const cors = require('cors');
const fs = require('fs');
const path = require('path');
const rateLimit = require('express-rate-limit');
const OpenAI = require('openai');

if (!process.env.OPENAI_API_KEY) {
  console.error('Не задан OPENAI_API_KEY в .env');
  process.exit(1);
}
const openai = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });
const MODEL = process.env.OPENAI_MODEL || 'gpt-4o-mini';
const PRICE_IN = 0.15 / 1e6;  // $ за токен (gpt-4o-mini)
const PRICE_OUT = 0.6 / 1e6;
const CONTEXT_LIMIT = 20;     // сколько последних сообщений уходит в OpenAI

// ---------- Роли (System Prompt) ----------
const ROLES = {
  assistant: 'Ты — дружелюбный универсальный AI-помощник. Отвечай кратко и по делу, на языке пользователя.',
  teacher: 'Ты — терпеливый преподаватель. Объясняй простыми словами, приводи примеры и проверяй понимание.',
  programmer: 'Ты — опытный программист. Давай рабочий код с краткими пояснениями и указывай на возможные ошибки.',
  translator: 'Ты — профессиональный переводчик. Переводи точно, сохраняя стиль, и при необходимости поясняй нюансы.',
  consultant: 'Ты — деловой консультант. Анализируй ситуацию, предлагай варианты и называй риски.',
};

// ---------- Хранилище (JSON-файл) ----------
const DATA_DIR = path.join(__dirname, 'data');
const LOG_DIR = path.join(__dirname, 'logs');
fs.mkdirSync(DATA_DIR, { recursive: true });
fs.mkdirSync(LOG_DIR, { recursive: true });
const DB_FILE = path.join(DATA_DIR, 'db.json');
let db = { conversations: {}, stats: { requests: 0, errors: 0, promptTokens: 0, completionTokens: 0 } };
if (fs.existsSync(DB_FILE)) db = JSON.parse(fs.readFileSync(DB_FILE, 'utf8'));
const save = () => fs.writeFileSync(DB_FILE, JSON.stringify(db, null, 2));

// ---------- Приложение ----------
const app = express();
app.use(cors());
app.use(express.json({ limit: '100kb' }));

// Журнал запросов
app.use((req, res, next) => {
  const t = Date.now();
  res.on('finish', () => {
    const line = `${new Date().toISOString()} ${req.method} ${req.originalUrl} ${res.statusCode} ${Date.now() - t}ms user=${req.get('x-user-id') || '-'}\n`;
    process.stdout.write(line);
    fs.appendFile(path.join(LOG_DIR, 'requests.log'), line, () => {});
  });
  next();
});

app.use('/api/chat', rateLimit({
  windowMs: 60 * 1000, max: 20,
  standardHeaders: true, legacyHeaders: false,
  handler: (req, res) => res.status(429).json({ success: false, error: 'Слишком много запросов. Подождите минуту.' }),
}));

const httpErr = (status, message) => Object.assign(new Error(message), { status });
const userOf = (req) => req.get('x-user-id') || 'anonymous';

function prepare(req) {
  const { message, conversationId, role } = req.body || {};
  if (typeof message !== 'string' || !message.trim() || message.length > 4000)
    throw httpErr(400, 'Поле message должно быть строкой от 1 до 4000 символов');
  if (conversationId !== undefined && !/^[\w-]{1,64}$/.test(conversationId))
    throw httpErr(400, 'Некорректный conversationId');
  if (role !== undefined && !ROLES[role]) throw httpErr(400, 'Неизвестная роль');

  const userId = userOf(req);
  const id = conversationId || 'conv_' + Date.now().toString(36);
  let conv = db.conversations[id];
  if (conv && conv.userId !== userId) throw httpErr(403, 'Нет доступа к диалогу');
  const isNew = !conv;
  if (isNew) conv = { id, userId, role: role || 'assistant', title: message.trim().slice(0, 40), createdAt: new Date().toISOString(), messages: [] };

  const text = message.trim();
  const messages = [
    { role: 'system', content: ROLES[conv.role] },
    ...conv.messages.slice(-CONTEXT_LIMIT).map(({ role, content }) => ({ role, content })),
    { role: 'user', content: text },
  ];
  return { conv, isNew, text, messages };
}

function commit(conv, isNew, text, reply, usage) {
  const now = new Date().toISOString();
  conv.messages.push({ role: 'user', content: text, time: now }, { role: 'assistant', content: reply, time: new Date().toISOString() });
  db.conversations[conv.id] = conv;
  db.stats.requests++;
  if (usage) { db.stats.promptTokens += usage.prompt_tokens || 0; db.stats.completionTokens += usage.completion_tokens || 0; }
  save();
}

function mapOpenAIError(e) {
  if (e.status) return e;
  const s = e.status || e.code;
  if (s === 401) return httpErr(502, 'Неверный API-ключ OpenAI');
  if (s === 429) return httpErr(503, 'Лимит OpenAI исчерпан, попробуйте позже');
  return httpErr(502, 'Ошибка при обращении к OpenAI');
}
function failure(e) {
  db.stats.errors++; save();
  const status = e.status === 401 ? 502 : e.status === 429 ? 503 : (e.status >= 400 && e.status < 500 && !e.openai ? e.status : 502);
  console.error('Ошибка:', e.message);
  return { status, message: e.openai ? 'Ошибка OpenAI: ' + e.message : e.message };
}

// ---------- POST /api/chat ----------
app.post('/api/chat', async (req, res) => {
  try {
    const { conv, isNew, text, messages } = prepare(req);
    let completion;
    try {
      completion = await openai.chat.completions.create({ model: MODEL, messages });
    } catch (e) { e.openai = true; throw e; }
    const reply = completion.choices[0].message.content || '';
    commit(conv, isNew, text, reply, completion.usage);
    res.json({ success: true, reply, conversationId: conv.id });
  } catch (e) {
    const { status, message } = failure(e);
    res.status(status).json({ success: false, error: message });
  }
});

// ---------- POST /api/chat/stream (SSE) ----------
app.post('/api/chat/stream', rateLimit({ windowMs: 60000, max: 20, handler: (q, r) => r.status(429).json({ success: false, error: 'Слишком много запросов' }) }), async (req, res) => {
  let prepared;
  try { prepared = prepare(req); }
  catch (e) { const f = failure(e); return res.status(f.status).json({ success: false, error: f.message }); }
  const { conv, isNew, text, messages } = prepared;

  res.set({ 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-cache', Connection: 'keep-alive' });
  res.flushHeaders();
  const send = (obj) => res.write(`data: ${JSON.stringify(obj)}\n\n`);
  try {
    const stream = await openai.chat.completions.create({ model: MODEL, messages, stream: true, stream_options: { include_usage: true } });
    let reply = '', usage = null;
    for await (const chunk of stream) {
      const delta = chunk.choices[0]?.delta?.content;
      if (delta) { reply += delta; send({ delta }); }
      if (chunk.usage) usage = chunk.usage;
    }
    commit(conv, isNew, text, reply, usage);
    send({ done: true, conversationId: conv.id });
  } catch (e) {
    e.openai = true;
    send({ error: failure(e).message });
  }
  res.end();
});

// ---------- История ----------
app.get('/api/conversations', (req, res) => {
  const list = Object.values(db.conversations)
    .filter((c) => c.userId === userOf(req))
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
    .map((c) => ({ id: c.id, title: c.title, role: c.role, createdAt: c.createdAt, messageCount: c.messages.length }));
  res.json({ success: true, conversations: list });
});

app.get('/api/conversations/:id', (req, res) => {
  const c = db.conversations[req.params.id];
  if (!c || c.userId !== userOf(req)) return res.status(404).json({ success: false, error: 'Диалог не найден' });
  res.json({ success: true, role: c.role, messages: c.messages });
});

app.delete('/api/conversations/:id', (req, res) => {
  const c = db.conversations[req.params.id];
  if (!c || c.userId !== userOf(req)) return res.status(404).json({ success: false, error: 'Диалог не найден' });
  delete db.conversations[req.params.id]; save();
  res.json({ success: true });
});

// ---------- Панель администратора ----------
app.get('/api/admin/stats', (req, res) => {
  if (!process.env.ADMIN_KEY || req.get('x-admin-key') !== process.env.ADMIN_KEY)
    return res.status(401).json({ success: false, error: 'Неверный ключ администратора' });
  const convs = Object.values(db.conversations);
  const perUser = {};
  convs.forEach((c) => { perUser[c.userId] = (perUser[c.userId] || 0) + c.messages.length; });
  const s = db.stats;
  res.json({
    success: true,
    requests: s.requests, errors: s.errors,
    promptTokens: s.promptTokens, completionTokens: s.completionTokens,
    costUsd: +(s.promptTokens * PRICE_IN + s.completionTokens * PRICE_OUT).toFixed(5),
    conversations: convs.length,
    activeUsers: Object.keys(perUser).length,
    messagesPerUser: perUser,
  });
});

// Глобальный обработчик ошибок (некорректный JSON и т.п.)
app.use((err, req, res, next) => {
  res.status(err.status || 500).json({ success: false, error: err.status === 400 ? 'Некорректный JSON' : 'Внутренняя ошибка сервера' });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => console.log(`Backend запущен на http://localhost:${PORT}`));
