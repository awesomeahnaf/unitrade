import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';
import 'screens/auth_screens.dart';
import 'screens/home_shell.dart';
import 'services/auth_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const UniTradeApp());
}

class UniTradeApp extends StatelessWidget {
  const UniTradeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'UniTrade',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: StreamBuilder<User?>(
          stream: AuthService.changes,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            return snap.data == null ? const LoginScreen() : const HomeShell();
          },
        ),
      );
}
