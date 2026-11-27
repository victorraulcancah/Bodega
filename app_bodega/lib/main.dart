import 'package:flutter/material.dart';

import 'core/constants/app_constants.dart';
import 'presentation/pages/main_shell_page.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppConstants.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      // Sigue el modo claro u oscuro del teléfono.
      themeMode: ThemeMode.system,
      home: const MainShellPage(),
    );
  }
}
