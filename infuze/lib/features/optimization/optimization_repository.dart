import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../campaigns/campaign_repository.dart';
import 'optimization_models.dart';

/// UC-08 Optimize Creator Combination: Campaign.optimize(constraints), getPlan, acceptPlan().
class OptimizationRepository {
  OptimizationRepository(this._api);
  final ApiClient _api;

  Future<OptimizerState> optimize(
    String campaignId,
    OptimizeConstraints constraints,
  ) async => OptimizerState.fromJson(
    await _api.post('/campaigns/$campaignId/optimize', constraints.toJson()),
  );

  /// The accepted or latest proposed plan, or null when the campaign was never optimized.
  Future<OptimizationPlan?> plan(String campaignId) async {
    final data = await _api.get('/campaigns/$campaignId/plan');
    final p = data['plan'];
    return p == null
        ? null
        : OptimizationPlan.fromJson(p as Map<String, dynamic>);
  }

  Future<OptimizationPlan> accept(String campaignId, String planId) async {
    final data = await _api.post('/campaigns/$campaignId/plans/$planId/accept');
    return OptimizationPlan.fromJson(data['plan'] as Map<String, dynamic>);
  }
}

final optimizationRepositoryProvider = Provider<OptimizationRepository>(
  (ref) => OptimizationRepository(ref.read(apiClientProvider)),
);

/// Optimizer screen state. Opens the saved plan; with none yet, solves with the campaign's
/// own constraints straight away (like the recommendations screen).
class OptimizerController extends AsyncNotifier<OptimizerState> {
  OptimizerController(this.campaignId);
  final String campaignId;

  OptimizationRepository get _repo => ref.read(optimizationRepositoryProvider);

  @override
  Future<OptimizerState> build() async {
    final saved = await _repo.plan(campaignId);
    if (saved != null) return OptimizerState.ofPlan(saved);
    return _repo.optimize(campaignId, const OptimizeConstraints());
  }

  /// Re-solves with new constraints (goal toggle, edited constraints or a suggestion).
  /// On an API error the previous result stays on screen and the error is rethrown.
  Future<void> run(OptimizeConstraints constraints) async {
    final previous = state.value;
    state = const AsyncLoading();
    try {
      state = AsyncData(await _repo.optimize(campaignId, constraints));
      _refreshCampaign();
    } on ApiException catch (e, st) {
      state = previous != null ? AsyncData(previous) : AsyncError(e, st);
      rethrow;
    }
  }

  /// acceptPlan(): the selected creators are added to the shortlist by the server.
  Future<void> accept() async {
    final plan = state.value?.plan;
    if (plan == null) return;
    final accepted = await _repo.accept(campaignId, plan.id);
    state = AsyncData(OptimizerState.ofPlan(accepted));
    _refreshCampaign();
    ref.invalidate(shortlistProvider(campaignId));
  }

  void _refreshCampaign() {
    ref.invalidate(campaignDetailProvider(campaignId));
    ref.invalidate(campaignListProvider);
  }
}

final optimizerProvider = AsyncNotifierProvider.autoDispose
    .family<OptimizerController, OptimizerState, String>(
      OptimizerController.new,
    );
