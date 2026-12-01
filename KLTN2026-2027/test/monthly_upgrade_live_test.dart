import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/data/repositories/monthly_upgrade_repository_impl.dart';
import 'package:kltn2026_2027/ui/screen/club/monthly_upgrade_screen.dart';

void main() {
  final handoff = Platform.environment['MONTHLY_V2_FLUTTER_HANDOFF'];

  testWidgets('V2 chạy hai luồng Flutter qua API và PostgreSQL sandbox', (
    tester,
  ) async {
    final options =
        jsonDecode(File(handoff!).readAsStringSync()) as Map<String, dynamic>;
    final url = Uri.parse(options['baseUrl'] as String);
    if (url.scheme != 'http' || url.host != '127.0.0.1') {
      throw StateError(
        'Kiểm thử chỉ chấp nhận API HTTP sandbox trên loopback.',
      );
    }
    HttpOverrides.global = null;
    final club = options['clubId'] as String;
    final directUserId = options['directUserId'] as String;
    Dio client(String key) => Dio(
      BaseOptions(
        baseUrl: url.toString(),
        headers: {'Authorization': 'Bearer ${options[key]}'},
      ),
    );
    final host = client('hostToken');
    final member = client('memberToken');
    addTearDown(() {
      host.close();
      member.close();
      File('$handoff.done').writeAsStringSync('done');
    });
    final hostRepository = MonthlyUpgradeRepositoryImpl(host);
    final memberRepository = MonthlyUpgradeRepositoryImpl(member);

    Future<void> waitFor(Finder target) async {
      for (var attempt = 0; attempt < 100; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (target.evaluate().isNotEmpty) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      expect(target, findsWidgets);
    }

    Future<void> show(
      MonthlyUpgradeRepositoryImpl repository,
      MonthlyUpgradeView view, {
      String? userId,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            monthlyUpgradeRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            locale: const Locale('vi'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MonthlyUpgradeScreen(
              clubId: club,
              view: view,
              userId: userId,
            ),
          ),
        ),
      );
    }

    await show(hostRepository, MonthlyUpgradeView.settings);
    final sessions = find.byType(TextFormField).at(1);
    await waitFor(find.text('Số buổi tối thiểu'));
    await tester.enterText(sessions, '1');
    await tester.tap(find.text('Lưu điều kiện'));
    await waitFor(find.text('Đã lưu điều kiện.'));

    await show(memberRepository, MonthlyUpgradeView.member);
    final submit = find.widgetWithText(FilledButton, 'Gửi yêu cầu');
    await waitFor(submit);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await show(hostRepository, MonthlyUpgradeView.settings);
    await waitFor(find.text('Số buổi tối thiểu'));
    await tester.enterText(sessions, '');
    await tester.tap(find.text('Lưu điều kiện'));
    await waitFor(find.text('Đã lưu điều kiện.'));

    await show(memberRepository, MonthlyUpgradeView.member);
    await waitFor(submit);
    await tester.tap(submit);
    await waitFor(find.text('Chờ duyệt'));

    await show(hostRepository, MonthlyUpgradeView.queue);
    final request = find.text('Thành viên một');
    await waitFor(request);
    await tester.tap(request);
    await tester.pump(const Duration(milliseconds: 400));
    final approve = find.widgetWithText(FilledButton, 'Duyệt');
    await waitFor(approve);
    await tester.tap(approve);
    await waitFor(find.text('Chưa có yêu cầu đang chờ.'));

    await show(memberRepository, MonthlyUpgradeView.member);
    await waitFor(find.text('Đã nâng gói'));

    await show(hostRepository, MonthlyUpgradeView.direct, userId: directUserId);
    final direct = find.widgetWithText(FilledButton, 'Nâng trực tiếp');
    await waitFor(direct);
    await tester.tap(direct);
    for (
      var attempt = 0;
      attempt < 100 && direct.evaluate().isNotEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    expect(direct, findsNothing);
    await show(hostRepository, MonthlyUpgradeView.direct, userId: directUserId);
    await waitFor(find.text('Đã nâng gói'));
    await tester.pumpWidget(const SizedBox.shrink());
    host.close(force: true);
    member.close(force: true);
    await tester.pump(const Duration(seconds: 4));
  }, skip: handoff == null);
}
