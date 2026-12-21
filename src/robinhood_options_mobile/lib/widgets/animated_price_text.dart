import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

class AnimatedPriceText extends StatefulWidget {
  final double price;
  final NumberFormat? format;
  final TextStyle? style;
  final Duration duration;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final int? maxLines;
  final bool? softWrap;
  final Color? flashColorUp;
  final Color? flashColorDown;
  final String? semanticsLabel;
  final bool adaptiveDuration;

  const AnimatedPriceText({
    super.key,
    required this.price,
    this.format,
    this.style,
    this.duration = const Duration(milliseconds: 750), // 500
    this.overflow,
    this.textAlign,
    this.maxLines,
    this.softWrap,
    this.flashColorUp,
    this.flashColorDown,
    this.semanticsLabel,
    this.adaptiveDuration = true,
  });

  /// Computes a flash duration scaled by the relative price change:
  /// tiny ticks flash briskly (`350ms`), while `>= 1%` moves linger (`1800ms`).
  static Duration computeFlashDuration(double oldPrice, double newPrice) {
    final diff = (newPrice - oldPrice).abs();
    if (diff == 0 || !diff.isFinite) return const Duration(milliseconds: 350);
    final base = oldPrice.abs();
    final relChange = base > 0 ? diff / base : 0.01;
    final normalized = (relChange / 0.01).clamp(0.0, 1.0);
    final ms = (350 + (1450 * math.sqrt(normalized))).round();
    return Duration(milliseconds: ms);
  }

  @override
  State<AnimatedPriceText> createState() => _AnimatedPriceTextState();
}

class _AnimatedPriceTextState extends State<AnimatedPriceText>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    // Initialize with no animation
    _colorAnimation = AlwaysStoppedAnimation(widget.style?.color);
  }

  @override
  void didUpdateWidget(AnimatedPriceText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.price != oldWidget.price) {
      Color targetColor;
      final brightness = Theme.of(context).brightness;
      final defaultUpColor = brightness == Brightness.light
          ? Colors.green
          : Colors.lightGreenAccent;
      final defaultDownColor =
          brightness == Brightness.light ? Colors.red : Colors.redAccent;

      if (widget.price > oldWidget.price) {
        targetColor = widget.flashColorUp ?? defaultUpColor;
      } else if (widget.price < oldWidget.price) {
        targetColor = widget.flashColorDown ?? defaultDownColor;
      } else {
        targetColor = widget.style?.color ??
            DefaultTextStyle.of(context).style.color ??
            Theme.of(context).textTheme.bodyMedium?.color ??
            Colors.black;
      }

      // Resolve the end color (original text color)
      final endColor = widget.style?.color ??
          DefaultTextStyle.of(context).style.color ??
          Theme.of(context).textTheme.bodyMedium?.color;

      // Animate from flash color back to original color
      _controller.duration = widget.adaptiveDuration
          ? AnimatedPriceText.computeFlashDuration(
              oldWidget.price, widget.price)
          : widget.duration;
      _colorAnimation = ColorTween(
        begin: targetColor,
        end: endColor,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.format != null
        ? widget.format!.format(widget.price)
        : widget.price.toString();

    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) {
        return Text(
          text,
          style: (widget.style ?? const TextStyle()).copyWith(
            color: _controller.isAnimating
                ? _colorAnimation.value
                : widget.style?.color,
          ),
          overflow: widget.overflow,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          softWrap: widget.softWrap,
          semanticsLabel: widget.semanticsLabel,
        );
      },
    );
  }
}
