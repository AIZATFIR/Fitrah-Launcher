import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'focusclock_tab.dart';

/// Focus Clock's web deployment entry surface without the Fitrah launcher.
///
/// The clock remains the same feature used by Fitrah. This wrapper only avoids
/// constructing the launcher pages around it in the dedicated web build.
class FocusClockStandalone extends StatelessWidget {
  const FocusClockStandalone({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: BookpaperPalette.bg,
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: kIsWeb && width >= 768 ? 960 : 500,
          ),
          child: const FocusClockTab(),
        ),
      ),
    );
  }
}
