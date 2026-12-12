import 'package:flutter/material.dart';

import '../core/theme.dart';

class ColorSwatchPicker extends StatefulWidget {
  const ColorSwatchPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<ColorSwatchPicker> createState() => _ColorSwatchPickerState();
}

class _ColorSwatchPickerState extends State<ColorSwatchPicker> {
  int _activeCategory = 0; // 0: Bookpaper, 1: classic colors
  double _hue = 38;
  double _saturation = 0.42;
  double _value = 0.88;
  bool _showCustomColor = false;

  @override
  void initState() {
    super.initState();
    _syncHsv(widget.value);
    _showCustomColor =
        !pastelBookColors.contains(widget.value) &&
        !presetColors.contains(widget.value);
  }

  @override
  void didUpdateWidget(covariant ColorSwatchPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _syncHsv(widget.value);
  }

  void _syncHsv(int argb) {
    final hsv = HSVColor.fromColor(Color(argb));
    _hue = hsv.hue;
    _saturation = hsv.saturation;
    _value = hsv.value;
  }

  void _emitColor() {
    final color = HSVColor.fromAHSV(1, _hue, _saturation, _value).toColor();
    widget.onChanged(color.toARGB32());
  }

  @override
  Widget build(BuildContext context) {
    final colors = _activeCategory == 0 ? pastelBookColors : presetColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _tabButton(0, 'Bookpaper'),
            const SizedBox(width: 8),
            _tabButton(1, 'Warna cerah'),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: colors.map((c) {
            final selected = c == widget.value;
            return GestureDetector(
              onTap: () => widget.onChanged(c),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Colors.white : Colors.white24,
                    width: selected ? 2.5 : 1.0,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Color(c).withValues(alpha: 0.35),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: selected
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : null,
              ),
            );
          }).toList(),
        ),
        TextButton.icon(
          onPressed: () => setState(() => _showCustomColor = !_showCustomColor),
          icon: Icon(
            _showCustomColor ? Icons.expand_less_rounded : Icons.tune_rounded,
            size: 18,
          ),
          label: Text(
            _showCustomColor ? 'Tutup pemilih warna' : 'Pilih warna bebas',
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppPalette.textDim,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          ),
        ),
        if (_showCustomColor) ...[
          const SizedBox(height: 4),
          _buildCustomColorControl(context),
        ],
      ],
    );
  }

  Widget _buildCustomColorControl(BuildContext context) {
    final selectedColor = Color(widget.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Warna pilihan',
                style: TextStyle(
                  color: AppPalette.textDim,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: selectedColor,
                shape: BoxShape.circle,
                border: Border.all(color: AppPalette.stroke),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _SaturationValuePlane(
          hue: _hue,
          saturation: _saturation,
          value: _value,
          onChanged: (saturation, value) {
            setState(() {
              _saturation = saturation;
              _value = value;
            });
            _emitColor();
          },
        ),
        const SizedBox(height: 4),
        _HueStrip(
          hue: _hue,
          onChanged: (hue) {
            setState(() => _hue = hue);
            _emitColor();
          },
        ),
      ],
    );
  }

  Widget _tabButton(int index, String label) {
    final active = _activeCategory == index;
    return GestureDetector(
      onTap: () => setState(() => _activeCategory = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? AppPalette.accent.withValues(alpha: 0.15)
              : AppPalette.bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? AppPalette.accent : AppPalette.stroke,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? AppPalette.accent : AppPalette.textDim,
          ),
        ),
      ),
    );
  }
}

class _SaturationValuePlane extends StatelessWidget {
  const _SaturationValuePlane({
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  final double hue;
  final double saturation;
  final double value;
  final void Function(double saturation, double value) onChanged;

  void _select(Offset localPosition, Size size) {
    onChanged(
      (localPosition.dx / size.width).clamp(0.0, 1.0),
      (1 - localPosition.dy / size.height).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, 120);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _select(details.localPosition, size),
          onPanDown: (details) => _select(details.localPosition, size),
          onPanUpdate: (details) => _select(details.localPosition, size),
          child: CustomPaint(
            size: size,
            painter: _SaturationValuePainter(
              hue: hue,
              saturation: saturation,
              value: value,
            ),
          ),
        );
      },
    );
  }
}

class _HueStrip extends StatelessWidget {
  const _HueStrip({required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  void _select(Offset position, Size size) => onChanged(
    (((position.dx - 9) / (size.width - 18)).clamp(0.0, 1.0) * 360).toDouble(),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(constraints.maxWidth, 28);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => _select(details.localPosition, size),
        onPanDown: (details) => _select(details.localPosition, size),
        onPanUpdate: (details) => _select(details.localPosition, size),
        child: CustomPaint(
          size: size,
          painter: _HueStripPainter(position: hue / 360),
        ),
      );
    },
  );
}

class _HueStripPainter extends CustomPainter {
  const _HueStripPainter({required this.position});

  final double position;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 8, size.width, 12);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFFFF0000),
            Color(0xFFFFFF00),
            Color(0xFF00FF00),
            Color(0xFF00FFFF),
            Color(0xFF0000FF),
            Color(0xFFFF00FF),
            Color(0xFFFF0000),
          ],
        ).createShader(rect),
    );
    final x = 9 + position * (size.width - 18);
    canvas.drawCircle(
      Offset(x, size.height / 2),
      9,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      Offset(x, size.height / 2),
      7,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _HueStripPainter oldDelegate) =>
      oldDelegate.position != position;
}

class _SaturationValuePainter extends CustomPainter {
  const _SaturationValuePainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  final double hue;
  final double saturation;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    canvas.drawRRect(rrect, Paint()..color = base);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Colors.transparent],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
    final point = Offset(saturation * size.width, (1 - value) * size.height);
    canvas.drawCircle(
      point,
      9,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      point,
      7,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SaturationValuePainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.saturation != saturation ||
      oldDelegate.value != value;
}
