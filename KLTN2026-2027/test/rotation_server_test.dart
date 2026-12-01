import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/data/repositories/session_operations_repository_impl.dart';
import 'package:kltn2026_2027/data/dto/session/create_session_request_dto.dart';
import 'package:kltn2026_2027/data/dto/session/session_dto.dart';
import 'package:kltn2026_2027/data/mapper/session_mapper.dart';
import 'package:kltn2026_2027/domain/entities/session/session_rotation.dart';
import 'package:kltn2026_2027/domain/exceptions/app_exception.dart';

void main() {
  test('persists and reads the match mode when creating a session', () {
    final request = CreateSessionRequestDto(title: 'Buổi chơi', startTime: '2026-11-29T08:00:00Z',
        endTime: '2026-11-29T10:00:00Z', courtLocation: 'Sân', playersPerTeam: 1);
    expect(request.toJson()['playersPerTeam'], 1);
    expect(SessionMapper.toEntity(SessionDto.fromJson({'playersPerTeam': 1})).playersPerTeam, 1);
  });
  Map<String, dynamic> response(String state) => {
        'sessionStatus': 'PLAYING',
        'rotationVersion': 1,
        'serverTime': '2026-11-29T08:00:00Z',
        'rotationStartedAt': '2026-11-29T08:00:00Z',
        'playersPerTeam': 1,
        'courts': [
          {
            'courtNumber': 1,
            'state': state,
            'match': {
              'matchId': 'match-id',
              'players': [
                {'userId': 'a', 'name': 'A', 'team': 'TEAM_A'},
                {'userId': 'b', 'name': 'B', 'team': 'TEAM_B'},
              ],
            },
          },
        ],
        'players': [
          {'userId': 'a', 'name': 'A'},
          {'userId': 'b', 'name': 'B'},
          {'userId': 'c', 'name': 'C'},
        ],
      };

  test('uses the server lineup and keeps the third player waiting', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.resolve(Response(requestOptions: options, statusCode: 200, data: response('Proposed')));
    }));
    final snapshot = await SessionOperationsRepositoryImpl(dio: dio).getRotation('s');
    expect(snapshot.threePlayerMode, ThreePlayerMatchMode.singlesRotation);
    expect(snapshot.courts.single.matchId, 'match-id');
    expect(snapshot.courts.single.teamA.single.userId, 'a');
    expect(snapshot.courts.single.teamB.single.userId, 'b');
    expect(snapshot.queuePlayers.single.userId, 'c');
  });

  test('does not report a match as started when the server rejects it', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.method == 'GET') {
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: response('Proposed')));
      } else {
        handler.reject(DioException(requestOptions: options, response: Response(requestOptions: options, statusCode: 409)));
      }
    }));
    final repo = SessionOperationsRepositoryImpl(dio: dio);
    await expectLater(repo.startMatch(sessionId: 's', matchId: 'match-id'), throwsA(isA<DioException>()));
  });

  test('generateProposals recovers via initialize when server returns 409', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path.endsWith('/rotation/proposals')) {
        handler.reject(DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 409,
            data: {'code': 'Rotation.NotInitialized', 'detail': 'Chưa bắt đầu điều phối.'},
          ),
        ));
      } else if (options.path.endsWith('/rotation/initialize')) {
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: response('Proposed')));
      } else {
        handler.resolve(Response(requestOptions: options, statusCode: 200, data: response('Proposed')));
      }
    }));
    final repo = SessionOperationsRepositoryImpl(dio: dio);
    final snapshot = await repo.generateProposals('s');
    expect(snapshot.courts.single.state, 'Proposed');
    expect(snapshot.courts.single.matchId, 'match-id');
  });

  test('generateProposals throws AppException instead of creating transient local matches on rejection', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 409,
          data: {'code': 'Rotation.Closed', 'detail': 'Chỉ điều phối trong thời gian diễn ra buổi chưa đóng.'},
        ),
      ));
    }));
    final repo = SessionOperationsRepositoryImpl(dio: dio);
    await expectLater(
      repo.generateProposals('s'),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Chỉ điều phối trong thời gian diễn ra buổi chưa đóng.',
        ),
      ),
    );
  });

  test('getRotation replaces previously manual-edited court when server pushes a newer lineup', () async {
    var fetchCount = 0;
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      fetchCount++;
      final teamBPlayer = fetchCount == 1
          ? {'userId': 'b', 'name': 'B', 'team': 'TEAM_B', 'hasManualIntervention': true}
          : {'userId': 'c', 'name': 'C', 'team': 'TEAM_B', 'hasManualIntervention': true};
      handler.resolve(Response(
        requestOptions: options,
        statusCode: 200,
        data: {
          'sessionStatus': 'PLAYING',
          'rotationVersion': fetchCount,
          'serverTime': '2026-11-29T08:00:00Z',
          'courts': [
            {
              'courtNumber': 1,
              'state': 'Proposed',
              'match': {
                'matchId': 'match-id',
                'hasManualIntervention': true,
                'players': [
                  {'userId': 'a', 'name': 'A', 'team': 'TEAM_A', 'hasManualIntervention': true},
                  teamBPlayer,
                ],
              },
            },
          ],
          'players': [
            {'userId': 'a', 'name': 'A'},
            {'userId': 'b', 'name': 'B'},
            {'userId': 'c', 'name': 'C'},
          ],
        },
      ));
    }));
    final repo = SessionOperationsRepositoryImpl(dio: dio);
    final first = await repo.getRotation('s');
    expect(first.courts.single.isManualSwapped, isTrue);
    expect(first.courts.single.teamB.single.userId, 'b');

    final second = await repo.getRotation('s');
    expect(second.courts.single.teamB.single.userId, 'c');
    expect(second.queuePlayers.single.userId, 'b');
  });

  test('movePlayer on empty court calls court manual-lineup endpoint and clearCourt calls clear endpoint', () async {
    final calls = <String>[];
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      calls.add('${options.method} ${options.path}');
      if (options.method == 'GET') {
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: {
            'sessionStatus': 'PLAYING',
            'rotationVersion': 1,
            'serverTime': '2026-11-29T08:00:00Z',
            'courts': [
              {'courtNumber': 1, 'state': 'Empty', 'match': null},
            ],
            'players': [
              {'userId': 'a', 'name': 'A'},
              {'userId': 'b', 'name': 'B'},
            ],
          },
        ));
      } else if (options.path.endsWith('/courts/1/manual-lineup')) {
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: response('Proposed'),
        ));
      } else if (options.path.endsWith('/matches/match-id/clear')) {
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: {
            'sessionStatus': 'PLAYING',
            'rotationVersion': 3,
            'serverTime': '2026-11-29T08:01:00Z',
            'courts': [
              {'courtNumber': 1, 'state': 'Empty', 'match': null},
            ],
            'players': [
              {'userId': 'a', 'name': 'A'},
              {'userId': 'b', 'name': 'B'},
            ],
          },
        ));
      } else {
        handler.next(options);
      }
    }));

    final repo = SessionOperationsRepositoryImpl(dio: dio);
    const pA = RotationPlayer(userId: 'a', fullName: 'A', skillLevel: 1);
    const pB = RotationPlayer(userId: 'b', fullName: 'B', skillLevel: 1);
    await repo.getRotation('s');

    final staged = await repo.movePlayer(
      sessionId: 's',
      payload: const DraggingPlayerPayload(player: pA),
      targetCourtMatchId: 'empty-1',
      targetTeam: 'A',
      targetSpotIndex: 0,
    );
    expect(staged.courts.single.teamA.single.userId, 'a');

    final assigned = await repo.movePlayer(
      sessionId: 's',
      payload: const DraggingPlayerPayload(player: pB),
      targetCourtMatchId: 'empty-1',
      targetTeam: 'B',
      targetSpotIndex: 0,
    );
    expect(assigned.courts.single.matchId, 'match-id');
    expect(calls, contains('PUT /api/v1/sessions/s/courts/1/manual-lineup'));

    final cleared = await repo.clearCourt(sessionId: 's', matchId: 'match-id');
    expect(cleared.courts.single.state, 'Empty');
    expect(calls, contains('POST /api/v1/sessions/s/matches/match-id/clear'));
  });
}
