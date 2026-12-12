import 'package:material_ui/material_ui.dart';

import '../core/motion.dart';

/// Smoothly animates an integer rupee value using [formatter], respecting reduced motion.
class AnimatedAmount extends StatefulWidget {
  final int value;
  final String Function(int value) formatter;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  const AnimatedAmount({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.maxLines,
    this.overflow,
  });

  @override
  State<AnimatedAmount> createState() => _AnimatedAmountState();
}

class _AnimatedAmountState extends State<AnimatedAmount> {
  late int _previousValue;

  @override
  void initState() {
    super.initState();
    _previousValue = widget.value;
  }

  @override
  void didUpdateWidget(covariant AnimatedAmount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _previousValue = oldWidget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.effectiveDuration(
      context,
      const Duration(milliseconds: 280),
    );
    if (duration == Duration.zero) {
      return Text(
        widget.formatter(widget.value),
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        begin: _previousValue.toDouble(),
        end: widget.value.toDouble(),
      ),
      duration: duration,
      curve: AppMotion.pageCurve,
      builder: (context, animated, _) {
        return Text(
          widget.formatter(animated.round()),
          style: widget.style,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
        );
      },
    );
  }
}
