import 'package:material_ui/material_ui.dart';

const ink = Color(0xff192042);
const secondary = Color(0xff535d7b);
const indigo = Color(0xff4945c7);
const teal = Color(0xff007568);
const danger = Color(0xffaf314a);
const outline = Color(0xffdce0f0);

class Welcome extends StatelessWidget {
  const Welcome(this.choose, {super.key});
  final ValueChanged<String> choose;

  static const prompts = [
    (
      Icons.lightbulb_outline_rounded,
      'Brainstorm',
      'Suggest three creative ways to reuse a glass jar.',
      indigo,
    ),
    (
      Icons.landscape_outlined,
      'Explore',
      'Plan a weekend of scenic walks in Taipei.',
      teal,
    ),
    (
      Icons.code_rounded,
      'Learn Dart',
      'Explain Dart streams with a short example.',
      Color(0xffa54b25),
    ),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final compact = space.maxWidth < 640;
      final short = space.maxHeight < 440;
      final cards = [
        for (final (icon, title, text, color) in prompts)
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => choose(text),
              child: Padding(
                padding: EdgeInsets.all(compact ? 12 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: Icon(icon, color: color, size: 20),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.north_east_rounded,
                          color: secondary,
                          size: 17,
                        ),
                      ],
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 12),
                      Text(
                        text,
                        style: const TextStyle(height: 1.45, color: secondary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ];
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: space.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(height: short ? 4 : 16),
              CustomPaint(
                size: short
                    ? const Size(144, 72)
                    : compact
                    ? const Size(192, 96)
                    : const Size(280, 140),
                painter: const _Signal(),
              ),
              const SizedBox(height: 12),
              Text(
                'What’s on your mind?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact
                      ? 28
                      : short
                      ? 32
                      : 40,
                  letterSpacing: -1.1,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Start with a prompt, an image or your voice.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: secondary),
              ),
              SizedBox(
                height: short
                    ? 16
                    : compact
                    ? 24
                    : 38,
              ),
              if (compact)
                Column(spacing: 8, children: cards)
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [for (final card in cards) Expanded(child: card)],
                  ),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      );
    },
  );
}

// A voice waveform crossing two speech bubbles, echoing the SDK banner.
class _Signal extends CustomPainter {
  const _Signal();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 280);
    final paint = Paint()..strokeCap = StrokeCap.round;
    void star(double x, double y, double r, Color color) {
      final path = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + 1, y - 1, x + r, y)
        ..quadraticBezierTo(x + 1, y + 1, x, y + r)
        ..quadraticBezierTo(x - 1, y + 1, x - r, y)
        ..quadraticBezierTo(x - 1, y - 1, x, y - r);
      canvas.drawPath(path, paint..color = color);
    }

    const mint = Color(0xff42dec5);
    star(55, 39, 14, mint);
    star(227, 94, 11, indigo);
    star(237, 27, 6, const Color(0xff9694fb));
    canvas.drawCircle(
      const Offset(71, 105),
      4,
      paint..color = const Color(0xffacaaff),
    );
    canvas.drawCircle(const Offset(251, 70), 3, paint..color = mint);
    canvas.drawCircle(const Offset(30, 76), 3, paint..color = indigo);
    final back = Path()
      ..addRRect(RRect.fromLTRBR(133, 12, 211, 76, const Radius.circular(27)))
      ..moveTo(175, 68)
      ..lineTo(203, 88)
      ..lineTo(201, 53)
      ..close();
    canvas.drawPath(back, paint..color = mint);
    for (final x in [164.0, 177.0, 190.0]) {
      canvas.drawCircle(Offset(x, 35), 3.7, paint..color = ink);
    }
    final bubble = Path()
      ..addRRect(RRect.fromLTRBR(78, 41, 179, 114, const Radius.circular(32)))
      ..moveTo(87, 89)
      ..lineTo(87, 130)
      ..lineTo(126, 103)
      ..close();
    canvas.drawShadow(bubble, indigo, 7, true);
    canvas.drawPath(
      bubble,
      paint
        ..shader = const LinearGradient(
          colors: [Color(0xff7368f6), Color(0xff3832ac)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bubble.getBounds()),
    );
    paint
      ..shader = null
      ..color = Colors.white
      ..strokeWidth = 5;
    var x = 101.0;
    for (final height in [4, 10, 6, 19, 10, 15, 7, 3]) {
      canvas.drawLine(
        Offset(x, 77.0 - height),
        Offset(x, 77.0 + height),
        paint,
      );
      x += 8;
    }
  }

  @override
  bool shouldRepaint(_Signal oldDelegate) => false;
}
