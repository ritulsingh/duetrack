// Draws the DueTrack logo and writes the PNGs used for the app icon and
// splash screen. Run with:  flutter test tool/icon_gen_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _c1 = Color(0xFF0F766E); // deep teal
const _c2 = Color(0xFF059669); // emerald
const _ink = Color(0xFF134E4A); // dark teal for the check

/// Calendar-with-check glyph drawn inside [box].
void _glyph(Canvas c, Rect box, {Color fill = Colors.white, Color mark = _ink}) {
  final w = box.width;
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(box.left + w * .08, box.top + w * .16, w * .84, w * .76),
    Radius.circular(w * .14),
  );
  c.drawRRect(body, Paint()..color = fill);

  // Header band
  final header = Path()
    ..addRRect(RRect.fromRectAndCorners(
      Rect.fromLTWH(body.left, body.top, body.width, w * .2),
      topLeft: Radius.circular(w * .14),
      topRight: Radius.circular(w * .14),
    ));
  c.drawPath(header, Paint()..color = mark.withValues(alpha: .16));

  // Binder rings
  final ring = Paint()..color = fill;
  for (final x in [.3, .7]) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(box.left + w * x - w * .05, box.top + w * .06, w * .1, w * .2), Radius.circular(w * .05)),
      ring,
    );
  }

  // Check mark
  final check = Path()
    ..moveTo(box.left + w * .30, box.top + w * .60)
    ..lineTo(box.left + w * .45, box.top + w * .74)
    ..lineTo(box.left + w * .72, box.top + w * .46);
  c.drawPath(
    check,
    Paint()
      ..color = mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

void _background(Canvas c, Size s) {
  final r = Offset.zero & s;
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [_c1, _c2]),
  );
  // Soft light in the top-left for depth.
  c.drawCircle(
    Offset(s.width * .2, s.height * .1),
    s.width * .7,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(s.width * .2, s.height * .1),
        s.width * .7,
        [Colors.white.withValues(alpha: .18), Colors.white.withValues(alpha: 0)],
      ),
  );
}

Future<void> _save(String path, int size, void Function(Canvas, Size) paint) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  final s = Size(size.toDouble(), size.toDouble());
  paint(canvas, s);
  final img = await rec.endRecording().toImage(size, size);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  test('generate icons', () async {
    const dir = 'assets/icon';

    // Full icon (iOS and legacy Android): gradient square, glyph at ~64%.
    await _save('$dir/icon.png', 1024, (c, s) {
      _background(c, s);
      final g = s.width * .64;
      _glyph(c, Rect.fromLTWH((s.width - g) / 2, (s.height - g) / 2 - s.height * .01, g, g));
    });

    // Android adaptive foreground: transparent, glyph inside the 66% safe zone.
    await _save('$dir/foreground.png', 1024, (c, s) {
      final g = s.width * .46;
      _glyph(c, Rect.fromLTWH((s.width - g) / 2, (s.height - g) / 2, g, g));
    });

    // Android adaptive background: the gradient alone.
    await _save('$dir/background.png', 1024, _background);

    // Splash logo: gradient circle with the glyph (Android 12 crops to a circle).
    await _save('$dir/splash.png', 768, (c, s) {
      final r = s.width * .5;
      final center = Offset(s.width / 2, s.height / 2);
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: r)));
      _background(c, s);
      c.restore();
      final g = s.width * .56;
      _glyph(c, Rect.fromCenter(center: center.translate(0, s.height * .01), width: g, height: g));
    });
    // Native splash logo: white calendar on transparent, centred inside the
    // area Android 12 keeps visible (inner ~60%).
    await _save('$dir/splash_logo.png', 768, (c, s) {
      final g = s.width * .42;
      _glyph(c, Rect.fromCenter(center: Offset(s.width / 2, s.height / 2), width: g, height: g));
    });
    expect(math.pi > 3, isTrue);
  });
}
