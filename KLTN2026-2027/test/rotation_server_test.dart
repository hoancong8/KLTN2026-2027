import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/data/repositories/session_operations_repository_impl.dart';
import 'package:kltn2026_2027/data/dto/session/create_session_request_dto.dart';
import 'package:kltn2026_2027/data/dto/session/session_dto.dart';
import 'package:kltn2026_2027/data/mapper/session_mapper.dart';
import 'package:kltn2026_2027/domain/entities/session/session_rotation.dart';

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
}
