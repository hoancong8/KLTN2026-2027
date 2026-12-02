import 'package:dio/dio.dart';

import '../../app/consts/app_config.dart';
import '../../domain/entities/ledger/club_bank_outflow.dart';
import '../../domain/entities/ledger/ledger.dart';
import '../../domain/repositories/club_bank_outflow_repository.dart';
import '../datasource/remote/base_remote_datasource.dart';
import '../dto/ledger/ledger_dto.dart';

class ClubBankOutflowRepositoryImpl extends BaseRemoteDatasource
    implements ClubBankOutflowRepository {
  ClubBankOutflowRepositoryImpl(this._dio);
  final Dio _dio;

  Future<T> _request<T>(
    String club,
    String url,
    T Function(Response<Object?>) parse, {
    bool write = false,
    Object? data,
    Map<String, Object>? query,
  }) async {
    try {
      final response = await _dio.request<String>(
        url,
        data: data,
        queryParameters: query,
        options: Options(
          method: write ? 'POST' : 'GET',
          responseType: ResponseType.plain,
          extra: {AppConfig.ledgerClubRequestKey: club},
        ),
      );
      checkSecurity(response.data);
      return parse(
        Response(
          requestOptions: response.requestOptions,
          data: response.data == null ? null : decodeLedgerJson(response.data!),
        ),
      );
    } catch (error) {
      throw handleError(error);
    }
  }

  LedgerMoney _money(LedgerDto row, String key) =>
      LedgerMoney.tryParse(row.text(key)) ??
      (throw FormatException('Invalid ledger amount $key'));

  Future<List<T>> _list<T>(
    String club,
    String suffix,
    int page,
    T Function(LedgerDto) parse, {
    Map<String, Object> filter = const {},
  }) => _request(
    club,
    '${AppConfig.clubLedgerEndpoint(club)}$suffix',
    (response) =>
        handleListResponse(response, (json) => parse(LedgerDto.fromJson(json))),
    query: {'page': page, ...filter},
  );

  Future<void> _post(String club, String suffix, [Object? data]) => _request(
    club,
    '${AppConfig.clubLedgerEndpoint(club)}$suffix',
    (_) {},
    write: true,
    data: data,
  );

  ClubBankOutflow _outflow(LedgerDto x) => (
      id: x.text('id'),
      status: x.text('status'),
      description: x.text('description'),
      amount: _money(x, 'amount'),
      code: x.text('code'),
      bank: x.text('recipientBank'),
      account: x.text('recipientAccount'),
      recipient: x.text('recipientName'),
      reportedReference: x.optionalText('reportedReference'),
    );

  @override
  Future<List<ClubBankOutflow>> list(String club, int page) => _list(club, '/outflows', page, _outflow);

  @override
  Future<ClubBankOutflow> get(String club, String id) => _request(
    club, '${AppConfig.clubLedgerEndpoint(club)}/outflows/$id',
    (response) => handleResponse(response, (json) => _outflow(LedgerDto.fromJson(json))),
  );

  @override
  Future<List<ClubBankDebit>> debits(String club, int page) => _list(
    club,
    '/outflow-reconciliations',
    page,
    (x) => (
      id: x.text('transactionId'),
      status: x.text('status'),
      description: x.optionalText('transferContent') ?? '',
      amount: _money(x, 'amountReceived'),
      reference: x.optionalText('referenceCode'),
      reason: x.optionalText('reasonCode'),
    ),
  );

  @override
  Future<List<ClubExpenseEntry>> expenseEntries(String club, int page) => _list(
    club,
    '/transactions',
    page,
    (x) => (
      id: x.text('ledgerId'),
      description: x.text('description'),
      amount: _money(x, 'amount'),
    ),
    filter: {'type': 'OUTFLOW'},
  );

  @override
  Future<void> create(String club, ClubExpenseInput input) =>
      _post(club, '/outflows', {
        'requestId': input.requestId,
        'amount': input.amount,
        'category': input.category.wire,
        'sessionId': ?input.sessionId,
        'description': input.description,
        'recipientBank': input.bank,
        'recipientAccount': input.account,
        'recipientName': input.recipient,
      });

  @override
  Future<void> report(String club, String id, String reference) =>
      _post(club, '/outflows/$id/report', {'reference': reference});

  @override
  Future<void> cancel(String club, String id) =>
      _post(club, '/outflows/$id/cancel');

  @override
  Future<void> confirm(
    String club,
    String id, {
    required String reason,
    String? outflowId,
    String? ledgerId,
    ClubExpenseCategory? category,
    String? description,
  }) => _post(club, '/outflow-reconciliations/$id/confirm', {
    'reason': reason,
    'outflowId': ?outflowId,
    'ledgerId': ?ledgerId,
    if (category != null) 'category': category.wire,
    'description': ?description,
  });

  @override
  Future<ClubOutflowConnection> connection(String club) => _request(
    club,
    AppConfig.clubSepayEndpoint(club),
    (response) => handleResponse(response, (json) {
      final dto = LedgerDto.fromJson(json);
      return (
        enabled: dto.optionalDate('outflowEnabledAt') != null,
        syncedAt: dto.optionalDate('lastSyncedAt'),
        syncStatus: dto.optionalText('lastSyncStatus'),
      );
    }),
  );

  @override
  Future<void> sync(String club) => _request(
    club,
    '${AppConfig.clubSepayEndpoint(club)}/sync',
    (_) {},
    write: true,
  );

  @override
  Future<void> updateConnection(String club) => _request(
    club,
    AppConfig.clubSepayActivateEndpoint(club),
    (_) {},
    write: true,
  );
}
