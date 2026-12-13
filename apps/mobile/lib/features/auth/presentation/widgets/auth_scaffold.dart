import 'dart:math' as math;

import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_messages.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Auth layout: animated brand panel beside the form on wide screens,
/// gradient header above a floating card on phones.
class AuthScaffold extends StatelessWidget {
  const new({
    required this.title,
    required this.children,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: Text(
              title,
              style: theme.textTheme.headlineMedium,
              textAlign: wide ? TextAlign.start : TextAlign.center,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppTokens.space8),
            FadeSlideIn(
              delay: const Duration(milliseconds: 60),
              child: Text(
                subtitle!,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: wide ? TextAlign.start : TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space24),
          FadeSlideIn(
            delay: const Duration(milliseconds: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );

    if (wide) {
      return Scaffold(
        backgroundColor: theme.colorScheme.surface,
        body: Row(
          children: [
            const Expanded(flex: 11, child: _BrandPanel()),
            Expanded(
              flex: 9,
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppTokens.space32),
                    child: form,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 280,
            child: _AnimatedGradient(),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppTokens.space16),
                child: Column(
                  children: [
                    const SizedBox(height: AppTokens.space16),
                    const _BrandMark(light: true),
                    const SizedBox(height: AppTokens.space24),
                    FadeSlideIn(
                      offset: 24,
                      child: Card(
                        elevation: 12,
                        shadowColor: Colors.black26,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusLg,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppTokens.space24),
                          child: form,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const new({this.light = false});

  final bool light;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: const Icon(Icons.auto_graph_rounded, color: Colors.white),
        ),
        const SizedBox(width: AppTokens.space12),
        Flexible(
          child: Text(
            l.appTitle,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// Brand gradient with slowly drifting glow blobs. Still when the system
/// asks for reduced motion.
class _AnimatedGradient extends StatefulWidget {
  const new({this.child});

  final Widget? child;

  @override
  State<_AnimatedGradient> createState() => _AnimatedGradientState();
}

class _AnimatedGradientState extends State<_AnimatedGradient>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF312E81), Color(0xFF5B5BF6), Color(0xFF9333EA)],
      ),
    ),
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value * 2 * math.pi;
        return Stack(
          fit: StackFit.expand,
          children: [
            _blob(
              Alignment(-0.8 + 0.3 * math.sin(t), -0.7 + 0.2 * math.cos(t)),
              const Color(0xFF22D3EE),
              420,
            ),
            _blob(
              Alignment(0.9 + 0.2 * math.cos(t), 0.6 + 0.3 * math.sin(t)),
              const Color(0xFFD946EF),
              480,
            ),
            _blob(
              Alignment(0.2 * math.sin(2 * t), 0.1 * math.cos(t)),
              const Color(0xFF818CF8),
              360,
            ),
            ?child,
          ],
        );
      },
      child: widget.child,
    ),
  );

  Widget _blob(Alignment at, Color color, double size) => Align(
    alignment: at,
    child: IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.45), color.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );
}

class _BrandPanel extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final points = [
      (Icons.auto_awesome_rounded, l.authHeroPoint1),
      (Icons.pie_chart_rounded, l.authHeroPoint2),
      (Icons.lock_rounded, l.authHeroPoint3),
    ];
    return _AnimatedGradient(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _BrandMark(),
            const Spacer(),
            FadeSlideIn(
              child: Text(
                l.authHeroTitle,
                style: text.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space16),
            FadeSlideIn(
              delay: const Duration(milliseconds: 100),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Text(
                  l.authHeroSubtitle,
                  style: text.titleMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w400,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space32),
            for (final (i, (icon, label)) in points.indexed)
              FadeSlideIn(
                delay: Duration(milliseconds: 200 + 80 * i),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.space12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: AppTokens.space12),
                      Text(
                        label,
                        style: text.bodyLarge?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: AppTokens.space24),
            const FadeSlideIn(
              delay: Duration(milliseconds: 500),
              child: _PreviewCard(),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

/// Glass card with a tiny animated bar chart: a taste of the dashboard.
class _PreviewCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    const bars = [0.35, 0.55, 0.42, 0.7, 0.5, 0.82, 0.64];
    return Container(
      width: 360,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: SizedBox(
        height: 96,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, h) in bars.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: h),
                  duration: Duration(milliseconds: 900 + 90 * i),
                  curve: Curves.easeOutBack,
                  builder: (context, v, _) => FractionallySizedBox(
                    heightFactor: v.clamp(0, 1),
                    alignment: Alignment.bottomCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.white.withValues(alpha: 0.35),
                            Colors.white.withValues(alpha: i == 5 ? 1 : 0.7),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows the last failed auth action of the current screen, if any.
class AuthErrorBanner extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(authActionProvider).error;
    if (error == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space16),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space12),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline, color: scheme.onErrorContainer),
              const SizedBox(width: AppTokens.space8),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).authError(error),
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Primary button that shows a spinner while the auth action runs.
class AuthSubmitButton extends ConsumerWidget {
  const new({required this.label, required this.onPressed, super.key});

  final String label;

  /// Null disables the button (e.g. during a cooldown).
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(authActionProvider).isLoading;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      child: loading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }
}
