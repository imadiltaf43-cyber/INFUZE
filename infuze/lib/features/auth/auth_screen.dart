import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'auth_repository.dart';
import 'google_auth_service.dart';
import 'session_controller.dart';

/// Minimum password length enforced by the backend (POST /api/v1/auth/register).
const int kMinPasswordLength = 12;

enum _Mode { create, signIn }

enum _Role { business, creator }

/// Create Account / Sign In screen — built from
/// docs/ui/01b_authentication_role_selection.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.onAuthenticated,
    this.onBack,
    this.startOnSignIn = false,
  });

  /// Opens the Sign In tab first (used by "Sign In" on the launch screen).
  final bool startOnSignIn;

  /// Called after a successful register/login. Use it to navigate by role:
  /// user.role is 'business' or 'creator'.
  final void Function(BuildContext context, AuthUser user)? onAuthenticated;

  /// Called by the back arrow. Defaults to Navigator.maybePop.
  final VoidCallback? onBack;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  late _Mode _mode = widget.startOnSignIn ? _Mode.signIn : _Mode.create;
  _Role _role = _Role.business;
  bool _loading = false;

  bool get _creating => _mode == _Mode.create;
  String get _roleName => _role == _Role.business ? 'business' : 'creator';

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String get _ctaLabel {
    if (!_creating) return 'Sign In';
    return _role == _Role.business
        ? 'Continue to Brand Campaign Setup'
        : 'Continue to Creator Profile Verification';
  }

  void _setMode(_Mode mode) {
    if (mode == _mode) return;
    // Clear old errors so the other tab starts clean.
    _formKey.currentState?.reset();
    setState(() => _mode = mode);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _onSuccess(AuthUser user) {
    if (widget.onAuthenticated != null) {
      widget.onAuthenticated!(context, user);
      return;
    }
    // The root (SessionGate) switches to the Business or Creator home.
    ref.read(sessionProvider.notifier).signedIn(user);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _run(Future<AuthUser> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      final user = await action();
      if (mounted) _onSuccess(user);
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = ref.read(authRepositoryProvider);
    await _run(
      () => _creating
          ? repo.register(
              // Creators sign up with email + password only (no organization name).
              fullName: _role == _Role.business ? _name.text.trim() : null,
              email: _email.text.trim(),
              password: _password.text,
              role: _roleName,
            )
          : repo.login(email: _email.text.trim(), password: _password.text),
    );
  }

  Future<void> _google() => _run(() async {
    final idToken = await ref.read(googleAuthServiceProvider).getIdToken();
    return ref
        .read(authRepositoryProvider)
        .googleAuth(
          idToken: idToken,
          mode: _creating ? 'signup' : 'signin',
          role: _roleName,
        );
  });

  // ---- validators ------------------------------------------------------------

  String? _validateName(String v) =>
      v.trim().length < 2 ? 'Enter your name or organization' : null;

  String? _validateEmail(String v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
      ? null
      : 'Enter a valid email';

  String? _validatePassword(String v) {
    if (!_creating) return v.isEmpty ? 'Enter your password' : null;
    return v.length < kMinPasswordLength
        ? 'Use at least $kMinPasswordLength characters'
        : null;
  }

  String? _validateConfirm(String v) =>
      v != _password.text ? 'Passwords do not match' : null;

  // ---- build -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceContainerLowest,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                _header(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.marginMobile,
                      AppSpacing.md,
                      AppSpacing.marginMobile,
                      AppSpacing.xl,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _intro(),
                          const SizedBox(height: AppSpacing.md),
                          SegmentedTabs<_Mode>(
                            segments: const [
                              (_Mode.create, 'Create Account'),
                              (_Mode.signIn, 'Sign In'),
                            ],
                            selected: _mode,
                            onChanged: _setMode,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          ..._fields(),
                          if (_creating) ...[
                            const SizedBox(height: AppSpacing.lg),
                            ..._roleSection(),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          PrimaryButton(
                            label: _ctaLabel,
                            trailingIcon: Icons.arrow_forward,
                            loading: _loading,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 12),
                          SecondaryButton(
                            label: _creating
                                ? 'Sign up with Google as ${_role == _Role.business ? 'Business' : 'Creator'}'
                                : 'Sign in with Google',
                            leading: const GoogleMark(),
                            onPressed: _loading ? null : _google,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _recoverLink(),
                          const SizedBox(height: AppSpacing.md),
                          const InfoNote(text: 'Your data is secure.'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- pieces ----------------------------------------------------------------

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile - 8,
        AppSpacing.sm,
        AppSpacing.marginMobile,
        AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.surfaceContainer)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: widget.onBack ?? () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back),
          ),
          const InfuzeWordmark(),
          const Spacer(),
          const Flexible(
            flex: 3,
            child: StatusPill(
              label: 'Step 0 • Access & Role',
              icon: Icons.hub,
              foreground: AppColors.onSurface,
              iconColor: AppColors.secondary,
              borderColor: AppColors.surfaceContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _intro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _creating ? 'Create your account' : 'Welcome back',
          style: AppTextStyles.headlineLg,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _creating
              ? 'Choose how you want to use Infuze'
              : 'Sign in to continue to Infuze',
          style: AppTextStyles.bodyMd.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  List<Widget> _fields() {
    const gap = SizedBox(height: 12);
    return [
      // Only businesses give a name / organization at signup.
      if (_creating && _role == _Role.business) ...[
        AppTextField(
          key: const ValueKey('name'),
          label: 'Full Name or Organization',
          controller: _name,
          hint: 'Apex Global Ventures or Alex Vance',
          icon: Icons.badge_outlined,
          keyboardType: TextInputType.name,
          textInputAction: TextInputAction.next,
          validator: _validateName,
        ),
        gap,
      ],
      AppTextField(
        key: const ValueKey('email'),
        label: 'Work Email Address',
        controller: _email,
        hint: 'alex.vance@agencycore.io',
        icon: Icons.mail_outline,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        validator: _validateEmail,
      ),
      gap,
      AppTextField(
        key: ValueKey('password-$_mode'),
        label: _creating
            ? 'Password (min $kMinPasswordLength characters)'
            : 'Password',
        controller: _password,
        hint: '••••••••••••••••',
        icon: Icons.lock_outline,
        obscure: true,
        textInputAction: _creating
            ? TextInputAction.next
            : TextInputAction.done,
        validator: _validatePassword,
      ),
      if (_creating) ...[
        gap,
        AppTextField(
          key: const ValueKey('confirm'),
          label: 'Confirm Password',
          controller: _confirm,
          hint: '••••••••••••••••',
          icon: Icons.lock_reset,
          obscure: true,
          textInputAction: TextInputAction.done,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: _validateConfirm,
        ),
      ],
    ];
  }

  List<Widget> _roleSection() {
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'PRIMARY ACCOUNT ROLE',
              style: AppTextStyles.labelCaps.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Icon(
            Icons.psychology_outlined,
            size: 14,
            color: AppColors.secondary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            'Adaptive UX Enabled',
            style: AppTextStyles.labelSm.copyWith(
              color: AppColors.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      SelectableCard(
        selected: _role == _Role.business,
        icon: Icons.business_center_outlined,
        title: 'Business / Brand',
        subtitle: 'Launch AI-Optimized Campaigns',
        description:
            'Set campaign goals, discover perfectly matched creators, manage '
            'collaborations, and track proven results.',
        footer: 'Navigates to: Campaign Creation & Optimizer',
        onTap: () => setState(() => _role = _Role.business),
      ),
      const SizedBox(height: AppSpacing.sm),
      SelectableCard(
        selected: _role == _Role.creator,
        icon: Icons.auto_awesome,
        title: 'Creator / Influencer',
        subtitle: 'Monetize & Verify Profile',
        description:
            'Connect your Instagram, TikTok, or YouTube accounts to showcase '
            'your verified audience insights and earn brand sponsorships.',
        footer: 'Navigates to: Creator Intelligence & Profile',
        onTap: () => setState(() => _role = _Role.creator),
      ),
    ];
  }

  Widget _recoverLink() {
    return Center(
      child: InkWell(
        borderRadius: AppRadius.smAll,
        // Password recovery is a later slice (needs an email service).
        onTap: () => _showError('Password recovery is coming soon'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Text.rich(
            TextSpan(
              text: 'Forgot password? ',
              style: AppTextStyles.bodySm.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              children: [
                TextSpan(
                  text: 'Recover access',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
