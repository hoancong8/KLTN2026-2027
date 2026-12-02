import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import 'package:kltn2026_2027/domain/entities/club/club_detail.dart';
import 'package:kltn2026_2027/domain/entities/club/club_fee_rule.dart';
import 'package:kltn2026_2027/domain/entities/club/club_schedule_defaults.dart';
import 'package:kltn2026_2027/domain/usecases/session/session_usecases.dart';
import 'package:kltn2026_2027/ui/screen/club/create_session_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_vm.dart';
import 'package:kltn2026_2027/ui/screen/club/widgets/create_session_dialog.dart';
import 'package:kltn2026_2027/ui/screen/club_detail/club_detail_vm/club_detail_state.dart';
import 'package:kltn2026_2027/ui/screen/club_detail/club_detail_vm/club_detail_vm.dart';

class _FakeClubDetailViewModel extends StateNotifier<ClubDetailState>
    implements ClubDetailViewModel {
  @override
  final String clubId;

  _FakeClubDetailViewModel(this.clubId, super.initialState);

  void emitClub(ClubDetail club) {
    state = state.copyWith(isLoading: false, club: club);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClubSessionsViewModel extends StateNotifier<ClubSessionsState>
    implements ClubSessionsViewModel {
  @override
  final String clubId;
  CreateSessionParams? capturedParams;

  _FakeClubSessionsViewModel(this.clubId)
      : super(const ClubSessionsState(isLoading: false, sessions: []));

  @override
  Future<String?> createSession(CreateSessionParams params) async {
    capturedParams = params;
    return 'new-session-1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClubScheduleDefaultsNotifier
    extends StateNotifier<ClubScheduleDefaults>
    implements ClubScheduleDefaultsNotifier {
  @override
  final String clubId;

  _FakeClubScheduleDefaultsNotifier(this.clubId, super.initialState);

  @override
  Future<ClubScheduleDefaults> loadDefaults() async => state;

  @override
  Future<void> save({
    required int courtCount,
    required double courtRentalCost,
  }) async {
    state = ClubScheduleDefaults(
      courtCount: courtCount,
      courtRentalCost: courtRentalCost,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ClubDetail _sampleClub() {
  return const ClubDetail(
    id: 'club-1',
    groupName: 'CLB Cầu Giấy',
    code: 'CG01',
    fixedVenueName: 'Sân Cầu Lông Nghĩa Tân',
    fixedAddress: '12 Tô Hiệu, Cầu Giấy, Hà Nội',
    lat: 21.0456,
    lng: 105.7923,
    qualityScore: 5.0,
    isRecruiting: true,
    memberCount: 20,
    host: ClubHostEntity(userId: 'host-1', fullName: 'Nguyễn Văn A'),
    schedules: [],
    currentUserStatus: ClubUserStatusEntity(
      isMember: true,
      roleName: 'Host',
      hasPendingJoinRequest: false,
    ),
    courtCount: 4,
    courtRentalCost: 480000,
  );
}

Widget _wrapApp({
  required _FakeClubDetailViewModel detailVm,
  required _FakeClubSessionsViewModel sessionsVm,
  required Widget home,
}) {
  return ProviderScope(
    overrides: [
      clubDetailViewModelProvider('club-1').overrideWith((ref) => detailVm),
      clubSessionsViewModelProvider('club-1').overrideWith((ref) => sessionsVm),
      clubScheduleDefaultsProvider('club-1').overrideWith(
        (ref) => _FakeClubScheduleDefaultsNotifier(
          'club-1',
          const ClubScheduleDefaults(courtCount: 2, courtRentalCost: 300000),
        ),
      ),
      clubFeeRuleProvider('club-1').overrideWith(
        (ref) async => const ClubFeeRule(
          id: 'rule-1',
          clubId: 'club-1',
          feeMode: 'DYNAMIC',
          monthlyFee: 0,
          dailyMemberFee: 0,
          guestFee: 0,
          femaleDiscountMonthly: 0,
          femaleDiscountDaily: 0,
          femaleDiscountGuest: 0,
          roundRule: 1000,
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
      home: home,
    ),
  );
}

void main() {
  testWidgets(
    'CreateSessionScreen auto-fills club fixed location, courtCount and cost after async load and submits them',
    (tester) async {
      final detailVm = _FakeClubDetailViewModel(
        'club-1',
        const ClubDetailState(isLoading: true, club: null),
      );
      final sessionsVm = _FakeClubSessionsViewModel('club-1');

      await tester.pumpWidget(
        _wrapApp(
          detailVm: detailVm,
          sessionsVm: sessionsVm,
          home: const CreateSessionScreen(
            clubId: 'club-1',
            clubName: 'CLB Cầu Giấy',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Chưa đặt tên sân'), findsOneWidget);

      detailVm.emitClub(_sampleClub());
      await tester.pumpAndSettle();

      expect(find.text('Sân Cầu Lông Nghĩa Tân'), findsNWidgets(2));
      expect(find.text('12 Tô Hiệu, Cầu Giấy, Hà Nội'), findsNWidgets(2));
      expect(find.textContaining('21.0456, 105.7923'), findsOneWidget);
      expect(find.text('4 sân'), findsOneWidget);
      expect(find.text('480.000'), findsOneWidget);

      await tester.tap(find.text('Tạo buổi chơi ngay'));
      await tester.pumpAndSettle();

      final submitted = sessionsVm.capturedParams;
      expect(submitted, isNotNull);
      expect(submitted!.courtLocation, 'Sân Cầu Lông Nghĩa Tân');
      expect(submitted.address, '12 Tô Hiệu, Cầu Giấy, Hà Nội');
      expect(submitted.lat, 21.0456);
      expect(submitted.lng, 105.7923);
      expect(submitted.courtCount, 4);
      expect(submitted.courtRentalCost, 480000.0);
    },
  );

  testWidgets(
    'CreateSessionScreen preserves user-edited venue and address when club detail loads later',
    (tester) async {
      final detailVm = _FakeClubDetailViewModel(
        'club-1',
        const ClubDetailState(isLoading: true, club: null),
      );
      final sessionsVm = _FakeClubSessionsViewModel('club-1');

      await tester.pumpWidget(
        _wrapApp(
          detailVm: detailVm,
          sessionsVm: sessionsVm,
          home: const CreateSessionScreen(
            clubId: 'club-1',
            clubName: 'CLB Cầu Giấy',
          ),
        ),
      );
      await tester.pump();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(1), 'Sân Tự Nhập');
      await tester.enterText(fields.at(2), '99 Xuân Thủy, Cầu Giấy');
      await tester.pump();

      detailVm.emitClub(_sampleClub());
      await tester.pumpAndSettle();

      expect(find.text('Sân Tự Nhập'), findsNWidgets(2));
      expect(find.text('99 Xuân Thủy, Cầu Giấy'), findsNWidgets(2));
      expect(find.text('Sân Cầu Lông Nghĩa Tân'), findsNothing);
      expect(find.text('12 Tô Hiệu, Cầu Giấy, Hà Nội'), findsNothing);
    },
  );

  testWidgets(
    'CreateSessionDialog auto-fills club fixed location after async load and submits address and coordinates',
    (tester) async {
      final detailVm = _FakeClubDetailViewModel(
        'club-1',
        const ClubDetailState(isLoading: true, club: null),
      );
      final sessionsVm = _FakeClubSessionsViewModel('club-1');

      await tester.pumpWidget(
        _wrapApp(
          detailVm: detailVm,
          sessionsVm: sessionsVm,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  CreateSessionDialog.show(
                    context,
                    clubId: 'club-1',
                    clubName: 'CLB Cầu Giấy',
                  );
                },
                child: const Text('Mở dialog'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Mở dialog'));
      await tester.pumpAndSettle();

      detailVm.emitClub(_sampleClub());
      await tester.pumpAndSettle();

      expect(find.text('Sân Cầu Lông Nghĩa Tân'), findsOneWidget);
      expect(find.text('4 sân'), findsOneWidget);
      expect(find.text('480.000'), findsOneWidget);

      await tester.ensureVisible(find.text('Tạo buổi chơi'));
      await tester.tap(find.text('Tạo buổi chơi'));
      await tester.pumpAndSettle();

      final submitted = sessionsVm.capturedParams;
      expect(submitted, isNotNull);
      expect(submitted!.courtLocation, 'Sân Cầu Lông Nghĩa Tân');
      expect(submitted.address, '12 Tô Hiệu, Cầu Giấy, Hà Nội');
      expect(submitted.lat, 21.0456);
      expect(submitted.lng, 105.7923);
      expect(submitted.courtCount, 4);
      expect(submitted.courtRentalCost, 480000.0);
    },
  );
}
