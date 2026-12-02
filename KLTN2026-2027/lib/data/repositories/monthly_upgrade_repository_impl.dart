import 'package:dio/dio.dart';

import '../../app/consts/app_config.dart';
import '../../domain/repositories/monthly_upgrade_repository.dart';
import '../datasource/remote/base_remote_datasource.dart';

class MonthlyUpgradeRepositoryImpl extends BaseRemoteDatasource
    implements MonthlyUpgradeRepository {
  MonthlyUpgradeRepositoryImpl(this._dio);

  final Dio _dio;

  String _path(String clubId) =>
      '${AppConfig.clubDetailPath(clubId)}/monthly-membership/v2';

  Future<T> _read<T>(
    Future<Response<dynamic>> request,
    T Function(dynamic) parse,
  ) async {
    try {
      return await handleResponse(await request, parse);
    } catch (error) {
      throw handleError(error);
    }
  }

  @override
  Future<MonthlyUpgradeConditions> conditions(
    String clubId, {
    String? userId,
    String? requestId,
  }) => _read(
    _dio.get(
      requestId == null
          ? '${_path(clubId)}/conditions'
          : '${_path(clubId)}/requests/$requestId',
      queryParameters: {'userId': ?userId},
    ),
    _conditions,
  );

  @override
  Future<MonthlyUpgradePage> pending(String clubId, int page) => _read(
    _dio.get('${_path(clubId)}/requests', queryParameters: {'page': page}),
    (value) {
      final map = _map(value);
      final items = map['items'];
      return (
        items: items is List
            ? items.whereType<Map>().map(_conditions).toList()
            : <MonthlyUpgradeConditions>[],
        hasNext: map['hasNextPage'] == true,
      );
    },
  );

  @override
  Future<void> saveThresholds(String clubId, MonthlyThresholds thresholds) =>
      _read(
        _dio.put(
          '${_path(clubId)}/policy',
          data: {
            'minimumReputation': thresholds.reputation,
            'minimumSessions': thresholds.sessions,
          },
        ),
        (_) {},
      );

  @override
  Future<void> submit(String clubId, {bool downgrade = false}) => _read(
    _dio.post(
      '${_path(clubId)}/requests',
      queryParameters: {'downgrade': downgrade},
    ),
    (_) {},
  );

  @override
  Future<void> withdraw(String clubId, String requestId) =>
      _read(_dio.delete('${_path(clubId)}/requests/$requestId'), (_) {});

  @override
  Future<void> review(
    String clubId,
    String userId, {
    required bool approve,
    String? requestId,
    String? reason,
    bool downgrade = false,
  }) => _read(
    _dio.post(
      '${_path(clubId)}/members/$userId/upgrade',
      data: {
        'approve': approve,
        'requestId': requestId,
        'reason': reason,
        'downgrade': downgrade,
      },
    ),
    (_) {},
  );

  static Map<dynamic, dynamic> _map(dynamic value) =>
      value is Map ? value : const {};
  static String? _string(dynamic value) => value is String ? value : null;
  static bool? _bool(dynamic value) => value is bool ? value : null;
  static int? _int(dynamic value) =>
      value is int ? value : int.tryParse(value?.toString() ?? '');

  static MonthlyUpgradeConditions _conditions(dynamic value) {
    final data = _map(value);
    final limits = _map(data['thresholds']);
    final blockers = data['blockers'];
    return MonthlyUpgradeConditions(
      userId: _string(data['userId']) ?? '',
      name: _string(data['displayName']) ?? '',
      thresholds: MonthlyThresholds(
        _int(limits['minimumReputation']),
        _int(limits['minimumSessions']),
      ),
      reputation: num.tryParse(data['reputation']?.toString() ?? ''),
      attendance: _int(data['attendanceCount']) ?? 0,
      reputationMet: _bool(data['reputationMet']),
      attendanceMet: _bool(data['attendanceMet']),
      blockers: blockers is List
          ? blockers.whereType<String>().toList()
          : const [],
      canUpgrade: data['canUpgrade'] == true,
      requestId: _string(data['requestId']),
      status: _string(data['status']),
      reason: _string(data['rejectionReason']),
      requestedAt: DateTime.tryParse(_string(data['requestedAt']) ?? ''),
      isMonthlyMember: data['isMonthlyMember'] == true,
      isDowngradeRequest: data['isDowngradeRequest'] == true,
      canDowngrade: data['canDowngrade'] == true,
      monthlyFee: num.tryParse(data['monthlyFee']?.toString() ?? ''),
      currentMonthAmountDue: num.tryParse(
        data['currentMonthAmountDue']?.toString() ?? '',
      ),
      monthlyBenefitsActive: data['monthlyBenefitsActive'] == true,
      canManagePlan: data['canManagePlan'] == true,
      canWithdrawUpgrade: data['canWithdrawUpgrade'] == true,
    );
  }
}
