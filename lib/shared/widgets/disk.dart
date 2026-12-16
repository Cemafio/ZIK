import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../app/theme/aura_theme.dart';

/// Disque vinyle qui tourne tant que [playing] est vrai et s'arrête à sa
/// position quand la lecture est en pause. La pochette est au centre.
class VinylDisc extends StatefulWidget {
  const VinylDisc({
    super.key,
    required this.playing,
    this.artworkPath,
    this.size = 300,
    this.secondsPerTurn = 6,
    this.labelColor = const Color.fromARGB(255, 26, 26, 26),
  });

  final bool playing;

  /// Chemin du fichier image de la pochette (comme `LocalTrack.artworkPath`).
  final String? artworkPath;
  final double size;

  /// Durée d'un tour complet. Un vrai 33 tours ferait 1,8 s : trop rapide
  /// à l'écran.
  final int secondsPerTurn;

  /// Couleur de l'étiquette quand il n'y a pas de pochette.
  final Color labelColor;

  @override
  State<VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    // Créé ici (et non en `late final` paresseux) pour éviter l'erreur
    // "Looking up a deactivated widget's ancestor" au dispose.
    _controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.secondsPerTurn),
    );
    if (widget.playing) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.secondsPerTurn != widget.secondsPerTurn) {
      _controller.duration = Duration(seconds: widget.secondsPerTurn);
    }
    if (widget.playing && !_controller.isAnimating) {
      _controller.repeat(); // reprend là où le disque s'était arrêté
    } else if (!widget.playing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final labelSize = size * .34;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .45),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Partie qui tourne : sillons + étiquette.
              RotationTransition(
                turns: _controller,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const CustomPaint(
                      size: Size.infinite,
                      painter: _GroovesPainter(),
                    ),
                    Container(
                      width: labelSize,
                      height: labelSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF0B0B0D),
                          width: size * .012,
                        ),
                      ),
                      child: ClipOval(child: _label()),
                    ),
                    // Trou central.
                    Container(
                      width: size * .04,
                      height: size * .04,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF0B0B0D),
                      ),
                    ),
                  ],
                ),
              ),
              // Reflets fixes : la lumière ne tourne pas avec le disque.
              const IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _ShinePainter(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label() {
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            widget.labelColor,
            Color.lerp(widget.labelColor, Colors.black, .55)!,
          ],
        ),
      ),
      // child: Icon(
      //   Icons.music_note_rounded,
      //   color: Colors.white.withValues(alpha: .85),
      //   size: widget.size * .12,
      // ),
    );
    final path = widget.artworkPath;
    if (path == null || path.isEmpty) return fallback;
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _GroovesPainter extends CustomPainter {
  const _GroovesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 1.7;

    // Fond noir légèrement dégradé.
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1D1D22), Color(0xFF09090B)],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );

    // Sillons fins.
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    var i = 0;
    for (var radius = r * .36; radius < r * .96; radius += r * .018) {
      groove.color = Colors.white.withValues(alpha: i.isEven ? .05 : .09);
      canvas.drawCircle(center, radius, groove);
      i++;
    }

    // Espaces entre les plages.
    final gap = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .012
      ..color = Colors.black.withValues(alpha: .75);
    for (final fraction in const [.5, .68, .82]) {
      canvas.drawCircle(center, r * fraction, gap);
    }

    // Bord du disque.
    canvas.drawCircle(
      center,
      r * .985,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .03
        ..color = Colors.white.withValues(alpha: .06),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ShinePainter extends CustomPainter {
  const _ShinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 1.7;
    final rect = Rect.fromCircle(center: center, radius: r);
    final glow = Colors.white.withValues(alpha: .14);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            glow,
            Colors.transparent,
            Colors.transparent,
            glow,
            Colors.transparent,
            Colors.transparent,
          ],
          stops: const [0, .08, .16, .5, .58, .66, 1],
          transform: const GradientRotation(-math.pi / 4),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}