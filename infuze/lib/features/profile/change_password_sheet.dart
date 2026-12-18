import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/auth_repository.dart';
import '../auth/auth_screen.dart' show kMinPasswordLength;
import '../auth/session_controller.dart';

/// "Change Password" bottom sheet (docs/ui/17_profile_settings, SFR-004
/// User.changePassword(oldPwd, newPwd)). Returns true when the password changed.
Future<bool?> showChangePasswordSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) => const ChangePasswordSheet(),
  );
}

/// "Last updated 42 days ago" under the Change Password row.
String passwordUpdatedLabel(AuthUser? user, {DateTime? now}) {
  if (user == null) return 'Update your sign-in password';
  if (!user.hasPassword) return 'You sign in with Google';
  final changed = user.passwordChangedAt;
  if (changed == null) return 'Update your sign-in password';
  final days = (now ?? DateTime.now()).difference(changed.toLocal()).inDays;
  return switch (days) {
    <= 0 => 'Last updated today',
    1 => 'Last updated yesterday',
    _ => 'Last updated $days days ago',
  };
}

class ChangePasswordSheet extends ConsumerStatefulWidget {
  const ChangePasswordSheet({super.key});

  @override
  ConsumerState<ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _password.text,
          );
      ref.read(sessionProvider.notifier).signedIn(user);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.sm,
            AppSpacing.marginMobile,
            AppSpacing.lg,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.outlineVariant,
                      borderRadius: AppRadius.pillAll,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.password,
                                size: 22,
                                color: AppColors.secondary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: Text(
                                  'Change Password',
                                  style: AppTextStyles.headlineMd,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Enter your current password and choose a strong new password.',
                            style: AppTextStyles.bodySm.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceContainerLow,
                      ),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  label: 'Current Password',
                  controller: _current,
                  icon: Icons.lock_outline,
                  obscure: true,
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      v.isEmpty ? 'Enter your current password' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'New Password',
                  controller: _password,
                  hint: 'Min. $kMinPasswordLength characters',
                  icon: Icons.key,
                  obscure: true,
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    if (v.length < kMinPasswordLength) {
                      return 'Use at least $kMinPasswordLength characters';
                    }
                    return v == _current.text
                        ? 'Choose a different password'
                        : null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.sm),
                PasswordStrengthMeter(
                  password: _password.text,
                  minLength: kMinPasswordLength,
                  compact: true,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Confirm New Password',
                  controller: _confirm,
                  icon: Icons.lock_reset,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  validator: (v) =>
                      v != _password.text ? 'Passwords do not match' : null,
                  onChanged: (_) => setState(() {}),
                ),
                PasswordMatchLine(
                  password: _password.text,
                  confirm: _confirm.text,
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'Update Password',
                  trailingIcon: Icons.check_circle_outline,
                  loading: _saving,
                  onPressed: _submit,
                ),
                const SizedBox(height: AppSpacing.sm),
                const InfoNote(
                  text: 'Changing your password signs you out on your other devices.',
                  icon: Icons.shield_outlined,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
