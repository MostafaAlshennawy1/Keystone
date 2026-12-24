import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../../../core/widgets/keystone_logo.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

/// Login-First Liquid Glass authentication screen for signing into Keystone.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const String _demoEmail = 'demo@keystone.app';
  static const String _demoPassword = 'password123';

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController(
    text: ApiConstants.useMockRemote ? _demoEmail : '',
  );
  final TextEditingController _passwordController = TextEditingController(
    text: ApiConstants.useMockRemote ? _demoPassword : '',
  );

  bool _obscurePassword = true;
  bool _isSignUp = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _fillDemoCredentials() {
    _emailController.text = _demoEmail;
    _passwordController.text = _demoPassword;
    _formKey.currentState?.validate();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final cubit = context.read<AuthCubit>();
    if (_isSignUp) {
      cubit.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
    } else {
      cubit.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final controller = TextEditingController(text: _emailController.text.trim());
    final dialogFormKey = GlobalKey<FormState>();

    final submittedEmail = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset password'),
        content: Form(
          key: dialogFormKey,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofocus: true,
            validator: _validateEmail,
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'you@example.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (dialogFormKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Send link'),
          ),
        ],
      ),
    );

    controller.dispose();
    if (!mounted || submittedEmail == null || submittedEmail.isEmpty) {
      return;
    }
    await context.read<AuthCubit>().requestPasswordReset(submittedEmail);
  }

  void _showSnackBar({
    required String message,
    required Color backgroundColor,
    required Color foregroundColor,
    required IconData icon,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: Row(
            children: [
              Icon(icon, color: foregroundColor, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(message, style: TextStyle(color: foregroundColor)),
              ),
            ],
          ),
        ),
      );
  }

  bool _shouldShowResendButton(String message) {
    final lower = message.toLowerCase();
    return lower.contains('verif') ||
        lower.contains('confirm') ||
        lower.contains('otp_expired');
  }

  String? _validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Please enter your email address.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Please enter your password.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: BlocConsumer<AuthCubit, AuthState>(
            listener: (context, state) {
              if (state is AuthError) {
                _showSnackBar(
                  message: state.message,
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                  icon: Icons.error_outline_rounded,
                );
              } else if (state is AuthUnauthenticated &&
                  state.message != null &&
                  state.message!.trim().isNotEmpty) {
                _showSnackBar(
                  message: state.message!,
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                  icon: Icons.info_outline_rounded,
                );
              }
            },
            builder: (context, state) {
              final isLoading = state is AuthLoading;
              final inlineBannerMessage = switch (state) {
                AuthError(:final message) => message,
                AuthUnauthenticated(:final message)
                    when message != null && message.trim().isNotEmpty =>
                  message.trim(),
                _ => null,
              };
              final isErrorBanner = state is AuthError;

              final authCard = ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GlassContainer(
                  borderRadius: 28,
                  blurSigma: 18,
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              GlassPill(
                                isSelected: !_isSignUp,
                                onTap: isLoading
                                    ? null
                                    : () => setState(() => _isSignUp = false),
                                child: Text(
                                  'Sign In',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: !_isSignUp
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: !_isSignUp
                                        ? colorScheme.primary
                                        : colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GlassPill(
                                isSelected: _isSignUp,
                                onTap: isLoading
                                    ? null
                                    : () => setState(() => _isSignUp = true),
                                child: Text(
                                  'Create Account',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: _isSignUp
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: _isSignUp
                                        ? colorScheme.primary
                                        : colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          _BrandHeader(
                            colorScheme: colorScheme,
                            textTheme: theme.textTheme,
                            isSignUp: _isSignUp,
                          ),
                          if (inlineBannerMessage != null) ...[
                            const SizedBox(height: 18),
                            _InlineAuthBanner(
                              message: inlineBannerMessage,
                              isError: isErrorBanner,
                            ),
                            if (_shouldShowResendButton(
                              inlineBannerMessage,
                            )) ...[
                              const SizedBox(height: 8),
                              Center(
                                child: TextButton(
                                  onPressed: isLoading
                                      ? null
                                      : () => context
                                            .read<AuthCubit>()
                                            .resendConfirmation(
                                              _emailController.text.trim(),
                                            ),
                                  child: const Text(
                                    'Resend verification email',
                                  ),
                                ),
                              ),
                            ],
                          ],
                          const SizedBox(height: 24),
                          TextFormField(
                            controller: _emailController,
                            enabled: !isLoading,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            autofillHints: const [AutofillHints.email],
                            validator: _validateEmail,
                            decoration: InputDecoration(
                              labelText: 'Email',
                              hintText: ApiConstants.useMockRemote
                                  ? _demoEmail
                                  : 'you@example.com',
                              prefixIcon: const Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            enabled: !isLoading,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            validator: _validatePassword,
                            onFieldSubmitted: (_) {
                              if (!isLoading) {
                                _submit();
                              }
                            },
                            decoration: InputDecoration(
                              labelText: 'Password',
                              hintText: 'Enter your password',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: isLoading
                                    ? null
                                    : () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          if (!_isSignUp) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: isLoading
                                    ? null
                                    : _showForgotPasswordDialog,
                                child: const Text('Forgot password?'),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ] else
                            const SizedBox(height: 22),
                          GlassButton(
                            label: _isSignUp ? 'Create Account' : 'Sign In',
                            icon: _isSignUp
                                ? Icons.person_add_alt_1_rounded
                                : Icons.login_rounded,
                            isLoading: isLoading,
                            onPressed: _submit,
                          ),
                          if (!_isSignUp && ApiConstants.useMockRemote) ...[
                            const SizedBox(height: 16),
                            Center(
                              child: GlassPill(
                                onTap: isLoading ? null : _fillDemoCredentials,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_fix_high_rounded,
                                      size: 16,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Use Demo Credentials',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: colorScheme.onSurface,
                                              ),
                                        ),
                                        Text(
                                          _demoEmail,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );

              return LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 900) {
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 40,
                          vertical: 32,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1080),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const Expanded(flex: 6, child: _DesktopHeroPanel()),
                              const SizedBox(width: 48),
                              Flexible(flex: 5, child: authCard),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 28,
                      ),
                      child: authCard,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({
    required this.colorScheme,
    required this.textTheme,
    required this.isSignUp,
  });

  final ColorScheme colorScheme;
  final TextTheme textTheme;
  final bool isSignUp;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const KeystoneLogo(size: 68, borderRadius: 20),
        const SizedBox(height: 16),
        Text(
          isSignUp ? 'Join Keystone' : 'Keystone',
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isSignUp
              ? 'Create your offline-first workspace'
              : 'Sign in to access your tasks & cloud sync',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _DesktopHeroPanel extends StatelessWidget {
  const _DesktopHeroPanel();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const KeystoneLogo(size: 56, borderRadius: 18),
            const SizedBox(width: 14),
            Text(
              'Keystone',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          'Stay in sync.\nEven offline.',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: -1.0,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Organize tasks, track daily streaks, and plan your week with an instant offline-first workspace synced seamlessly across web and mobile.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 28),
        const _DesktopFeatureRow(
          icon: Icons.bolt_rounded,
          title: 'Instant Offline-First',
          subtitle: 'Zero loading spinners — works locally in your browser & device.',
        ),
        const SizedBox(height: 14),
        const _DesktopFeatureRow(
          icon: Icons.cloud_done_outlined,
          title: 'Automatic Cloud Sync',
          subtitle: 'Changes push and pull seamlessly with Supabase when online.',
        ),
        const SizedBox(height: 14),
        const _DesktopFeatureRow(
          icon: Icons.insights_rounded,
          title: 'Weekly Insights & Agenda',
          subtitle: 'Visual progress rings, streaks, and a 14-day calendar strip.',
        ),
      ],
    );
  }
}

class _DesktopFeatureRow extends StatelessWidget {
  const _DesktopFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassContainer(
          borderRadius: 14,
          enableBlur: false,
          lightweight: true,
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20, color: colorScheme.primary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineAuthBanner extends StatelessWidget {
  const _InlineAuthBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final accent = isError ? colorScheme.error : colorScheme.primary;

    return GlassContainer(
      borderRadius: 16,
      blurSigma: 10,
      enableBlur: false,
      tintColor: accent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
