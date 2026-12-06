import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitrah_launcher/core/theme.dart';
import '../services/app_launcher_service.dart';

class AppIconWidget extends ConsumerWidget {
  const AppIconWidget({
    super.key,
    required this.packageName,
    required this.appName,
    this.size = 36,
    this.fallbackIcon,
  });

  final String packageName;
  final String appName;
  final double size;
  final IconData? fallbackIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconAsync = ref.watch(appIconProvider(packageName));

    return iconAsync.when(
      data: (bytes) {
        if (bytes != null && bytes.isNotEmpty) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(size * 0.24),
            child: Image.memory(
              bytes,
              width: size,
              height: size,
              cacheWidth: (size * 2.5).toInt(),
              cacheHeight: (size * 2.5).toInt(),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => _buildFallback(),
            ),
          );
        }
        return _buildFallback();
      },
      loading: () => _buildFallback(),
      error: (_, __) => _buildFallback(),
    );
  }

  Widget _buildFallback() {
    if (fallbackIcon != null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: BookpaperPalette.cardHigh,
          borderRadius: BorderRadius.circular(size * 0.22),
          border: Border.all(color: BookpaperPalette.stroke, width: 1.0),
        ),
        child: Center(
          child: Icon(
            fallbackIcon,
            size: size * 0.55,
            color: BookpaperPalette.accent,
          ),
        ),
      );
    }
    final char = appName.isNotEmpty ? appName[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: BookpaperPalette.cardHigh,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(color: BookpaperPalette.stroke, width: 1.0),
      ),
      child: Center(
        child: Text(
          char,
          style: TextStyle(
            fontSize: size * 0.45,
            fontWeight: FontWeight.bold,
            color: BookpaperPalette.accent,
          ),
        ),
      ),
    );
  }
}
