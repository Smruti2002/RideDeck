import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'state/dashboard_state.dart';
import 'ui/dashboard_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  runApp(
    ChangeNotifierProvider(
      create: (_) => DashboardState()..start(),
      child: const RideDeckApp(),
    ),
  );
}

class RideDeckApp extends StatelessWidget {
  const RideDeckApp({super.key});

  @override
  Widget build(BuildContext context) {
    final night = context.select<DashboardState, bool>((s) => s.nightMode);
    return MaterialApp(
      title: 'RideDeck',
      debugShowCheckedModeBanner: false,
      themeMode: night ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        scaffoldBackgroundColor: const Color(0xFFF4F1EA),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.orange,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      home: const DashboardScreen(),
    );
  }
}
