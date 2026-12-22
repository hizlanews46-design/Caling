import 'package:flutter/material.dart';
import 'main_navigation_screen.dart';

/// Compatibility alias pointing to the canonical 5-tab [MainNavigationScreen].
class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) => const MainNavigationScreen();
}
