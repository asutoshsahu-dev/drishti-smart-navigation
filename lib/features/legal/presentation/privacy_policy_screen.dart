import 'package:flutter/material.dart';

import 'legal_screen.dart';

/// Drishti Privacy Policy Screen.
/// Wraps the unified [LegalScreen] with the Privacy Policy tab pre-selected.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalScreen(initialTabIndex: 0);
  }
}
