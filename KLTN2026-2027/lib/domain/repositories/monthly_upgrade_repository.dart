class MonthlyThresholds {
  const MonthlyThresholds(this.reputation, this.sessions);

  final int? reputation;
  final int? sessions;
}

class MonthlyUpgradeConditions {
  const MonthlyUpgradeConditions({
    required this.userId,
    required this.name,
    required this.thresholds,
    required this.reputation,
    required this.attendance,
    required this.reputationMet,
    required this.attendanceMet,
    required this.blockers,
    required this.canUpgrade,
    this.requestId,
    this.status,
    this.reason,
    this.requestedAt,
    this.isMonthlyMember = false,
    this.isDowngradeRequest = false,
    this.canDowngrade = false,
    this.monthlyFee,
    this.currentMonthAmountDue,
    this.monthlyBenefitsActive = false,
    this.canManagePlan = false,
    this.canWithdrawUpgrade = false,
  });

  final String userId;
  final String name;
  final MonthlyThresholds thresholds;
  final num? reputation;
  final int attendance;
  final bool? reputationMet;
  final bool? attendanceMet;
  final List<String> blockers;
  final bool canUpgrade;
  final String? requestId;
  final String? status;
  final String? reason;
  final DateTime? requestedAt;
  final bool isMonthlyMember;
  final bool isDowngradeRequest;
  final bool canDowngrade;
  final num? monthlyFee;
  final num? currentMonthAmountDue;
  final bool monthlyBenefitsActive;
  final bool canManagePlan;
  final bool canWithdrawUpgrade;
}

typedef MonthlyUpgradePage = ({
  List<MonthlyUpgradeConditions> items,
  bool hasNext,
});

abstract interface class MonthlyUpgradeRepository {
  Future<MonthlyUpgradeConditions> conditions(
    String clubId, {
    String? userId,
    String? requestId,
  });
  Future<MonthlyUpgradePage> pending(String clubId, int page);
  Future<void> saveThresholds(String clubId, MonthlyThresholds thresholds);
  Future<void> submit(String clubId, {bool downgrade = false});
  Future<void> withdraw(String clubId, String requestId);
  Future<void> review(
    String clubId,
    String userId, {
    required bool approve,
    String? requestId,
    String? reason,
    bool downgrade = false,
  });
}
