import 'package:flutter/material.dart';
import 'package:icxl_rtemp_companion/theme/app_theme.dart';

/// Header surface shared by discovery and the live instrument panel.
class RiderHeader extends StatelessWidget {
  const RiderHeader({super.key, required this.child, this.showSensor = false});
  final Widget child;
  final bool showSensor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTokens.ink,
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: LayoutBuilder(
          builder: (context, box) {
            final graphic =
                showSensor &&
                box.maxWidth > 245 &&
                MediaQuery.textScalerOf(context).scale(16) < 22;
            return Row(
              children: [
                Expanded(child: child),
                if (graphic) ...[
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: CustomPaint(
                      size: Size(box.maxWidth > 360 ? 126 : 86, 82),
                      painter: const _SensorPainter(),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Profile of the chest-worn sensor, with its two status lights and strap.
class _SensorPainter extends CustomPainter {
  const _SensorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 120;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.rotate(-.25);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final radius in [56.0, 66.0, 76.0]) {
      stroke.color = AppTokens.mint.withValues(alpha: .19);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        -1.4,
        1.05,
        false,
        stroke,
      );
    }
    stroke.color = AppTokens.mint.withValues(alpha: .5);
    for (final y in [-9.0, 9.0]) {
      canvas.drawLine(Offset(-58, y), Offset(-35, y), stroke);
      canvas.drawLine(Offset(35, y), Offset(58, y), stroke);
    }
    final pod = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 76, height: 43),
      const Radius.circular(20),
    );
    canvas.drawRRect(pod, Paint()..color = const Color(0xff235345));
    stroke.color = AppTokens.mint;
    canvas.drawRRect(pod, stroke);
    canvas.drawRRect(
      pod.deflate(4),
      stroke..color = AppTokens.mint.withValues(alpha: .3),
    );
    final trace = Path()
      ..moveTo(-19, 1)
      ..lineTo(-12, 1)
      ..lineTo(-8, -6)
      ..lineTo(-3, 6)
      ..lineTo(1, 0)
      ..lineTo(6, 0);
    canvas.drawPath(trace, stroke..color = AppTokens.mint);
    canvas.drawCircle(
      const Offset(17, -4),
      2,
      Paint()..color = AppTokens.coral,
    );
    canvas.drawCircle(const Offset(17, 4), 2, Paint()..color = AppTokens.mint);
  }

  @override
  bool shouldRepaint(covariant _SensorPainter oldDelegate) => false;
}
