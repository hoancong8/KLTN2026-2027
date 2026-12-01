import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kltn2026_2027/data/dto/notification/notification_dto.dart';
import 'package:kltn2026_2027/data/mapper/notification_mapper.dart';
import 'package:kltn2026_2027/app/consts/app_config.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/entities/app_notification.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/session/session_attendance.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/ui/screen/club/club_vm/club_context_vm.dart';
import 'package:kltn2026_2027/ui/screen/notification/notification_vm/notification_vm.dart';
import 'package:kltn2026_2027/ui/screen/notification/widgets/ledger_notification_navigation.dart';

class _ClubContext extends ClubContextViewModel {
  _ClubContext(Ref ref)
      : super(
          ref: ref,
          getMyClubsUseCase: ref.read(getMyClubsUseCaseProvider),
          createClubUseCase: ref.read(createClubUseCaseProvider),
          joinClubUseCase: ref.read(joinClubUseCaseProvider),
          removeClubMemberUseCase: ref.read(removeClubMemberUseCaseProvider),
          switchClubContextUseCase: ref.read(switchClubContextUseCaseProvider),
        );

  @override
  Future<void> loadMyClubs() async {}

  @override
  Future<bool> switchClub(String clubId) async {
    ref.read(activeClubContextProvider.notifier).state = _club(clubId);
    return true;
  }
}

ActiveClubContext _club(String id) => ActiveClubContext(
      clubId: id,
      clubName: id,
      role: ClubRole.member,
      permissions: const [],
    );

void main() {
  test('ledger notification retains its transaction and club identifiers', () {
    final notification = NotificationMapper.toEntity(NotificationDto.fromJson({
      'id': 'notification-id',
      'title': 'Sổ quỹ được cập nhật',
      'content': 'Nhóm vừa ghi nhận một khoản thu hoặc chi.',
      'type': 'PAYMENT',
      'referenceType': 'GroupLedger',
      'referenceId': 'ledger-id',
      'groupId': 'club-id',
      'isRead': false,
      'createdAt': '2026-11-23T00:00:00Z',
    }));

    expect(notification.referenceId, 'ledger-id');
    expect(notification.groupId, 'club-id');
    expect(AppConfig.clubLedgerScreenPath(notification.groupId!), '/club/club-id/ledger?switchClub=1');
  });

  testWidgets('returning from another club ledger restores the previous club', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, state) => Consumer(
        builder: (context, ref, _) => Scaffold(
          body: TextButton(
            onPressed: () => openLedgerFromNotification(context, ref, 'club-b'),
            child: const Text('Open'),
          ),
        ),
      )),
      GoRoute(path: '/club/:clubId/ledger', builder: (context, state) => Consumer(
        builder: (context, ref, _) => Scaffold(
          body: TextButton(
            onPressed: () {
              ref.read(activeClubContextProvider.notifier).state = _club('club-b');
              context.pop();
            },
            child: const Text('Back'),
          ),
        ),
      )),
    ]);
    addTearDown(router.dispose);
    final container = ProviderContainer(overrides: [
      activeClubContextProvider.overrideWith((ref) => _club('club-a')),
      clubContextViewModelProvider.overrideWith((ref) => _ClubContext(ref)),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(container.read(activeClubContextProvider)?.clubId, 'club-a');
  });

  testWidgets('tapping GUEST_RECRUIT notification invalidates cached attendance and opens session detail', (tester) async {
    var attendanceBuildCount = 0;
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) {
            ref.watch(sessionAttendanceProvider('session-1'));
            final vm = ref.read(notificationViewModelProvider.notifier);
            final item = AppNotification(
              id: 'notif-1',
              title: 'Có người tham gia',
              content: 'Thành viên mới vừa đăng ký',
              type: 'GUEST_RECRUIT',
              referenceType: 'Session',
              referenceId: 'session-1',
              isRead: true,
              createdAt: DateTime.utc(2026, 12, 1),
            );
            return Scaffold(
              body: TextButton(
                onPressed: () => openNotificationTarget(context, ref, vm, item),
                child: const Text('OpenSession'),
              ),
            );
          },
        ),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (context, state) => Text('Detail:${state.pathParameters['id']}'),
      ),
    ]);
    addTearDown(router.dispose);
    final container = ProviderContainer(overrides: [
      activeClubContextProvider.overrideWith((ref) => _club('club-a')),
      notificationViewModelProvider.overrideWith((ref) => _StubNotificationVm(ref)),
      sessionAttendanceProvider('session-1').overrideWith((ref) async {
        attendanceBuildCount++;
        return SessionAttendanceSnapshot(
          sessionId: 'session-1',
          groupId: 'club-a',
          startTime: DateTime.utc(2026, 12, 1, 18),
          endTime: DateTime.utc(2026, 12, 1, 20),
          maxPlayers: 6,
          presentCount: attendanceBuildCount,
          notArrivedCount: 0,
          noShowCount: 0,
          waitlistCount: 0,
          readyCount: attendanceBuildCount,
          canEdit: true,
          canStartRotation: false,
          players: const [],
        );
      }),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(attendanceBuildCount, 1);

    await tester.tap(find.text('OpenSession'));
    await tester.pumpAndSettle();

    expect(find.text('Detail:session-1'), findsOneWidget);
    expect(attendanceBuildCount, 2);
  });
}

class _StubNotificationVm extends NotificationViewModel {
  _StubNotificationVm(Ref ref)
      : super(
          ref.read(getNotificationsUseCaseProvider),
          ref.read(markNotificationReadUseCaseProvider),
          ref.read(markAllNotificationsReadUseCaseProvider),
        );

  @override
  Future<void> loadNotifications() async {}

  @override
  Future<void> markAsRead(String id) async {}
}
