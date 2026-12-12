import '../../launcher/widgets/launcher_action_feedback.dart';
import '../../../core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../launcher/services/app_launcher_service.dart';

class AllowedAppsSelectorDialog extends ConsumerStatefulWidget {
  const AllowedAppsSelectorDialog({
    super.key,
    required this.initialAllowed,
    required this.onSaved,
  });

  final List<String> initialAllowed;
  final ValueChanged<List<String>> onSaved;

  @override
  ConsumerState<AllowedAppsSelectorDialog> createState() => _AllowedAppsSelectorDialogState();
}

class _AllowedAppsSelectorDialogState extends ConsumerState<AllowedAppsSelectorDialog> {
  late Set<String> _selectedPackages;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedPackages = Set.from(widget.initialAllowed);
  }

  @override
  Widget build(BuildContext context) {
    final installedAppsAsync = ref.watch(installedAppsFutureProvider);

    return Dialog(
      backgroundColor: BookpaperPalette.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: BookpaperPalette.stroke),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 650),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title
              Row(
                children: [
                  const Icon(Icons.shield_outlined, color: BookpaperPalette.accent, size: 22),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Pilih Aplikasi Diizinkan (Whitelist)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BookpaperPalette.text),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: BookpaperPalette.textDim, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Hanya aplikasi yang dicentang yang dapat dibuka selama sesi fokus YPT.',
                style: TextStyle(fontSize: 12, color: BookpaperPalette.textDim),
              ),
              const SizedBox(height: 14),

              // Search field
              Container(
                height: 42,
                decoration: BoxDecoration(
                  color: BookpaperPalette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: BookpaperPalette.stroke),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(Icons.search, size: 18, color: BookpaperPalette.textDim),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        style: const TextStyle(fontSize: 14, color: BookpaperPalette.text),
                        decoration: const InputDecoration(
                          hintText: 'Cari aplikasi...',
                          hintStyle: TextStyle(fontSize: 13, color: BookpaperPalette.textDim),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // App List
              Expanded(
                child: installedAppsAsync.when(
                  skipLoadingOnRefresh: false,
                  data: (apps) {
                    final filtered = _searchQuery.isEmpty
                        ? apps
                        : apps.where((a) => a.appName.toLowerCase().contains(_searchQuery)).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: Text(
                          _searchQuery.isEmpty ? 'Tidak ada aplikasi terpasang yang dapat dibuka.' : 'Tidak ada aplikasi yang cocok dengan pencarian.',
                          style: TextStyle(color: BookpaperPalette.textDim, fontSize: 13),
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final app = filtered[idx];
                        final isSelected = _selectedPackages.contains(app.packageName);

                        return CheckboxListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          title: Text(
                            app.appName,
                            style: const TextStyle(fontSize: 14, color: BookpaperPalette.text),
                          ),
                          subtitle: Text(
                            app.packageName,
                            style: const TextStyle(fontSize: 11, color: BookpaperPalette.textDim),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          value: isSelected,
                          activeColor: BookpaperPalette.accent,
                          checkColor: Colors.white,
                          onChanged: (val) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (val == true) {
                                _selectedPackages.add(app.packageName);
                              } else {
                                _selectedPackages.remove(app.packageName);
                              }
                            });
                          },
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => LauncherAppListFailure(error: e),
                ),
              ),

              const SizedBox(height: 16),

              // Save Button
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: BookpaperPalette.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  widget.onSaved(_selectedPackages.toList());
                  Navigator.pop(context);
                },
                child: Text(
                  'Simpan (${_selectedPackages.length} Aplikasi Diizinkan)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
