import '../entities/ledger/club_bank_outflow.dart';

abstract interface class ClubBankOutflowRepository {
  Future<List<ClubBankOutflow>> list(String club, int page);
  Future<ClubBankOutflow> get(String club, String id);
  Future<List<ClubBankDebit>> debits(String club, int page);
  Future<List<ClubExpenseEntry>> expenseEntries(String club, int page);
  Future<void> create(String club, ClubExpenseInput input);
  Future<void> report(String club, String id, String reference);
  Future<void> cancel(String club, String id);
  Future<void> confirm(
    String club,
    String id, {
    required String reason,
    String? outflowId,
    String? ledgerId,
    ClubExpenseCategory? category,
    String? description,
  });
  Future<ClubOutflowConnection> connection(String club);
  Future<void> sync(String club);
  Future<void> updateConnection(String club);
}
