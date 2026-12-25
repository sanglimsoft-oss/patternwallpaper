import 'package:flutter/material.dart';

import '../../core/l10n.dart';

/// Picks any opaque colour with hue, saturation and brightness sliders.
Future<int?> pickColor(BuildContext context, int initial) {
  var hsv = HSVColor.fromColor(Color(initial));
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        Widget row(
          String label,
          double value,
          double max,
          HSVColor Function(double) set,
        ) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            Slider(
              value: value,
              max: max,
              onChanged: (v) => setState(() => hsv = set(v)),
            ),
          ],
        );
        return AlertDialog(
          title: Text(context.t('Colour', '색')),
          scrollable: true,
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: 56, color: hsv.toColor()),
                const SizedBox(height: 12),
                row(context.t('Hue', '색상'), hsv.hue, 360, hsv.withHue),
                row(
                  context.t('Saturation', '채도'),
                  hsv.saturation,
                  1,
                  hsv.withSaturation,
                ),
                row(context.t('Brightness', '밝기'), hsv.value, 1, hsv.withValue),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.t('Cancel', '취소')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, hsv.toColor().toARGB32()),
              child: Text(context.t('OK', '확인')),
            ),
          ],
        );
      },
    ),
  );
}
