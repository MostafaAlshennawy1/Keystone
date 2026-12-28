import 'package:flutter/material.dart';

/// Flat Carbon / Bone / Ember 3-card skippable onboarding experience.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.onSkip,
    required this.onGetStarted,
  });

  final VoidCallback onSkip;
  final VoidCallback onGetStarted;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      eyebrow: '01 / 03',
      title: 'Focus Blocks',
      description:
          'Turn your tasks into uninterrupted focus intervals with zero noise. '
          'Every completed block counts toward your daily momentum.',
      icon: Icons.timer_outlined,
      detail: '50 min focus · 10 min reset',
    ),
    _OnboardingSlide(
      eyebrow: '02 / 03',
      title: '3-Slot Daily Plan',
      description:
          'Cap each day at three priority tasks. Unfinished tasks '
          'carry forward automatically without overwriting locked slots.',
      icon: Icons.view_agenda_outlined,
      detail: 'Tap + on Today to add your first task',
    ),
    _OnboardingSlide(
      eyebrow: '03 / 03',
      title: 'Streak & Weekly Review',
      description:
          'Complete your tasks consistently across weeks, protect hard-earned '
          'streaks with weekly freezes, and review real output.',
      icon: Icons.local_fire_department_outlined,
      detail: 'Daily stats · Weekly freeze protection',
    ),
  ];

  late final PageController _pageController;
  int _currentPage = 0;

  bool get _isLastPage => _currentPage == _slides.length - 1;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handlePrimaryAction() {
    if (_isLastPage) {
      widget.onGetStarted();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'KEYSTONE',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.2,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const Key('onboarding_skip_button'),
                    onPressed: widget.onSkip,
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'Skip',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final slide = _slides[index];
                    return _OnboardingCard(
                      slide: slide,
                      background: theme.scaffoldBackgroundColor,
                      surface: scheme.surface,
                      border: scheme.outlineVariant,
                      iconSurface: scheme.surfaceContainerHighest,
                      onSurface: scheme.onSurface,
                      muted: scheme.onSurfaceVariant,
                      accent: scheme.primary,
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _slides.length; i++)
                    Container(
                      width: i == _currentPage ? 24 : 8,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: i == _currentPage
                            ? scheme.primary
                            : scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  key: Key(
                    _isLastPage
                        ? 'onboarding_get_started_button'
                        : 'onboarding_next_button',
                  ),
                  onPressed: _handlePrimaryAction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  child: Text(_isLastPage ? 'Get Started' : 'Next'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    required this.detail,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;
  final String detail;
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.slide,
    required this.background,
    required this.surface,
    required this.border,
    required this.iconSurface,
    required this.onSurface,
    required this.muted,
    required this.accent,
  });

  final _OnboardingSlide slide;
  final Color background;
  final Color surface;
  final Color border;
  final Color iconSurface;
  final Color onSurface;
  final Color muted;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: iconSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Icon(slide.icon, color: accent, size: 28),
          ),
          const SizedBox(height: 28),
          Text(
            slide.eyebrow,
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            slide.title,
            style: TextStyle(
              color: onSurface,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            slide.description,
            style: TextStyle(
              color: muted,
              fontSize: 15,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Text(
              slide.detail,
              style: TextStyle(
                color: onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    ),
  ),
    );
  }
}
