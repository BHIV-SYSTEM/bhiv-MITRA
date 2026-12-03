import 'package:flutter/material.dart';
import '../../core/constants.dart';

class ThinkingDots extends StatefulWidget {
  const ThinkingDots({super.key});

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<ThinkingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: MitraConstants.cardDark,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
        border: Border.all(color: MitraConstants.borderDark),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final phase = (_controller.value - (i * 0.18)) % 1.0;
              final bounce = phase < 0.5 ? (phase * 2) : ((1.0 - phase) * 2);
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 7,
                height: 7,
                transform: Matrix4.translationValues(0, -3.5 * bounce, 0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MitraConstants.primaryPurpleGlow.withValues(
                    alpha: 0.45 + (0.55 * bounce),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}
