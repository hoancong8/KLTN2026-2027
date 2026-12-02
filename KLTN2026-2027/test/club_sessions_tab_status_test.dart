import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/session/session.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/domain/enums/session_enums.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_vm.dart';
import 'package:kltn2026_2027/ui/screen/home/tab/club/widgets/club_sessions_tab.dart';

class _FakeClubSessionsViewModel extends StateNotifier<ClubSessionsState>
    implements ClubSessionsViewModel {
  @override
  final String clubId;
  final List<Session> Function()? onReload;

  _FakeClubSessionsViewModel(
    this.clubId,
    List<Session> initialSessions, {
    this.onReload,
  }) : super(ClubSessionsState(isLoading: false, sessions: initialSessions));

  @override
  Future<void> loadSessions({bool silent = false}) async {
    if (onReload != null) {
      state = state.copyWith(isLoading: false, sessions: onReload!());
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Session _buildSession({
  required String id,
  required String title,
  required SessionStatus status,
  required DateTime startTime,
  required DateTime endTime,
  bool isBookedByCurrentUser = true,
  BookingStatus? currentUserBookingStatus = BookingStatus.confirmed,
}) {
  return Session(
    id: id,
    groupId: 'club-1',
    clubName: 'test',
    title: title,
    startTime: startTime,
    endTime: endTime,
    courtLocation: 'Sân Cầu Lông Kỳ Hòa',
    courtCount: 1,
    targetPlayerPerCourt: 6,
    maxPlayers: 6,
    deadlineBooking: startTime.subtract(const Duration(hours: 2)),
    courtRentalCost: 120000,
    status: status,
    confirmedCount: 3,
    waitingCount: 0,
    isBookedByCurrentUser: isBookedByCurrentUser,
    currentUserBookingStatus: currentUserBookingStatus,
  );
}

Widget _wrapWithApp({
  required _FakeClubSessionsViewModel vm,
}) {
  return ProviderScope(
    overrides: [
      clubSessionsViewModelProvider('club-1').overrideWith((ref) => vm),
      activeClubContextProvider.overrideWith(
        (ref) => const ActiveClubContext(
          clubId: 'club-1',
          clubName: 'test',
          role: ClubRole.host,
          permissions: [],
        ),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: const ClubSessionsTab(
        clubId: 'club-1',
        clubName: 'test',
        isHost: true,
      ),
    ),
  );
}

void main() {
  group('resolveClubSessionDisplayStatus', () {
    final now = DateTime(2026, 12, 1, 14, 0);

    test('prioritizes ended for completed and notHeld even if endTime is future', () {
      final completed = _buildSession(
        id: '1',
        title: 'Completed',
        status: SessionStatus.completed,
        startTime: now.add(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 3)),
      );
      final notHeld = _buildSession(
        id: '2',
        title: 'NotHeld',
        status: SessionStatus.notHeld,
        startTime: now.add(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 3)),
      );

      expect(
        resolveClubSessionDisplayStatus(completed, now: now),
        ClubSessionDisplayStatus.ended,
      );
      expect(
        resolveClubSessionDisplayStatus(notHeld, now: now),
        ClubSessionDisplayStatus.ended,
      );
    });

    test('returns calculated for CALCULATED session even when endTime is in the past', () {
      final pastCalculated = _buildSession(
        id: '3',
        title: 'Calculated Past',
        status: SessionStatus.calculated,
        startTime: now.subtract(const Duration(days: 5)),
        endTime: now.subtract(const Duration(days: 5)).add(const Duration(hours: 2)),
      );

      expect(
        resolveClubSessionDisplayStatus(pastCalculated, now: now),
        ClubSessionDisplayStatus.calculated,
      );
      expect(
        ClubSessionDisplayStatus.calculated.label,
        'Đã chốt phí - Chờ kết thúc',
      );
    });

    test('returns booked for active pre-settlement sessions', () {
      final openFuture = _buildSession(
        id: '4',
        title: 'Open',
        status: SessionStatus.open,
        startTime: now.add(const Duration(days: 1)),
        endTime: now.add(const Duration(days: 1, hours: 2)),
        isBookedByCurrentUser: false,
      );

      expect(
        resolveClubSessionDisplayStatus(openFuture, now: now),
        ClubSessionDisplayStatus.booked,
      );
      expect(ClubSessionDisplayStatus.booked.label, 'Đã giữ chỗ');
    });
  });

  group('ClubSessionsTab single canonical status rendering', () {
    testWidgets('newly created OPEN session renders only Đã giữ chỗ', (tester) async {
      final futureStart = DateTime.now().add(const Duration(days: 2));
      final vm = _FakeClubSessionsViewModel('club-1', [
        _buildSession(
          id: 's-open',
          title: 'Buổi mới tạo',
          status: SessionStatus.open,
          startTime: futureStart,
          endTime: futureStart.add(const Duration(hours: 2)),
          isBookedByCurrentUser: true,
        ),
      ]);

      await tester.pumpWidget(_wrapWithApp(vm: vm));
      await tester.pumpAndSettle();

      expect(find.text('Đã giữ chỗ'), findsOneWidget);
      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsNothing);
      expect(find.text('Đã kết thúc'), findsNothing);

      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Đã giữ chỗ'), findsOneWidget);
      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsNothing);
      expect(find.text('Đã kết thúc'), findsNothing);
      expect(find.textContaining('ĐÃ CHỐT PHÍ'), findsNothing);
      expect(find.text('ĐANG DIỄN RA'), findsNothing);
    });

    testWidgets('past CALCULATED session renders only Đã chốt phí - Chờ kết thúc', (tester) async {
      final pastStart = DateTime.now().subtract(const Duration(days: 5));
      final vm = _FakeClubSessionsViewModel('club-1', [
        _buildSession(
          id: 's-calc',
          title: 'Buổi đã chốt phí',
          status: SessionStatus.calculated,
          startTime: pastStart,
          endTime: pastStart.add(const Duration(hours: 2)),
          isBookedByCurrentUser: true,
        ),
      ]);

      await tester.pumpWidget(_wrapWithApp(vm: vm));
      await tester.pumpAndSettle();

      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsOneWidget);
      expect(find.text('Đã kết thúc'), findsNothing);
      expect(find.text('Đã giữ chỗ'), findsNothing);
      expect(find.textContaining('Hàng đợi'), findsNothing);

      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsOneWidget);
      expect(find.text('Đã kết thúc'), findsNothing);
      expect(find.text('Đã giữ chỗ'), findsNothing);
      expect(find.textContaining('Hàng đợi'), findsNothing);
    });

    testWidgets('Chọn ngày vẫn hiện buổi đã chốt phí sau khi lọc Đã xong', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day, 18);
      final vm = _FakeClubSessionsViewModel('club-1', [
        _buildSession(
          id: 's-calc',
          title: 'Buổi 18h đã chốt phí',
          status: SessionStatus.calculated,
          startTime: start,
          endTime: start.add(const Duration(hours: 3)),
        ),
      ]);
      await tester.pumpWidget(_wrapWithApp(vm: vm));
      await tester.pumpAndSettle();

      final endedFilter = find.text('Đã xong (0)');
      await tester.tap(endedFilter.hitTestable());
      await tester.pumpAndSettle();

      final day = find.text('${start.day}');
      await tester.tap(day.hitTestable());
      await tester.pumpAndSettle();

      final dateSummary = find.textContaining('Lịch ngày ');
      expect(tester.widget<Text>(dateSummary).data, endsWith('(1 buổi)'));
    });

    testWidgets('COMPLETED session shows only Đã kết thúc across all and history tabs and persists after reload', (tester) async {
      final pastStart = DateTime.now().subtract(const Duration(days: 4));
      var currentList = [
        _buildSession(
          id: 's-calc',
          title: 'Buổi chuyển kết thúc',
          status: SessionStatus.calculated,
          startTime: pastStart,
          endTime: pastStart.add(const Duration(hours: 2)),
          isBookedByCurrentUser: true,
        ),
      ];
      final vm = _FakeClubSessionsViewModel(
        'club-1',
        currentList,
        onReload: () => currentList,
      );

      await tester.pumpWidget(_wrapWithApp(vm: vm));
      await tester.pumpAndSettle();

      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsOneWidget);

      currentList = [
        _buildSession(
          id: 's-calc',
          title: 'Buổi chuyển kết thúc',
          status: SessionStatus.completed,
          startTime: pastStart,
          endTime: pastStart.add(const Duration(hours: 2)),
          isBookedByCurrentUser: true,
        ),
      ];
      await vm.loadSessions();
      await tester.pumpAndSettle();

      expect(find.text('Đã kết thúc'), findsOneWidget);
      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsNothing);
      expect(find.text('Đã giữ chỗ'), findsNothing);

      await tester.ensureVisible(find.text('Đã xong (1)'));
      await tester.tap(find.text('Đã xong (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Đã kết thúc'), findsOneWidget);
      expect(find.text('Đã chốt phí - Chờ kết thúc'), findsNothing);
      expect(find.text('Đã giữ chỗ'), findsNothing);
    });
  });
}
