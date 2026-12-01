import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/ihub_protocol.dart';
import 'package:signalr_netcore/signalr_client.dart';
import '../../domain/entities/auth_token.dart';
import '../consts/app_config.dart';
import 'secure_storage_service.dart';

class RealtimeHubService {
  static RealtimeHubService? _instance;
  static RealtimeHubService get instance => _instance ??= RealtimeHubService._();

  RealtimeHubService._();

  HubConnection? _connection;
  String? _userId;
  Future<void> _transition = Future.value();
  final Set<String> _joinedSessionIds = {};
  final Map<String, int> _sessionJoinCounts = {};
  bool _intentionalStop = false;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  final _reputationController = StreamController<Map<String, dynamic>>.broadcast();
  final _reconnectedController = StreamController<void>.broadcast();

  Stream<Map<String, dynamic>> get onReputation => _reputationController.stream;
  Stream<void> get onReconnected => _reconnectedController.stream;

  Future<void> _serialize(Future<void> Function() action) {
    final next = _transition.then((_) => action());
    _transition = next.catchError((Object _) {});
    return next;
  }
  final _ledgerUpdatedController = StreamController<Map<String, dynamic>>.broadcast();
  final _rotationChangedController = StreamController<Map<String, dynamic>>.broadcast();
  final _bookingUpdatedController = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get onLedgerUpdated => _ledgerUpdatedController.stream;
  Stream<Map<String, dynamic>> get onRotationChanged => _rotationChangedController.stream;
  Stream<Map<String, dynamic>> get onBookingUpdated => _bookingUpdatedController.stream;

  bool get isConnected => _connection?.state == HubConnectionState.Connected;

  Future<void> start() => _serialize(_start);

  Future<void> _start() async {
    try {
      final token = await SecureStorageService.instance.getAuthToken();
      if (token == null || token.accessToken.isEmpty) return;
      if (_userId == token.userId && _connection?.state != HubConnectionState.Disconnected &&
          _connection != null) {
        return;
      }
      await _stop();
      _intentionalStop = false;
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _userId = token.userId;

      final hubUrl = '${AppConfig.baseUrl}/hubs/sessions';
      final headers = MessageHeaders();
      for (final entry in AppConfig.developmentTunnelHeaders.entries) {
        headers.setHeaderValue(entry.key, entry.value);
      }

      _connection = HubConnectionBuilder()
          .withUrl(
            hubUrl,
            options: HttpConnectionOptions(
              accessTokenFactory: () => _getValidAccessToken(),
              headers: headers,
            ),
          )
          .withAutomaticReconnect()
          .build();

      _connection?.on('LedgerUpdated', _handleLedgerUpdated);
      _connection?.on('RotationChanged', _handleRotationChanged);
      _connection?.on('MyMatchesChanged', _handleRotationChanged);
      _connection?.on('BookingUpdated', _handleBookingUpdated);
      _connection?.on('ReviewInvitation', (args) => _handleReputation(args, 'ReviewInvitationPush'));
      _connection?.on('ReputationUpdated', (args) => _handleReputation(args, 'ReputationUpdatedPush'));

      _connection?.onclose(({error}) {
        if (kDebugMode) {
          debugPrint('[RealtimeHubService] Connection closed: $error');
        }
        if (!_intentionalStop) {
          _scheduleReconnect();
        }
      });

      _connection?.onreconnected(({connectionId}) {
        _reconnectAttempt = 0;
        unawaited(_rejoinSessions());
        _reconnectedController.add(null);
        if (kDebugMode) {
          debugPrint('[RealtimeHubService] Reconnected: $connectionId');
        }
      });

      await _connection?.start();
      _reconnectAttempt = 0;
      if (_joinedSessionIds.isNotEmpty) {
        await _rejoinSessions();
        _reconnectedController.add(null);
      }
      if (kDebugMode) {
        debugPrint('[RealtimeHubService] SignalR Connected to $hubUrl');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[RealtimeHubService] Start failed: $e');
      }
      if (!_intentionalStop) {
        _scheduleReconnect();
      }
    }
  }

  void _scheduleReconnect() {
    if (_reconnectTimer != null || _userId == null) return;
    final delays = [2, 5, 10, 20];
    final delaySeconds = delays[_reconnectAttempt.clamp(0, delays.length - 1)];
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      _reconnectTimer = null;
      if (!_intentionalStop) {
        unawaited(start());
      }
    });
  }

  void _handleLedgerUpdated(List<Object?>? args) {
    if (args != null && args.isNotEmpty && args[0] is Map) {
      final data = Map<String, dynamic>.from(args[0] as Map);
      _ledgerUpdatedController.add(data);
    }
  }

  void _handleRotationChanged(List<Object?>? args) {
    if (args != null && args.isNotEmpty && args[0] is Map) {
      final data = Map<String, dynamic>.from(args[0] as Map);
      _rotationChangedController.add(data);
    }
  }

  void _handleBookingUpdated(List<Object?>? args) {
    if (args != null && args.isNotEmpty && args[0] is Map) {
      final data = Map<String, dynamic>.from(args[0] as Map);
      _bookingUpdatedController.add(data);
    }
  }

  Future<void> joinSession(String sessionId) async {
    if (sessionId.isEmpty) return;
    _sessionJoinCounts[sessionId] = (_sessionJoinCounts[sessionId] ?? 0) + 1;
    _joinedSessionIds.add(sessionId);
    if (!isConnected) {
      await start();
    } else {
      await _transition;
    }
    if (!isConnected || _connection == null) return;
    await _invokeJoinSession(sessionId);
  }

  Future<void> _invokeJoinSession(String sessionId) async {
    if (!isConnected || _connection == null) return;
    try {
      await _connection?.invoke('JoinSession', args: [sessionId]);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[RealtimeHubService] JoinSession failed: $e');
      }
    }
  }

  Future<void> _rejoinSessions() async {
    for (final sessionId in _joinedSessionIds.toList()) {
      await _invokeJoinSession(sessionId);
    }
  }

  void emitBookingUpdatedFromPush({
    required String sessionId,
    String userId = '',
    String action = 'PUSH_SYNC',
  }) {
    _bookingUpdatedController.add({
      'sessionId': sessionId,
      'userId': userId,
      'action': action,
    });
  }

  Future<void> leaveSession(String sessionId) async {
    final remaining = (_sessionJoinCounts[sessionId] ?? 1) - 1;
    if (remaining > 0) {
      _sessionJoinCounts[sessionId] = remaining;
      return;
    }
    _sessionJoinCounts.remove(sessionId);
    _joinedSessionIds.remove(sessionId);
    if (!isConnected || _connection == null) return;
    try {
      await _connection?.invoke('LeaveSession', args: [sessionId]);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[RealtimeHubService] LeaveSession failed: $e');
      }
    }
  }

  void _handleReputation(List<Object?>? args, String kind) {
    final data = args?.firstOrNull;
    if (data is Map) _reputationController.add({...Map<String, dynamic>.from(data), 'kind': kind});
  }

  static bool _isTokenExpiredOrExpiring(String token, {int bufferSeconds = 60}) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payloadString = utf8.decode(base64Url.decode(normalized));
      final Map<String, dynamic> payload = jsonDecode(payloadString);
      if (payload.containsKey('exp')) {
        final exp = payload['exp'];
        final expSeconds = exp is int ? exp : int.tryParse('$exp') ?? 0;
        final nowSeconds = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        return nowSeconds >= (expSeconds - bufferSeconds);
      }
    } catch (_) {}
    return false;
  }

  Future<String> _getValidAccessToken() async {
    final current = await SecureStorageService.instance.getAuthToken();
    if (current == null || current.accessToken.isEmpty) return '';

    if (_isTokenExpiredOrExpiring(current.accessToken) && current.refreshToken.isNotEmpty) {
      try {
        final dio = Dio(
          BaseOptions(
            baseUrl: AppConfig.baseUrl,
            headers: {
              'Content-Type': 'application/json',
              'FromMobile': 'true',
              ...AppConfig.developmentTunnelHeaders,
            },
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        final res = await dio.post(
          AppConfig.refreshToken,
          data: {'refreshToken': current.refreshToken},
          queryParameters: {
            'refreshToken': current.refreshToken,
            'accessToken': current.accessToken,
          },
          options: Options(
            headers: {'Authorization': 'Bearer ${current.accessToken}'},
          ),
        );
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data is Map<String, dynamic>
              ? (res.data['result'] ?? res.data)
              : res.data;
          final newAccessToken = (data['accessToken'] as String?) ?? '';
          final newRefreshToken = (data['refreshToken'] as String?) ?? current.refreshToken;
          if (newAccessToken.isNotEmpty) {
            final newToken = AuthToken(
              accessToken: newAccessToken,
              refreshToken: newRefreshToken,
              userId: current.userId,
            );
            await SecureStorageService.instance.saveAuthToken(newToken);
            if (kDebugMode) {
              debugPrint('[RealtimeHubService] Proactively refreshed access token for SignalR');
            }
            return newAccessToken;
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[RealtimeHubService] Token refresh in factory failed: $e');
        }
      }
    }

    return current.accessToken;
  }

  Future<void> stop() => _serialize(_stop);

  Future<void> _stop() async {
    _intentionalStop = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    final connection = _connection;
    _connection = null;
    _userId = null;
    try {
      await connection?.stop();
    } catch (_) {}
  }
}
