import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'auth_repository.dart';
import 'auth_screen.dart' show kMinPasswordLength;
import 'password_helpers.dart';

enum _Step { request, sent, update }

/// Forgot Password (SFR-003, User.resetPassword(email)), built from
/// docs/ui/forgot_password_reset: 1. Request → 2. Sent (enter the emailed code) → 3. Update.
/// Pops with the email when the password was changed, so the sign-in form can be pre-filled.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  _Step _step = _Step.request;
  bool _loading = false;
  String? _suggestion;
  String _sentTo = '';
  DateTime? _sentAt;
  int _resendIn = 0;
  Timer? _timer;

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _suggestion = suggestEmail(_email.text);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _busy(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendIn = seconds);
    // Ticks every second: drives the resend countdown and the "Just now" label.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _resendIn = _resendIn > 0 ? _resendIn - 1 : 0);
    });
  }

  // ---- actions -------------------------------------------------------------

  Future<void> _sendCode() async {
    if (!(_emailForm.currentState?.validate() ?? false)) return;
    final email = _email.text.trim().toLowerCase();
    await _busy(() async {
      final cooldown = await _repo.requestPasswordReset(email);
      if (!mounted) return;
      _code.clear();
      setState(() {
        _sentTo = email;
        _sentAt = DateTime.now();
        _step = _Step.sent;
      });
      _startCountdown(cooldown);
    });
  }

  Future<void> _resend() => _busy(() async {
    final cooldown = await _repo.requestPasswordReset(_sentTo);
    if (!mounted) return;
    _code.clear();
    setState(() => _sentAt = DateTime.now());
    _startCountdown(cooldown);
    _snack('A new code is on its way to $_sentTo');
  });

  Future<void> _verifyCode() async {
    if (!(_codeForm.currentState?.validate() ?? false)) return;
    await _busy(() async {
      await _repo.verifyResetCode(_sentTo, _code.text.trim());
      if (mounted) setState(() => _step = _Step.update);
    });
  }

  Future<void> _updatePassword() async {
    if (!(_passwordForm.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await _repo.resetPassword(
        email: _sentTo,
        code: _code.text.trim(),
        password: _password.text,
      );
      if (mounted) Navigator.of(context).pop(_sentTo);
    } on ApiException catch (e) {
      if (!mounted) return;
      _snack(e.message);
      // The code ran out while the user was typing: go back and ask for a new one.
      if (e.code == 'CODE_EXPIRED') setState(() => _step = _Step.sent);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goTo(_Step step) {
    // Only earlier steps can be revisited (e.g. to fix the email).
    if (_loading || step.index >= _step.index) return;
    setState(() => _step = step);
  }

  // ---- validators -----------------------------------------------------------

  String? _validateEmail(String v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
      ? null
      : 'Please enter a valid email address';

  String? _validateCode(String v) =>
      RegExp(r'^\d{6}$').hasMatch(v.trim()) ? null : 'Enter the 6-digit code';

  String? _validatePassword(String v) => v.length < kMinPasswordLength
      ? 'Use at least $kMinPasswordLength characters'
      : null;

  String? _validateConfirm(String v) =>
      v != _password.text ? 'Passwords do not match' : null;

  // ---- build -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final (title, description) = switch (_step) {
      _Step.request => (
        'Reset your password',
        "Enter your registered email and we'll send you a reset code.",
      ),
      _Step.sent => (
        'Check your inbox',
        'We emailed you a 6-digit code. Enter it below to continue.',
      ),
      _Step.update => (
        'Choose a new password',
        'Your identity is verified. Set a new password for your account.',
      ),
    };

    return Scaffold(
      backgroundColor: AppColors.surface,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _stepper(),
                        const SizedBox(height: AppSpacing.lg),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: StatusPill.info(label: 'Identity Recovery'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(title, style: AppTextStyles.headlineLg),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          description,
                          style: AppTextStyles.bodyLg.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: KeyedSubtree(
                            key: ValueKey(_step),
                            child: switch (_step) {
                              _Step.request => _requestCard(),
                              _Step.sent => _sentCard(),
                              _Step.update => _updateCard(),
                            },
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        _sessionNote(),
                        const SizedBox(height: AppSpacing.lg),
                        Center(
                          child: TextButton.icon(
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.chevron_left),
                            label: const Text('Back to Login'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.onSurface,
                              textStyle: AppTextStyles.headlineSm,
                            ),
                          ),
                        ),
                      ],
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
        color: AppColors.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: AppColors.surfaceContainer)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text('Forgot Password', style: AppTextStyles.headlineMd),
        ],
      ),
    );
  }

  /// 1. REQUEST · 2. SENT · 3. UPDATE
  Widget _stepper() {
    const labels = ['1. Request', '2. Sent', '3. Update'];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.pillAll,
      ),
      child: Row(
        children: [
          for (final step in _Step.values)
            Expanded(
              child: GestureDetector(
                onTap: () => _goTo(step),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: step == _step ? AppColors.primaryContainer : null,
                    borderRadius: AppRadius.pillAll,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[step.index].toUpperCase(),
                    style: AppTextStyles.labelCaps.copyWith(
                      color: step == _step
                          ? AppColors.onPrimary
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cardTitle(String text, IconData icon, {String? heading}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text.toUpperCase(),
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              if (heading != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(heading, style: AppTextStyles.headlineMd),
              ],
            ],
          ),
        ),
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: AppColors.surfaceContainerHigh,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: AppColors.secondary),
        ),
      ],
    );
  }

  // Step 1 -----------------------------------------------------------------------

  Widget _requestCard() {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _emailForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cardTitle('Step 01 • Account Verification', Icons.lock_reset),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Email Address',
              controller: _email,
              hint: 'name@company.com',
              icon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              validator: _validateEmail,
              onChanged: (v) => setState(() => _suggestion = suggestEmail(v)),
            ),
            if (_suggestion != null) ...[
              const SizedBox(height: AppSpacing.md),
              _suggestionBox(_suggestion!),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Send Reset Code',
              trailingIcon: Icons.arrow_forward,
              loading: _loading,
              onPressed: _sendCode,
            ),
          ],
        ),
      ),
    );
  }

  Widget _suggestionBox(String suggestion) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_fix_high, size: 18, color: AppColors.secondary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Did you mean ',
                children: [
                  TextSpan(
                    text: suggestion,
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const TextSpan(text: '?'),
                ],
              ),
              style: AppTextStyles.bodyMd,
            ),
          ),
          TextButton(
            onPressed: () {
              _email.text = suggestion;
              setState(() => _suggestion = null);
              _emailForm.currentState?.validate();
            },
            style: TextButton.styleFrom(
              backgroundColor: AppColors.surfaceContainerLowest,
              foregroundColor: AppColors.secondary,
              textStyle: AppTextStyles.labelMd,
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            ),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  // Step 2 -----------------------------------------------------------------------

  Widget _sentCard() {
    final ago = _sentAt == null
        ? ''
        : DateTime.now().difference(_sentAt!).inMinutes < 1
        ? 'Just now'
        : '${DateTime.now().difference(_sentAt!).inMinutes} min ago';
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _codeForm,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.successContainer,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle,
                size: 22,
                color: AppColors.success,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'TRANSMISSION COMPLETE',
                          style: AppTextStyles.labelCaps.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ),
                      Text(
                        ago,
                        style: AppTextStyles.labelSm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text.rich(
                    TextSpan(
                      text: 'Reset code sent to ',
                      children: [
                        TextSpan(
                          text: _sentTo,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const TextSpan(text: '. Check your inbox to proceed.'),
                      ],
                    ),
                    style: AppTextStyles.bodyLg,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Reset Code',
                    controller: _code,
                    hint: '6-digit code',
                    icon: Icons.pin_outlined,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    validator: _validateCode,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _resendBox(),
                  const SizedBox(height: AppSpacing.md),
                  PrimaryButton(
                    label: 'Verify Code',
                    trailingIcon: Icons.arrow_forward,
                    variant: PrimaryButtonVariant.accent,
                    loading: _loading,
                    onPressed: _verifyCode,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resendBox() {
    final canResend = _resendIn == 0 && !_loading;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.smAll,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            "Didn't receive it? Check spam folder or ",
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          InkWell(
            onTap: canResend ? _resend : null,
            borderRadius: AppRadius.smAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend code',
                  style: AppTextStyles.labelMd.copyWith(
                    color: canResend ? AppColors.secondary : AppColors.outline,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.refresh,
                  size: 14,
                  color: canResend ? AppColors.secondary : AppColors.outline,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Step 3 -----------------------------------------------------------------------

  Widget _updateCard() {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _passwordForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cardTitle(
              'Step 02 • New Credentials',
              Icons.key,
              heading: 'Set New Password',
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'New Password',
              controller: _password,
              hint: 'At least $kMinPasswordLength characters',
              icon: Icons.lock_outline,
              obscure: true,
              textInputAction: TextInputAction.next,
              validator: _validatePassword,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.sm),
            _strengthMeter(),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Confirm New Password',
              controller: _confirm,
              hint: 'Re-enter password',
              icon: Icons.lock_reset,
              obscure: true,
              textInputAction: TextInputAction.done,
              validator: _validateConfirm,
              onChanged: (_) => setState(() {}),
            ),
            if (_confirm.text.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              _matchLine(),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Update Password',
              trailingIcon: Icons.done_all,
              loading: _loading,
              onPressed: _updatePassword,
            ),
          ],
        ),
      ),
    );
  }

  Widget _strengthMeter() {
    final score = passwordStrength(
      _password.text,
      minLength: kMinPasswordLength,
    );
    final color = switch (score) {
      0 || 1 => AppColors.error,
      2 => AppColors.warningDot,
      3 => AppColors.secondary,
      _ => AppColors.success,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Security Level',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            if (_password.text.isNotEmpty) ...[
              Icon(
                score >= 3 ? Icons.verified_user_outlined : Icons.info_outline,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 2),
              Text(
                passwordStrengthLabels[score],
                style: AppTextStyles.labelSm.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < score ? color : AppColors.surfaceContainerHigh,
                    borderRadius: AppRadius.pillAll,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Use $kMinPasswordLength+ characters with upper and lower case, a number and a symbol.',
          style: AppTextStyles.bodySm.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _matchLine() {
    final match = _confirm.text == _password.text;
    final color = match ? AppColors.success : AppColors.error;
    return Row(
      children: [
        Icon(match ? Icons.check : Icons.close, size: 14, color: color),
        const SizedBox(width: AppSpacing.xs),
        Text(
          match ? 'Passwords match' : 'Passwords do not match yet',
          style: AppTextStyles.labelSm.copyWith(color: color),
        ),
      ],
    );
  }

  Widget _sessionNote() {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: AppColors.surfaceContainer),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shield_outlined,
              size: 18,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Secure Session Termination',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.onSurface,
                  ),
                ),
                Text(
                  'Resetting your password signs you out on every other device.',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
