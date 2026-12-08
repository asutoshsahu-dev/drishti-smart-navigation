import 'package:flutter/material.dart';

import 'legal_screen.dart';

/// Drishti Terms of Service Screen.
/// Wraps the unified [LegalScreen] with the Terms of Service tab pre-selected.
class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalScreen(initialTabIndex: 1);
  }
}
