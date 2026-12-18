import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../campaigns/campaign_models.dart';
import '../campaigns/campaign_repository.dart';
import 'optimization_models.dart';
import 'optimization_repository.dart';

/// Campaign Optimizer (Module 4, UC-08 Optimize Creator Combination), built from
/// docs/ui/04_multi_creator_campaign_optimizer: goal toggle → ILP plan (cost, expected
/// results, audience de-duplication) → every candidate with its cost and contribution or the
/// reason it was left out → constraints → Accept Plan.
class OptimizerScreen extends ConsumerWidget {
  const OptimizerScreen({super.key, required this.campaignId});

  final String campaignId;

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    OptimizeConstraints constraints,
  ) async {
    try {
      await ref.read(optimizerProvider(campaignId).notifier).run(constraints);
    } on ApiException catch (e) {
      if (context.mounted) _snack(context, e.message);
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    OptimizerState state,
    Campaign? campaign,
  ) async {
    final edited = await showModalBottomSheet<OptimizeConstraints>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (_) => _ConstraintsSheet(
        initial: state.constraints,
        campaign: campaign,
      ),
    );
    if (edited != null && context.mounted) await _run(context, ref, edited);
  }

  Future<void> _accept(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(optimizerProvider(campaignId).notifier).accept();
      if (context.mounted) {
        _snack(context, 'Plan accepted. Its creators were added to the shortlist.');
      }
    } on ApiException catch (e) {
      if (context.mounted) _snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(optimizerProvider(campaignId));
    final campaign = ref.watch(campaignDetailProvider(campaignId)).value;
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
              'MODULE 4 : COMBINATORIAL OPTIMIZER',
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.secondary,
              ),
            ),
            Text('Smart Optimizer', style: AppTextStyles.headlineMd),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Solve again',
            onPressed: value.isLoading || value.value == null
                ? null
                : () => _run(context, ref, value.value!.constraints),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: switch (value) {
        AsyncData(:final value) => _Body(
          state: value,
          campaign: campaign,
          onGoal: (g) => _run(
            context,
            ref,
            value.constraints.merge({'goal': g}),
          ),
          onEdit: () => _edit(context, ref, value, campaign),
          onSuggestion: (s) =>
              _run(context, ref, value.constraints.merge(s.change)),
          onAccept: () => _accept(context, ref),
          onProposals: () => showComingSoon(context, 'Proposals'),
        ),
        AsyncError(:final error) => ErrorRetry(
          message: error.toString(),
          onRetry: () => ref.invalidate(optimizerProvider(campaignId)),
        ),
        _ => const _Solving(),
      },
    );
  }
}

class _Solving extends StatelessWidget {
  const _Solving();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Finding the best creator combination',
              style: AppTextStyles.headlineSm,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Solving an integer linear program over your candidates…',
              style: AppTextStyles.bodySm.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

String _goalMetricLabel(String goal) => switch (goal) {
  'MAX_REACH' => 'Reach',
  'MAX_ENGAGEMENT' => 'Engagements',
  'BALANCED' => 'Value share',
  _ => 'Conversions',
};

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.campaign,
    required this.onGoal,
    required this.onEdit,
    required this.onSuggestion,
    required this.onAccept,
    required this.onProposals,
  });

  final OptimizerState state;
  final Campaign? campaign;
  final ValueChanged<String> onGoal;
  final VoidCallback onEdit;
  final ValueChanged<PlanSuggestion> onSuggestion;
  final VoidCallback onAccept;
  final VoidCallback onProposals;

  @override
  Widget build(BuildContext context) {
    final plan = state.plan;
    final c = state.constraints;
    final goal = c.goal ?? campaign?.optimizationGoal ?? 'MAX_CONVERSIONS';
    final budget = c.budget ?? campaign?.budget;
    final count = c.creatorCount ?? campaign?.creatorCount;
    final candidates = plan?.candidates ?? state.candidates;
    final selected = candidates.where((x) => x.selected).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        AppSpacing.sm,
        AppSpacing.marginMobile,
        AppSpacing.xl,
      ),
      children: [
        _ContextHeader(
          name: campaign?.name ?? 'Campaign',
          detail: [
            if (budget != null) '${Fmt.pkrCompact(budget)} Budget',
            if (count != null) 'Req: $count Creator${count == 1 ? '' : 's'}',
          ].join(', '),
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: Text(
                'OPTIMIZATION OBJECTIVE',
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            const Icon(Icons.functions, size: 16, color: AppColors.secondary),
            const SizedBox(width: 2),
            Text(
              'ILP Maximize',
              style: AppTextStyles.labelMd.copyWith(color: AppColors.secondary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SegmentedTabs<String>(
          segments: [
            for (final e in optimizerGoals.entries) (e.key, e.value),
          ],
          selected: goal,
          onChanged: (g) {
            if (g != goal) onGoal(g);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        if (plan != null)
          _PlanSummary(plan: plan)
        else
          _NoPlan(
            message: state.message ?? 'No combination satisfies the constraints.',
            suggestions: state.suggestions,
            onSuggestion: onSuggestion,
          ),
        if (candidates.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: 'Candidate Allocations',
            count: '$selected Selected / ${candidates.length - selected} Excluded',
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final x in candidates) ...[
            _CandidateRow(candidate: x, goal: goal),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        if (plan != null) ...[
          const SizedBox(height: AppSpacing.md),
          _ConstraintsCard(plan: plan),
        ],
        const SizedBox(height: AppSpacing.lg),
        SecondaryButton(
          label: 'Edit Constraints',
          icon: Icons.tune,
          onPressed: onEdit,
        ),
        if (plan != null) ...[
          const SizedBox(height: AppSpacing.sm),
          if (plan.accepted)
            PrimaryButton(
              label: 'Proceed to Proposals',
              trailingIcon: Icons.arrow_forward,
              onPressed: onProposals,
            )
          else
            PrimaryButton(
              label: 'Accept Plan',
              trailingIcon: Icons.check_circle_outline,
              onPressed: onAccept,
            ),
          const SizedBox(height: AppSpacing.sm),
          InfoNote(
            icon: Icons.info_outline,
            text: plan.accepted
                ? 'Plan accepted. Its creators are on your shortlist, ready for proposals.'
                : 'Nothing is booked or paid until you send proposals and both sides agree.',
          ),
        ],
      ],
    );
  }
}

class _ContextHeader extends StatelessWidget {
  const _ContextHeader({required this.name, required this.detail});
  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.secondaryTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.auto_awesome,
            size: 20,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Campaign Optimizer', style: AppTextStyles.headlineSm),
              Text(
                detail.isEmpty ? name : '$name ($detail)',
                style: AppTextStyles.bodySm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _range(Range r) => r.low == r.high
    ? Fmt.compact(r.expected)
    : '${Fmt.compact(r.low)} - ${Fmt.compact(r.high)}';

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.plan});
  final OptimizationPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = plan.totals;
    final names = plan.selected.map((c) => c.name).join(' + ');
    final optimal = plan.solverStatus == 'Optimal';
    final goalIsConversions = plan.goal == 'MAX_CONVERSIONS';
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle,
                size: 18,
                color: optimal ? AppColors.success : AppColors.warningDot,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  optimal ? 'GLOBAL OPTIMUM FOUND' : 'BEST PLAN FOUND IN TIME LIMIT',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: optimal ? AppColors.success : AppColors.onWarningContainer,
                  ),
                ),
              ),
              if (plan.accepted) const StatusPill.positive(label: 'Accepted'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Recommended Bundle: $names',
                  style: AppTextStyles.headlineSm,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(Icons.psychology_outlined, color: AppColors.secondary),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _MetricGrid(
            children: [
              MetricCard(
                label: 'Total Projected Cost',
                value: Fmt.pkrCompact(t.cost),
                caption: t.cost <= plan.budgetLimit
                    ? 'Within budget ✓'
                    : 'Over budget',
                valueColor: AppColors.onSurface,
              ),
              MetricCard(
                label: 'Total Expected Reach',
                value: _range(t.uniqueReach),
                caption: 'Combined footprint',
                valueColor: plan.goal == 'MAX_REACH'
                    ? AppColors.secondary
                    : AppColors.onSurface,
              ),
              MetricCard(
                label: 'Expected Conversions',
                value: _range(t.conversions),
                caption: goalIsConversions ? 'Maximized objective' : 'Sum of creators',
                valueColor: goalIsConversions
                    ? AppColors.secondary
                    : AppColors.onSurface,
              ),
              MetricCard(
                label: 'Engagement Rate',
                value: t.engagementRate == null
                    ? '—'
                    : '${(t.engagementRate! * 100).toStringAsFixed(1)}%',
                caption: '${Fmt.compact(t.engagement.expected)} engagements',
                valueColor: plan.goal == 'MAX_ENGAGEMENT'
                    ? AppColors.secondary
                    : AppColors.onSurface,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _DedupBar(efficiency: t.uniqueReachEfficiency),
        ],
      ),
    );
  }
}

/// 2 × 2 metrics; each row is as tall as its tallest card (no fixed aspect ratio, so long
/// labels or large system fonts never overflow).
class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: children[i]),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: i + 1 < children.length
                      ? children[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DedupBar extends StatelessWidget {
  const _DedupBar({required this.efficiency});
  final double efficiency;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.filter_vintage_outlined, size: 18, color: AppColors.secondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('Audience De-duplication', style: AppTextStyles.labelMd),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  '${(efficiency * 100).round()}% Unique Reach Efficiency',
                  textAlign: TextAlign.right,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: AppRadius.pillAll,
            child: LinearProgressIndicator(
              value: efficiency.clamp(0, 1).toDouble(),
              minHeight: 6,
              backgroundColor: AppColors.surfaceContainerHigh,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Share of the combined reach that is not the same people seeing several creators.',
            style: AppTextStyles.bodySm.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _NoPlan extends StatelessWidget {
  const _NoPlan({
    required this.message,
    required this.suggestions,
    required this.onSuggestion,
  });

  final String message;
  final List<PlanSuggestion> suggestions;
  final ValueChanged<PlanSuggestion> onSuggestion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.errorContainer.withValues(alpha: 0.45),
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: AppColors.errorContainer),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.block, size: 18, color: AppColors.error),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'NO FEASIBLE COMBINATION',
                style: AppTextStyles.labelCaps.copyWith(color: AppColors.error),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(message, style: AppTextStyles.bodyMd),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Try one of these:',
              style: AppTextStyles.labelMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final s in suggestions)
                  ActionChip(
                    avatar: const Icon(Icons.auto_fix_high, size: 16),
                    label: Text(s.label),
                    onPressed: () => onSuggestion(s),
                    backgroundColor: AppColors.surfaceContainerLowest,
                    side: const BorderSide(color: AppColors.border),
                    labelStyle: AppTextStyles.labelMd.copyWith(
                      color: AppColors.secondary,
                    ),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({required this.candidate, required this.goal});
  final PlanCandidate candidate;
  final String goal;

  @override
  Widget build(BuildContext context) {
    final x = candidate;
    final metric = switch (goal) {
      'MAX_REACH' => x.reach == null ? null : 'Reach: ${Fmt.compact(x.reach!.expected)}',
      'BALANCED' => x.contribution == null
          ? (x.conversions == null ? null : 'Conversions: ${Fmt.grouped(x.conversions!.expected)}')
          : '${_goalMetricLabel(goal)}: ${(x.contribution!.share * 100).round()}%',
      'MAX_ENGAGEMENT' => x.contribution == null
          ? null
          : 'Engagements: ${Fmt.compact(x.contribution!.expected)}',
      _ => x.conversions == null ? null : 'Conversions: ${Fmt.grouped(x.conversions!.expected)}',
    };
    final facts = [
      x.cost == null ? 'Cost: unknown' : 'Cost: ${Fmt.pkrCompact(x.cost!)}',
      ?metric,
      if (x.matchScore != null) 'Match: ${x.matchScore!.round()}%',
    ].join('  •  ');

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: x.selected
            ? AppColors.surfaceContainerLowest
            : AppColors.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: AppRadius.cardAll,
        border: Border.all(
          color: x.selected ? AppColors.secondary : AppColors.surfaceContainer,
          width: x.selected ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsAvatar(name: x.name, size: 40, dark: x.selected),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        x.name,
                        style: AppTextStyles.bodyMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: x.selected ? AppColors.onSurface : AppColors.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    x.selected
                        ? const StatusPill.info(label: 'Selected')
                        : const StatusPill.neutral(label: 'Unselected'),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  facts,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                if (x.reason != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    x.reason!,
                    style: AppTextStyles.labelSm.copyWith(
                      color: x.reason!.startsWith('Over budget') ||
                              x.reason!.startsWith('Risk')
                          ? AppColors.error
                          : AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (x.selected && x.contribution != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${(x.contribution!.share * 100).round()}% of the plan’s '
                    '${goal == 'BALANCED' ? 'value' : _goalMetricLabel(goal).toLowerCase()} · '
                    '${(x.contribution!.costShare * 100).round()}% of the cost',
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Icon(
            x.selected ? Icons.check_circle : Icons.block,
            size: 20,
            color: x.selected ? AppColors.secondary : AppColors.outline,
          ),
        ],
      ),
    );
  }
}

class _ConstraintsCard extends StatelessWidget {
  const _ConstraintsCard({required this.plan});
  final OptimizationPlan plan;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ACTIVE LINEAR CONSTRAINTS',
            style: AppTextStyles.labelCaps.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final c in [
            ...plan.constraints,
            PlanConstraint(
              plan.candidateSource == 'shortlist'
                  ? 'Candidates: your shortlist'
                  : 'Candidates: all recommended creators',
              true,
            ),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    c.met ? Icons.check_circle : Icons.cancel,
                    size: 16,
                    color: c.met ? AppColors.success : AppColors.error,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(c.label, style: AppTextStyles.bodySm)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// UC-08 step 2: confirm or edit the budget, number of creators, risk limit and candidates.
class _ConstraintsSheet extends StatefulWidget {
  const _ConstraintsSheet({required this.initial, required this.campaign});
  final OptimizeConstraints initial;
  final Campaign? campaign;

  @override
  State<_ConstraintsSheet> createState() => _ConstraintsSheetState();
}

class _ConstraintsSheetState extends State<_ConstraintsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _budget = TextEditingController(
    text: (widget.initial.budget ?? widget.campaign?.budget)?.round().toString() ?? '',
  );
  late int _count =
      widget.initial.creatorCount ?? widget.campaign?.creatorCount ?? 3;
  late String _risk = widget.initial.riskLimit ?? 'MEDIUM';
  late String _source = widget.initial.source ?? 'recommendations';

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  void _apply() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      OptimizeConstraints(
        goal: widget.initial.goal,
        budget: double.parse(_budget.text),
        creatorCount: _count,
        riskLimit: _risk,
        source: _source,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shortlistCount = widget.campaign?.shortlistCount;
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
                Text('Edit Constraints', style: AppTextStyles.headlineMd),
                Text(
                  'The optimizer picks the best combination that meets all of these.',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  label: 'Budget Limit (PKR)',
                  controller: _budget,
                  icon: Icons.payments_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final n = double.tryParse(v);
                    if (n == null) return 'Enter the budget';
                    return n < 10000 ? 'At least Rs. 10,000' : null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                CountStepper(
                  label: 'Number of creators',
                  icon: Icons.groups_outlined,
                  value: _count,
                  min: 1,
                  max: 20,
                  onChanged: (v) => setState(() => _count = v),
                ),
                const SizedBox(height: AppSpacing.md),
                const FieldLabel('Maximum risk level'),
                SegmentedTabs<String>(
                  segments: const [('LOW', 'Low only'), ('MEDIUM', 'Low + Medium')],
                  selected: _risk,
                  onChanged: (v) => setState(() => _risk = v),
                ),
                const SizedBox(height: AppSpacing.md),
                const FieldLabel('Candidate creators'),
                SegmentedTabs<String>(
                  segments: [
                    (
                      'shortlist',
                      shortlistCount == null ? 'Shortlist' : 'Shortlist ($shortlistCount)',
                    ),
                    ('recommendations', 'All recommended'),
                  ],
                  selected: _source,
                  onChanged: (v) => setState(() => _source = v),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'High-risk creators are never included.',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'Optimize',
                  trailingIcon: Icons.functions,
                  onPressed: _apply,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
