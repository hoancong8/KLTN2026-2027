import 'ledger.dart';

typedef ClubOutflowConnection = ({
  bool enabled,
  DateTime? syncedAt,
  String? syncStatus,
});

enum ClubExpenseCategory {
  courtRent('COURT_RENT'),
  shuttle('SHUTTLE_EXPENSE'),
  other('OTHER');

  const ClubExpenseCategory(this.wire);
  final String wire;
}

typedef ClubBankOutflow = ({
  String id,
  String status,
  String description,
  LedgerMoney amount,
  String code,
  String bank,
  String account,
  String recipient,
  String? reportedReference,
});

typedef ClubBankDebit = ({
  String id,
  String status,
  String description,
  LedgerMoney amount,
  String? reference,
  String? reason,
});

typedef ClubExpenseEntry = ({
  String id,
  String description,
  LedgerMoney amount,
});

typedef ClubExpenseInput = ({
  String requestId,
  String amount,
  ClubExpenseCategory category,
  String? sessionId,
  String description,
  String bank,
  String account,
  String recipient,
});
