import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/session_controller.dart';
import 'profile_models.dart';
import 'profile_repository.dart';

/// Edit Profile form (UC-03 Update Profile), styled like the
/// Business Profile card of docs/ui/17_profile_settings.
/// Pass exactly one of [business] or [creator]. Pops `true` when saved.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key, this.business, this.creator})
    : assert((business == null) != (creator == null));

  final BusinessProfile? business;
  final CreatorProfile? creator;

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.business?.businessName ?? widget.creator?.displayName ?? '',
  );
  late final _location = TextEditingController(
    text: widget.business?.location ?? '',
  );
  late final _website = TextEditingController(
    text:
        widget.business?.website?.replaceFirst(RegExp(r'^https?://'), '') ?? '',
  );
  late final _bio = TextEditingController(text: widget.creator?.bio ?? '');
  late final _price = TextEditingController(
    text: widget.creator?.pricePerPost?.round().toString() ?? '',
  );
  late String? _industry = widget.business?.industry;
  late String? _niche = widget.creator?.niche;
  late String? _city = widget.creator?.location;
  bool _saving = false;

  bool get _isBusiness => widget.business != null;

  @override
  void dispose() {
    for (final c in [_name, _location, _website, _bio, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final repo = ref.read(profileRepositoryProvider);
    String? orNull(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      if (_isBusiness) {
        final p = await repo.updateBusiness(
          businessName: _name.text.trim(),
          industry: _industry,
          location: orNull(_location),
          website: orNull(_website),
        );
        ref.read(sessionProvider.notifier).nameChanged(p.businessName);
        ref.invalidate(businessProfileProvider);
      } else {
        final p = await repo.updateCreator(
          displayName: _name.text.trim(),
          niche: _niche,
          location: _city!,
          bio: orNull(_bio),
          pricePerPost: double.tryParse(_price.text.trim()),
        );
        ref.read(sessionProvider.notifier).nameChanged(p.displayName ?? '');
        ref.invalidate(creatorProfileProvider);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Edit Profile', style: AppTextStyles.headlineMd),
      ),
      body: SafeArea(
        child: AsyncBody(
          value: catalog,
          onRetry: () => ref.invalidate(catalogProvider),
          data: (c) => Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.marginMobile,
                AppSpacing.sm,
                AppSpacing.marginMobile,
                AppSpacing.xl,
              ),
              children: [
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _isBusiness
                        ? _businessFields(c)
                        : _creatorFields(c),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'Save Changes',
                  trailingIcon: Icons.check_circle_outline,
                  loading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _gap = SizedBox(height: 12);

  List<Widget> _businessFields(Catalog c) => [
    AppTextField(
      label: 'Business Name',
      controller: _name,
      hint: 'GlowCo Skincare Pvt Ltd',
      icon: Icons.business_outlined,
      textInputAction: TextInputAction.next,
      validator: (v) => v.trim().length < 2 ? 'Enter your business name' : null,
    ),
    _gap,
    AppDropdownField<String>(
      label: 'Industry',
      items: c.industries,
      value: _industry,
      hint: 'Choose an industry',
      icon: Icons.category_outlined,
      onChanged: (v) => setState(() => _industry = v),
      validator: (v) => v == null ? 'Choose an industry' : null,
    ),
    _gap,
    AppTextField(
      label: 'Headquarters',
      controller: _location,
      hint: 'Lahore, Pakistan',
      icon: Icons.location_on_outlined,
      textInputAction: TextInputAction.next,
      validator: (v) =>
          v.trim().length < 2 ? 'Enter your headquarters city' : null,
    ),
    _gap,
    AppTextField(
      label: 'Website (optional)',
      controller: _website,
      hint: 'www.glowco.pk',
      icon: Icons.language,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.done,
      validator: (v) {
        final t = v.trim();
        if (t.isEmpty) return null;
        return RegExp(r'^(https?://)?[^\s.]+\.[^\s]+$').hasMatch(t)
            ? null
            : 'Enter a valid website';
      },
    ),
  ];

  List<Widget> _creatorFields(Catalog c) => [
    AppTextField(
      label: 'Display Name',
      controller: _name,
      hint: 'Zainab Ali',
      icon: Icons.badge_outlined,
      textInputAction: TextInputAction.next,
      validator: (v) => v.trim().length < 2 ? 'Enter your display name' : null,
    ),
    _gap,
    AppDropdownField<String>(
      label: widget.creator?.nicheSource == 'detected'
          ? 'Niche (detected from your content)'
          : 'Niche (optional)',
      items: c.niches,
      value: _niche,
      hint: 'Detected when you link a profile',
      icon: Icons.interests_outlined,
      onChanged: (v) => setState(() => _niche = v),
    ),
    _gap,
    AppDropdownField<String>(
      label: 'City',
      items: c.cities,
      value: _city,
      hint: 'Choose your city',
      icon: Icons.location_on_outlined,
      onChanged: (v) => setState(() => _city = v),
      validator: (v) => v == null ? 'Choose a city' : null,
    ),
    _gap,
    AppTextField(
      label: 'Price per Post (Rs.)',
      controller: _price,
      hint: '25000',
      icon: Icons.payments_outlined,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.next,
    ),
    _gap,
    AppTextField(
      label: 'Bio (optional)',
      controller: _bio,
      hint: 'What do you create, and for whom?',
      maxLines: 3,
      maxLength: 300,
    ),
  ];
}
