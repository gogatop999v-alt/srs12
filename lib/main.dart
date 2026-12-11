import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'chat_provider.dart';
import 'screens/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  var userId = prefs.getString('user_id');
  if (userId == null) {
    userId = 'u${DateTime.now().millisecondsSinceEpoch}${Random().nextInt(9999)}';
    await prefs.setString('user_id', userId);
  }
  runApp(ChangeNotifierProvider(
    create: (_) => ChatProvider(ApiService(userId!)),
    child: const MyApp(),
  ));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Мой AI-помощник',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const WelcomeScreen(),
      );
}
