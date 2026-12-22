import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data.dart';
import 'forms.dart';
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseAnonKey);
  runApp(const SkladApp());
}

class SkladApp extends StatelessWidget {
  const SkladApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Учёт склада',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _buildTheme(),
      home: const Gate(),
    );
  }
}

ThemeData _buildTheme() {
  const bg = Color(0xFF17151E), card = Color(0xFF211E2B), field = Color(0xFF322D45);
  const accent = Color(0xFFC9B6F0);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark).copyWith(
    primary: accent,
    onPrimary: bg,
    secondaryContainer: field,
    surface: bg,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: card,
    surfaceContainerHighest: field,
  );
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: const AppBarTheme(backgroundColor: bg, scrolledUnderElevation: 0),
    cardTheme: CardThemeData(color: card, elevation: 0, shape: round),
    navigationBarTheme: const NavigationBarThemeData(height: 68, backgroundColor: card, indicatorColor: field),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: round, minimumSize: const Size(64, 48))),
    inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
    chipTheme: ChipThemeData(shape: round, selectedColor: field),
  );
}

/// Показывает вход или склад в зависимости от того, вошёл ли пользователь.
class Gate extends StatefulWidget {
  const Gate({super.key});

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  Session? _session = sb.auth.currentSession;
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = sb.auth.onAuthStateChange.listen((data) {
      if (mounted) setState(() => _session = data.session);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _session == null ? const LoginPage() : const HomePage();
  }
}
