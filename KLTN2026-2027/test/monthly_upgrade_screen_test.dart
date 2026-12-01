import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/repositories/monthly_upgrade_repository.dart';
import 'package:kltn2026_2027/ui/screen/club/monthly_upgrade_screen.dart';

class _MonthlyUpgradeRepository implements MonthlyUpgradeRepository {
  bool eligible = false;
  bool submitted = false;

  @override
  Future<MonthlyUpgradeConditions> conditions(
    String clubId, {
    String? userId,
    String? requestId,
  }) async => MonthlyUpgradeConditions(
    userId: 'member',
    name: 'Thành viên',
    thresholds: const MonthlyThresholds(80, 3),
    reputation: 85,
    attendance: eligible ? 3 : 2,
    reputationMet: true,
    attendanceMet: eligible,
    blockers: eligible ? [] : ['AttendanceBelowMinimum'],
    canUpgrade: eligible,
    status: submitted ? 'Pending' : null,
  );

  @override
  Future<void> submit(String clubId) async => submitted = true;

  @override
  Future<MonthlyUpgradePage> pending(String clubId, int page) async =>
      (items: <MonthlyUpgradeConditions>[], hasNext: false);

  @override
  Future<void> review(
    String clubId,
    String userId, {
    required bool approve,
    String? requestId,
    String? reason,
  }) async {}

  @override
  Future<void> saveThresholds(
    String clubId,
    MonthlyThresholds thresholds,
  ) async {}
}

Widget _screen(_MonthlyUpgradeRepository repository, MonthlyUpgradeView view) =>
    ProviderScope(
      overrides: [
        monthlyUpgradeRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MonthlyUpgradeScreen(clubId: 'club', view: view),
      ),
    );

void main() {
  testWidgets('Thành viên thấy tiến độ và chỉ gửi được khi đủ điều kiện', (
    tester,
  ) async {
    final repository = _MonthlyUpgradeRepository();
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Gửi yêu cầu'),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    repository.eligible = true;
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gửi yêu cầu'));
    await tester.pumpAndSettle();
    expect(repository.submitted, isTrue);
    expect(find.text('Chờ duyệt'), findsOneWidget);
  });

  testWidgets(
    'Màn nâng trực tiếp hiển thị cả hai điều kiện và khóa nút khi chưa đạt',
    (tester) async {
      await tester.pumpWidget(
        _screen(_MonthlyUpgradeRepository(), MonthlyUpgradeView.direct),
      );
      await tester.pumpAndSettle();
      expect(find.text('85 / 80'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Nâng trực tiếp'),
            )
            .onPressed,
        isNull,
      );
    },
  );
}
