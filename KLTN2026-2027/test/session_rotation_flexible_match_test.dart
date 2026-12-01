import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'package:kltn2026_2027/domain/exceptions/app_exception.dart';
import 'package:kltn2026_2027/data/repositories/session_operations_repository_impl.dart';
import 'package:kltn2026_2027/domain/entities/session/session_rotation.dart';
import 'package:kltn2026_2027/widget/badminton_court_widget.dart';

void main() {
  group('Kiểm tra logic Bắt đầu trận đấu & Đội hình linh hoạt (7 trường hợp)', () {
    late SessionOperationsRepositoryImpl repo;
    const p1 = RotationPlayer(userId: 'u1', fullName: 'Nguyễn Văn A', skillLevel: 1);
    const p2 = RotationPlayer(userId: 'u2', fullName: 'Trần Văn B', skillLevel: 2);
    const p3 = RotationPlayer(userId: 'u3', fullName: 'Lê Văn C', skillLevel: 3);
    const p4 = RotationPlayer(userId: 'u4', fullName: 'Phạm Văn D', skillLevel: 4);
    const p5 = RotationPlayer(userId: 'u5', fullName: 'Hoàng Văn E', skillLevel: 1);

    setUp(() {
      final dio = Dio();
      final playersById = {'u1': p1, 'u2': p2, 'u3': p3};
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        if (options.path.contains('/manual-lineup') && options.data is Map) {
          final body = Map<String, dynamic>.from(options.data as Map);
          final teamA = (body['teamA'] as List? ?? []).cast<String>();
          final teamB = (body['teamB'] as List? ?? []).cast<String>();
          final courtPlayers = <Map<String, dynamic>>[
            for (final id in teamA)
              {'userId': id, 'name': playersById[id]?.fullName ?? id, 'skillLevel': playersById[id]?.skillLevel ?? 1, 'team': 'TEAM_A'},
            for (final id in teamB)
              {'userId': id, 'name': playersById[id]?.fullName ?? id, 'skillLevel': playersById[id]?.skillLevel ?? 1, 'team': 'TEAM_B'},
          ];
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: {
              'sessionStatus': 'PLAYING',
              'rotationVersion': 2,
              'serverTime': DateTime.now().toIso8601String(),
              'courts': [
                {
                  'courtNumber': 1,
                  'state': 'Proposed',
                  'match': {'matchId': 'm-manual-1', 'players': courtPlayers},
                },
              ],
              'players': [
                for (final p in [p1, p2, p3])
                  {'userId': p.userId, 'name': p.fullName, 'skillLevel': p.skillLevel},
              ],
            },
          ));
          return;
        }
        handler.next(options);
      }));
      repo = SessionOperationsRepositoryImpl(dio: dio);
    });

    void seedSnapshot(CourtMatch court, List<RotationPlayer> queue) {
      repo.setMockRotationSnapshot(
        'session-test',
        SessionRotationSnapshot(
          sessionId: 'session-test',
          sessionStatus: 'PLAYING',
          rotationVersion: 1,
          serverTime: DateTime.now(),
          canInitialize: false,
          canGenerateProposals: true,
          readyCandidateCount: queue.length,
          coolingDownCount: 0,
          courts: [court],
          queuePlayers: queue,
        ),
      );
    }

    test('Trường hợp 1: 1 vs 1 -> Hợp lệ, bắt đầu thành công, chỉ 2 người trên sân tham gia', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [p2],
      );
      seedSnapshot(court, const [p3, p4, p5]);

      final updated = await repo.startMatch(sessionId: 'session-test', matchId: 'empty-1');

      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Playing');
      expect(activeCourt.teamA.length, 1);
      expect(activeCourt.teamB.length, 1);
      expect(activeCourt.teamA.first.userId, 'u1');
      expect(activeCourt.teamB.first.userId, 'u2');

      // TUYỆT ĐỐI KHÔNG lấy thêm người từ hàng chờ
      expect(updated.queuePlayers.length, 3);
      expect(updated.queuePlayers.map((p) => p.userId).toSet(), containsAll(['u3', 'u4', 'u5']));
      expect(updated.queuePlayers.any((p) => p.userId == 'u1' || p.userId == 'u2'), isFalse);
    });

    test('Trường hợp 2: 2 vs 1 -> Hợp lệ, bắt đầu thành công, chỉ 3 người trên sân tham gia', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1, p2],
        teamB: const [p3],
      );
      seedSnapshot(court, const [p4, p5]);

      final updated = await repo.startMatch(sessionId: 'session-test', matchId: 'empty-1');

      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Playing');
      expect(activeCourt.teamA.length, 2);
      expect(activeCourt.teamB.length, 1);
      expect(activeCourt.teamA.map((p) => p.userId).toList(), ['u1', 'u2']);
      expect(activeCourt.teamB.first.userId, 'u3');

      // Không tự ý nhét thêm người vào Đội B
      expect(updated.queuePlayers.length, 2);
      expect(updated.queuePlayers.map((p) => p.userId).toSet(), containsAll(['u4', 'u5']));
    });

    test('Trường hợp 3: 1 vs 2 -> Hợp lệ, bắt đầu thành công, chỉ 3 người trên sân tham gia', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [p2, p3],
      );
      seedSnapshot(court, const [p4, p5]);

      final updated = await repo.startMatch(sessionId: 'session-test', matchId: 'empty-1');

      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Playing');
      expect(activeCourt.teamA.length, 1);
      expect(activeCourt.teamB.length, 2);
      expect(activeCourt.teamA.first.userId, 'u1');
      expect(activeCourt.teamB.map((p) => p.userId).toList(), ['u2', 'u3']);

      // Không tự ý nhét thêm người vào Đội A
      expect(updated.queuePlayers.length, 2);
      expect(updated.queuePlayers.map((p) => p.userId).toSet(), containsAll(['u4', 'u5']));
    });

    test('Trường hợp 4: 2 vs 2 -> Hợp lệ, bắt đầu thành công, cả 4 người tham gia', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1, p2],
        teamB: const [p3, p4],
      );
      seedSnapshot(court, const [p5]);

      final updated = await repo.startMatch(sessionId: 'session-test', matchId: 'empty-1');

      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Playing');
      expect(activeCourt.teamA.length, 2);
      expect(activeCourt.teamB.length, 2);
      expect(updated.queuePlayers.length, 1);
      expect(updated.queuePlayers.first.userId, 'u5');
    });

    test('Trường hợp 5: 1 vs 0 hoặc 2 vs 0 -> Bị chặn, ném ngoại lệ Đội 2 chưa có người chơi', () async {
      final court1v0 = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [],
      );
      seedSnapshot(court1v0, const [p2, p3]);

      expect(
        () => repo.startMatch(sessionId: 'session-test', matchId: 'empty-1'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Đội 2 chưa có người chơi'))),
      );
    });

    test('Trường hợp 6: 0 vs 1 hoặc 0 vs 2 -> Bị chặn, ném ngoại lệ Đội 1 chưa có người chơi', () async {
      final court0v1 = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [],
        teamB: const [p2],
      );
      seedSnapshot(court0v1, const [p1, p3]);

      expect(
        () => repo.startMatch(sessionId: 'session-test', matchId: 'empty-1'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Đội 1 chưa có người chơi'))),
      );
    });

    test('Trường hợp 7: 0 vs 0 -> Bị chặn, ném ngoại lệ Sân thi đấu chưa có người chơi', () async {
      final court0v0 = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Empty',
        teamA: const [],
        teamB: const [],
      );
      seedSnapshot(court0v0, const [p1, p2, p3]);

      expect(
        () => repo.startMatch(sessionId: 'session-test', matchId: 'empty-1'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Sân thi đấu chưa có người chơi'))),
      );
    });
  });

  group('Kiểm tra Drag & Drop vị trí trên sân và hoàn tất trận', () {
    late SessionOperationsRepositoryImpl repo;
    const p1 = RotationPlayer(userId: 'u1', fullName: 'Nguyễn Văn A', skillLevel: 1);
    const p2 = RotationPlayer(userId: 'u2', fullName: 'Trần Văn B', skillLevel: 2);
    const p3 = RotationPlayer(userId: 'u3', fullName: 'Lê Văn C', skillLevel: 3);

    setUp(() {
      final dio = Dio();
      final playersById = {'u1': p1, 'u2': p2, 'u3': p3};
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        if (options.path.contains('/manual-lineup') && options.data is Map) {
          final body = Map<String, dynamic>.from(options.data as Map);
          final teamA = (body['teamA'] as List? ?? []).cast<String>();
          final teamB = (body['teamB'] as List? ?? []).cast<String>();
          final courtPlayers = <Map<String, dynamic>>[
            for (final id in teamA)
              {'userId': id, 'name': playersById[id]?.fullName ?? id, 'skillLevel': playersById[id]?.skillLevel ?? 1, 'team': 'TEAM_A'},
            for (final id in teamB)
              {'userId': id, 'name': playersById[id]?.fullName ?? id, 'skillLevel': playersById[id]?.skillLevel ?? 1, 'team': 'TEAM_B'},
          ];
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: {
              'sessionStatus': 'PLAYING',
              'rotationVersion': 2,
              'serverTime': DateTime.now().toIso8601String(),
              'courts': [
                {
                  'courtNumber': 1,
                  'state': 'Proposed',
                  'match': {'matchId': 'm-manual-1', 'players': courtPlayers},
                },
              ],
              'players': [
                for (final p in [p1, p2, p3])
                  {'userId': p.userId, 'name': p.fullName, 'skillLevel': p.skillLevel},
              ],
            },
          ));
          return;
        }
        handler.next(options);
      }));
      repo = SessionOperationsRepositoryImpl(dio: dio);
    });

    test('Kéo vào ô trống cập nhật đúng ô và không đẩy người khác', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [],
      );
      repo.setMockRotationSnapshot(
        'session-test',
        SessionRotationSnapshot(
          sessionId: 'session-test',
          sessionStatus: 'PLAYING',
          rotationVersion: 1,
          serverTime: DateTime.now(),
          canInitialize: false,
          canGenerateProposals: true,
          readyCandidateCount: 2,
          coolingDownCount: 0,
          courts: [court],
          queuePlayers: const [p2, p3],
        ),
      );

      final payload = DraggingPlayerPayload(player: p2);
      final updated = await repo.movePlayer(
        sessionId: 'session-test',
        payload: payload,
        targetCourtMatchId: 'empty-1',
        targetTeam: 'B',
        targetSpotIndex: 0,
      );

      final activeCourt = updated.courts.first;
      expect(activeCourt.teamA.length, 1);
      expect(activeCourt.teamA.first.userId, 'u1');
      expect(activeCourt.teamB.length, 1);
      expect(activeCourt.teamB.first.userId, 'u2');
      expect(updated.queuePlayers.length, 1);
      expect(updated.queuePlayers.first.userId, 'u3');
    });

    test('Kéo vào ô đã có người thì người cũ quay về hàng chờ, người mới chiếm ô', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [p2],
      );
      repo.setMockRotationSnapshot(
        'session-test',
        SessionRotationSnapshot(
          sessionId: 'session-test',
          sessionStatus: 'PLAYING',
          rotationVersion: 1,
          serverTime: DateTime.now(),
          canInitialize: false,
          canGenerateProposals: true,
          readyCandidateCount: 1,
          coolingDownCount: 0,
          courts: [court],
          queuePlayers: const [p3],
        ),
      );

      // Kéo p3 vào ô của p2 (Đội B, slot 0)
      final payload = DraggingPlayerPayload(player: p3);
      final updated = await repo.movePlayer(
        sessionId: 'session-test',
        payload: payload,
        targetCourtMatchId: 'empty-1',
        targetTeam: 'B',
        targetSpotIndex: 0,
      );

      final activeCourt = updated.courts.first;
      expect(activeCourt.teamA.first.userId, 'u1');
      expect(activeCourt.teamB.first.userId, 'u3');
      expect(updated.queuePlayers.any((p) => p.userId == 'u2'), isTrue);
      expect(updated.queuePlayers.any((p) => p.userId == 'u3'), isFalse);
    });

    test('Kết thúc trận giải phóng sân và đưa người chơi về nghỉ 5 phút', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Playing',
        startedAt: DateTime.now(),
        teamA: const [p1],
        teamB: const [p2],
      );
      repo.setMockRotationSnapshot(
        'session-test',
        SessionRotationSnapshot(
          sessionId: 'session-test',
          sessionStatus: 'PLAYING',
          rotationVersion: 1,
          serverTime: DateTime.now(),
          canInitialize: false,
          canGenerateProposals: true,
          readyCandidateCount: 1,
          coolingDownCount: 0,
          courts: [court],
          queuePlayers: const [p3],
        ),
      );

      final updated = await repo.finishMatch(sessionId: 'session-test', matchId: 'empty-1');
      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Empty');
      expect(activeCourt.teamA, isEmpty);
      expect(activeCourt.teamB, isEmpty);

      expect(updated.queuePlayers.length, 3);
      final resting = updated.queuePlayers.where((p) => p.userId == 'u1' || p.userId == 'u2').toList();
      expect(resting.length, 2);
      expect(resting.every((p) => p.isResting && p.restSecondsLeft == 300), isTrue);
    });

    test('Kéo người chơi từ sân về hàng chờ làm trống sân, bảo toàn trạng thái sân trống không tự nhảy người', () async {
      final court = CourtMatch(
        matchId: 'empty-1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [],
      );
      repo.setMockRotationSnapshot(
        'session-test',
        SessionRotationSnapshot(
          sessionId: 'session-test',
          sessionStatus: 'PLAYING',
          rotationVersion: 1,
          serverTime: DateTime.now(),
          canInitialize: false,
          canGenerateProposals: true,
          readyCandidateCount: 1,
          coolingDownCount: 0,
          courts: [court],
          queuePlayers: const [p2],
        ),
      );

      // Kéo p1 từ sân về hàng chờ (targetCourtMatchId == null)
      final payload = DraggingPlayerPayload(player: p1, sourceCourtMatchId: 'empty-1');
      final updated = await repo.movePlayer(
        sessionId: 'session-test',
        payload: payload,
        targetCourtMatchId: null,
      );

      final activeCourt = updated.courts.first;
      expect(activeCourt.state, 'Empty');
      expect(activeCourt.teamA, isEmpty);
      expect(activeCourt.teamB, isEmpty);
      expect(activeCourt.isManualSwapped, isTrue);
      expect(updated.queuePlayers.length, 2);
      expect(updated.queuePlayers.any((p) => p.userId == 'u1'), isTrue);
      expect(updated.queuePlayers.any((p) => p.userId == 'u2'), isTrue);
    });
  });

  group('Kiểm tra giao diện BadmintonCourtWidget với các cấu hình đội hình', () {
    const p1 = RotationPlayer(userId: 'u1', fullName: 'Nguyễn Văn A', skillLevel: 1);
    const p2 = RotationPlayer(userId: 'u2', fullName: 'Trần Văn B', skillLevel: 2);

    Widget wrap(Widget child) {
      return MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      );
    }

    testWidgets('Giao diện hiển thị nút Bắt Đầu Trận Đấu (1 vs 1) khi hợp lệ', (tester) async {
      final court = CourtMatch(
        matchId: 'c1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [p2],
      );

      await tester.pumpWidget(wrap(BadmintonCourtWidget(
        court: court,
        isManualMode: true,
        onStartMatch: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('Bắt Đầu Trận Đấu (1 vs 1)'), findsOneWidget);
      expect(find.textContaining('Đội 1 chưa có người chơi'), findsNothing);
      expect(find.textContaining('Đội 2 chưa có người chơi'), findsNothing);
    });

    testWidgets('Giao diện cảnh báo thiếu người khi Đội 2 trống (1 vs 0)', (tester) async {
      final court = CourtMatch(
        matchId: 'c1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [p1],
        teamB: const [],
      );

      await tester.pumpWidget(wrap(BadmintonCourtWidget(
        court: court,
        isManualMode: true,
        onStartMatch: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('Bắt Đầu Trận Đấu (Thiếu người)'), findsOneWidget);
      expect(find.textContaining('Đội 2 chưa có người chơi'), findsOneWidget);
    });

    testWidgets('Giao diện cảnh báo thiếu người khi Đội 1 trống (0 vs 1)', (tester) async {
      final court = CourtMatch(
        matchId: 'c1',
        courtNumber: 1,
        state: 'Proposed',
        teamA: const [],
        teamB: const [p2],
      );

      await tester.pumpWidget(wrap(BadmintonCourtWidget(
        court: court,
        isManualMode: true,
        onStartMatch: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('Bắt Đầu Trận Đấu (Thiếu người)'), findsOneWidget);
      expect(find.textContaining('Đội 1 chưa có người chơi'), findsOneWidget);
    });
  });
}
