import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider/session_advance_provider.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import 'package:kltn2026_2027/domain/entities/payment/session_advance.dart';
import 'package:kltn2026_2027/domain/exceptions/app_exception.dart';
import 'package:kltn2026_2027/domain/repositories/session_advance_repository.dart';
import 'package:kltn2026_2027/ui/screen/payment/advance/session_advance_ui.dart';

class _AdvanceRepository implements SessionAdvanceRepository {
  bool failRelease = false;
  int releaseCalls = 0;

  @override
  Future<void> releaseUnpaidBooking(String sessionId) async {
    expect(sessionId, 'session');
    releaseCalls++;
    if (failRelease) throw const AppException(message: 'Không thể nhả suất');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [360.0, 1100.0]) {
    testWidgets('optional advance action fits width $width', (tester) async {
      tester.view.physicalSize = Size(width, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionAdvanceQuoteProvider('session').overrideWith(
              (ref) => const SessionAdvance(
                id: null,
                sessionId: 'session',
                title: 'Buổi thử',
                status: 'AVAILABLE',
                amount: 50000,
                received: 0,
                applied: 0,
                refundDue: 0,
                canPrepare: true,
                canHandle: false,
                refundClaimed: false,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('vi'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: SessionAdvanceCard(sessionId: 'session'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Đóng trước ·'), findsOneWidget);
      expect(find.text('Đóng sau'), findsNothing);
      await tester.tap(find.textContaining('Đóng trước ·'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'mandatory deposit handles system back and the dialog back button',
    (tester) async {
      final repository = _AdvanceRepository();
      bool? released;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionAdvanceRepositoryProvider.overrideWithValue(repository),
            sessionAdvanceQuoteProvider('session').overrideWith(
              (ref) => const SessionAdvance(
                id: 'advance',
                sessionId: 'session',
                title: 'Buổi thử',
                status: 'OPEN',
                amount: 50000,
                received: 0,
                applied: 0,
                refundDue: 0,
                canPrepare: true,
                canHandle: false,
                refundClaimed: false,
                canReleaseUnpaidBooking: true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('vi'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    released = await showAdvanceDetail(context, 'session');
                  },
                  child: const Text('Mở màn cọc'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở màn cọc'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Rời màn đóng cọc?'), findsOneWidget);
      await tester.tap(find.text('Tiếp tục chuyển khoản'));
      await tester.pumpAndSettle();
      expect(repository.releaseCalls, 0);
      expect(find.text('Buổi thử'), findsOneWidget);

      repository.failRelease = true;
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quay lại và nhả suất'));
      await tester.pumpAndSettle();
      expect(repository.releaseCalls, 1);
      expect(released, isNull);
      expect(find.text('Không thể nhả suất'), findsOneWidget);

      repository.failRelease = false;
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quay lại và nhả suất'));
      await tester.pumpAndSettle();
      expect(repository.releaseCalls, 2);
      expect(released, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
