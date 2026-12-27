import 'organization/services/repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:syncfusion_localizations/syncfusion_localizations.dart';

import 'core/app_config.dart';
import 'providers/calendar_provider.dart';
import 'organization/providers/organization_provider.dart';
import 'screens/main_layout_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );

  await initializeDateFormatting(); // nạp dữ liệu ngày tháng cho vi và en

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CalendarProvider()),
        ChangeNotifierProvider(create: (_) => CalendarMode()),
        ChangeNotifierProvider(
          create: (_) =>
              OrganizationProvider(OrganizationRepository())..watch(),
        ),
      ],
      child: const SchedulAIApp(),
    ),
  );
}

class SchedulAIApp extends StatelessWidget {
  const SchedulAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<CalendarProvider, ThemeMode>(
      (p) => p.themeMode,
    );
    final locale = context.select<CalendarProvider, Locale>((p) => p.locale);

    return MaterialApp(
      title: 'SchedulAI - Quản lý Lịch tuần',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        SfGlobalLocalizations.delegate, // chữ trong lịch Syncfusion (T2, T3...)
      ],
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        fontFamily: 'Segoe UI',
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'Segoe UI',
      ),
      home: const MainLayoutScreen(),
    );
  }
}
