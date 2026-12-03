import '../domain/reports/prescription_register.dart';
import '../domain/reports/profit_report.dart';
import 'api_client.dart';
import 'billing_api.dart';

/// Reports the server works out from its data (profit from bills).
class ReportsApi {
  ReportsApi([ApiClient? api]) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// GET /reports/profit for [from]..[to] (inclusive dates).
  Future<ApiOutcome<ProfitReport>> profit(String token,
      {required DateTime from, required DateTime to}) async {
    final ({int status, Map<String, dynamic>? body}) r = await _api.getResult(
      '/reports/profit',
      token: token,
      query: <String, String>{
        'from': BillingApi.ymd(from),
        'to': BillingApi.ymd(to),
      },
      timeout: const Duration(seconds: 30),
    );
    if (r.status == 200 && r.body != null) {
      try {
        return ApiOutcome<ProfitReport>.ok(ProfitReport.fromJson(r.body!));
      } catch (_) {
        return const ApiOutcome<ProfitReport>.failed(
            200, 'The server sent a report this app could not read.');
      }
    }
    return ApiOutcome<ProfitReport>.failed(
        r.status, BillingApi.errorMessage(r.status, r.body));
  }

  /// GET /prescription-register for [from]..[to], one [schedule] or all.
  Future<ApiOutcome<List<RxEntry>>> prescriptions(String token,
      {required DateTime from, required DateTime to, String? schedule}) async {
    final ({int status, Map<String, dynamic>? body}) r = await _api.getResult(
      '/prescription-register',
      token: token,
      query: <String, String>{
        'from': BillingApi.ymd(from),
        'to': BillingApi.ymd(to),
        'schedule': ?schedule,
      },
      timeout: const Duration(seconds: 30),
    );
    if (r.status == 200 && r.body?['rows'] is List) {
      return ApiOutcome<List<RxEntry>>.ok(<RxEntry>[
        for (final Object? row in r.body!['rows'] as List<Object?>)
          RxEntry.fromJson(Map<String, dynamic>.from(row! as Map)),
      ]);
    }
    return ApiOutcome<List<RxEntry>>.failed(r.status, BillingApi.errorMessage(r.status, r.body));
  }
}
