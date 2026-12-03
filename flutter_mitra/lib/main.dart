import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/constants.dart';
import 'state/auth_provider.dart';
import 'state/chat_provider.dart';
import 'ui/screens/main_shell_screen.dart';
import 'ui/screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MitraApp());
}

class MitraApp extends StatelessWidget {
  const MitraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..initSession()),
        ChangeNotifierProvider(create: (_) => ChatProvider()..loadSavedSessions()),
      ],
      child: MaterialApp(
        title: 'MITRA AI Companion',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: MitraConstants.bgDark,
          primaryColor: MitraConstants.primaryIndigo,
          colorScheme: const ColorScheme.dark(
            primary: MitraConstants.primaryIndigo,
            secondary: MitraConstants.accentCyan,
            surface: MitraConstants.surfaceDark,
          ),
          fontFamily: 'Roboto',
        ),
        initialRoute: '/home',
        routes: {
          '/login': (context) => const LoginScreen(),
          '/home': (context) => const MainShellScreen(),
        },
      ),
    );
  }
}
