import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../campaigns/campaign_models.dart';
import '../campaigns/campaign_repository.dart';
import 'campaign_report_screen.dart';
import 'performance_models.dart';
import 'performance_repository.dart';

/// Record Final Results (UC-14 step 1). Live monitoring (periodic platform snapshots) is not
/// built yet, so the business enters each selected creator's final numbers. Submitting rates
/// every creator against their AI prediction, marks the campaign COMPLETED and updates each
/// creator's long-term performance history.
class RecordResultsScreen extends ConsumerStatefulWidget {
  const RecordResultsScreen({
    super.key,
    required this.campaign,
    required this.creators,
  });

  final Campaign campaign;
  final List<ShortlistEntry> creators; // shortlisted creators with a prediction

  @override
  ConsumerState<RecordResultsScreen> createState() => _RecordResultsScreenState();
}

class _Fields {
  _Fields(int planned)
    : delivered = TextEditingController(text: '$planned'),
      daysLate = TextEditingController(text: '0');
  final reach = TextEditingController();
  final engagement = TextEditingController();
  final clicks = TextEditingController();
  final conversions = TextEditingController();
  final TextEditingController delivered;
  final TextEditingController daysLate;
  final payout = TextEditingController();

  List<TextEditingController> get all =>
      [reach, engagement, clicks, conversions, delivered, daysLate, payout];
}

class _RecordResultsScreenState extends ConsumerState<RecordResultsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final int _planned =
      widget.campaign.deliverables.values.fold(0, (s, n) => s + n);
  late final Map<String, _Fields> _fields = {
    for (final c in widget.creators) c.creatorId: _Fields(_planned),
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final f in _fields.values) {
      for (final c in f.all) {
        c.dispose();
      }
    }
    super.dispose();
  }

  int? _int(TextEditingController c) =>
      c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final results = [
      for (final c in widget.creators)
        CreatorResultInput(
          creatorId: c.creatorId,
          reach: _int(_fields[c.creatorId]!.reach),
          engagement: _int(_fields[c.creatorId]!.engagement),
          clicks: _int(_fields[c.creatorId]!.clicks),
          conversions: _int(_fields[c.creatorId]!.conversions),
          deliverablesDelivered: _int(_fields[c.creatorId]!.delivered),
          daysLate: _int(_fields[c.creatorId]!.daysLate),
          payout: _int(_fields[c.creatorId]!.payout)?.toDouble(),
        ),
    ];
    final missing = results.where(
      (r) => [r.reach, r.engagement, r.clicks, r.conversions].every((v) => v == null),
    );
    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least one final metric for every creator')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref
          .read(performanceRepositoryProvider)
          .submitResults(widget.campaign.id, results);
      ref.invalidate(campaignListProvider);
      ref.invalidate(campaignReportProvider(widget.campaign.id));
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CampaignReportScreen(campaignId: widget.campaign.id),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Final Results', style: AppTextStyles.headlineMd),
            Text(
              widget.campaign.name,
              style: AppTextStyles.labelSm.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.xs,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            // UC-14 pre-condition: the campaign end date should have passed.
            if (widget.campaign.endDate.isAfter(DateTime.now())) ...[
              InfoNote(
                icon: Icons.event_busy_outlined,
                text:
                    'This campaign ends on ${Fmt.dayMonth(widget.campaign.endDate)}, ${widget.campaign.endDate.year}. Final '
                    'results are normally recorded after the end date, once every post '
                    'has run its course.',
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            const InfoNote(
              icon: Icons.insights_outlined,
              text:
                  'Enter each creator’s final campaign numbers. INFUZE compares them with '
                  'the AI prediction, rates every creator and adds the result to their '
                  'performance history. Leave a metric empty if you don’t have it.',
            ),
            const SizedBox(height: AppSpacing.md),
            for (final c in widget.creators) ...[
              _CreatorResultCard(
                entry: c,
                fields: _fields[c.creatorId]!,
                planned: _planned,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            PrimaryButton(
              label: 'Complete Campaign & Rate Creators',
              leadingIcon: Icons.verified_outlined,
              loading: _saving,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorResultCard extends StatelessWidget {
  const _CreatorResultCard({
    required this.entry,
    required this.fields,
    required this.planned,
  });

  final ShortlistEntry entry;
  final _Fields fields;
  final int planned;

  @override
  Widget build(BuildContext context) {
    final p = entry.prediction;
    String? hint(Range? r) => r == null ? null : 'AI: ${Fmt.compact(r.low)}–${Fmt.compact(r.high)}';
    Widget number(String label, TextEditingController c, {String? helper, int? max}) =>
        Expanded(
          child: AppTextField(
            label: label,
            controller: c,
            hint: helper,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
            validator: (v) {
              if (v.trim().isEmpty || max == null) return null;
              final n = int.tryParse(v.trim());
              return n != null && n > max ? 'Max $max' : null;
            },
          ),
        );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: entry.displayName, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.displayName, style: AppTextStyles.headlineSm),
                    Text(
                      [entry.niche, entry.location].whereType<String>().join(' • '),
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              number('Reach', fields.reach, helper: hint(p?.reach)),
              const SizedBox(width: 12),
              number('Engagements', fields.engagement, helper: hint(p?.engagement)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              number('Clicks', fields.clicks, helper: hint(p?.clicks)),
              const SizedBox(width: 12),
              number('Conversions', fields.conversions, helper: hint(p?.conversions)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              number('Delivered (of $planned)', fields.delivered, max: planned),
              const SizedBox(width: 12),
              number('Days late', fields.daysLate, max: 365),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              number('Payout (Rs.)', fields.payout, helper: 'optional'),
            ],
          ),
        ],
      ),
    );
  }
}
