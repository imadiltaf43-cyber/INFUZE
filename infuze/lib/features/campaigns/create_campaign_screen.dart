import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../profile/profile_repository.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'recommendations_screen.dart';

/// Create Campaign (UC-06) — built from docs/ui/03b_business_campaign_creation.
/// The ILP optimizer step shown in the design is out of scope; the goal is still saved.
class CreateCampaignScreen extends ConsumerStatefulWidget {
  const CreateCampaignScreen({super.key});

  @override
  ConsumerState<CreateCampaignScreen> createState() =>
      _CreateCampaignScreenState();
}

class _CreateCampaignScreenState extends ConsumerState<CreateCampaignScreen> {
  final _formKey = GlobalKey<FormState>();
  final _draft = CampaignDraft();
  final _brief = TextEditingController();
  final _name = TextEditingController();
  final _product = TextEditingController();
  final _budget = TextEditingController(text: '200000');
  bool _autofilling = false;
  bool _saving = false;
  String? _nicheError;

  @override
  void dispose() {
    for (final c in [_brief, _name, _product, _budget]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  // ------------------------------------------------------------------ AI assist
  Future<void> _autofill() async {
    if (_brief.text.trim().length < 15) {
      _snack('Describe the campaign in a sentence or two first');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _autofilling = true);
    try {
      final r = await ref
          .read(campaignRepositoryProvider)
          .autofill(_brief.text);
      final f = r.fields;
      final catalog = ref.read(catalogProvider).value;
      setState(() {
        if (f['name'] is String) _name.text = f['name'] as String;
        if (f['product'] is String) _product.text = f['product'] as String;
        if (Labels.objectives.containsKey(f['objective'])) {
          _draft.objective = f['objective'] as String;
        }
        if (f['niches'] is List) {
          _draft.niches = (f['niches'] as List)
              .whereType<String>()
              .where((n) => catalog?.niches.contains(n) ?? true)
              .take(3)
              .toList();
        }
        if (Labels.platforms.containsKey(f['platform'])) {
          _setPlatform(f['platform'] as String);
        }
        if (f['deliverables'] is Map) {
          final allowed = Labels.deliverableTypes[_draft.platform]!;
          final d = <String, int>{};
          (f['deliverables'] as Map).forEach((k, v) {
            if (allowed.contains(k) && v is num && v > 0) {
              d[k as String] = v.toInt();
            }
          });
          if (d.isNotEmpty) _draft.deliverables = d;
        }
        if (f['cities'] is List) {
          _draft.cities = (f['cities'] as List).whereType<String>().toList();
        }
        if (f['ageMin'] is num) {
          _draft.ageMin = (f['ageMin'] as num).toInt().clamp(13, 55);
        }
        if (f['ageMax'] is num) {
          _draft.ageMax = (f['ageMax'] as num).toInt().clamp(_draft.ageMin, 65);
        }
        if (f['budget'] is num) {
          _draft.budget = (f['budget'] as num).toDouble();
          _budget.text = _draft.budget.round().toString();
        }
        if (f['creatorCount'] is num) {
          _draft.creatorCount = (f['creatorCount'] as num).toInt().clamp(1, 20);
        }
        if (f['startDate'] is String) {
          _draft.startDate =
              DateTime.tryParse(f['startDate'] as String) ?? _draft.startDate;
        }
        if (f['endDate'] is String) {
          _draft.endDate =
              DateTime.tryParse(f['endDate'] as String) ?? _draft.endDate;
        }
        if (Labels.goals.containsKey(f['optimizationGoal'])) {
          _draft.optimizationGoal = f['optimizationGoal'] as String;
        }
        _nicheError = null;
      });
      _snack(
        f.isEmpty
            ? 'Could not find campaign details in that text — fill the form below'
            : 'Filled ${f.length} fields ${r.source == 'openai' ? 'with AI' : 'from your text'} — please review',
      );
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _autofilling = false);
    }
  }

  void _setPlatform(String p) {
    _draft.platform = p;
    final allowed = Labels.deliverableTypes[p]!;
    final kept = {
      for (final e in _draft.deliverables.entries)
        if (allowed.contains(e.key)) e.key: e.value,
    };
    _draft.deliverables = kept.isEmpty ? {allowed.first: 1} : kept;
  }

  // ------------------------------------------------------------------ submit
  Future<void> _submit({required bool findCreators}) async {
    final valid = _formKey.currentState?.validate() ?? false;
    setState(
      () => _nicheError = _draft.niches.isEmpty
          ? 'Choose at least one niche'
          : null,
    );
    if (!valid || _nicheError != null) {
      _snack('Please fix the highlighted fields');
      return;
    }
    if (_draft.deliverables.values.every((n) => n == 0)) {
      _snack('Add at least one deliverable');
      return;
    }
    FocusScope.of(context).unfocus();
    _draft
      ..name = _name.text.trim()
      ..product = _product.text.trim().isEmpty ? null : _product.text.trim()
      ..description = _brief.text.trim().isEmpty ? null : _brief.text.trim()
      ..budget = double.parse(_budget.text);
    setState(() => _saving = true);
    try {
      final campaign = await ref
          .read(campaignRepositoryProvider)
          .create(_draft);
      ref.invalidate(campaignListProvider);
      ref.invalidate(dashboardProvider);
      if (!mounted) return;
      if (findCreators) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => RecommendationsScreen(campaignId: campaign.id),
          ),
        );
      } else {
        Navigator.of(context).pop();
        _snack('Saved "${campaign.name}" as a draft');
      }
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDateRange: DateTimeRange(
        start: _draft.startDate,
        end: _draft.endDate,
      ),
    );
    if (range != null) {
      setState(() {
        _draft.startDate = range.start;
        _draft.endDate = range.end;
      });
    }
  }

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'NEW CAMPAIGN',
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.secondary,
              ),
            ),
            Text('Campaign Setup', style: AppTextStyles.headlineMd),
          ],
        ),
      ),
      body: AsyncBody(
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
              _aiAssist(),
              const SizedBox(height: AppSpacing.md),
              _identity(),
              const SizedBox(height: AppSpacing.md),
              _objective(),
              const SizedBox(height: AppSpacing.md),
              _audience(c.cities),
              const SizedBox(height: AppSpacing.md),
              _niches(c.niches),
              const SizedBox(height: AppSpacing.md),
              _platform(),
              const SizedBox(height: AppSpacing.md),
              _budgetSection(),
              const SizedBox(height: AppSpacing.md),
              _summary(),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Find Matching Creators',
                trailingIcon: Icons.arrow_forward,
                loading: _saving,
                onPressed: () => _submit(findCreators: true),
              ),
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(
                label: 'Save as Draft',
                icon: Icons.bookmark_border,
                onPressed: _saving ? null : () => _submit(findCreators: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _aiAssist() => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: AppColors.secondaryTint,
      borderRadius: AppRadius.cardAll,
      border: Border.all(color: AppColors.secondaryFixed),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.auto_awesome,
              size: 18,
              color: AppColors.secondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Describe your campaign (optional)',
                style: AppTextStyles.headlineSm,
              ),
            ),
            const StatusPill(
              label: 'AI Assist',
              foreground: AppColors.secondary,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _brief,
          minLines: 3,
          maxLines: 5,
          maxLength: 2000,
          style: AppTextStyles.bodyMd,
          decoration: const InputDecoration(
            hintText:
                'e.g. Launching our summer sunscreen in Karachi and Lahore for women 18–30. '
                'Budget Rs. 200K for 3 creators, 2 reels and 3 stories each, for 4 weeks.',
          ),
        ),
        Row(
          children: [
            const Icon(
              Icons.info_outline,
              size: 14,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'AI will fill the form for you to review',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _autofilling ? null : _autofill,
              icon: _autofilling
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 16),
              label: const Text('Auto-fill with AI'),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _identity() => FormSection(
    icon: Icons.badge_outlined,
    title: 'Campaign Identity',
    tag: 'STEP 1',
    children: [
      AppTextField(
        label: 'Campaign Name',
        controller: _name,
        hint: 'Summer Glow Launch',
        icon: Icons.campaign_outlined,
        textInputAction: TextInputAction.next,
        validator: (v) => v.trim().length < 3 ? 'At least 3 characters' : null,
      ),
      const SizedBox(height: 12),
      AppTextField(
        label: 'Product / Hero SKU (optional)',
        controller: _product,
        hint: 'SPF 50 Sunscreen',
        icon: Icons.spa_outlined,
      ),
      const SizedBox(height: 12),
      const FieldLabel('Campaign Duration'),
      Material(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          onTap: _pickDates,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 18,
                  color: AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${Fmt.dayMonth(_draft.startDate)}, ${_draft.startDate.year}  →  '
                    '${Fmt.dayMonth(_draft.endDate)}, ${_draft.endDate.year}',
                    style: AppTextStyles.bodyMd,
                  ),
                ),
                Text(
                  '${_draft.endDate.difference(_draft.startDate).inDays + 1} days',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _objective() => FormSection(
    icon: Icons.track_changes,
    title: 'Primary Objective',
    tag: 'SELECT ONE',
    children: [
      Text(
        'Select your primary goal to help match the right creator profiles.',
        style: AppTextStyles.bodySm.copyWith(color: AppColors.onSurfaceVariant),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final e in Labels.objectives.entries)
            ChoicePill(
              label: e.value,
              icon: Labels.objectiveIcons[e.key],
              selected: _draft.objective == e.key,
              onTap: () => setState(() => _draft.objective = e.key),
            ),
        ],
      ),
    ],
  );

  Widget _audience(List<String> cities) => FormSection(
    icon: Icons.public,
    title: 'Target Audience & Geo',
    tag: 'STEP 2',
    children: [
      Row(
        children: [
          Expanded(child: FieldLabel('Target Age Range')),
          Text(
            '${_draft.ageMin}–${_draft.ageMax >= 55 ? '55+' : _draft.ageMax}',
            style: AppTextStyles.headlineSm.copyWith(
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
      RangeSlider(
        min: 13,
        max: 55,
        divisions: 42,
        values: RangeValues(
          _draft.ageMin.toDouble(),
          _draft.ageMax.clamp(13, 55).toDouble(),
        ),
        labels: RangeLabels('${_draft.ageMin}', '${_draft.ageMax}'),
        onChanged: (v) => setState(() {
          _draft.ageMin = v.start.round();
          _draft.ageMax = v.end.round() >= 55 ? 65 : v.end.round();
        }),
      ),
      const SizedBox(height: AppSpacing.sm),
      const FieldLabel('Target Geography'),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          ChoicePill(
            label: 'All Pakistan',
            icon: Icons.flag_outlined,
            selected: _draft.cities.isEmpty,
            onTap: () => setState(() => _draft.cities = []),
          ),
          for (final city in cities)
            ChoicePill(
              label: city,
              selected: _draft.cities.contains(city),
              onTap: () => setState(() {
                _draft.cities.contains(city)
                    ? _draft.cities.remove(city)
                    : _draft.cities.add(city);
              }),
            ),
        ],
      ),
    ],
  );

  Widget _niches(List<String> niches) => FormSection(
    icon: Icons.auto_fix_high,
    title: 'Preferred Niches',
    tag: 'UP TO 3',
    children: [
      if (_nicheError != null) FieldLabel('', error: _nicheError),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final n in niches)
            ChoicePill(
              label: n,
              selected: _draft.niches.contains(n),
              onTap: () => setState(() {
                if (_draft.niches.contains(n)) {
                  _draft.niches.remove(n);
                } else if (_draft.niches.length < 3) {
                  _draft.niches.add(n);
                } else {
                  _snack('You can choose up to 3 niches');
                }
                _nicheError = null;
              }),
            ),
        ],
      ),
    ],
  );

  Widget _platform() => FormSection(
    icon: Icons.perm_media_outlined,
    title: 'Platform & Deliverables',
    tag: 'STEP 3',
    children: [
      for (final p in Labels.platforms.keys) ...[
        _PlatformOption(
          platform: p,
          selected: _draft.platform == p,
          onTap: () => setState(() => _setPlatform(p)),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      const SizedBox(height: AppSpacing.xs),
      for (final t in Labels.deliverableTypes[_draft.platform]!) ...[
        CountStepper(
          label: Labels.deliverables[t]!,
          icon: Labels.deliverableIcons[t],
          value: _draft.deliverables[t] ?? 0,
          max: 10,
          onChanged: (v) => setState(() => _draft.deliverables[t] = v),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      Text(
        'Per creator',
        style: AppTextStyles.labelSm.copyWith(
          color: AppColors.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _budgetSection() => FormSection(
    icon: Icons.account_balance_wallet_outlined,
    title: 'Budget & Creators',
    tag: 'STEP 4',
    children: [
      AppTextField(
        label: 'Total Campaign Budget (PKR)',
        controller: _budget,
        icon: Icons.payments_outlined,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (v) =>
            setState(() => _draft.budget = double.tryParse(v) ?? 0),
        validator: (v) {
          final n = double.tryParse(v) ?? 0;
          if (n < 10000) return 'At least Rs. 10,000';
          if (n / _draft.creatorCount < 2000) {
            return 'Too small for that many creators';
          }
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final amount in [50000, 200000, 500000, 1000000])
            ChoicePill(
              label: Fmt.pkrCompact(amount),
              selected: _draft.budget == amount,
              onTap: () => setState(() {
                _draft.budget = amount.toDouble();
                _budget.text = '$amount';
              }),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      CountStepper(
        label: 'Creator Roster',
        icon: Icons.group_outlined,
        value: _draft.creatorCount,
        min: 1,
        max: 20,
        onChanged: (v) => setState(() => _draft.creatorCount = v),
      ),
      const SizedBox(height: AppSpacing.md),
      AppDropdownField<String>(
        label: 'Optimization Goal',
        items: Labels.goals.keys.toList(),
        itemLabel: Labels.goal,
        value: _draft.optimizationGoal,
        icon: Icons.tune,
        onChanged: (v) => setState(
          () => _draft.optimizationGoal = v ?? _draft.optimizationGoal,
        ),
      ),
    ],
  );

  Widget _summary() {
    final perCreator = _draft.budget / _draft.creatorCount;
    final rows = [
      ('TARGET CREATORS', '${_draft.creatorCount} creators'),
      ('NICHE', _draft.niches.isEmpty ? '—' : _draft.niches.join(', ')),
      (
        'PLATFORM',
        '${Labels.platform(_draft.platform)} · ${Labels.deliverableSummary(_draft.deliverables)}',
      ),
      ('BUDGET PER CREATOR', Fmt.pkr(perCreator)),
      (
        'AUDIENCE',
        '${_draft.ageMin}–${_draft.ageMax >= 55 ? '55+' : _draft.ageMax}, '
            '${_draft.cities.isEmpty ? 'All Pakistan' : _draft.cities.join(', ')}',
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.primaryContainer,
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.summarize_outlined,
                color: AppColors.onPrimary,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Campaign Summary',
                  style: AppTextStyles.headlineSm.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
              const StatusPill(
                label: 'Ready to Match',
                dotColor: AppColors.secondaryContainer,
                foreground: AppColors.onPrimary,
                background: AppColors.tertiaryContainer,
                uppercase: false,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final (k, v) in rows) ...[
            Text(
              k,
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.onPrimaryContainer,
              ),
            ),
            Text(
              v,
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.onPrimary),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _PlatformOption extends StatelessWidget {
  const _PlatformOption({
    required this.platform,
    required this.selected,
    required this.onTap,
  });

  final String platform;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SelectableCard(
      selected: selected,
      icon: Labels.platformIcon(platform),
      title: Labels.platform(platform),
      subtitle: Labels.platformTaglines[platform]!,
      description:
          'Deliverables: '
          '${Labels.deliverableTypes[platform]!.map((t) => Labels.deliverables[t]).join(', ')}',
      onTap: onTap,
    );
  }
}
