import 'dart:math' as math;

import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// True when the user (or a test) asked the system for less motion.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades and slides [child] up when it first appears. [delay] staggers lists.
class FadeSlideIn extends StatefulWidget {
  const new({
    required this.child,
    this.delay = Duration.zero,
    this.offset = 16,
    super.key,
  });

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    final total = widget.delay + AppTokens.slow;
    final start = widget.delay.inMilliseconds / total.inMilliseconds;
    _c = AnimationController(vsync: this, duration: total)..forward();
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    builder: (context, child) => Opacity(
      opacity: _t.value,
      child: Transform.translate(
        offset: Offset(0, widget.offset * (1 - _t.value)),
        child: child,
      ),
    ),
    child: widget.child,
  );
}

/// Lifts [child] slightly and adds a soft shadow under the mouse.
class HoverLift extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final shadow = Theme.of(context).colorScheme.primary
        .withValues(alpha: 0.12);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppTokens.fast,
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: [
            if (_hover)
              BoxShadow(
                color: shadow,
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

/// Moving highlight over grey placeholders while content loads.
class Shimmer extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1B2140) : const Color(0xFFE9EBF3);
    final shine = dark ? const Color(0xFF2A3260) : const Color(0xFFF8F9FD);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          colors: [base, shine, base],
          stops: const [0.35, 0.5, 0.65],
          begin: Alignment(-1 - 2 + 4 * _c.value, -0.3),
          end: Alignment(1 - 2 + 4 * _c.value, 0.3),
        ).createShader(rect),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// A rounded placeholder block for skeleton screens.
class SkeletonBox extends StatelessWidget {
  const new({this.height = 16, this.width, this.radius, super.key});

  final double height;
  final double? width;
  final double? radius;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius ?? AppTokens.radiusSm),
    ),
  );
}

/// Generic skeleton: a row of KPI tiles and a few content cards.
class PageSkeleton extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Semantics(
      label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
      child: Shimmer(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (var i = 0; i < (wide ? 4 : 2); i++) ...[
                    if (i > 0) const SizedBox(width: AppTokens.space12),
                    const Expanded(child: SkeletonBox(height: 92, radius: 16)),
                  ],
                ],
              ),
              const SizedBox(height: AppTokens.space16),
              const SkeletonBox(height: 220, radius: 16),
              const SizedBox(height: AppTokens.space16),
              for (var i = 0; i < 3; i++) ...[
                Row(
                  children: [
                    const SkeletonBox(height: 40, width: 40, radius: 20),
                    const SizedBox(width: AppTokens.space12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 160 + 40.0 * i, height: 12),
                          const SizedBox(height: 8),
                          const SkeletonBox(width: 90, height: 10),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space16),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Staggered entrance for the first items of a list; later ones (reached by
/// scrolling) appear at once so long lists never feel slow.
Widget staggered(int i, Widget child) => i < 12
    ? FadeSlideIn(
        delay: Duration(milliseconds: 45 * i),
        child: child,
      )
    : child;

/// Three bouncing dots: "the assistant is typing".
class TypingDots extends StatefulWidget {
  const new({super.key});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Transform.translate(
              // Each dot peaks a third of a cycle after the previous one.
              offset: Offset(
                0,
                -4 * math.max(0, math.sin((_c.value - i / 3) * 2 * math.pi)),
              ),
              child: Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}

/// [staggered] applied to a whole list of children.
List<Widget> staggerAll(List<Widget> children) => [
  for (final (i, w) in children.indexed) staggered(i, w),
];
