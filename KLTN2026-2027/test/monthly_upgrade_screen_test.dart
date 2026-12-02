import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/club/club_detail.dart';
import 'package:kltn2026_2027/domain/entities/club/my_club.dart';
import 'package:kltn2026_2027/domain/enums/club_member_status.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/domain/repositories/monthly_upgrade_repository.dart';
import 'package:kltn2026_2027/ui/screen/club/club_management_vm/club_members_state.dart';
import 'package:kltn2026_2027/ui/screen/club/club_management_vm/club_members_vm.dart';
import 'package:kltn2026_2027/ui/screen/club/club_vm/club_context_state.dart';
import 'package:kltn2026_2027/ui/screen/club/club_vm/club_context_vm.dart';
import 'package:kltn2026_2027/ui/screen/club/monthly_upgrade_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_vm.dart';
import 'package:kltn2026_2027/ui/screen/club_detail/club_detail_screen.dart';
import 'package:kltn2026_2027/ui/screen/club_detail/club_detail_vm/club_detail_state.dart';
import 'package:kltn2026_2027/ui/screen/club_detail/club_detail_vm/club_detail_vm.dart';
import 'package:kltn2026_2027/ui/screen/home/tab/club/widgets/club_detail_view.dart';

class _MonthlyUpgradeRepository implements MonthlyUpgradeRepository {
  _MonthlyUpgradeRepository({
    this.minimumSessions = 3,
    this.reputation = 85,
    this.monthly = false,
    this.canManagePlan = false,
  });

  final int minimumSessions;
  final int? reputation;
  final bool monthly;
  final bool canManagePlan;
  bool eligible = false;
  bool submitted = false;
  bool? submittedDowngrade;
  bool? reviewedDowngrade;
  bool withdrawn = false;

  @override
  Future<MonthlyUpgradeConditions> conditions(
    String clubId, {
    String? userId,
    String? requestId,
  }) async => MonthlyUpgradeConditions(
    userId: 'member',
    name: 'Thành viên',
    thresholds: MonthlyThresholds(80, minimumSessions),
    reputation: reputation,
    attendance: eligible ? minimumSessions : minimumSessions - 1,
    reputationMet: reputation != null,
    attendanceMet: eligible,
    blockers: eligible ? [] : ['AttendanceBelowMinimum'],
    canUpgrade: eligible,
    requestId: submitted || withdrawn ? 'request' : null,
    status: reviewedDowngrade == true
        ? 'Approved'
        : (submitted ? 'Pending' : (withdrawn ? 'Withdrawn' : null)),
    isMonthlyMember: monthly && reviewedDowngrade != true,
    isDowngradeRequest: reviewedDowngrade ?? submittedDowngrade ?? false,
    canDowngrade: monthly && reviewedDowngrade != true,
    monthlyFee: 300000,
    currentMonthAmountDue: monthly ? 0 : null,
    monthlyBenefitsActive: monthly,
    canManagePlan: canManagePlan,
    canWithdrawUpgrade: submitted,
  );

  @override
  Future<void> submit(String clubId, {bool downgrade = false}) async {
    submitted = true;
    submittedDowngrade = downgrade;
    withdrawn = false;
  }

  @override
  Future<void> withdraw(String clubId, String requestId) async {
    expect(requestId, 'request');
    submitted = false;
    withdrawn = true;
  }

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
    bool downgrade = false,
  }) async => reviewedDowngrade = downgrade;

  @override
  Future<void> saveThresholds(
    String clubId,
    MonthlyThresholds thresholds,
  ) async {}
}

class _ClubContext extends StateNotifier<ClubContextState>
    implements ClubContextViewModel {
  _ClubContext(ActiveClubContext activeContext)
    : super(ClubContextState(activeContext: activeContext));

  @override
  Future<void> loadMyClubs() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ClubDetail extends StateNotifier<ClubDetailState>
    implements ClubDetailViewModel {
  _ClubDetail(ClubDetail club)
    : super(ClubDetailState(club: club, isLoading: false));

  @override
  Future<void> loadDetail() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ClubMembers extends StateNotifier<ClubMembersState>
    implements ClubMembersViewModel {
  _ClubMembers() : super(const ClubMembersState());

  @override
  Future<void> loadForClub(String targetClubId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ClubSessions extends StateNotifier<ClubSessionsState>
    implements ClubSessionsViewModel {
  _ClubSessions() : super(const ClubSessionsState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
  testWidgets('Hội viên tháng xem phí, quyền lợi và gửi yêu cầu hạ gói', (
    tester,
  ) async {
    final repository = _MonthlyUpgradeRepository(monthly: true);
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(find.text('Điều kiện nâng lên gói tháng'), findsOneWidget);
    expect(find.text('85 / 80'), findsOneWidget);
    expect(find.textContaining('300.000'), findsOneWidget);
    expect(find.text('Còn phải đóng kỳ này'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Quyền lợi hội viên tháng'), 150);
    expect(find.text('Quyền lợi hội viên tháng'), findsOneWidget);
    expect(find.textContaining('Đang có hiệu lực'), findsOneWidget);
    final submit = find.widgetWithText(FilledButton, 'Gửi yêu cầu hạ gói');
    await tester.scrollUntilVisible(submit, 180);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.submittedDowngrade, isTrue);
    expect(find.text('Chờ duyệt'), findsOneWidget);
    expect(find.text('Gửi yêu cầu hạ gói'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Thu hồi yêu cầu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Thu hồi yêu cầu'));
    await tester.pumpAndSettle();
    expect(repository.withdrawn, isTrue);
    expect(find.text('Chờ duyệt'), findsNothing);
  });

  testWidgets('Host tự hạ gói ngay trong tab sau khi xác nhận', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _MonthlyUpgradeRepository(
      monthly: true,
      canManagePlan: true,
    );
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(find.text('Điều kiện nâng lên gói tháng'), findsOneWidget);
    expect(find.text('Gửi yêu cầu hạ gói'), findsNothing);
    final downgrade = find.widgetWithText(
      FilledButton,
      'Hạ xuống gói theo buổi',
    );
    await tester.tap(downgrade);
    await tester.pumpAndSettle();
    expect(repository.reviewedDowngrade, isNull);
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: downgrade),
    );
    await tester.pumpAndSettle();
    expect(repository.reviewedDowngrade, isTrue);
    expect(repository.submittedDowngrade, isNull);
    expect(find.text('Đã hạ gói'), findsOneWidget);
  });

  testWidgets('Người quản lý xác nhận hạ gói từ màn Chuyển gói sinh hoạt', (
    tester,
  ) async {
    final repository = _MonthlyUpgradeRepository(monthly: true, canManagePlan: true);
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.direct));
    await tester.pumpAndSettle();
    expect(find.textContaining('300.000'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Quyền lợi hội viên tháng'), 150);
    expect(find.text('Quyền lợi hội viên tháng'), findsOneWidget);
    final downgrade = find.widgetWithText(
      FilledButton,
      'Hạ xuống gói theo buổi',
    );
    await tester.tap(downgrade);
    await tester.pumpAndSettle();
    expect(repository.reviewedDowngrade, isNull);
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: downgrade,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(repository.reviewedDowngrade, isTrue);
  });

  testWidgets('Thành viên thường mở được Hội viên tháng từ CLB của mình', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    const homeNavigation = ValueKey('home-navigation');

    const club = MyClub(
      clubId: 'club',
      clubName: 'CLB A',
      clubCode: '',
      role: ClubRole.member,
      status: ClubMemberStatus.active,
    );
    const activeContext = ActiveClubContext(
      clubId: 'club',
      clubName: 'CLB A',
      role: ClubRole.member,
      permissions: [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeClubContextProvider.overrideWith((_) => activeContext),
          clubContextViewModelProvider.overrideWith(
            (_) => _ClubContext(activeContext),
          ),
          clubMembersViewModelProvider.overrideWith((_) => _ClubMembers()),
          clubSessionsViewModelProvider(
            'club',
          ).overrideWith((_) => _ClubSessions()),
          monthlyUpgradeRepositoryProvider.overrideWithValue(
            _MonthlyUpgradeRepository(minimumSessions: 1, reputation: null),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            extendBody: true,
            bottomNavigationBar: SafeArea(
              top: false,
              child: SizedBox(key: homeNavigation, height: 76),
            ),
            body: Scaffold(
              body: ClubDetailView(club: club, isActiveContext: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tabs = tester.widget<TabBar>(find.byType(TabBar)).tabs;
    final ledgerTab = tester.widget<Tab>(find.widgetWithText(Tab, 'Sổ Quỹ'));
    final monthlyTab = find.widgetWithText(Tab, 'Hội viên tháng');
    expect(tabs[tabs.indexOf(ledgerTab) + 1], tester.widget<Tab>(monthlyTab));
    await tester.ensureVisible(monthlyTab);
    await tester.tap(monthlyTab);
    await tester.pumpAndSettle();

    expect(find.byType(MonthlyUpgradeScreen), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);
    expect(find.text('Chưa đạt'), findsWidgets);
    expect(find.textContaining('Chưa đủ dữ liệu uy tín'), findsOneWidget);
    final submit = find.widgetWithText(FilledButton, 'Gửi yêu cầu');
    final list = find.descendant(
      of: find.byType(MonthlyUpgradeScreen),
      matching: find.byType(ListView),
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(submit).dy,
      lessThan(tester.getTopLeft(find.byKey(homeNavigation)).dy),
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(find.byType(ClubDetailView), findsOneWidget);

    final sessionsTab = find.widgetWithText(Tab, 'Lịch Sinh Hoạt');
    await tester.ensureVisible(sessionsTab);
    await tester.tap(sessionsTab);
    await tester.pumpAndSettle();
    expect(submit, findsNothing);
  });

  testWidgets('Chi tiết CLB mở trực tiếp đặt Hội viên tháng sau Sổ quỹ', (
    tester,
  ) async {
    const club = ClubDetail(
      id: 'club',
      groupName: 'CLB A',
      code: 'A',
      qualityScore: 0,
      isRecruiting: true,
      memberCount: 2,
      host: ClubHostEntity(userId: 'host', fullName: 'Host'),
      schedules: [],
      currentUserStatus: ClubUserStatusEntity(
        isMember: true,
        hasPendingJoinRequest: false,
      ),
    );
    const activeContext = ActiveClubContext(
      clubId: 'club',
      clubName: 'CLB A',
      role: ClubRole.member,
      permissions: [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeClubContextProvider.overrideWith((_) => activeContext),
          clubContextViewModelProvider.overrideWith(
            (_) => _ClubContext(activeContext),
          ),
          clubDetailViewModelProvider(
            'club',
          ).overrideWith((_) => _ClubDetail(club)),
          clubSessionsViewModelProvider(
            'club',
          ).overrideWith((_) => _ClubSessions()),
          monthlyUpgradeRepositoryProvider.overrideWithValue(
            _MonthlyUpgradeRepository(),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ClubDetailScreen(clubId: 'club'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tabs = tester.widget<TabBar>(find.byType(TabBar)).tabs;
    final ledgerTab = tester.widget<Tab>(find.widgetWithText(Tab, 'Sổ quỹ mở'));
    final monthlyTab = find.widgetWithText(Tab, 'Hội viên tháng');
    expect(tabs.indexOf(ledgerTab), 2);
    expect(tabs[3], tester.widget<Tab>(monthlyTab));
    await tester.ensureVisible(monthlyTab);
    await tester.tap(monthlyTab);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('Thành viên thấy tiến độ và chỉ gửi được khi đủ điều kiện', (
    tester,
  ) async {
    final repository = _MonthlyUpgradeRepository();
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    final submit = find.widgetWithText(FilledButton, 'Gửi yêu cầu');
    await tester.scrollUntilVisible(submit, 180);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
    repository.eligible = true;
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsNothing);
    await tester.scrollUntilVisible(submit, 180);
    expect(
      find.ancestor(of: submit, matching: find.byType(ListView)),
      findsOneWidget,
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.submitted, isTrue);
    expect(find.text('Chờ duyệt'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Thu hồi yêu cầu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Thu hồi yêu cầu'));
    await tester.pumpAndSettle();
    expect(repository.withdrawn, isTrue);
    expect(find.text('Chờ duyệt'), findsNothing);
    await tester.scrollUntilVisible(submit, 180);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.submitted, isTrue);
    expect(find.text('Chờ duyệt'), findsOneWidget);
  });

  testWidgets('Host nâng trực tiếp từ tab Hội viên tháng', (tester) async {
    final repository = _MonthlyUpgradeRepository(canManagePlan: true)
      ..eligible = true;
    await tester.pumpWidget(_screen(repository, MonthlyUpgradeView.member));
    await tester.pumpAndSettle();
    expect(find.text('Gửi yêu cầu'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Nâng trực tiếp'));
    await tester.pumpAndSettle();
    expect(repository.reviewedDowngrade, isFalse);
    expect(repository.submitted, isFalse);
  });

  testWidgets(
    'Màn nâng trực tiếp hiển thị cả hai điều kiện và khóa nút khi chưa đạt',
    (tester) async {
      await tester.pumpWidget(
        _screen(_MonthlyUpgradeRepository(canManagePlan: true), MonthlyUpgradeView.direct),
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
