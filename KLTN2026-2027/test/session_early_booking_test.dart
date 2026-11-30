import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/data/dto/session/create_session_request_dto.dart';
import 'package:kltn2026_2027/data/dto/session/session_booking_dto.dart';
import 'package:kltn2026_2027/data/dto/session/session_dto.dart';
import 'package:kltn2026_2027/data/mapper/session_mapper.dart';
import 'package:kltn2026_2027/ui/screen/club/widgets/session_early_booking_settings.dart';

void main() {
  testWidgets('editing a duration already elapsed shows opening immediately', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('vi'),
      localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Form(child: SessionEarlyBookingSettings(
        enabled: true, initialMinutes: 1, startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
        deadline: DateTime.now().add(const Duration(hours: 2)), onEnabled: (_) {}, onMinutes: (_) {},
      ))),
    ));
    expect(find.text('Mở đăng ký chung ngay khi lưu.'), findsOneWidget);
  });

  test('early booking and queue eligibility are mapped from the API', () {
    final session = SessionMapper.toEntity(SessionDto.fromJson({
      'earlyBookingEnabled': true,
      'publicBookingOpenAt': '2026-11-29T04:00:00Z',
    }));
    final booking = SessionMapper.toBookingEntity(SessionBookingDto.fromJson({
      'isNextEligible': true,
      'ineligibilityReason': null,
    }));
    expect(session.earlyBookingEnabled, isTrue);
    expect(session.publicBookingOpenAt?.toUtc(), DateTime.utc(2026, 11, 29, 4));
    expect(booking.isNextEligible, isTrue);
    final request = CreateSessionRequestDto(title: 'Buổi', startTime: '', endTime: '', courtLocation: 'Sân',
      earlyBookingEnabled: true, earlyBookingMinutes: 120).toJson();
    expect(request['earlyBookingMinutes'], 120);
  });

  testWidgets('priority duration converts hours and validates the deadline', (tester) async {
    bool enabled = false;
    int? minutes;
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('vi'),
      localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: StatefulBuilder(builder: (context, setState) => Form(
        key: form,
        child: SessionEarlyBookingSettings(enabled: enabled, initialMinutes: 1,
          deadline: DateTime.now().add(const Duration(hours: 3)),
          onEnabled: (value) => setState(() => enabled = value),
          onMinutes: (value) => minutes = value),
      ))),
    ));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giờ').last);
    await tester.pumpAndSettle();
    expect(minutes, 60);
    await tester.enterText(find.byType(TextFormField), '4');
    expect(form.currentState!.validate(), isFalse);
  });
}
