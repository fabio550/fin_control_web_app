import 'package:fin_control_web_app/presentation/pages/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'presentation/theme/app_shapes.dart';
import 'presentation/theme/app_tokens.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fin Control',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Plus Jakarta Sans',
        colorScheme: ColorScheme.fromSeed(seedColor: DashboardColors.brandSeed),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(shape: appControlShape),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(shape: appControlShape),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(shape: appControlShape),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(shape: appControlShape),
        ),
        dataTableTheme: const DataTableThemeData(
          dataTextStyle: TextStyle(fontSize: 10),
          headingTextStyle: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: const CardThemeData(shape: appControlShape),
        chipTheme: const ChipThemeData(shape: appControlShape),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: const ButtonStyle(
            shape: WidgetStatePropertyAll(appControlShape),
          ),
        ),
        dialogTheme: const DialogThemeData(shape: appControlShape),
        datePickerTheme: const DatePickerThemeData(shape: appControlShape),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: appBorderRadius),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(shape: appControlShape),
        ),
      ),
      home: const HomePage(),
    );
  }
}
