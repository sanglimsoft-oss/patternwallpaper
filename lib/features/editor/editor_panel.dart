import 'dart:math';

import 'package:flutter/material.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

import '../../core/l10n.dart';
import 'color_dialog.dart';
import 'editor_controller.dart';

typedef Edit = void Function(Project Function(Project));

const _swatches = [
  0xffffffff,
  0xfff2ede4,
  0xffd9d9d6,
  0xff8a8f94,
  0xff2b2d31,
  0xff000000,
  0xff1f3a5f,
  0xff2f5d50,
  0xffa4452f,
  0xffc9a227,
  0xff8fa9bf,
  0xffc58f8a,
];

class LayoutPanel extends StatelessWidget {
  const LayoutPanel({super.key, required this.project, required this.edit});

  final Project project;
  final Edit edit;

  @override
  Widget build(BuildContext context) {
    final types = {
      PatternType.grid: context.t('Grid', '격자'),
      PatternType.brick: context.t('Brick', '벽돌'),
      PatternType.halfDrop: context.t('Half-drop', '엇갈림'),
      PatternType.mirror: context.t('Mirror', '대칭'),
    };
    final orders = {
      PieceOrder.sequential: context.t('In order', '차례대로'),
      PieceOrder.rowShift: context.t('Row shift', '줄마다 밀기'),
      PieceOrder.random: context.t('Shuffled', '섞기'),
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(:key, :value) in types.entries)
              ChoiceChip(
                label: Text(value),
                selected: project.type == key,
                onSelected: (_) => edit((p) => p.copyWith(type: key)),
              ),
          ],
        ),
        if (project.pieces.length > 1) ...[
          const SizedBox(height: 12),
          Text(context.t('Order of pieces', '조각 순서')),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(:key, :value) in orders.entries)
                ChoiceChip(
                  label: Text(value),
                  selected: project.order == key,
                  onSelected: (_) => edit((p) => p.copyWith(order: key)),
                ),
              if (project.order == PieceOrder.random)
                ActionChip(
                  avatar: const Icon(Icons.shuffle, size: 18),
                  label: Text(context.t('Again', '다시 섞기')),
                  onPressed: () =>
                      edit((p) => p.copyWith(seed: Random().nextInt(1 << 30))),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class SizePanel extends StatelessWidget {
  const SizePanel({super.key, required this.project, required this.edit});

  final Project project;
  final Edit edit;

  @override
  Widget build(BuildContext context) {
    final size = project.sizeFraction.clamp(0.08, 0.9);
    final gap = project.gapFraction.clamp(-0.4, 1.0);
    final degrees = project.rotation * 180 / pi;
    final screen = View.of(context).physicalSize;
    final canvases = {
      context.t('This device', '이 기기'): Size2(
        screen.shortestSide,
        screen.longestSide,
      ),
      context.t('Phone', '휴대폰'): const Size2(1080, 2340),
      context.t('Tablet', '태블릿'): const Size2(2048, 2732),
      context.t('Desktop', 'PC'): const Size2(2560, 1440),
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${context.t('Wallpaper size', '배경화면 크기')} · '
          '${project.canvas.width.round()}×${project.canvas.height.round()}',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(:key, :value) in canvases.entries)
              ChoiceChip(
                label: Text(key),
                selected:
                    project.canvas.width == value.width &&
                    project.canvas.height == value.height,
                onSelected: (_) => edit((p) => p.resizeCanvas(value)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _LabeledSlider(
          label: context.t('Size', '크기'),
          value: size,
          min: 0.08,
          max: 0.9,
          onChanged: (v) => edit((p) => p.withSizing(v, gap)),
        ),
        _LabeledSlider(
          label: context.t('Spacing', '간격'),
          value: gap,
          min: -0.4,
          max: 1,
          onChanged: (v) => edit((p) => p.withSizing(size, v)),
        ),
        _LabeledSlider(
          label: context.t('Rotation', '회전'),
          value: degrees.clamp(-180, 180),
          min: -180,
          max: 180,
          onChanged: (v) => edit((p) => p.copyWith(rotation: v * pi / 180)),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => edit(
              (p) => p.copyWith(rotation: 0, offset: const Point2(0, 0)),
            ),
            child: Text(context.t('Reset angle and position', '회전·위치 초기화')),
          ),
        ),
      ],
    );
  }
}

class BackgroundPanel extends StatelessWidget {
  const BackgroundPanel({super.key, required this.project, required this.edit});

  final Project project;
  final Edit edit;

  @override
  Widget build(BuildContext context) {
    final background = project.background;
    final gradient = background is LinearGradientBackground ? background : null;
    final first = switch (background) {
      SolidBackground(:final color) => color,
      LinearGradientBackground(:final stops) => stops.first.color,
    };
    final second = gradient?.stops.last.color ?? 0xff2b2d31;

    Background build(int a, int b, double angle) => LinearGradientBackground(
      stops: [GradientStop(0, a), GradientStop(1, b)],
      angle: angle,
    );
    void setColor(int color, {required bool end}) => edit(
      (p) => p.copyWith(
        background: gradient == null
            ? SolidBackground(color)
            : build(end ? first : color, end ? color : second, gradient.angle),
      ),
    );

    Widget colors(String label, int selected, {required bool end}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(label),
        ),
        Wrap(
          children: [
            for (final color in _swatches)
              IconButton(
                tooltip:
                    '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0')}',
                isSelected: color == selected,
                onPressed: () => setColor(color, end: end),
                icon: _dot(context, color, color == selected),
              ),
            IconButton(
              tooltip: context.t('Custom colour', '직접 고르기'),
              icon: const Icon(Icons.colorize),
              onPressed: () async {
                final color = await pickColor(context, selected);
                if (color != null) setColor(color, end: end);
              },
            ),
          ],
        ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(context.t('Solid', '단색'))),
            ButtonSegment(
              value: true,
              label: Text(context.t('Gradient', '그라디언트')),
            ),
          ],
          selected: {gradient != null},
          onSelectionChanged: (s) => edit(
            (p) => p.copyWith(
              background: s.first
                  ? build(first, second, pi / 2)
                  : SolidBackground(first),
            ),
          ),
        ),
        colors(
          gradient == null
              ? context.t('Colour', '색')
              : context.t('Start colour', '시작 색'),
          first,
          end: false,
        ),
        if (gradient != null) ...[
          colors(context.t('End colour', '끝 색'), second, end: true),
          _LabeledSlider(
            label: context.t('Direction', '방향'),
            value: (gradient.angle * 180 / pi).clamp(0, 360),
            min: 0,
            max: 360,
            onChanged: (v) => edit(
              (p) => p.copyWith(background: build(first, second, v * pi / 180)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _dot(BuildContext context, int color, bool selected) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Color(color),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 3 : 1,
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      Slider(
        value: value,
        min: min,
        max: max,
        semanticFormatterCallback: (v) => '$label ${v.toStringAsFixed(2)}',
        onChanged: onChanged,
      ),
    ],
  );
}
