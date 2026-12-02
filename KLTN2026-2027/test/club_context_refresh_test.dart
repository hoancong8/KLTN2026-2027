import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/club/my_club.dart';
import 'package:kltn2026_2027/domain/enums/club_member_status.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/domain/repositories/club_repository.dart';
import 'package:kltn2026_2027/ui/screen/club/club_vm/club_context_vm.dart';
import 'package:kltn2026_2027/ui/screen/home/tab/club/widgets/club_empty_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClubRepository implements ClubRepository {
  List<MyClub> clubs = const [];
  int getMyClubsCalls = 0;

  @override
  Future<List<MyClub>> getMyClubs() async {
    getMyClubsCalls++;
    return clubs;
  }

  @override
  Future<ActiveClubContext> switchClubContext(String clubId) async {
    final club = clubs.firstWhere((c) => c.clubId == clubId);
    return ActiveClubContext(
      clubId: club.clubId,
      clubName: club.clubName,
      role: club.role,
      roleName: club.roleName,
      permissions: club.permissions,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MyClub _sampleClub(String id, String name) => MyClub(
      clubId: id,
      clubName: name,
      clubCode: 'CODE-$id',
      role: ClubRole.member,
      roleName: 'Thành viên',
      status: ClubMemberStatus.active,
    );

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('refreshMyClubs activates newly approved club from empty state and preserves active club when second club added', () async {
    final repo = _FakeClubRepository();
    final container = ProviderContainer(
      overrides: [clubRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    final vm = container.read(clubContextViewModelProvider.notifier);
    await vm.loadMyClubs();
    expect(container.read(clubContextViewModelProvider).myClubs, isEmpty);
    expect(container.read(activeClubContextProvider), isNull);

    repo.clubs = [_sampleClub('club-x', 'CLB X')];
    await vm.refreshMyClubs();

    final stateAfterFirst = container.read(clubContextViewModelProvider);
    expect(stateAfterFirst.myClubs.map((c) => c.clubId), ['club-x']);
    expect(stateAfterFirst.activeContext?.clubId, 'club-x');
    expect(container.read(activeClubContextProvider)?.clubId, 'club-x');

    repo.clubs = [_sampleClub('club-x', 'CLB X'), _sampleClub('club-y', 'CLB Y')];
    await vm.refreshMyClubs();

    final stateAfterSecond = container.read(clubContextViewModelProvider);
    expect(stateAfterSecond.myClubs.map((c) => c.clubId), ['club-x', 'club-y']);
    expect(stateAfterSecond.activeContext?.clubId, 'club-x');
  });

  testWidgets('ClubEmptyState refresh action reloads newly approved club', (tester) async {
    final repo = _FakeClubRepository();
    final container = ProviderContainer(
      overrides: [clubRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    await container.read(clubContextViewModelProvider.notifier).loadMyClubs();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: ClubEmptyState()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    repo.clubs = [_sampleClub('club-x', 'CLB X')];
    final refreshBtn = find.text('Kiểm tra lại danh sách CLB');
    await tester.ensureVisible(refreshBtn);
    await tester.tap(refreshBtn);
    await tester.pumpAndSettle();

    expect(container.read(clubContextViewModelProvider).myClubs.map((c) => c.clubId), ['club-x']);
    expect(container.read(activeClubContextProvider)?.clubId, 'club-x');
  });
}
