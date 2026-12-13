import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../widgets/activity_icon.dart';
import '../../../models/habit.dart';
import '../../../providers/sadar_providers.dart';

class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  final PageController _pageCtrl = PageController();
  int _currentPage = 0;

  final Set<String> _selectedTopics = {};
  final Set<int> _selectedInspirations = {};

  static const List<
    ({String title, String icon, String topic, int target, int color})
  > _inspirations = [
    (
      title: 'Fokus',
      icon: 'computer',
      topic: 'Belajar',
      target: 45,
      color: 0xFFF0C987,
    ),
    (
      title: 'Olahraga',
      icon: 'running',
      topic: 'Olahraga',
      target: 30,
      color: 0xFFF0C987,
    ),
    (
      title: 'Membaca',
      icon: 'book',
      topic: 'Membaca',
      target: 20,
      color: 0xFFF0C987,
    ),
    (
      title: 'Meditasi',
      icon: 'meditate',
      topic: 'Ibadah',
      target: 15,
      color: 0xFFF0C987,
    ),
    (
      title: 'Belajar bahasa',
      icon: 'language',
      topic: 'Bahasa',
      target: 20,
      color: 0xFFF0C987,
    ),
    (
      title: 'Menulis jurnal',
      icon: 'writing',
      topic: 'Kreativitas',
      target: 15,
      color: 0xFFF0C987,
    ),
    (
      title: 'Waktu bersama keluarga',
      icon: 'home',
      topic: 'Keluarga',
      target: 30,
      color: 0xFFF0C987,
    ),
  ];

  List<int> get _visibleInspirations =>
      List.generate(_inspirations.length, (i) => i)
          .where(
            (i) =>
                _selectedTopics.isEmpty ||
                _selectedTopics.contains(_inspirations[i].topic),
          )
          .toList();

  void _nextPage() {
    HapticFeedback.selectionClick();
    if (_currentPage < 4) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _finishOnboarding();
    }
  }

  Future<void> _finishOnboarding() async {
    HapticFeedback.mediumImpact();
    final repo = ref.read(sadarRepoProvider);
    final existingNames = (await repo.getHabits())
        .map((habit) => habit.name.trim().toLowerCase())
        .toSet();
    for (final i in _selectedInspirations.toList()..sort()) {
      final item = _inspirations[i];
      if (existingNames.contains(item.title.toLowerCase())) continue;
      final h = Habit()
        ..name = item.title
        ..iconKey = item.icon
        ..target = item.target
        ..unit = HabitUnit.min
        ..colorValue = item.color
        ..orderIndex = i
        ..createdAt = DateTime.now();
      await repo.upsertHabit(h);
    }
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BookpaperPalette.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Top page indicators
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  final active = index == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 24 : 8,
                    height: 4,
                    decoration: BoxDecoration(
                      color: active ? BookpaperPalette.accent : BookpaperPalette.stroke,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }),
              ),
            ),

            Expanded(
              child: PageView(
                controller: _pageCtrl,
                onPageChanged: (i) => setState(() => _currentPage = i),
                children: [
                  _buildStep1(),
                  _buildStep2(),
                  _buildStep3(),
                  _buildStep4(),
                  _buildStep5(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1() {
    return _buildContainer(
      children: [
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: BookpaperPalette.accent.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: BookpaperPalette.accent.withValues(alpha: 0.4)),
          ),
          child: const Icon(
            Icons.spa_rounded,
            size: 54,
            color: BookpaperPalette.accent,
          ),
        ),
        const SizedBox(height: 32),
        const Text(
          'SADAR',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: 4.0,
            color: BookpaperPalette.text,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Lihat tujuanmu. Pilih satu langkah untuk hari ini.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            color: BookpaperPalette.textDim,
            height: 1.4,
          ),
        ),
        const Spacer(),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BookpaperPalette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _nextPage,
          child: const Text(
            'Mulai',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildStep2() {
    return _buildContainer(
      children: [
        const Spacer(),
        const Text(
          'Apa yang ingin kamu jaga?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: BookpaperPalette.text,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Pilih hal yang ingin kamu beri ruang dalam hari ini.',
          style: TextStyle(
            fontSize: 14,
            color: BookpaperPalette.textDim,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 32),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children:
              [
                'Ibadah',
                'Belajar',
                'Olahraga',
                'Bahasa',
                'Membaca',
                'Kreativitas',
                'Keluarga',
              ].map((topic) {
                final isSel = _selectedTopics.contains(topic);
                return FilterChip(
                  selected: isSel,
                  label: Text(topic),
                  labelStyle: TextStyle(
                    color: isSel ? Colors.white : BookpaperPalette.text,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                  ),
                  selectedColor: BookpaperPalette.accent,
                  backgroundColor: BookpaperPalette.card,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedTopics.add(topic);
                      } else {
                        _selectedTopics.remove(topic);
                      }
                    });
                  },
                );
              }).toList(),
        ),
        const Spacer(),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BookpaperPalette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _nextPage,
          child: const Text(
            'Lanjut',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildStep3() {
    return _buildContainer(
      children: [
        const SizedBox(height: 16),
        const Text(
          'Pilih kebiasaan',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: BookpaperPalette.text,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Pilih yang ingin kamu mulai. Pilihan bisa diubah nanti.',
          style: TextStyle(fontSize: 13, color: BookpaperPalette.textDim),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: ListView.separated(
            itemCount: _visibleInspirations.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final sourceIndex = _visibleInspirations[i];
              final item = _inspirations[sourceIndex];
              final selected = _selectedInspirations.contains(sourceIndex);
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() {
                  if (selected) {
                    _selectedInspirations.remove(sourceIndex);
                  } else {
                    _selectedInspirations.add(sourceIndex);
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? BookpaperPalette.accent.withValues(alpha: 0.12)
                        : BookpaperPalette.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? BookpaperPalette.accent
                          : BookpaperPalette.stroke,
                    ),
                  ),
                  child: Row(
                    children: [
                      ActivityIcon(
                        iconKey: item.icon,
                        size: 20,
                        color: BookpaperPalette.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: BookpaperPalette.text,
                          ),
                        ),
                      ),
                      Text(
                        '${item.target} min',
                        style: const TextStyle(
                          fontSize: 12,
                          color: BookpaperPalette.accent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 20,
                        color: selected
                            ? BookpaperPalette.accent
                            : BookpaperPalette.textDim,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BookpaperPalette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _nextPage,
          child: const Text(
            'Lanjut',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildStep4() {
    return _buildContainer(
      children: [
        const Spacer(),
        const Text(
          'Catat yang kamu jalani',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: BookpaperPalette.text,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Timer mencatat durasi nyata. Kebiasaan bisa diubah kapan saja.',
          style: TextStyle(
            fontSize: 14,
            color: BookpaperPalette.textDim,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: BookpaperPalette.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: BookpaperPalette.stroke),
          ),
          child: Text(
            _selectedInspirations.isEmpty
                ? 'Belum ada kebiasaan dipilih. Kamu bisa menambahkannya nanti.'
                : '${_selectedInspirations.length} kebiasaan dipilih. Kamu bisa mengubahnya kapan saja.',
            style: const TextStyle(color: BookpaperPalette.text, height: 1.4),
          ),
        ),
        const Spacer(),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BookpaperPalette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _nextPage,
          child: const Text(
            'Lanjut',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildStep5() {
    return _buildContainer(
      children: [
        const Spacer(),
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 64,
          color: BookpaperPalette.accent,
        ),
        const SizedBox(height: 24),
        const Text(
          'Siap mulai',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: BookpaperPalette.text,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Tujuanmu tersimpan. Pilih satu tindakan untuk memulainya.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            color: BookpaperPalette.textDim,
            height: 1.5,
          ),
        ),
        const Spacer(),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BookpaperPalette.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _finishOnboarding,
          child: const Text(
            'Buka Sadar',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildContainer({required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: children,
        ),
      ),
    );
  }
}
