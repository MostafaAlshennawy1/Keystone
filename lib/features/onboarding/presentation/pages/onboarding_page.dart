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
  static const Color _bg = Color(0xFF0D0D0E);
  static const Color _surface = Color(0xFF151517);
  static const Color _border = Color(0xFF262629);
  static const Color _bone = Color(0xFFF2EFE9);
  static const Color _muted = Color(0xFF8E8C88);
  static const Color _ember = Color(0xFFF2EFE9);

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      eyebrow: '01 / 03',
      title: 'Focus Blocks',
      description:
          'Commit to uninterrupted work intervals with zero noise. '
          'Every completed block counts toward your daily momentum.',
      icon: Icons.timer_outlined,
      detail: '50 min focus · 10 min reset',
    ),
    _OnboardingSlide(
      eyebrow: '02 / 03',
      title: '3-Slot Daily Plan',
      description:
          'Cap each day at three decisive priorities. Unfinished work '
          'carries forward automatically without overwriting locked slots.',
      icon: Icons.view_agenda_outlined,
      detail: 'Max 3 slots · Locked manual picks',
    ),
    _OnboardingSlide(
      eyebrow: '03 / 03',
      title: 'Streak & Weekly Review',
      description:
          'Track consistent execution across weeks, protect hard-earned '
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
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text(
                    'KEYSTONE',
                    style: TextStyle(
                      color: _bone,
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
                      foregroundColor: _muted,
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
                      surface: _surface,
                      border: _border,
                      bone: _bone,
                      muted: _muted,
                      ember: _ember,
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
                        color: i == _currentPage ? _ember : _border,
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
                    backgroundColor: _ember,
                    foregroundColor: _bone,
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
    required this.surface,
    required this.border,
    required this.bone,
    required this.muted,
    required this.ember,
  });

  final _OnboardingSlide slide;
  final Color surface;
  final Color border;
  final Color bone;
  final Color muted;
  final Color ember;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFF1D1D20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Icon(slide.icon, color: ember, size: 28),
          ),
          const SizedBox(height: 28),
          Text(
            slide.eyebrow,
            style: TextStyle(
              color: ember,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            slide.title,
            style: TextStyle(
              color: bone,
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
              color: const Color(0xFF0D0D0E),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Text(
              slide.detail,
              style: TextStyle(
                color: bone,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
