/// Адрес backend. Для эмулятора Android localhost = 10.0.2.2.
/// Для реального телефона: flutter run --dart-define=API_URL=http://IP_КОМПЬЮТЕРА:3000
const String kBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:3000');
