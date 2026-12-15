import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

Future<Uint8List> _png(ui.PictureRecorder recorder, int size) async {
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Could not render map artwork');
  return data.buffer.asUint8List();
}

Future<Uint8List> renderForestPattern() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (final center in const [
    Offset(10, 13),
    Offset(42, 8),
    Offset(26, 34),
    Offset(57, 38),
    Offset(8, 58),
    Offset(42, 58),
  ]) {
    final path = Path()
      ..moveTo(center.dx, center.dy - 8)
      ..lineTo(center.dx - 5, center.dy + 5)
      ..lineTo(center.dx + 5, center.dy + 5)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF438C7A));
    final side = Path()
      ..moveTo(center.dx, center.dy - 8)
      ..lineTo(center.dx + 5, center.dy + 5)
      ..lineTo(center.dx, center.dy + 5)
      ..close();
    canvas.drawPath(side, Paint()..color = const Color(0xFF286B60));
  }
  return _png(recorder, 64);
}

Future<Uint8List> renderSkierMarker() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawCircle(const Offset(24, 24), 22, Paint()..color = Colors.white);
  canvas.drawCircle(
    const Offset(24, 24),
    19,
    Paint()..color = const Color(0xFFFF975F),
  );
  final text = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(Icons.downhill_skiing.codePoint),
      style: TextStyle(
        fontFamily: Icons.downhill_skiing.fontFamily,
        package: Icons.downhill_skiing.fontPackage,
        fontSize: 28,
        color: Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset(24 - text.width / 2, 24 - text.height / 2));
  text.dispose();
  return _png(recorder, 48);
}
