import 'package:flutter/material.dart';
import 'package:babygo_front/theme/app_theme.dart';

/// 用一排星星表达进度，带轻量填充动画。
class StarProgress extends StatelessWidget {
  final double progress;
  final int starCount;
  final double size;

  const StarProgress({
    super.key,
    required this.progress,
    this.starCount = 5,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: AppTokens.durationNormal,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final filled = (value * starCount).round();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(starCount, (index) {
            final active = index < filled;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AnimatedScale(
                scale: active ? 1.0 : 0.86,
                duration: AppTokens.durationFast,
                child: Icon(
                  Icons.star_rounded,
                  size: size,
                  color: active ? AppTokens.star : Colors.grey.shade300,
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// 根据累计积分展示等级徽章。
class LevelBadge extends StatelessWidget {
  final num score;

  const LevelBadge({super.key, required this.score});

  @override
  Widget build(BuildContext context) {
    final level = (score.toInt() ~/ 100) + 1;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.6), width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 16, color: AppTokens.star),
          Text(
            'Lv.$level',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AppTokens.kidPrimaryDark,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
