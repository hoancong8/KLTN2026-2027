// test/session_operations_screens_test.dart

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/domain/entities/club/active_club_context.dart';
import 'package:kltn2026_2027/domain/entities/club/club_fee_rule.dart';
import 'package:kltn2026_2027/domain/entities/payment/personal_fee.dart';
import 'package:kltn2026_2027/domain/enums/club_role.dart';
import 'package:kltn2026_2027/domain/enums/session_enums.dart';
import 'package:kltn2026_2027/domain/entities/session/session.dart';
import 'package:kltn2026_2027/domain/entities/session/session_attendance.dart';
import 'package:kltn2026_2027/domain/entities/session/session_detail.dart';
import 'package:kltn2026_2027/domain/entities/session/session_rotation.dart';
import 'package:kltn2026_2027/domain/entities/session/session_settlement.dart';
import 'package:kltn2026_2027/data/repositories/session_operations_repository_impl.dart';
import 'package:kltn2026_2027/domain/repositories/session_operations_repository.dart';
import 'package:kltn2026_2027/ui/screen/club/session_operations/session_attendance_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/club_sessions_vm.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/session_detail_state.dart';
import 'package:kltn2026_2027/ui/screen/club/session_vm/session_detail_vm.dart';
import 'package:kltn2026_2027/ui/screen/reputation/reputation_screens.dart';
import 'package:kltn2026_2027/app/provider/reputation_provider.dart';
import 'package:kltn2026_2027/domain/entities/reputation/reputation.dart';
import 'package:kltn2026_2027/domain/entities/auth_token.dart';
import 'package:kltn2026_2027/ui/screen/club/session_operations/session_rotation_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_operations/session_settlement_screen.dart';
import 'package:kltn2026_2027/ui/screen/club/session_operations/manual_bank_receipt_dialog.dart';

class FakeSessionOperationsRepository implements SessionOperationsRepository {
  @override
  Future<SessionSettlement> prepareMemberBankTransfer({required String sessionId, required String userId}) => getSettlement(sessionId);
  @override
  Future<SessionAttendanceSnapshot> getAttendance(String sessionId) async {
    return SessionAttendanceSnapshot(
      sessionId: sessionId,
      groupId: 'club-1',
      startTime: DateTime(2026, 10, 24, 18, 0),
      endTime: DateTime(2026, 10, 24, 20, 0),
      maxPlayers: 12,
      presentCount: 6,
      notArrivedCount: 2,
      noShowCount: 0,
      waitlistCount: 0,
      readyCount: 6,
      canEdit: true,
      canStartRotation: true,
      players: [
        AttendancePlayer(
          userId: 'u1',
          bookingId: 'b1',
          fullName: 'Nguyễn Văn An',
          status: 'CHECKED_IN',
          bookedAt: DateTime(2026, 10, 23),
          skillLevel: 4,
          isReady: true,
        ),
      ],
    );
  }

  @override
  Future<SessionAttendanceSnapshot> updateAttendanceStatus({
    required String sessionId,
    required String userId,
    required String status,
  }) async => getAttendance(sessionId);

  @override
  Future<SessionAttendanceSnapshot> addWalkIn({
    required String sessionId,
    required String fullName,
    String? phoneNumber,
  }) async => getAttendance(sessionId);

  @override
  Future<SessionAttendanceSnapshot> completeAttendance(String sessionId) async => getAttendance(sessionId);

  @override
  Future<SessionRotationSnapshot> getRotation(String sessionId) async {
    return SessionRotationSnapshot(
      sessionId: sessionId,
      sessionStatus: 'PLAYING',
      rotationVersion: 1,
      serverTime: DateTime(2026, 10, 24, 18, 30),
      canInitialize: false,
      canGenerateProposals: true,
      readyCandidateCount: 2,
      coolingDownCount: 0,
      courts: [
        const CourtMatch(
          matchId: 'm1',
          courtNumber: 1,
          state: 'Playing',
          teamA: [RotationPlayer(userId: 'u1', fullName: 'An', skillLevel: 4)],
          teamB: [RotationPlayer(userId: 'u2', fullName: 'Bình', skillLevel: 3)],
        ),
      ],
    );
  }

  @override
  Future<SessionRotationSnapshot> initializeRotation(String sessionId) async => getRotation(sessionId);
  @override
  Future<SessionRotationSnapshot> generateProposals(String sessionId) async => getRotation(sessionId);
  @override
  Future<SessionRotationSnapshot> startMatch({required String sessionId, required String matchId}) async => getRotation(sessionId);
  @override
  Future<SessionRotationSnapshot> finishMatch({required String sessionId, required String matchId}) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> pausePlayer({
    required String sessionId,
    required String userId,
    required bool isPaused,
  }) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> restoreProposal({
    required String sessionId,
    required String matchId,
  }) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> swapMatchPlayers({
    required String sessionId,
    required String matchId,
    required List<String> teamAUserIds,
    required List<String> teamBUserIds,
  }) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> setThreePlayerMode({
    required String sessionId,
    required ThreePlayerMatchMode mode,
  }) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> movePlayer({
    required String sessionId,
    required DraggingPlayerPayload payload,
    String? targetCourtMatchId,
    String? targetTeam,
    int? targetSpotIndex,
  }) async => getRotation(sessionId);

  @override
  Future<SessionRotationSnapshot> clearCourt({
    required String sessionId,
    required String matchId,
  }) async => getRotation(sessionId);

  @override
  void invalidateSettlementCache(String sessionId) {}

  @override
  Future<SessionSettlement> getSettlement(String sessionId) async {
    return const SessionSettlement(
      sessionId: 's1',
      shuttlecockUsed: 4,
      shuttlecockPrice: 25000,
      courtFee: 300000,
      extraFee: 40000,
      totalCost: 440000,
      totalCollected: 220000,
      isSettled: true,
      memberFees: [
        MemberSettlementFee(
          feeId: 'fee-1',
          userId: 'u1',
          fullName: 'Nguyễn Văn An',
          roleName: 'Hội viên ngày',
          gender: 'MALE',
          baseFee: 55000,
          discount: 0,
          finalFee: 55000,
          paymentStatus: 'PAID',
          vietQrUrl: '',
          paymentCode: 'PAY_AN_55K',
        ),
        MemberSettlementFee(
          feeId: 'fee-qr',
          userId: 'u2',
          fullName: 'Nguyễn Thị Bình',
          roleName: 'Hội viên ngày',
          gender: 'FEMALE',
          baseFee: 50000,
          discount: 0,
          finalFee: 50000,
          paymentStatus: 'UNPAID',
          vietQrUrl: '00020101021238570010A000000727',
          paymentCode: 'CLB TEST',
        ),
      ],
    );
  }

  @override
  Future<SessionSettlement> calculateSettlement({
    required String sessionId,
    required int shuttlecockUsed,
    required int extraFee,
    int? courtRentalCost,
    bool monthlyExemptCourtOnly = false,
    Future<bool> Function(List<SettlementAdvanceLine>)? confirmAdvances,
  }) async => getSettlement(sessionId);

  @override
  Future<SessionSettlement> markMemberPaid({required String sessionId, required String userId, int? bankReceiptAmount}) async => getSettlement(sessionId);

  @override
  Future<SessionSettlement> requestCashPayment({required String sessionId, required String userId, String? feeId}) async => getSettlement(sessionId);


}

void main() {
  testWidgets('manual bank confirmation submits the displayed amount without fields', (tester) async {
    final settlement = await FakeSessionOperationsRepository().getSettlement('s1');
    final fee = settlement.memberFees.last;
    (String, int)? confirmed;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('vi'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => showManualBankReceipt(context, fee, 50000, (id, amount) async {
          confirmed = (id, amount);
        }),
        child: const Text('Mở'),
      ))),
    ));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNothing);
    expect(find.text(fee.fullName), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(confirmed, (fee.userId, 50000));
    expect(find.byType(AlertDialog), findsNothing);
  });

  Widget buildTestableWidget(Widget child, {String? currentUserId}) {
    return ProviderScope(
      overrides: [
        sessionOperationsRepositoryProvider.overrideWithValue(FakeSessionOperationsRepository()),
        mySessionFeeProvider('session-1').overrideWith((ref) async => null),
        if (currentUserId != null)
          authTokenProvider.overrideWith((ref) => AuthToken(
                accessToken: 't',
                refreshToken: 'r',
                userId: currentUserId,
              )),
        activeClubContextProvider.overrideWith(
          (ref) => const ActiveClubContext(
            clubId: 'club-1',
            clubName: 'CLB Test',
            role: ClubRole.host,
            roleName: 'Chủ sân',
            permissions: ['FINANCE.FEE.MANAGE'],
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
        home: child,
      ),
    );
  }

  testWidgets('SessionAttendanceScreen renders FR14 attendance metrics and player cards', (tester) async {
    await tester.pumpWidget(buildTestableWidget(const SessionAttendanceScreen(sessionId: 'session-1')));
    await tester.pumpAndSettle();

    expect(find.text('Check-in & Điểm Danh Ra Sân'), findsOneWidget);
    expect(find.text('Đã Ra Sân'), findsWidgets);
    expect(find.text('Chưa Đến'), findsWidgets);
    expect(find.text('Báo Vắng'), findsWidgets);
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
  });

  testWidgets('SessionRotationScreen renders FR15 rotation status and court match', (tester) async {
    await tester.pumpWidget(buildTestableWidget(const SessionRotationScreen(sessionId: 'session-1')));
    await tester.pumpAndSettle();

    expect(find.text('Điều Phối Trận Đấu & Xoay Tua Sân'), findsOneWidget);
    expect(find.text('Trạng thái các sân thi đấu (1 sân)'), findsOneWidget);
    expect(find.text('SÂN SỐ 1'), findsOneWidget);
    expect(find.text('Đề xuất đội hình'), findsOneWidget);
    expect(find.text('Kéo thả để xếp sân'), findsOneWidget);
    expect(find.text('Hàng ghế dự bị (0/0 sẵn sàng)'), findsOneWidget);

    await tester.tap(find.text('Đề xuất đội hình'));
    await tester.pump();
    expect(find.text('Đã tạo gợi ý đội hình mới dựa trên thời gian hồi sức & trình độ!'), findsOneWidget);
  });

  testWidgets('SessionRotationScreen shows personal matchup overview card for participant', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(FakeSessionOperationsRepository()),
          authTokenProvider.overrideWith((ref) => AuthToken(
                accessToken: 't',
                refreshToken: 'r',
                userId: 'u1',
              )),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.member,
              roleName: 'Thành viên',
              permissions: [],
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: SessionRotationScreen(sessionId: 'session-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lịch Thi Đấu & Xoay Tua Sân'), findsOneWidget);
    expect(find.text('LƯỢT ĐẤU CỦA BẠN: SÂN SỐ 1'), findsOneWidget);
    expect(find.text('ĐỘI CỦA BẠN'), findsOneWidget);
    expect(find.text('ĐỐI THỦ'), findsOneWidget);
  });

  testWidgets('SessionSettlementScreen renders FR18-FR21 fee calculations and breakdown', (tester) async {
    await tester.pumpWidget(buildTestableWidget(const SessionSettlementScreen(sessionId: 'session-1')));
    await tester.pumpAndSettle();

    expect(find.text('Tổng kết chi phí buổi chơi'), findsOneWidget);
    expect(find.text('Tổng chi phí buổi chơi'), findsOneWidget);
    expect(find.text('440,000 đ'), findsOneWidget);
    expect(find.text('Đã đóng tiền'), findsOneWidget);
  });

  testWidgets('Settlement renders a generated QR from the payment payload', (tester) async {
    tester.view.physicalSize = const Size(2400, 2000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      buildTestableWidget(const SessionSettlementScreen(sessionId: 'session-1'), currentUserId: 'u2'),
    );
    await tester.pumpAndSettle();
    final button = find.widgetWithText(OutlinedButton, 'Mã QR chuyển khoản');
    expect(button, findsOneWidget);
    expect(find.text('Báo trả tiền mặt'), findsOneWidget);
    expect(find.text('Xác nhận tiền mặt'), findsNothing);
    tester.widget<OutlinedButton>(button).onPressed!();
    await tester.pumpAndSettle();

    expect(find.byType(QrImageView), findsOneWidget);
  });

  testWidgets('Host settlement hides QR and cash report on other member card and shows confirm cash', (tester) async {
    tester.view.physicalSize = const Size(2400, 2000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      buildTestableWidget(const SessionSettlementScreen(sessionId: 'session-1'), currentUserId: 'u1'),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(OutlinedButton, 'Mã QR chuyển khoản'), findsNothing);
    expect(find.text('Báo trả tiền mặt'), findsNothing);
    expect(find.text('Xác nhận tiền mặt'), findsOneWidget);
  });

  testWidgets('review invitation displays the persisted rating read-only', (tester) async {
    final expiresAt = DateTime.now().toUtc().add(const Duration(days: 1));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        reputationInvitationsProvider((page: 1, sessionId: 'session-1')).overrideWith(
          (ref) async => ReputationPage([
            ReviewInvitation(sessionId: 'session-1', groupId: 'club-1',
                sessionTitle: 'Buổi thử UC20', groupName: 'CLB thử',
                sessionStartAt: DateTime.utc(2026, 11, 28, 18, 30), expiresAt: expiresAt,
                review: SessionRating('session-1', 4, 'Đánh giá đã lưu', expiresAt)),
          ], 1, 20, 1),
        ),
      ],
      child: const MaterialApp(
        locale: Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ReviewInvitationsScreen(sessionId: 'session-1'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('01:30, 29/11/2026'), findsOneWidget);
    await tester.tap(find.text('Buổi thử UC20'));
    await tester.pumpAndSettle();
    expect(find.text('Đánh giá đã lưu'), findsOneWidget);
    expect(find.text('Gửi đánh giá'), findsNothing);
  });

  for (final width in [360.0, 1200.0]) {
    testWidgets('reputation history fits and expands at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          reputationEntriesProvider(1).overrideWith((ref) async => const ReputationPage([
            ReputationEntry(
              bookingId: 'booking-1', sessionId: 'session-1', sessionTitle: 'Buổi cầu lông',
              groupName: 'Câu lạc bộ', rawDelta: -3, computedAt: null, policyVersion: 'UC20-V1',
              evidence: null, reasons: [
                ReputationReason('CHECKED_IN_LATE', -3, false),
                ReputationReason('PAID_ON_TIME', 0, true),
              ],
            ),
          ], 1, 20, 1)),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ReputationHistoryScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buổi cầu lông'));
      await tester.pumpAndSettle();
      expect(find.text('Điểm danh trễ hơn 15 phút'), findsOneWidget);
      expect(find.text('Không cộng điểm thưởng vì buổi có vi phạm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 1200.0]) {
    testWidgets('UC20 screens fit and review dialog opens at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now().toUtc();
      final invitation = ReviewInvitation(sessionId: 'session-1', groupId: 'club-1',
          sessionTitle: 'Buổi cầu lông', groupName: 'Câu lạc bộ', sessionStartAt: now,
          expiresAt: now.add(const Duration(days: 1)), review: null);
      Future<void> show(Widget screen) async {
        await tester.pumpWidget(ProviderScope(
          overrides: [
            authTokenProvider.overrideWith((ref) => AuthToken(accessToken: 'token', refreshToken: '', userId: 'user-1')),
            activeClubContextProvider.overrideWith((ref) => const ActiveClubContext(
                clubId: 'club-1', clubName: 'CLB', role: ClubRole.host,
                permissions: ['OPERATIONS.SESSION.UPDATE'])),
            reputationInvitationsProvider((page: 1, sessionId: null)).overrideWith(
                (ref) async => ReputationPage([invitation], 1, 20, 1)),
            playerReputationProvider('user-1').overrideWith(
                (ref) async => PlayerReputation(72, 'Rủi ro bùng kèo', now, 4)),
            groupQualityProvider('club-1').overrideWith((ref) async => GroupQuality(
                score: 4.2, computedAt: now, reviews: 4, transparency: 4, density: 4,
                reviewCount: 5, sessionCount: 5, coverage: 1, hasResult: true)),
            reputationAuditProvider((clubId: 'club-1', sessionId: 'session-1', page: 1)).overrideWith(
                (ref) async => SessionReputationAudit(status: 'Finalized', pendingReason: null,
                    bookings: ReputationPage([ReputationAuditBooking('booking', 'user-1', -3, null,
                        SessionRating('session-1', 4, 'Buổi chơi tốt', now), fullName: 'Nguyễn Văn A')], 1, 20, 1),
                    financialSources: const [ReputationFinancialSource('user-1', 'PAID', 50000, null)],
                    playerCount: 1, courtCount: 1, invoiceCount: 0, expenseCount: 1)),
          ],
          child: MaterialApp(locale: const Locale('vi'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales, home: screen),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show(const ReviewInvitationsScreen());
      await tester.tap(find.text('Buổi cầu lông'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi đánh giá'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      await show(const PlayerReputationScreen(userId: 'user-1'));
      expect(find.text('Rủi ro bùng kèo'), findsOneWidget);
      await show(const GroupQualityScreen(groupId: 'club-1'));
      expect(find.text('Mật độ người/sân'), findsOneWidget);
      expect(find.text('Điểm chất lượng tổng hợp'), findsOneWidget);
      expect(find.text('Điểm đánh giá của người chơi'), findsOneWidget);
      expect(find.ancestor(of: find.text('Điểm đánh giá của người chơi'), matching: find.byType(Card)), findsNothing);
      await show(const SessionReputationAuditScreen(clubId: 'club-1', sessionId: 'session-1'));
      await tester.ensureVisible(find.text('Đánh giá và uy tín thành viên'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đánh giá và uy tín thành viên'));
      await tester.pumpAndSettle();
      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('SessionSettlementScreen updates all member fees immediately and preserves PAID status', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repo = _MutableSettlementFakeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(repo),
          authTokenProvider.overrideWith(
            (ref) => AuthToken(accessToken: 'tok', refreshToken: '', userId: 'u1'),
          ),
          mySessionFeeProvider('session-1').overrideWith(
            (ref) async => const PersonalFee(
              feeId: 'fee-1',
              sessionId: 'session-1',
              groupId: 'club-1',
              groupName: 'CLB Test',
              sessionStart: null,
              publicationState: 'PUBLISHED',
              amount: 50000,
              currency: 'VND',
              paymentCode: 'PAY_U1',
              paymentStatus: 'PAID',
              paymentProgress: null,
              paymentMethod: 'CASH',
              paymentRequestedAt: null,
              transferReportedAt: null,
              breakdown: null,
              availableActions: [],
              paymentInstructions: null,
              receipt: null,
            ),
          ),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.host,
              permissions: ['FINANCE.FEE.MANAGE'],
            ),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SessionSettlementScreen(sessionId: 'session-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('100,000 đ'), findsWidgets);
    expect(find.text('50,000 đ'), findsNWidgets(2));
    expect(find.text('Đã đóng tiền'), findsOneWidget);
    expect(find.text('Chưa đóng'), findsOneWidget);

    await tester.tap(find.text('Cập nhật số quả cầu và chi phí phát sinh'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '4');
    await tester.enterText(fields.at(2), '20000');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Cập nhật tổng kết chi phí'));
    await tester.pumpAndSettle();

    expect(find.text('220,000 đ'), findsOneWidget);
    expect(find.text('110,000 đ'), findsNWidgets(2));
    expect(find.text('Đã đóng tiền'), findsOneWidget);
    expect(find.text('Chưa đóng'), findsOneWidget);
    expect(find.text('Kết thúc buổi chơi'), findsOneWidget);
  });

  testWidgets('SessionSettlementScreen locks cost updates when session is COMPLETED', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repo = _MutableSettlementFakeRepository(completed: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(repo),
          mySessionFeeProvider('session-1').overrideWith((ref) async => null),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.host,
              permissions: ['FINANCE.FEE.MANAGE'],
            ),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SessionSettlementScreen(sessionId: 'session-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cập nhật số quả cầu và chi phí phát sinh'), findsNothing);
    expect(find.text('Kết thúc buổi chơi'), findsNothing);
    expect(
      find.text('Buổi chơi đã kết thúc. Toàn bộ chi phí và số tiền cần đóng đã được chốt cố định.'),
      findsOneWidget,
    );
  });

  testWidgets('SessionSettlementScreen shows FIXED fee rule amounts and warning in consumables dialog', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repo = _MutableSettlementFakeRepository(completed: false);
    const fixedRule = ClubFeeRule(
      id: 'rule-1',
      clubId: 'club-1',
      feeMode: 'FIXED',
      monthlyFee: 0,
      dailyMemberFee: 2000,
      guestFee: 0,
      femaleDiscountMonthly: 0,
      femaleDiscountDaily: 0,
      femaleDiscountGuest: 0,
      roundRule: 1000,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(repo),
          mySessionFeeProvider('session-1').overrideWith((ref) async => null),
          clubFeeRuleProvider('club-1').overrideWith((ref) async => fixedRule),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.host,
              permissions: ['FINANCE.FEE.MANAGE'],
            ),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SessionSettlementScreen(sessionId: 'session-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Hội viên ngày 2,000đ, Khách vãng lai 0đ'), findsOneWidget);

    await tester.tap(find.text('Cập nhật số quả cầu và chi phí phát sinh'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('CLB đang dùng định mức cố định'),
      findsOneWidget,
    );
  });

  testWidgets('Completed settlement hides finish and edit buttons while preserving members and status badge', (tester) async {
    final repo = _MutableSettlementFakeRepository(completed: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(repo),
          mySessionFeeProvider('session-1').overrideWith((ref) async => null),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.host,
              permissions: ['FINANCE.FEE.MANAGE'],
            ),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SessionSettlementScreen(sessionId: 'session-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đã kết thúc'), findsOneWidget);
    expect(find.text('Kết thúc buổi chơi'), findsNothing);
    expect(find.text('Cập nhật số quả cầu và chi phí phát sinh'), findsNothing);
    expect(find.text('Trần Việt Dũng'), findsOneWidget);
    expect(find.text('Lê Thăng Long'), findsOneWidget);
    expect(find.textContaining('Buổi chơi đã kết thúc.'), findsOneWidget);
  });

  testWidgets('Completing session from settlement switches to home clubs tab, invalidates club sessions, and navigates home', (tester) async {
    final repo = _MutableSettlementFakeRepository(completed: false);
    var clubSessionsBuildCount = 0;
    String? updatedStatus;
    final session = Session(
      id: 'session-1',
      groupId: 'club-1',
      clubName: 'CLB Test',
      title: 'Buổi Test',
      startTime: DateTime(2026, 12, 1, 18, 0),
      endTime: DateTime(2026, 12, 1, 20, 0),
      courtLocation: 'Sân Test',
      courtCount: 1,
      targetPlayerPerCourt: 6,
      maxPlayers: 6,
      deadlineBooking: DateTime(2026, 12, 1, 16, 0),
      courtRentalCost: 100000,
      status: SessionStatus.calculated,
      confirmedCount: 2,
      waitingCount: 0,
    );
    final router = GoRouter(
      initialLocation: '/session/session-1/settlement',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => Consumer(
            builder: (context, ref, _) {
              final tab = ref.watch(homeTabProvider);
              ref.watch(clubSessionsViewModelProvider('club-1'));
              return Scaffold(body: Text('HOME_TAB_$tab'));
            },
          ),
        ),
        GoRoute(
          path: '/session/:sessionId/settlement',
          builder: (_, state) => SessionSettlementScreen(
            sessionId: state.pathParameters['sessionId'] ?? '',
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionOperationsRepositoryProvider.overrideWithValue(repo),
          mySessionFeeProvider('session-1').overrideWith((ref) async => null),
          clubPaymentBankProvider('club-1').overrideWith((ref) async => null),
          sessionDetailViewModelProvider('session-1').overrideWith(
            (ref) => _FakeCompleteSessionDetailViewModel(
              'session-1',
              session,
              onStatusUpdated: (status) => updatedStatus = status,
            ),
          ),
          clubSessionsViewModelProvider('club-1').overrideWith((ref) {
            clubSessionsBuildCount++;
            return _FakeClubSessionsNotifier('club-1');
          }),
          activeClubContextProvider.overrideWith(
            (ref) => const ActiveClubContext(
              clubId: 'club-1',
              clubName: 'CLB Test',
              role: ClubRole.host,
              permissions: ['FINANCE.FEE.MANAGE'],
            ),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kết thúc buổi chơi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận kết thúc'));
    await tester.pumpAndSettle();

    expect(updatedStatus, 'COMPLETED');
    expect(find.text('HOME_TAB_1'), findsOneWidget);
    expect(clubSessionsBuildCount, greaterThanOrEqualTo(1));
  });

  test('getSettlement retries with session groupId when initial X-Group-Id returns 403', () async {
    final dio = Dio();
    dio.httpClientAdapter = _FakeSettlementHttpAdapter();
    final repo = SessionOperationsRepositoryImpl(dio: dio);

    final result = await repo.getSettlement('s-cross-club');
    expect(result.isSettled, isTrue);
    expect(result.memberFees.map((m) => m.fullName).toList(), [
      'Lê Thăng Long',
      'Nguyễn Thị Phương Mai',
      'Trần Việt Dũng',
    ]);
  });
}

class _FakeSettlementHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody jsonResponse(Object data, int statusCode) => ResponseBody.fromString(
          jsonEncode(data),
          statusCode,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );

    if (options.path == '/api/v1/sessions/s-cross-club/settlement') {
      if (options.headers['X-Group-Id'] != 'club-test') {
        return jsonResponse({'error': {'message': 'Forbidden'}}, 403);
      }
      return jsonResponse({
        'sessionId': 's-cross-club',
        'state': 'PUBLISHED',
        'sessionStatus': 'CALCULATED',
        'courtRentalCost': 10000,
        'totalCost': 10000,
        'isSettled': true,
        'memberFees': [
          {'feeId': 'f1', 'userId': 'u1', 'fullName': 'Lê Thăng Long', 'finalFee': 3000, 'paymentStatus': 'UNPAID'},
          {'feeId': 'f2', 'userId': 'u2', 'fullName': 'Nguyễn Thị Phương Mai', 'finalFee': 0, 'paymentStatus': 'EXEMPT'},
          {'feeId': 'f3', 'userId': 'u3', 'fullName': 'Trần Việt Dũng', 'finalFee': 3000, 'paymentStatus': 'UNPAID'},
        ],
      }, 200);
    }

    if (options.path == '/api/v1/sessions/s-cross-club') {
      return jsonResponse({
        'session': {
          'id': 's-cross-club',
          'groupId': 'club-test',
          'title': 'test',
          'status': 'CALCULATED',
          'courtRentalCost': 10000,
          'startTime': '2026-12-02T18:00:00Z',
          'endTime': '2026-12-02T20:00:00Z',
          'deadlineBooking': '2026-12-02T16:00:00Z',
        },
        'confirmedPlayers': [],
        'waitingQueue': [],
      }, 200);
    }

    return jsonResponse({}, 404);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeCompleteSessionDetailViewModel extends StateNotifier<SessionDetailState>
    implements SessionDetailViewModel {
  @override
  final String sessionId;
  final ValueChanged<String> onStatusUpdated;

  _FakeCompleteSessionDetailViewModel(
    this.sessionId,
    Session session, {
    required this.onStatusUpdated,
  })
      : super(
          SessionDetailState(
            isLoading: false,
            detail: SessionDetail(
              session: session,
              confirmedPlayers: const [],
              waitingQueue: const [],
            ),
          ),
        );

  @override
  Future<bool> updateStatus(
    String status, {
    bool confirmRemainingNoShows = true,
    int playersPerTeam = 2,
  }) async {
    onStatusUpdated(status);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClubSessionsNotifier extends StateNotifier<ClubSessionsState>
    implements ClubSessionsViewModel {
  @override
  final String clubId;

  _FakeClubSessionsNotifier(this.clubId) : super(const ClubSessionsState());

  @override
  Future<void> loadSessions({bool silent = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutableSettlementFakeRepository extends FakeSessionOperationsRepository {
  SessionSettlement _current;

  _MutableSettlementFakeRepository({bool completed = false})
      : _current = SessionSettlement(
          sessionId: 'session-1',
          sessionStatus: completed ? 'COMPLETED' : 'CALCULATED',
          shuttlecockUsed: 0,
          shuttlecockPrice: 25000,
          courtFee: 100000,
          extraFee: 0,
          totalCost: 100000,
          totalCollected: 50000,
          isSettled: true,
          memberFees: const [
            MemberSettlementFee(
              feeId: 'fee-1',
              userId: 'u1',
              fullName: 'Trần Việt Dũng',
              roleName: 'Hội viên ngày',
              gender: 'MALE',
              baseFee: 50000,
              discount: 0,
              finalFee: 50000,
              paymentStatus: 'PAID',
              vietQrUrl: '',
              paymentCode: 'PAY_U1',
            ),
            MemberSettlementFee(
              feeId: 'fee-2',
              userId: 'u2',
              fullName: 'Lê Thăng Long',
              roleName: 'Hội viên ngày',
              gender: 'MALE',
              baseFee: 50000,
              discount: 0,
              finalFee: 50000,
              paymentStatus: 'UNPAID',
              vietQrUrl: '',
              paymentCode: 'PAY_U2',
            ),
          ],
        );

  @override
  Future<SessionSettlement> getSettlement(String sessionId) async => _current;

  @override
  Future<SessionSettlement> calculateSettlement({
    required String sessionId,
    required int shuttlecockUsed,
    required int extraFee,
    int? courtRentalCost,
    bool monthlyExemptCourtOnly = false,
    Future<bool> Function(List<SettlementAdvanceLine>)? confirmAdvances,
  }) async {
    final court = courtRentalCost ?? _current.courtFee;
    final total = court + (shuttlecockUsed * 25000) + extraFee;
    final share = total ~/ _current.memberFees.length;
    _current = SessionSettlement(
      sessionId: sessionId,
      sessionStatus: _current.sessionStatus,
      shuttlecockUsed: shuttlecockUsed,
      shuttlecockPrice: 25000,
      courtFee: court,
      extraFee: extraFee,
      totalCost: total,
      totalCollected: share,
      isSettled: true,
      memberFees: _current.memberFees
          .map(
            (m) => m.copyWith(
              baseFee: share,
              finalFee: share,
              paidAmount: m.isPaid ? share : 0,
            ),
          )
          .toList(),
    );
    return _current;
  }
}
