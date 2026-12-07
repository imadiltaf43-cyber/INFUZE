import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'performance_models.dart';

/// Post-campaign intelligence (UC-14 Review Campaign Performance).
class PerformanceRepository {
  PerformanceRepository(this._api);
  final ApiClient _api;

  /// View Performance History. [creatorId] may be "me" for the signed-in creator.
  Future<PerformanceHistory> history(String creatorId) async =>
      PerformanceHistory.fromJson(
        await _api.get('/creator/$creatorId/performance-history'),
      );

  /// Campaign report (final evaluation + every creator's rating).
  Future<CampaignReport> report(String campaignId) async =>
      CampaignReport.fromJson(await _api.get('/campaigns/$campaignId/evaluation'));

  /// The same report as seen by a creator who took part (only their own rating).
  Future<CampaignReport> creatorReport(String campaignId) async => CampaignReport.fromJson(
    await _api.get('/creator/me/campaigns/$campaignId/report'),
  );

  /// Final results → ratings vs prediction, campaign COMPLETED, creator history updated.
  Future<CampaignReport> submitResults(
    String campaignId,
    List<CreatorResultInput> results,
  ) async => CampaignReport.fromJson(
    await _api.post('/campaigns/$campaignId/results', {
      'results': results.map((r) => r.toJson()).toList(),
    }),
  );
}

final performanceRepositoryProvider = Provider<PerformanceRepository>(
  (ref) => PerformanceRepository(ref.read(apiClientProvider)),
);

final performanceHistoryProvider = FutureProvider.autoDispose
    .family<PerformanceHistory, String>(
      (ref, creatorId) =>
          ref.read(performanceRepositoryProvider).history(creatorId),
    );

final creatorCampaignReportProvider = FutureProvider.autoDispose
    .family<CampaignReport, String>(
      (ref, campaignId) =>
          ref.read(performanceRepositoryProvider).creatorReport(campaignId),
    );

final campaignReportProvider = FutureProvider.autoDispose
    .family<CampaignReport, String>(
      (ref, campaignId) =>
          ref.read(performanceRepositoryProvider).report(campaignId),
    );
