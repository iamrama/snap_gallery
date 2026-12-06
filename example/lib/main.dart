import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

import 'home_screen.dart';
import 'settings.dart';

void main() => runApp(const SnapGalleryExampleApp());

/// Premium dark example app. Uses only the public `snap_gallery` API.
class SnapGalleryExampleApp extends StatefulWidget {
  const SnapGalleryExampleApp({super.key});

  @override
  State<SnapGalleryExampleApp> createState() => _SnapGalleryExampleAppState();
}

class _SnapGalleryExampleAppState extends State<SnapGalleryExampleApp> {
  final ExampleSettings _settings = ExampleSettings();

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const c = SnapGalleryColors.dark;
    return MaterialApp(
      title: 'SnapGallery',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: c.background,
        colorScheme: ColorScheme.dark(
          primary: c.primary,
          secondary: c.accent,
          surface: c.surface,
          error: c.error,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: c.background,
          foregroundColor: c.text,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      home: HomeScreen(settings: _settings),
    );
  }
}
