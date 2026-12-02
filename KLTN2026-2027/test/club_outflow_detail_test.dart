import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider/club_bank_outflow_provider.dart';
import 'package:kltn2026_2027/app/provider/ledger_provider.dart';
import 'package:kltn2026_2027/domain/entities/ledger/club_bank_outflow.dart';
import 'package:kltn2026_2027/domain/entities/ledger/ledger.dart';
import 'package:kltn2026_2027/domain/repositories/club_bank_outflow_repository.dart';
import 'package:kltn2026_2027/ui/screen/club/ledger/widgets/club_bank_outflow_dialog.dart';

class FakeOutflows implements ClubBankOutflowRepository {
  @override
  Future<ClubBankOutflow> get(String club, String id) async => (await list(club, 1)).single;
  @override
  Future<List<ClubBankOutflow>> list(String club, int page) async => [
    (
      id: 'expense-1',
      status: 'PENDING',
      description: 'Test tiền sân',
      amount: LedgerMoney(BigInt.from(1000000)),
      code: 'CLBCHI1234567890ABCDEF',
      bank: 'MBBank',
      account: '123456789',
      recipient: 'NGUYEN VAN A',
      reportedReference: null,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Mở trực tiếp phiếu chi từ danh sách thu chi', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        clubBankOutflowRepositoryProvider.overrideWithValue(FakeOutflows()),
        ledgerUpdateProvider.overrideWith((ref) => const Stream.empty()),
      ],
      child: MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => showClubBankOutflowDetail(context, 'club-1', 'expense-1'),
          child: const Text('Mở chi tiết'),
        ))),
      ),
    ));
    await tester.tap(find.text('Mở chi tiết'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nội dung chuyển khoản: CLBCHI1234567890ABCDEF'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Nhấn phiếu chi mở thông tin và mã chuyển khoản', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clubBankOutflowRepositoryProvider.overrideWithValue(FakeOutflows()),
          ledgerUpdateProvider.overrideWith((ref) => const Stream.empty()),
        ],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showClubBankOutflows(context, 'club-1'),
                child: const Text('Mở phiếu chi'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở phiếu chi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test tiền sân'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Nội dung chuyển khoản: CLBCHI1234567890ABCDEF'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
