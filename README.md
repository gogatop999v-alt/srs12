# Мой AI-помощник (Flutter + Node.js + OpenAI)

## 1. Backend
```bash
cd backend
cp .env.example .env      # впишите OPENAI_API_KEY и ADMIN_KEY
npm install
npm start                 # http://localhost:3000
```

## 2. Flutter
```bash
# в корне проекта (один раз создаёт android/ios папки, код lib/ не затрагивается)
flutter create . --project-name my_ai_assistant
flutter pub get
flutter run                                   # эмулятор Android (10.0.2.2)
flutter run --dart-define=API_URL=http://IP_ПК:3000   # реальный телефон в одной Wi‑Fi сети
```
Для HTTP (не HTTPS) на Android добавьте в `android/app/src/main/AndroidManifest.xml`
в тег `<application ...>` атрибут `android:usesCleartextTraffic="true"`,
а также разрешение `<uses-permission android:name="android.permission.INTERNET"/>` (если его нет).

## Что реализовано
- Экраны: Welcome, Chat, Chat History, Admin.
- Backend: `POST /api/chat`, `POST /api/chat/stream` (SSE), история, валидация, лог в `backend/logs/requests.log`, rate limit (20 запросов/мин), обработка ошибок OpenAI.
- Ключ OpenAI только в `backend/.env`.
- Состояния: Empty / Loading / Success / Error / Offline / Timeout, повтор запроса, блокировка отправки во время запроса, сохранение сообщения при ошибке.
- Дополнительно (3 шт.): выбор роли AI, Streaming Response, панель администратора.
