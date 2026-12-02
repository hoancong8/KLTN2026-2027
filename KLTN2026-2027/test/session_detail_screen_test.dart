// test/session_detail_screen_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/club/club_fee_rule.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/domain/entities/session/session.dart';
import 'package:kltn2026_2027/domain/entities/session/session_booking.dart';
import 'package:kltn2026_2027/domain/entities/session/session_detail.dart';
import 'package:kltn2026_2027/domain/enums/session_enums.dart';
import 'package:kltn2026_2027/domain/usecases/session/session_usecases.dart';
import 'package:kltn2026_2027/ui/screen/club/session_detail_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/session_detail_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/session_detail_vm.dart';
import 'package:kltn2026_2027/domain/entities/session/session_rotation.dart';
import 'package:kltn2026_2027/ui/screen/club/session_operations/session_rotation_screen.dart';

class FakeRotationNotifier extends SessionRotationNotifier {
  FakeRotationNotifier(String sessionId) : super(null, sessionId);

  @override
  Future<void> loadRotation({bool silent = false}) async {
    state = AsyncValue.data(
      SessionRotationSnapshot(
        sessionId: sessionId,
        sessionStatus: 'PLAYING',
        rotationVersion: 1,
        serverTime: DateTime(2026, 10, 24, 18, 30),
        canInitialize: false,
        canGenerateProposals: true,
        readyCandidateCount: 2,
        coolingDownCount: 0,
        courts: const [
          CourtMatch(
            matchId: 'm1',
            courtNumber: 1,
            state: 'Playing',
            teamA: [RotationPlayer(userId: 'u1', fullName: 'An', skillLevel: 4)],
            teamB: [RotationPlayer(userId: 'u2', fullName: 'Bình', skillLevel: 3)],
          ),
        ],
      ),
    );
  }
}

class FakeSessionDetailNotifier extends StateNotifier<SessionDetailState> implements SessionDetailViewModel {
  @override
  final String sessionId;
  int? startedMode;
  int? updatedMinimumPlayers;
  int? updatedShortageCheckMinutes;
  int? updatedCourtCount;
  int? updatedMaxPlayers;
  int? scheduledReminderMinutes;
  bool reminderCalled = false;
  String? rejectedBookingId;
  String? rejectedReason;
  CreateRecruitmentParams? createdRecruitment;

  FakeSessionDetailNotifier(this.sessionId, SessionDetail initialDetail)
      : super(SessionDetailState(isLoading: false, detail: initialDetail));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> loadDetail({bool silent = false}) async {}

  @override
  Future<bool> updateStatus(String status, {bool confirmRemainingNoShows = true, int playersPerTeam = 2}) async {
    startedMode = playersPerTeam;
    return true;
  }

  @override
  Future<bool> updateSession({
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String courtLocation,
    required int courtCount,
    required int maxPlayers,
    required DateTime deadlineBooking,
    int? minimumPlayers,
    int? shortageCheckMinutes,
    bool? advanceEnabled,
    int? advanceAmount,
    bool? earlyBookingEnabled,
    int? earlyBookingMinutes,
  }) async {
    updatedMinimumPlayers = minimumPlayers;
    updatedShortageCheckMinutes = shortageCheckMinutes;
    updatedCourtCount = courtCount;
    updatedMaxPlayers = maxPlayers;
    return true;
  }

  @override
  Future<bool> setShortageReminder(int? delayMinutes) async {
    reminderCalled = true;
    scheduledReminderMinutes = delayMinutes;
    if (state.detail != null) {
      state = state.copyWith(
        detail: state.detail!.copyWith(
          session: state.detail!.session.copyWith(shortageReminderSent: true),
        ),
      );
    }
    return true;
  }

  @override
  Future<bool> rejectBooking(String bookingId, {String? reason}) async {
    rejectedBookingId = bookingId;
    rejectedReason = reason;
    if (state.detail != null) {
      state = state.copyWith(
        detail: state.detail!.copyWith(
          waitingQueue: state.detail!.waitingQueue
              .where((b) => b.bookingId != bookingId)
              .toList(),
        ),
      );
    }
    return true;
  }

  @override
  Future<bool> createRecruitment(CreateRecruitmentParams params) async {
    createdRecruitment = params;
    return true;
  }
}

void main() {
  for (final allowed in [false, true]) {
    testWidgets('Schedule editor visibility follows session update permission: $allowed', (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
      final start = DateTime.now().add(const Duration(days: 2));
      final session = Session(
        id: 'schedule-$allowed', groupId: 'club-schedule', clubName: 'CLB', title: 'Buổi chơi',
        startTime: start, endTime: start.add(const Duration(hours: 2)), courtLocation: 'Sân',
        courtCount: 1, targetPlayerPerCourt: 6, maxPlayers: 6,
        deadlineBooking: DateTime.now().subtract(const Duration(minutes: 5)), courtRentalCost: 0,
        status: SessionStatus.open, confirmedCount: 0, waitingCount: 0,
      );
      final notifier = FakeSessionDetailNotifier(session.id, SessionDetail(session: session, confirmedPlayers: const [], waitingQueue: const []));
      await tester.pumpWidget(ProviderScope(overrides: [
        sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
        activeClubContextProvider.overrideWith((ref) => ActiveClubContext(
          clubId: 'club-schedule', clubName: 'CLB', role: allowed ? ClubRole.host : ClubRole.member,
          permissions: allowed ? const ['OPERATIONS.SESSION.UPDATE'] : const [],
        )),
      ], child: MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales, locale: const Locale('vi'), home: SessionDetailScreen(sessionId: session.id),
      )));
      await tester.pumpAndSettle();
      if (allowed) {
        await tester.ensureVisible(find.text('Tất cả tác vụ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tất cả tác vụ'));
        await tester.pumpAndSettle();
        expect(find.text('Chỉnh sửa thời gian'), findsOneWidget);
        expect(find.text('Nhắc khi thiếu người'), findsOneWidget);
        expect(find.text('Chốt Danh Sách Thi Đấu'), findsOneWidget);
        expect(find.text('Bắt Đầu Buổi Thi Đấu'), findsOneWidget);
        await tester.tap(find.text('Chỉnh sửa thời gian'));
        await tester.pumpAndSettle();
        expect(find.text('Hạn đăng ký giữ chỗ'), findsOneWidget);
        await tester.tap(find.text('Xác nhận'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Hạn đăng ký phải sau hiện tại'), findsOneWidget);
      } else {
        expect(find.text('Tất cả tác vụ'), findsNothing);
      }
    });
  }
  for (final count in [1, 2, 4]) {
    testWidgets('Chooses mode and checks $count confirmed players before starting', (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
      final start = DateTime.now().add(const Duration(days: 2));
      final session = Session(
        id: 'mode-$count', groupId: 'club-mode', clubName: 'CLB', title: 'Buổi chơi',
        startTime: start, endTime: start.add(const Duration(hours: 2)), courtLocation: 'Sân',
        courtCount: 1, targetPlayerPerCourt: 6, maxPlayers: 6,
        deadlineBooking: start.subtract(const Duration(hours: 1)), courtRentalCost: 0,
        status: SessionStatus.open, confirmedCount: count, waitingCount: 0,
        playersPerTeam: count == 4 ? 1 : 2, minimumPlayers: 4,
      );
      final notifier = FakeSessionDetailNotifier(session.id, SessionDetail(session: session, confirmedPlayers: const [], waitingQueue: const []));
      await tester.pumpWidget(ProviderScope(overrides: [
        sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
        activeClubContextProvider.overrideWith((ref) => const ActiveClubContext(clubId: 'club-mode', clubName: 'CLB', role: ClubRole.host, permissions: [])),
      ], child: MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales, locale: const Locale('vi'), home: SessionDetailScreen(sessionId: session.id),
      )));
      await tester.pumpAndSettle();
      final quickButtons = ['Tuyển khách', 'Bắt đầu luôn', 'Chốt danh sách']
          .map((label) => tester.getRect(find.ancestor(of: find.text(label).first, matching: find.byType(InkWell)).first))
          .toList();
      expect(find.text('Bắt đầu luôn'), findsOneWidget);
      expect(find.text('Bắt Đầu Luôn'), findsNothing);
      expect(quickButtons.map((rect) => rect.top).toSet(), hasLength(1));
      expect(quickButtons[0].width, closeTo(quickButtons[1].width, 0.01));
      expect(quickButtons[1].width, closeTo(quickButtons[2].width, 0.01));
      await tester.ensureVisible(find.text('Bắt đầu luôn').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bắt đầu luôn').first);
      await tester.pumpAndSettle();
      if (count < 4) {
        expect(find.textContaining('Còn thiếu ${4 - count} người để chơi 2v2'), findsOneWidget);
        expect(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Tuyển vãng lai')), findsOneWidget);
        expect(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Pass sân')), findsOneWidget);
        expect(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Chờ thêm')), findsOneWidget);
        expect(find.descendant(of: find.byType(AlertDialog).last, matching: find.text('Hủy buổi chơi')), findsOneWidget);
      }
      await tester.tap(find.text(count == 4 ? 'Chọn 2v2' : 'Chọn 1v1'));
      await tester.pumpAndSettle();
      expect(find.text(count == 4 ? '2v2 (đã chọn)' : '1v1 (đã chọn)'), findsOneWidget);
      if (count == 1) expect(find.textContaining('Còn thiếu 1 người để chơi 1v1'), findsOneWidget);
      if (count == 2) expect(find.textContaining('người để chơi 1v1'), findsNothing);
      await tester.ensureVisible(find.text('Bắt đầu buổi chơi'));
      await tester.tap(find.text('Bắt đầu buổi chơi'));
      await tester.pumpAndSettle();
      if (count == 1) {
        expect(find.textContaining('Chưa đủ người để bắt đầu'), findsOneWidget);
        expect(notifier.startedMode, isNull);
      } else if (count == 2) {
        expect(notifier.startedMode, 1);
      } else {
        expect(notifier.startedMode, 2);
      }
    });
  }
  testWidgets('Renders SessionDetailScreen without errors on desktop and mobile', (tester) async {
    tester.view.physicalSize = const Size(1024, 496);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final futureDate = DateTime.now().add(const Duration(days: 3));
    final session = Session(
      id: 'session-1',
      groupId: 'club-1',
      clubName: 'CLB Cầu Lông Chiến Binh Quận 10',
      title: 'Buổi sinh hoạt Thứ 2 (19:00 - 22:00)',
      startTime: futureDate,
      endTime: futureDate.add(const Duration(hours: 3)),
      courtLocation: 'Sân Cầu Lông Kỳ Hòa, 238 Đường 3/2, Phường 12, Quận 10, TP.HCM',
      courtCount: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 12,
      deadlineBooking: futureDate.subtract(const Duration(hours: 2)),
      courtRentalCost: 300000,
      status: SessionStatus.open,
      confirmedCount: 1,
      waitingCount: 0,
      isBookedByCurrentUser: false,
      currentUserBookingStatus: null,
      currentUserQueueOrder: 0,
    );

    final detail = SessionDetail(
      session: session,
      confirmedPlayers: [
        SessionBooking(
          bookingId: 'b-1',
          sessionId: 'session-1',
          userId: 'user-me',
          fullName: 'Nguyễn Văn A',
          skillLevel: 'TB',
          status: BookingStatus.confirmed,
          queueOrder: 0,
          bookedAt: DateTime(2026, 10, 25, 10, 0),
        ),
      ],
      waitingQueue: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider('session-1').overrideWith(
            (ref) => FakeSessionDetailNotifier('session-1', detail),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: SessionDetailScreen(sessionId: 'session-1'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Buổi sinh hoạt Thứ 2 (19:00 - 22:00)'), findsWidgets);
    expect(find.text('Đăng Ký Tham Gia'), findsOneWidget);
    expect(tester.getRect(find.byType(AppBar)).bottom, 56.0);
    expect(tester.getRect(find.byType(NestedScrollView)).height, greaterThan(200.0));
    expect(tester.getRect(find.text('Đăng Ký Tham Gia')).top, greaterThan(400.0));
  });

  testWidgets('Renders SessionDetailScreen with cancel confirmation button when booked', (tester) async {
    tester.view.physicalSize = const Size(1024, 496);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final futureDate = DateTime.now().add(const Duration(days: 3));
    final session = Session(
      id: 'session-2',
      groupId: 'club-1',
      clubName: 'CLB Cầu Lông Chiến Binh Quận 10',
      title: 'Buổi sinh hoạt Thứ 4 (19:00 - 22:00)',
      startTime: futureDate,
      endTime: futureDate.add(const Duration(hours: 3)),
      courtLocation: 'Sân Cầu Lông Kỳ Hòa, 238 Đường 3/2, Phường 12, Quận 10, TP.HCM',
      courtCount: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 12,
      deadlineBooking: futureDate.subtract(const Duration(hours: 2)),
      courtRentalCost: 300000,
      status: SessionStatus.open,
      confirmedCount: 1,
      waitingCount: 0,
      isBookedByCurrentUser: true,
      currentUserBookingStatus: BookingStatus.confirmed,
      currentUserQueueOrder: 0,
    );

    final detail = SessionDetail(
      session: session,
      confirmedPlayers: [
        SessionBooking(
          bookingId: 'b-2',
          sessionId: 'session-2',
          userId: 'user-me',
          fullName: 'Nguyễn Văn A',
          skillLevel: 'TB',
          status: BookingStatus.confirmed,
          queueOrder: 0,
          bookedAt: DateTime(2026, 10, 25, 10, 0),
        ),
      ],
      waitingQueue: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider('session-2').overrideWith(
            (ref) => FakeSessionDetailNotifier('session-2', detail),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: SessionDetailScreen(sessionId: 'session-2'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Hủy Giữ Chỗ'), findsOneWidget);
  });

  testWidgets('Disables cancel action and shows ongoing banner when session is currently playing', (tester) async {
    tester.view.physicalSize = const Size(1024, 496);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final session = Session(
      id: 'session-playing',
      groupId: 'club-1',
      clubName: 'CLB Cầu Lông Chiến Binh Quận 10',
      title: 'Buổi sinh hoạt đang diễn ra',
      startTime: now.subtract(const Duration(minutes: 30)),
      endTime: now.add(const Duration(hours: 2)),
      courtLocation: 'Sân Cầu Lông Kỳ Hòa',
      courtCount: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 12,
      deadlineBooking: now.subtract(const Duration(hours: 1)),
      courtRentalCost: 300000,
      status: SessionStatus.playing,
      confirmedCount: 1,
      waitingCount: 0,
      isBookedByCurrentUser: true,
      currentUserBookingStatus: BookingStatus.confirmed,
      currentUserQueueOrder: 0,
    );

    final detail = SessionDetail(
      session: session,
      confirmedPlayers: [
        SessionBooking(
          bookingId: 'b-playing',
          sessionId: 'session-playing',
          userId: 'user-me',
          fullName: 'Nguyễn Văn A',
          skillLevel: 'TB',
          status: BookingStatus.confirmed,
          queueOrder: 0,
          bookedAt: now.subtract(const Duration(days: 1)),
        ),
      ],
      waitingQueue: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider('session-playing').overrideWith(
            (ref) => FakeSessionDetailNotifier('session-playing', detail),
          ),
          sessionRotationNotifierProvider('session-playing').overrideWith(
            (ref) => FakeRotationNotifier('session-playing'),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: SessionDetailScreen(sessionId: 'session-playing'),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Buổi chơi đang diễn ra • Không thể hủy slot'), findsOneWidget);
    expect(find.text('Báo Vắng'), findsNothing);
    expect(find.text('Hủy Giữ Chỗ'), findsNothing);
  });

  testWidgets('Disables cancel action and shows deadline passed banner when session registration is expired', (tester) async {
    tester.view.physicalSize = const Size(1024, 496);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final session = Session(
      id: 'session-expired',
      groupId: 'club-1',
      clubName: 'CLB Cầu Lông Chiến Binh Quận 10',
      title: 'Buổi sinh hoạt đã khóa sổ',
      startTime: now.add(const Duration(minutes: 30)),
      endTime: now.add(const Duration(hours: 3)),
      courtLocation: 'Sân Cầu Lông Kỳ Hòa',
      courtCount: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 12,
      deadlineBooking: now.subtract(const Duration(minutes: 10)),
      courtRentalCost: 300000,
      status: SessionStatus.locked,
      confirmedCount: 1,
      waitingCount: 0,
      isBookedByCurrentUser: true,
      currentUserBookingStatus: BookingStatus.confirmed,
      currentUserQueueOrder: 0,
    );

    final detail = SessionDetail(
      session: session,
      confirmedPlayers: [
        SessionBooking(
          bookingId: 'b-expired',
          sessionId: 'session-expired',
          userId: 'user-me',
          fullName: 'Nguyễn Văn A',
          skillLevel: 'TB',
          status: BookingStatus.confirmed,
          queueOrder: 0,
          bookedAt: now.subtract(const Duration(days: 1)),
        ),
      ],
      waitingQueue: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider('session-expired').overrideWith(
            (ref) => FakeSessionDetailNotifier('session-expired', detail),
          ),
          sessionRotationNotifierProvider('session-expired').overrideWith(
            (ref) => FakeRotationNotifier('session-expired'),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: SessionDetailScreen(sessionId: 'session-expired'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Đã hết hạn đổi vé • Vui lòng liên hệ Host'), findsOneWidget);
    expect(find.text('Báo Vắng'), findsNothing);
    expect(find.text('Hủy Giữ Chỗ'), findsNothing);
    expect(find.text('Xem Bảng Sân Đấu'), findsOneWidget);
  });

  testWidgets('Shortage warning card and reminder/settings dialogs work for host', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final start = DateTime.now().add(const Duration(hours: 4));
    final session = Session(
      id: 'session-shortage',
      groupId: 'club-shortage',
      clubName: 'CLB Cầu Lông Test',
      title: 'Buổi tập thiếu người',
      startTime: start,
      endTime: start.add(const Duration(hours: 2)),
      courtLocation: 'Sân Test',
      courtCount: 2,
      playersPerTeam: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 12,
      deadlineBooking: start.subtract(const Duration(hours: 1)),
      courtRentalCost: 0,
      status: SessionStatus.open,
      confirmedCount: 2,
      waitingCount: 0,
      minimumPlayers: 6,
      shortageCheckMinutes: 120,
      shortageReminderSent: false,
    );

    final notifier = FakeSessionDetailNotifier(
      session.id,
      SessionDetail(session: session, confirmedPlayers: const [], waitingQueue: const []),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-shortage',
              clubName: 'CLB Cầu Lông Test',
              role: ClubRole.host,
              permissions: [],
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: SessionDetailScreen(sessionId: session.id),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Cảnh báo thiếu người chơi'), findsOneWidget);
    expect(find.text('2/6'), findsOneWidget);

    await tester.ensureVisible(find.text('Chờ thêm'));
    await tester.tap(find.text('Chờ thêm'));
    await tester.pumpAndSettle();

    expect(find.text('Chọn thời gian hoãn nhắc nhở trước giờ thi đấu'), findsOneWidget);
    await tester.tap(find.text('Nhắc sau 30 phút'));
    await tester.pumpAndSettle();
    expect(notifier.reminderCalled, isTrue);
    expect(notifier.scheduledReminderMinutes, 30);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nhắc khi thiếu người'));
    await tester.pumpAndSettle();

    expect(find.text('Cấu hình ngưỡng người tối thiểu và thời gian nhắc tự động'), findsOneWidget);
    await tester.tap(find.text('1h'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();

    expect(notifier.updatedMinimumPlayers, 6);
    expect(notifier.updatedShortageCheckMinutes, 60);
  });

  testWidgets('Shows slot progress bar and keeps recruit and pass buttons when open past start time', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final session = Session(
      id: 'session-open-now',
      groupId: 'club-open-now',
      clubName: 'CLB Cầu Lông Legends',
      title: 'Buổi sinh hoạt 29/11 10h',
      startTime: now.subtract(const Duration(minutes: 30)),
      endTime: now.add(const Duration(hours: 2)),
      courtLocation: 'Sân Test',
      courtCount: 1,
      playersPerTeam: 2,
      targetPlayerPerCourt: 6,
      maxPlayers: 6,
      deadlineBooking: now.subtract(const Duration(minutes: 15)),
      courtRentalCost: 0,
      status: SessionStatus.open,
      confirmedCount: 0,
      waitingCount: 0,
    );

    final notifier = FakeSessionDetailNotifier(
      session.id,
      SessionDetail(session: session, confirmedPlayers: const [], waitingQueue: const []),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-open-now',
              clubName: 'CLB Cầu Lông Legends',
              role: ClubRole.host,
              permissions: [],
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: SessionDetailScreen(sessionId: session.id),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('0/6 slot'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Tuyển khách'), findsOneWidget);
    expect(find.text('Tất cả tác vụ'), findsOneWidget);
    expect(find.text('NỘI BỘ • KHÔNG TUYỂN VÃNG LAI'), findsNothing);
    expect(
      find.text('Chưa mở tuyển vãng lai. Bấm "Tuyển vãng lai" nếu cần thêm người chơi.'),
      findsNothing,
    );
  });

  testWidgets('Host can reject a waiting queue player with optional reason', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final session = Session(
      id: 'session-reject-wait',
      groupId: 'club-wait',
      clubName: 'CLB Hàng Đợi',
      title: 'Buổi thử từ chối hàng đợi',
      startTime: now.add(const Duration(hours: 3)),
      endTime: now.add(const Duration(hours: 5)),
      courtLocation: 'Sân 1',
      courtCount: 1,
      targetPlayerPerCourt: 6,
      maxPlayers: 6,
      deadlineBooking: now.add(const Duration(hours: 2)),
      courtRentalCost: 150000,
      status: SessionStatus.open,
      confirmedCount: 0,
      waitingCount: 2,
      isBookedByCurrentUser: false,
    );

    final waitingPlayers = [
      SessionBooking(
        bookingId: 'b-w1',
        sessionId: session.id,
        userId: 'u-w1',
        fullName: 'Khách Chờ Một',
        skillLevel: 'TB',
        status: BookingStatus.waiting,
        queueOrder: 1,
        bookedAt: now.subtract(const Duration(minutes: 20)),
        isNextEligible: true,
      ),
      SessionBooking(
        bookingId: 'b-w2',
        sessionId: session.id,
        userId: 'u-w2',
        fullName: 'Khách Chờ Hai',
        skillLevel: 'TB',
        status: BookingStatus.waiting,
        queueOrder: 2,
        bookedAt: now.subtract(const Duration(minutes: 10)),
        isNextEligible: false,
      ),
    ];

    final notifier = FakeSessionDetailNotifier(
      session.id,
      SessionDetail(
        session: session,
        confirmedPlayers: const [],
        waitingQueue: waitingPlayers,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-wait',
              clubName: 'CLB Hàng Đợi',
              role: ClubRole.host,
              permissions: [],
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: SessionDetailScreen(sessionId: session.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Hàng đợi (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Duyệt'), findsOneWidget);
    expect(find.text('Từ chối'), findsNWidgets(2));

    await tester.tap(find.text('Từ chối').last);
    await tester.pumpAndSettle();

    expect(find.text('Từ chối khỏi hàng đợi'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Trình độ chưa phù hợp');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Từ chối'));
    await tester.pumpAndSettle();

    expect(notifier.rejectedBookingId, 'b-w2');
    expect(notifier.rejectedReason, 'Trình độ chưa phù hợp');
    expect(find.text('Khách Chờ Hai'), findsNothing);
    expect(find.text('Khách Chờ Một'), findsOneWidget);
  });

  testWidgets('Host can open expand session dialog and update courts and maxPlayers', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final session = Session(
      id: 'session-expand',
      groupId: 'club-expand',
      clubName: 'CLB Mở Rộng',
      title: 'Buổi mở rộng',
      startTime: now.add(const Duration(days: 2)),
      endTime: now.add(const Duration(days: 2, hours: 2)),
      courtLocation: 'Sân 1',
      courtCount: 1,
      targetPlayerPerCourt: 6,
      maxPlayers: 6,
      deadlineBooking: now.add(const Duration(days: 1)),
      courtRentalCost: 100000,
      status: SessionStatus.open,
      confirmedCount: 6,
      waitingCount: 2,
    );

    final notifier = FakeSessionDetailNotifier(
      session.id,
      SessionDetail(
        session: session,
        confirmedPlayers: const [],
        waitingQueue: const [],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-expand',
              clubName: 'CLB Mở Rộng',
              role: ClubRole.host,
              permissions: ['OPERATIONS.SESSION.UPDATE'],
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: SessionDetailScreen(sessionId: session.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tất cả tác vụ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tất cả tác vụ'));
    await tester.pumpAndSettle();

    expect(find.text('Mở rộng buổi chơi'), findsOneWidget);
    await tester.tap(find.text('Mở rộng buổi chơi'));
    await tester.pumpAndSettle();

    expect(find.text('Số lượng sân'), findsOneWidget);
    expect(find.text('Số người tối đa (slot)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_circle_outline_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(
      find.text('Khi lưu, hệ thống sẽ tự động đôn người đủ điều kiện ở Hàng đợi lên Chính thức theo chỗ trống mới.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận'));
    await tester.pumpAndSettle();

    expect(notifier.updatedCourtCount, 2);
    expect(notifier.updatedMaxPlayers, 12);
  });

  for (final feeMode in ['DYNAMIC', 'FIXED']) {
    testWidgets('Free guest switch in recruitment modal follows fee mode: $feeMode', (tester) async {
      final now = DateTime.now().toUtc();
      final session = Session(
        id: 'session-recruit-$feeMode',
        groupId: 'club-recruit-$feeMode',
        clubName: 'CLB Test',
        title: 'Buổi tuyển khách',
        startTime: now.add(const Duration(days: 2)),
        endTime: now.add(const Duration(days: 2, hours: 2)),
        courtLocation: 'Sân 1',
        courtCount: 1,
        targetPlayerPerCourt: 6,
        maxPlayers: 6,
        deadlineBooking: now.add(const Duration(days: 1)),
        courtRentalCost: 180000,
        status: SessionStatus.open,
        confirmedCount: 2,
        waitingCount: 0,
      );

      final notifier = FakeSessionDetailNotifier(
        session.id,
        SessionDetail(
          session: session,
          confirmedPlayers: const [],
          waitingQueue: const [],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionDetailViewModelProvider(session.id).overrideWith((ref) => notifier),
            clubFeeRuleProvider(session.groupId).overrideWith(
              (ref) async => ClubFeeRule(
                id: 'rule-1',
                clubId: session.groupId,
                feeMode: feeMode,
                monthlyFee: 0,
                dailyMemberFee: 40000,
                guestFee: 60000,
                femaleDiscountMonthly: 0,
                femaleDiscountDaily: 10000,
                femaleDiscountGuest: 10000,
                roundRule: 1000,
              ),
            ),
            activeClubContextProvider.overrideWith(
              (ref) => ActiveClubContext(
                clubId: session.groupId,
                clubName: 'CLB Test',
                role: ClubRole.host,
                permissions: const ['OPERATIONS.RECRUIT.MANAGE'],
              ),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: SessionDetailScreen(sessionId: session.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Tuyển khách'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tuyển khách'));
      await tester.pumpAndSettle();

      if (feeMode == 'DYNAMIC') {
        final toggle = find.text('Tuyển khách miễn phí (CLB bao)');
        expect(toggle, findsOneWidget);
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(find.text('Khách giao lưu (Nam & Nữ): 0 đ/buổi (Miễn phí hoàn toàn).'), findsOneWidget);
        final submitBtn = find.text('Đăng Tin Tuyển Vãng Lai');
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(notifier.createdRecruitment?.sharedCost, 0);
      } else {
        expect(find.text('Tuyển khách miễn phí (CLB bao)'), findsNothing);
      }
    });
  }
}
