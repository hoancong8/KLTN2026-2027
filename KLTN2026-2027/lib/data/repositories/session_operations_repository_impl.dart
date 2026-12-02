// lib/data/repositories/session_operations_repository_impl.dart

import 'package:dio/dio.dart';
import '../../app/utils/app_exception_handler.dart';
import '../../domain/entities/payment/personal_fee.dart';
import '../../domain/entities/session/session_attendance.dart';
import '../../domain/entities/session/session_rotation.dart';
import '../../domain/entities/session/session_settlement.dart';
import '../../domain/enums/session_enums.dart';
import '../../domain/exceptions/app_exception.dart';
import '../../domain/repositories/session_operations_repository.dart';
import '../../domain/utils/gender_helper.dart';
import '../datasource/local/club_schedule_local_datasource.dart';
import '../dto/club/club_detail_dto.dart';
import '../../app/consts/app_config.dart';
import '../dto/payment/payment_dto.dart';
import '../dto/session/session_detail_dto.dart';
import '../dto/session/session_settlement_dto.dart';
import '../mapper/payment_mapper.dart';
import '../mapper/session_settlement_mapper.dart';

class SessionOperationsRepositoryImpl implements SessionOperationsRepository {
  final Dio dio;

  final Map<String, SessionAttendanceSnapshot> _attendanceCache = {};
  final Map<String, SessionRotationSnapshot> _rotationCache = {};
  final Map<String, SessionSettlement> _settlementCache = {};
  final Map<String, int> _sessionCourtCountCache = {};
  final Map<String, String> _sessionGroupIdCache = {};
  final Map<String, ThreePlayerMatchMode> _threePlayerModeCache = {};

  SessionOperationsRepositoryImpl({required this.dio});

  void setMockRotationSnapshot(String sessionId, SessionRotationSnapshot snapshot) {
    _rotationCache[sessionId] = snapshot;
  }

  static int _parseInt(dynamic value, {int defaultValue = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  static bool _parseBool(dynamic value, {bool defaultValue = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase().trim();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return defaultValue;
  }

  static AppException _extractDioException(DioException e, {String? defaultMessage}) {
    final handled = AppExceptionHandler.handle(e);
    final data = e.response?.data;
    if (data is Map) {
      final err = data['error'] ?? data;
      if (err is Map) {
        final code = err['code']?.toString() ?? '';
        final detail = err['detail']?.toString() ?? err['message']?.toString();
        if (code == 'Settlement.InvalidParticipants') {
          return AppException(
            message: detail?.isNotEmpty == true
                ? detail!
                : 'Buổi chơi chưa có hội viên nào điểm danh (Check-in ra sân). Vui lòng điểm danh trước khi ghi nhận chi phí.',
            originalError: e,
          );
        }
        if (code == 'Settlement.PolicyRequired') {
          return AppException(
            message: 'Câu lạc bộ chưa thiết lập biểu phí. Vui lòng vào Cài đặt CLB -> Biểu phí để cấu hình trước khi ghi nhận chi phí.',
            originalError: e,
          );
        }
        if (code == 'Settlement.MonthlyExpiryRequired') {
          return AppException(
            message: detail?.isNotEmpty == true
                ? detail!
                : 'Hội viên tháng chưa có ngày hết hạn được xác nhận. Vui lòng kiểm tra lại thông tin hội viên.',
            originalError: e,
          );
        }
        if (code == 'Settlement.FeeNotFound') {
          return AppException(
            message: 'Khoản thu của hội viên chưa được tạo. Vui lòng bấm "Ghi nhận chi phí và tạo khoản thu" trước.',
            originalError: e,
          );
        }
        if (code == 'Settlement.Exempt') {
          return AppException(
            message: 'Khoản thu 0 đ hoặc được miễn thu, không cần xác nhận thanh toán.',
            originalError: e,
          );
        }
        if (code == 'Settlement.ApprovalRequired') {
          return AppException(
            message: 'Hãy ghi nhận chi phí và phát hành khoản thu trước khi kết thúc buổi chơi.',
            originalError: e,
          );
        }
        if (detail != null && detail.trim().isNotEmpty) {
          return AppException(
            message: detail.trim(),
            originalError: e,
          );
        }
      }
    }
    final raw = handled.message;
    final isTechnical = raw != null &&
        (raw.contains('DioException') ||
            raw.contains('RequestOptions') ||
            raw.contains('validateStatus') ||
            raw.contains('status code of'));
    if (!isTechnical &&
        raw?.isNotEmpty == true &&
        raw != 'Đã xảy ra lỗi không xác định') {
      return handled;
    }
    if (e.response?.statusCode == 409) {
      return AppException(
        message: defaultMessage ?? 'Đội hình hoặc phiên điều phối đã có thay đổi. Hệ thống đã tự động cập nhật.',
        originalError: e,
      );
    }
    return AppException(
      message: defaultMessage ?? 'Lỗi máy chủ (${e.response?.statusCode}).',
      originalError: e,
    );
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    if (str.isEmpty) return null;
    return DateTime.tryParse(str)?.toLocal();
  }

  static Map<String, dynamic>? _extractMapPayload(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['result'] is Map) {
        return Map<String, dynamic>.from(raw['result'] as Map);
      }
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return raw;
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['result'] is Map) {
        return Map<String, dynamic>.from(map['result'] as Map);
      }
      if (map['data'] is Map) {
        return Map<String, dynamic>.from(map['data'] as Map);
      }
      return map;
    }
    return null;
  }

  static String _normalizeAttendanceStatus(dynamic rawStatus, {bool hasCheckinAt = false}) {
    final normalized = rawStatus?.toString().trim().toUpperCase() ?? '';
    if (normalized == '4' || normalized == 'CHECKED_IN') {
      return 'CHECKED_IN';
    }
    if (normalized == '5' || normalized == 'NO_SHOW') {
      return 'NO_SHOW';
    }
    if (normalized == '2' || normalized == 'WAITING') {
      return 'WAITING';
    }
    if (normalized == '3' || normalized == 'ABSENT') {
      return 'ABSENT';
    }
    if (hasCheckinAt) {
      return 'CHECKED_IN';
    }
    return 'CONFIRMED';
  }

  static bool _isConfirmedParticipantStatus(String normalizedStatus) {
    return normalizedStatus == 'CONFIRMED' ||
        normalizedStatus == 'CHECKED_IN' ||
        normalizedStatus == 'NO_SHOW';
  }

  SessionAttendanceSnapshot _parseAttendanceSnapshot(
    Map<String, dynamic> payload, {
    required String fallbackSessionId,
  }) {
    final existingCache = _attendanceCache[fallbackSessionId];
    final localWalkIns = existingCache?.players.where((p) => p.isWalkIn).toList() ?? const <AttendancePlayer>[];

    final rawPlayers = payload['players'];
    final parsedPlayers = <AttendancePlayer>[];
    final seenUserIds = <String>{};

    if (rawPlayers is List) {
      for (final item in rawPlayers) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final checkinAt = _parseDateTime(map['checkinAt']);
        final status = _normalizeAttendanceStatus(map['status'], hasCheckinAt: checkinAt != null);
        if (!_isConfirmedParticipantStatus(status)) {
          continue;
        }
        final userId = map['userId']?.toString() ?? '';
        if (userId.isEmpty) continue;
        seenUserIds.add(userId);
        final skill = SkillLevel.fromString(map['skillLevel']);
        final fullName = map['fullName']?.toString() ?? '';
        final rawGender = map['gender']?.toString();
        final isFemale = GenderHelper.isFemale(genderString: rawGender, fullName: fullName);
        final gender = isFemale ? 'FEMALE' : 'MALE';
        final rawRole = map['roleName']?.toString() ?? map['role']?.toString() ?? map['priceType']?.toString() ?? '';
        final role = rawRole.isNotEmpty ? rawRole : 'MEMBER_DAILY';
        parsedPlayers.add(
          AttendancePlayer(
            userId: userId,
            bookingId: map['bookingId']?.toString() ?? '',
            fullName: fullName,
            avatarUrl: map['avatarUrl']?.toString(),
            status: status,
            checkinAt: status == 'CHECKED_IN' ? checkinAt : null,
            bookedAt: _parseDateTime(map['bookedAt']) ??
                _parseDateTime(map['attendanceMarkedAt']) ??
                DateTime.now(),
            skillLevel: skill.level,
            isReady: _parseBool(map['isReady'], defaultValue: status == 'CHECKED_IN'),
            gender: gender,
            roleName: role,
          ),
        );
      }
    }

    for (final walkIn in localWalkIns) {
      if (!seenUserIds.contains(walkIn.userId)) {
        parsedPlayers.add(walkIn);
      }
    }

    final startTime = _parseDateTime(payload['startTime']) ??
        existingCache?.startTime ??
        DateTime.now().subtract(const Duration(minutes: 15));
    final endTime = _parseDateTime(payload['endTime']) ??
        existingCache?.endTime ??
        DateTime.now().add(const Duration(hours: 2));
    final presentCount = parsedPlayers.where((p) => p.isCheckedIn).length;
    final noShowCount = parsedPlayers.where((p) => p.isNoShow).length;
    final notArrivedCount = parsedPlayers.where((p) => p.isNotArrived).length;
    final readyCount = parsedPlayers.where((p) => p.isCheckedIn && p.isReady).length;
    final now = DateTime.now();
    final defaultCanEdit =
        now.isAfter(startTime.subtract(const Duration(hours: 1))) && now.isBefore(endTime);
    final canEdit = payload.containsKey('canEdit')
        ? _parseBool(payload['canEdit'], defaultValue: defaultCanEdit)
        : defaultCanEdit;
    final canStartRotation = payload.containsKey('canStartRotation')
        ? _parseBool(payload['canStartRotation'])
        : presentCount >= 2;

    return SessionAttendanceSnapshot(
      sessionId: payload['sessionId']?.toString() ?? fallbackSessionId,
      groupId: payload['groupId']?.toString() ?? existingCache?.groupId ?? '',
      startTime: startTime,
      endTime: endTime,
      maxPlayers: _parseInt(payload['maxPlayers'], defaultValue: existingCache?.maxPlayers ?? 12),
      presentCount: presentCount,
      notArrivedCount: notArrivedCount,
      noShowCount: noShowCount,
      waitlistCount: _parseInt(payload['waitlistCount'], defaultValue: existingCache?.waitlistCount ?? 0),
      readyCount: readyCount,
      canEdit: canEdit,
      canStartRotation: canStartRotation,
      attendanceCompletedAt:
          _parseDateTime(payload['attendanceCompletedAt']) ?? existingCache?.attendanceCompletedAt,
      attendanceCompletedBy:
          payload['attendanceCompletedBy']?.toString() ?? existingCache?.attendanceCompletedBy,
      players: parsedPlayers,
    );
  }

  Future<SessionAttendanceSnapshot?> _buildAttendanceFromSessionDetail(String sessionId) async {
    try {
      final res = await dio.get('/api/v1/sessions/$sessionId');
      if (res.statusCode != 200 || res.data == null) return null;
      final payload = _extractMapPayload(res.data);
      if (payload == null) return null;

      final detailDto = SessionDetailDto.fromJson(payload);
      final existingCache = _attendanceCache[sessionId];
      final cachedByUser = <String, AttendancePlayer>{
        if (existingCache != null)
          for (final p in existingCache.players) p.userId: p,
      };

      final players = <AttendancePlayer>[];
      final seenUserIds = <String>{};

      for (final booking in detailDto.confirmedPlayers) {
        final checkinAt = _parseDateTime(booking.checkinAt);
        final statusFromDetail = _normalizeAttendanceStatus(
          booking.status,
          hasCheckinAt: checkinAt != null,
        );
        if (!_isConfirmedParticipantStatus(statusFromDetail)) {
          continue;
        }
        seenUserIds.add(booking.userId);
        final cached = cachedByUser[booking.userId];
        final effectiveStatus = cached != null && (cached.isCheckedIn || cached.isNoShow)
            ? cached.status
            : statusFromDetail;
        final effectiveCheckinAt = effectiveStatus == 'CHECKED_IN'
            ? (checkinAt ?? cached?.checkinAt)
            : null;
        final skill = SkillLevel.fromString(booking.skillLevel);
        final isFemale = GenderHelper.isFemale(explicitGender: booking.gender, fullName: booking.fullName);
        final gender = isFemale ? 'FEMALE' : 'MALE';

        players.add(
          AttendancePlayer(
            userId: booking.userId,
            bookingId: booking.bookingId,
            fullName: booking.fullName,
            avatarUrl: booking.avatarUrl,
            status: effectiveStatus,
            checkinAt: effectiveCheckinAt,
            bookedAt: _parseDateTime(booking.bookedAt) ?? DateTime.now(),
            skillLevel: skill.level,
            isReady: effectiveStatus == 'CHECKED_IN',
            gender: gender,
            roleName: 'MEMBER_DAILY',
          ),
        );
      }

      if (existingCache != null) {
        for (final walkIn in existingCache.players.where((p) => p.isWalkIn)) {
          if (!seenUserIds.contains(walkIn.userId)) {
            players.add(walkIn);
          }
        }
      }

      final groupId = detailDto.session.groupId;
      _sessionGroupIdCache[sessionId] = groupId;
      final rawCourtCount = detailDto.session.courtCount;
      final defaults = ClubScheduleLocalDatasource.getDefaultsSync(groupId);
      final effectiveCourtCount = rawCourtCount > 0
          ? rawCourtCount
          : (defaults.courtCount > 0 ? defaults.courtCount : 1);
      _sessionCourtCountCache[sessionId] = effectiveCourtCount;

      final startTime = _parseDateTime(detailDto.session.startTime) ??
          DateTime.now().subtract(const Duration(minutes: 15));
      final endTime = _parseDateTime(detailDto.session.endTime) ??
          DateTime.now().add(const Duration(hours: 2));
      final sessionStatus = SessionStatus.fromString(detailDto.session.status);
      final now = DateTime.now();
      final isEditableStatus = sessionStatus == SessionStatus.open ||
          sessionStatus == SessionStatus.locked ||
          sessionStatus == SessionStatus.playing;
      final isWithinWindow =
          now.isAfter(startTime.subtract(const Duration(hours: 1))) && now.isBefore(endTime);
      final canEdit = isEditableStatus && (isWithinWindow || sessionStatus == SessionStatus.playing);

      final presentCount = players.where((p) => p.isCheckedIn).length;
      final noShowCount = players.where((p) => p.isNoShow).length;
      final notArrivedCount = players.where((p) => p.isNotArrived).length;

      return SessionAttendanceSnapshot(
        sessionId: detailDto.session.id.isNotEmpty ? detailDto.session.id : sessionId,
        groupId: detailDto.session.groupId,
        startTime: startTime,
        endTime: endTime,
        maxPlayers: detailDto.session.maxPlayers > 0 ? detailDto.session.maxPlayers : 12,
        presentCount: presentCount,
        notArrivedCount: notArrivedCount,
        noShowCount: noShowCount,
        waitlistCount: detailDto.waitingQueue.isNotEmpty
            ? detailDto.waitingQueue.length
            : detailDto.session.waitingCount,
        readyCount: presentCount,
        canEdit: canEdit,
        canStartRotation: presentCount >= 2,
        attendanceCompletedAt: existingCache?.attendanceCompletedAt,
        attendanceCompletedBy: existingCache?.attendanceCompletedBy,
        players: players,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SessionAttendanceSnapshot> getAttendance(String sessionId) async {
    try {
      final res = await dio.get('/api/v1/sessions/$sessionId/attendance');
      if (res.statusCode == 200 && res.data != null) {
        final payload = _extractMapPayload(res.data);
        if (payload != null) {
          final snapshot = _parseAttendanceSnapshot(payload, fallbackSessionId: sessionId);
          _attendanceCache[sessionId] = snapshot;
          return snapshot;
        }
      }
    } catch (_) {}

    final fromDetail = await _buildAttendanceFromSessionDetail(sessionId);
    if (fromDetail != null) {
      _attendanceCache[sessionId] = fromDetail;
      return fromDetail;
    }

    if (_attendanceCache.containsKey(sessionId)) {
      return _attendanceCache[sessionId]!;
    }

    final emptySnapshot = SessionAttendanceSnapshot(
      sessionId: sessionId,
      groupId: '',
      startTime: DateTime.now(),
      endTime: DateTime.now().add(const Duration(hours: 2)),
      maxPlayers: 12,
      presentCount: 0,
      notArrivedCount: 0,
      noShowCount: 0,
      waitlistCount: 0,
      readyCount: 0,
      canEdit: true,
      canStartRotation: false,
      players: const [],
    );
    _attendanceCache[sessionId] = emptySnapshot;
    return emptySnapshot;
  }

  @override
  Future<SessionAttendanceSnapshot> updateAttendanceStatus({
    required String sessionId,
    required String userId,
    required String status,
  }) async {
    try {
      final res = await dio.put(
        '/api/v1/sessions/$sessionId/attendance/$userId',
        data: {'status': status},
      );
      if (res.statusCode == 200 && res.data != null) {
        final payload = _extractMapPayload(res.data);
        if (payload != null) {
          final snapshot = _parseAttendanceSnapshot(payload, fallbackSessionId: sessionId);
          _attendanceCache[sessionId] = snapshot;
          _syncRotationWithAttendance(sessionId);
          return snapshot;
        }
      }
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Lỗi điểm danh từ máy chủ (${e.response?.statusCode}).');
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(message: e.toString(), originalError: e);
    }

    final current = _attendanceCache[sessionId] ?? await getAttendance(sessionId);
    final updatedPlayers = current.players.map((p) {
      if (p.userId == userId) {
        final isCheckIn = status == 'CHECKED_IN';
        return p.copyWith(
          status: status,
          checkinAt: isCheckIn ? DateTime.now() : null,
          clearCheckinAt: !isCheckIn,
          isReady: isCheckIn,
        );
      }
      return p;
    }).toList();

    final present = updatedPlayers.where((p) => p.isCheckedIn).length;
    final noShow = updatedPlayers.where((p) => p.isNoShow).length;
    final notArrived = updatedPlayers.where((p) => p.isNotArrived).length;

    final updated = SessionAttendanceSnapshot(
      sessionId: current.sessionId,
      groupId: current.groupId,
      startTime: current.startTime,
      endTime: current.endTime,
      maxPlayers: current.maxPlayers,
      presentCount: present,
      notArrivedCount: notArrived,
      noShowCount: noShow,
      waitlistCount: current.waitlistCount,
      readyCount: present,
      canEdit: current.canEdit,
      canStartRotation: present >= 2,
      attendanceCompletedAt: current.attendanceCompletedAt,
      attendanceCompletedBy: current.attendanceCompletedBy,
      players: updatedPlayers,
    );
    _attendanceCache[sessionId] = updated;
    _syncRotationWithAttendance(sessionId);
    return updated;
  }

  @override
  Future<SessionAttendanceSnapshot> addWalkIn({
    required String sessionId,
    required String fullName,
    String? phoneNumber,
  }) async {
    try {
      final res = await dio.post('/api/v1/sessions/$sessionId/attendance/walk-ins', data: {
        'fullName': fullName,
        'phoneNumber': phoneNumber,
      });
      if (res.statusCode == 200 && res.data != null) {
        final payload = _extractMapPayload(res.data);
        if (payload != null) {
          final snapshot = _parseAttendanceSnapshot(payload, fallbackSessionId: sessionId);
          _attendanceCache[sessionId] = snapshot;
          _syncRotationWithAttendance(sessionId);
          return snapshot;
        }
      }
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Lỗi điểm danh từ máy chủ (${e.response?.statusCode}).');
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(message: e.toString(), originalError: e);
    }

    final current = _attendanceCache[sessionId] ?? await getAttendance(sessionId);
    final newPlayer = AttendancePlayer(
      userId: 'walkin-${DateTime.now().millisecondsSinceEpoch}',
      bookingId: 'bk-walkin-${DateTime.now().millisecondsSinceEpoch}',
      fullName: '$fullName (Khách)',
      status: 'CHECKED_IN',
      checkinAt: DateTime.now(),
      bookedAt: DateTime.now(),
      skillLevel: 3,
      isReady: true,
      isWalkIn: true,
    );

    final updatedPlayers = [...current.players, newPlayer];
    final present = updatedPlayers.where((p) => p.isCheckedIn).length;
    final noShow = updatedPlayers.where((p) => p.isNoShow).length;
    final notArrived = updatedPlayers.where((p) => p.isNotArrived).length;

    final updated = SessionAttendanceSnapshot(
      sessionId: current.sessionId,
      groupId: current.groupId,
      startTime: current.startTime,
      endTime: current.endTime,
      maxPlayers: current.maxPlayers,
      presentCount: present,
      notArrivedCount: notArrived,
      noShowCount: noShow,
      waitlistCount: current.waitlistCount,
      readyCount: present,
      canEdit: current.canEdit,
      canStartRotation: present >= 2,
      attendanceCompletedAt: current.attendanceCompletedAt,
      attendanceCompletedBy: current.attendanceCompletedBy,
      players: updatedPlayers,
    );
    _attendanceCache[sessionId] = updated;
    _syncRotationWithAttendance(sessionId);
    return updated;
  }

  @override
  Future<SessionAttendanceSnapshot> completeAttendance(String sessionId) async {
    try {
      final res = await dio.post('/api/v1/sessions/$sessionId/attendance/complete');
      if (res.statusCode == 200 && res.data != null) {
        final payload = _extractMapPayload(res.data);
        if (payload != null) {
          final snapshot = _parseAttendanceSnapshot(payload, fallbackSessionId: sessionId);
          _attendanceCache[sessionId] = snapshot;
          return snapshot;
        }
      }
    } catch (_) {}

    final current = _attendanceCache[sessionId] ?? await getAttendance(sessionId);
    final updated = SessionAttendanceSnapshot(
      sessionId: current.sessionId,
      groupId: current.groupId,
      startTime: current.startTime,
      endTime: current.endTime,
      maxPlayers: current.maxPlayers,
      presentCount: current.presentCount,
      notArrivedCount: current.notArrivedCount,
      noShowCount: current.noShowCount,
      waitlistCount: current.waitlistCount,
      readyCount: current.readyCount,
      canEdit: current.canEdit,
      canStartRotation: current.presentCount >= 2,
      attendanceCompletedAt: DateTime.now(),
      attendanceCompletedBy: 'Host',
      players: current.players,
    );
    _attendanceCache[sessionId] = updated;
    return updated;
  }

  // ==========================================
  // FR15 - FR17 / UC13: Điều phối xoay tua sân
  // ==========================================

  RotationPlayer _toRotationPlayer(AttendancePlayer p, {int restSeconds = 0}) {
    return RotationPlayer(
      userId: p.userId,
      fullName: p.fullName,
      avatarUrl: p.avatarUrl,
      skillLevel: p.skillLevel,
      restSecondsLeft: restSeconds,
    );
  }

  (List<RotationPlayer>, List<RotationPlayer>) _balanceTeams(List<RotationPlayer> four) {
    if (four.length == 2) {
      return ([four[0]], [four[1]]);
    }
    if (four.length == 3) {
      final p0 = four[0];
      final p1 = four[1];
      final p2 = four[2];
      final d0 = ((p1.skillLevel + p2.skillLevel) - p0.skillLevel).abs();
      final d1 = ((p0.skillLevel + p2.skillLevel) - p1.skillLevel).abs();
      final d2 = ((p0.skillLevel + p1.skillLevel) - p2.skillLevel).abs();

      if (d0 <= d1 && d0 <= d2) {
        return ([p1, p2], [p0]);
      } else if (d1 <= d0 && d1 <= d2) {
        return ([p0, p2], [p1]);
      } else {
        return ([p0, p1], [p2]);
      }
    }
    if (four.length < 4) {
      final mid = four.length ~/ 2;
      return (four.sublist(0, mid), four.sublist(mid));
    }
    final p0 = four[0];
    final p1 = four[1];
    final p2 = four[2];
    final p3 = four[3];

    final diff1 = ((p0.skillLevel + p1.skillLevel) - (p2.skillLevel + p3.skillLevel)).abs();
    final diff2 = ((p0.skillLevel + p2.skillLevel) - (p1.skillLevel + p3.skillLevel)).abs();
    final diff3 = ((p0.skillLevel + p3.skillLevel) - (p1.skillLevel + p2.skillLevel)).abs();

    if (diff1 <= diff2 && diff1 <= diff3) {
      return ([p0, p1], [p2, p3]);
    } else if (diff2 <= diff1 && diff2 <= diff3) {
      return ([p0, p2], [p1, p3]);
    } else {
      return ([p0, p3], [p1, p2]);
    }
  }

  int _getCourtCountSync(String sessionId) {
    if (_sessionCourtCountCache.containsKey(sessionId) && _sessionCourtCountCache[sessionId]! > 0) {
      return _sessionCourtCountCache[sessionId]!;
    }
    final attendance = _attendanceCache[sessionId];
    final groupId = attendance?.groupId ?? _sessionGroupIdCache[sessionId] ?? '';
    if (groupId.isNotEmpty) {
      final defaults = ClubScheduleLocalDatasource.getDefaultsSync(groupId);
      if (defaults.courtCount > 0) {
        _sessionCourtCountCache[sessionId] = defaults.courtCount;
        return defaults.courtCount;
      }
    }
    return 1;
  }

  SessionRotationSnapshot _buildRotationFromCheckedIn(
    String sessionId,
    List<AttendancePlayer> checkedIn, {
    int? courtCount,
    ThreePlayerMatchMode? threePlayerMode,
  }) {
    final mode = threePlayerMode ?? _threePlayerModeCache[sessionId] ?? ThreePlayerMatchMode.twoVsOne;
    final courts = <CourtMatch>[];
    final queue = <RotationPlayer>[];
    final totalCourts = (courtCount != null && courtCount > 0) ? courtCount : _getCourtCountSync(sessionId);

    int assignedPlayerIndex = 0;
    for (int courtIndex = 1; courtIndex <= totalCourts; courtIndex++) {
      final remaining = checkedIn.skip(assignedPlayerIndex).toList();
      List<RotationPlayer>? selected;
      if (remaining.length >= 4) {
        selected = remaining.take(4).map((p) => _toRotationPlayer(p)).toList();
        assignedPlayerIndex += 4;
      } else if (remaining.length == 3) {
        if (mode == ThreePlayerMatchMode.twoVsOne) {
          selected = remaining.take(3).map((p) => _toRotationPlayer(p)).toList();
          assignedPlayerIndex += 3;
        } else {
          selected = remaining.take(2).map((p) => _toRotationPlayer(p)).toList();
          assignedPlayerIndex += 2;
        }
      } else if (remaining.length == 2) {
        selected = remaining.take(2).map((p) => _toRotationPlayer(p)).toList();
        assignedPlayerIndex += 2;
      }

      if (selected != null && selected.isNotEmpty) {
        final balanced = _balanceTeams(selected);
        courts.add(CourtMatch(
          matchId: 'match-0$courtIndex-$sessionId',
          courtNumber: courtIndex,
          state: 'Proposed',
          startedAt: null,
          teamA: balanced.$1,
          teamB: balanced.$2,
        ));
      } else {
        courts.add(CourtMatch(
          matchId: 'match-0$courtIndex-$sessionId',
          courtNumber: courtIndex,
          state: 'Empty',
          teamA: const [],
          teamB: const [],
        ));
      }
    }

    if (assignedPlayerIndex < checkedIn.length) {
      queue.addAll(checkedIn.skip(assignedPlayerIndex).map((p) => _toRotationPlayer(p)));
    }

    final readyCount = queue.where((p) => !p.isResting).length;
    final coolingCount = queue.where((p) => p.isResting).length;

    final snapshot = SessionRotationSnapshot(
      sessionId: sessionId,
      sessionStatus: 'PLAYING',
      rotationVersion: 1,
      serverTime: DateTime.now(),
      rotationStartedAt: DateTime.now().subtract(const Duration(minutes: 10)),
      canInitialize: false,
      canGenerateProposals: true,
      readyCandidateCount: readyCount,
      coolingDownCount: coolingCount,
      courts: courts,
      queuePlayers: queue,
      threePlayerMode: mode,
    );

    _rotationCache[sessionId] = snapshot;
    return snapshot;
  }

  SessionRotationSnapshot _syncRotationWithAttendance(
    String sessionId, {
    int? courtCount,
    ThreePlayerMatchMode? threePlayerMode,
  }) {
    final mode = threePlayerMode ?? _threePlayerModeCache[sessionId] ?? ThreePlayerMatchMode.twoVsOne;
    final totalCourts = (courtCount != null && courtCount > 0) ? courtCount : _getCourtCountSync(sessionId);
    final attendance = _attendanceCache[sessionId];
    if (attendance == null) {
      return _buildRotationFromCheckedIn(sessionId, const [], courtCount: totalCourts, threePlayerMode: mode);
    }

    final checkedInPlayers = attendance.players.where((p) => p.isCheckedIn).toList();
    final checkedInMap = {for (final p in checkedInPlayers) p.userId: p};

    final currentRotation = _rotationCache[sessionId];
    if (currentRotation == null) {
      return _buildRotationFromCheckedIn(sessionId, checkedInPlayers, courtCount: totalCourts, threePlayerMode: mode);
    }

    final updatedCourts = <CourtMatch>[];
    final freedPlayers = <RotationPlayer>[];

    for (final court in currentRotation.courts) {
      if (court.courtNumber > totalCourts) {
        for (final p in [...court.teamA, ...court.teamB]) {
          if (checkedInMap.containsKey(p.userId)) {
            freedPlayers.add(p);
          }
        }
        continue;
      }
      if (court.isPlaying) {
        updatedCourts.add(court);
      } else if (court.isProposed) {
        final allCourtPlayers = [...court.teamA, ...court.teamB];
        final allStillCheckedIn = allCourtPlayers.every((p) => checkedInMap.containsKey(p.userId));
        if (allStillCheckedIn) {
          updatedCourts.add(court);
        } else {
          for (final p in allCourtPlayers) {
            if (checkedInMap.containsKey(p.userId)) {
              freedPlayers.add(p);
            }
          }
          updatedCourts.add(CourtMatch(
            matchId: court.matchId,
            courtNumber: court.courtNumber,
            state: 'Empty',
            teamA: const [],
            teamB: const [],
          ));
        }
      } else {
        updatedCourts.add(court);
      }
    }

    final existingCourtNumbers = updatedCourts.map((c) => c.courtNumber).toSet();
    for (int i = 1; i <= totalCourts; i++) {
      if (!existingCourtNumbers.contains(i)) {
        updatedCourts.add(CourtMatch(
          matchId: 'match-0$i-$sessionId',
          courtNumber: i,
          state: 'Empty',
          teamA: const [],
          teamB: const [],
        ));
      }
    }
    updatedCourts.sort((a, b) => a.courtNumber.compareTo(b.courtNumber));

    final userIdsOnCourt = <String>{};
    for (final c in updatedCourts) {
      if (c.isPlaying || c.isProposed) {
        for (final p in c.teamA) {
          userIdsOnCourt.add(p.userId);
        }
        for (final p in c.teamB) {
          userIdsOnCourt.add(p.userId);
        }
      }
    }

    final newQueue = <RotationPlayer>[];
    final queuedUserIds = <String>{};

    for (final p in [...currentRotation.queuePlayers, ...freedPlayers]) {
      if (checkedInMap.containsKey(p.userId) && !userIdsOnCourt.contains(p.userId) && !queuedUserIds.contains(p.userId)) {
        newQueue.add(p);
        queuedUserIds.add(p.userId);
      }
    }

    for (final p in checkedInPlayers) {
      if (!userIdsOnCourt.contains(p.userId) && !queuedUserIds.contains(p.userId)) {
        newQueue.add(_toRotationPlayer(p));
        queuedUserIds.add(p.userId);
      }
    }

    final finalCourts = List<CourtMatch>.from(updatedCourts);

    final readyCount = newQueue.where((p) => !p.isResting).length;
    final coolingCount = newQueue.where((p) => p.isResting).length;

    final snapshot = SessionRotationSnapshot(
      sessionId: sessionId,
      sessionStatus: 'PLAYING',
      rotationVersion: currentRotation.rotationVersion + 1,
      serverTime: DateTime.now(),
      rotationStartedAt: currentRotation.rotationStartedAt ?? DateTime.now(),
      canInitialize: false,
      canGenerateProposals: true,
      readyCandidateCount: readyCount,
      coolingDownCount: coolingCount,
      courts: finalCourts,
      queuePlayers: newQueue,
      threePlayerMode: mode,
    );

    _rotationCache[sessionId] = snapshot;
    return snapshot;
  }

  int _parseSkillLevel(dynamic val) {
    if (val == null) return 3;
    if (val is num) return val.toInt();
    final s = val.toString().toUpperCase().trim();
    if (s == 'NB' || s == '1') return 1;
    if (s == 'BEGINNER' || s == '2') return 2;
    if (s == 'INTERMEDIATE' || s == '3') return 3;
    if (s == 'ADVANCED' || s == '4') return 4;
    if (s == 'PRO' || s == '5') return 5;
    return int.tryParse(s) ?? 3;
  }

  SessionRotationSnapshot _rotationFromResponse(String sessionId, dynamic raw) {
    final data = _extractMapPayload(raw);
    if (data == null) throw AppException(message: 'Dữ liệu điều phối không hợp lệ.');
    final now = _parseDateTime(data['serverTime'] ?? data['ServerTime']) ?? DateTime.now().toUtc();
    RotationPlayer player(Map<String, dynamic> p) {
      final eligibleAt = _parseDateTime(p['eligibleAgainAt'] ?? p['EligibleAgainAt']);
      return RotationPlayer(
        userId: '${p['userId'] ?? p['UserId'] ?? ''}',
        fullName: '${p['name'] ?? p['Name'] ?? ''}',
        skillLevel: _parseSkillLevel(p['skillLevel'] ?? p['SkillLevel']),
        lastFinishedAt: _parseDateTime(p['lastMatchEndAt'] ?? p['LastMatchEndAt']),
        restSecondsLeft: eligibleAt != null && eligibleAt.isAfter(now)
            ? eligibleAt.difference(now).inSeconds
            : _parseInt(p['restSecondsLeft'] ?? p['RestSecondsLeft']),
        isPaused: _parseBool(p['isRotationPaused'] ?? p['IsRotationPaused']),
      );
    }

    final courts = <CourtMatch>[];
    final assigned = <String>{};
    final rawCourts = (data['courts'] ?? data['Courts']) as List? ?? [];
    for (final item in rawCourts) {
      if (item is! Map) continue;
      final court = Map<String, dynamic>.from(item);
      final rawMatch = court['match'] ?? court['Match'];
      final match = rawMatch is Map ? Map<String, dynamic>.from(rawMatch) : null;
      final teamA = <RotationPlayer>[];
      final teamB = <RotationPlayer>[];
      final rawPlayers = (match?['players'] ?? match?['Players']) as List? ?? [];
      for (final pItem in rawPlayers) {
        if (pItem is! Map) continue;
        final p = Map<String, dynamic>.from(pItem);
        final parsed = player(p);
        if (parsed.userId.isNotEmpty) {
          assigned.add(parsed.userId.toLowerCase());
        }
        final teamRaw = p['team'] ?? p['Team'] ?? p['sideTeam'] ?? p['SideTeam'];
        final teamStr = teamRaw?.toString().toUpperCase().trim() ?? '';
        final isTeamB = teamStr.endsWith('B') ||
            teamStr == '2' ||
            teamStr == 'TEAM_B' ||
            teamStr == 'TEAMB' ||
            teamStr == 'B';
        final isTeamA = teamStr.endsWith('A') ||
            teamStr == '1' ||
            teamStr == 'TEAM_A' ||
            teamStr == 'TEAMA' ||
            teamStr == 'A';
        if (isTeamB) {
          teamB.add(parsed);
        } else if (isTeamA) {
          teamA.add(parsed);
        } else {
          if (teamA.length <= teamB.length) {
            teamA.add(parsed);
          } else {
            teamB.add(parsed);
          }
        }
      }
      final courtNum = _parseInt(court['courtNumber'] ?? court['CourtNumber'], defaultValue: 1);
      final matchId = '${match?['matchId'] ?? match?['MatchId'] ?? ''}';
      courts.add(CourtMatch(
        matchId: matchId.isNotEmpty ? matchId : 'empty-$courtNum',
        courtNumber: courtNum,
        state: '${court['state'] ?? court['State'] ?? (match != null ? 'Proposed' : 'Empty')}',
        startedAt: _parseDateTime(match?['timeStart'] ?? match?['TimeStart']),
        teamA: teamA,
        teamB: teamB,
        isManualSwapped: _parseBool(match?['hasManualIntervention'] ?? match?['HasManualIntervention']),
      ));
    }

    final rawPlayers = (data['players'] ?? data['Players']) as List? ?? [];
    final queue = rawPlayers
        .whereType<Map>()
        .map((p) => player(Map<String, dynamic>.from(p)))
        .where((p) => !assigned.contains(p.userId.toLowerCase()))
        .toList();

    final modeVal = _parseInt(data['playersPerTeam'] ?? data['PlayersPerTeam'], defaultValue: 2);
    final snapshot = SessionRotationSnapshot(
      sessionId: sessionId,
      sessionStatus: '${data['sessionStatus'] ?? data['SessionStatus'] ?? 'PLAYING'}',
      rotationVersion: _parseInt(data['rotationVersion'] ?? data['RotationVersion'], defaultValue: 1),
      serverTime: now,
      rotationStartedAt: _parseDateTime(data['rotationStartedAt'] ?? data['RotationStartedAt']),
      canInitialize: _parseBool(data['canInitialize'] ?? data['CanInitialize']),
      canGenerateProposals: _parseBool(data['canGenerateProposals'] ?? data['CanGenerateProposals']),
      reason: (data['reason'] ?? data['Reason'])?.toString(),
      minRestMinutes: _parseInt(data['minRestMinutes'] ?? data['MinRestMinutes'], defaultValue: 5),
      readyCandidateCount: _parseInt(data['readyCandidateCount'] ?? data['ReadyCandidateCount']),
      coolingDownCount: _parseInt(data['coolingDownCount'] ?? data['CoolingDownCount']),
      courts: courts,
      queuePlayers: queue,
      threePlayerMode: _threePlayerModeCache[sessionId] ??
          (modeVal == 1 ? ThreePlayerMatchMode.singlesRotation : ThreePlayerMatchMode.twoVsOne),
    );
    _rotationCache[sessionId] = snapshot;
    return snapshot;
  }

  @override
  Future<SessionRotationSnapshot> getRotation(String sessionId) async {
    final cached = _rotationCache[sessionId];
    try {
      final res = await dio.get('/api/v1/sessions/$sessionId/rotation');
      if (res.statusCode == 200 && res.data != null) {
        final snapshot = _rotationFromResponse(sessionId, res.data);

        if (cached != null) {
          final hasIncompleteStaging = cached.courts.any((localCourt) {
            final serverCourt = snapshot.courts.where((c) => c.courtNumber == localCourt.courtNumber).firstOrNull;
            final playerCount = localCourt.teamA.length + localCourt.teamB.length;
            return serverCourt != null &&
                serverCourt.state == 'Empty' &&
                localCourt.matchId.startsWith('empty-') &&
                playerCount == 1;
          });
          if (!hasIncompleteStaging) {
            _rotationCache[sessionId] = snapshot;
            return snapshot;
          }

          final mergedCourts = snapshot.courts.map((serverCourt) {
            final localCourt = cached.courts.where((c) => c.courtNumber == serverCourt.courtNumber).firstOrNull;
            final playerCount = localCourt == null ? 0 : localCourt.teamA.length + localCourt.teamB.length;
            if (localCourt != null &&
                serverCourt.state == 'Empty' &&
                localCourt.matchId.startsWith('empty-') &&
                playerCount == 1) {
              return localCourt;
            }
            return serverCourt;
          }).toList();

          final usedCleanIds = <String>{
            for (final c in mergedCourts) ...{
              for (final p in [...c.teamA, ...c.teamB]) p.userId.replaceAll('-', '').toLowerCase().trim()
            }
          };

          final allKnownPlayers = <String, RotationPlayer>{
            for (final p in snapshot.queuePlayers) p.userId.replaceAll('-', '').toLowerCase().trim(): p,
            for (final c in snapshot.courts)
              for (final p in [...c.teamA, ...c.teamB]) p.userId.replaceAll('-', '').toLowerCase().trim(): p,
          };

          final mergedQueue = allKnownPlayers.values
              .where((p) => !usedCleanIds.contains(p.userId.replaceAll('-', '').toLowerCase().trim()))
              .toList();

          final finalSnapshot = SessionRotationSnapshot(
            sessionId: snapshot.sessionId,
            sessionStatus: snapshot.sessionStatus,
            rotationVersion: snapshot.rotationVersion,
            serverTime: snapshot.serverTime,
            rotationStartedAt: snapshot.rotationStartedAt,
            canInitialize: snapshot.canInitialize,
            canGenerateProposals: snapshot.canGenerateProposals,
            reason: snapshot.reason,
            minRestMinutes: snapshot.minRestMinutes,
            readyCandidateCount: mergedQueue.where((p) => !p.isResting && !p.isPaused).length,
            coolingDownCount: mergedQueue.where((p) => p.isResting || p.isPaused).length,
            courts: mergedCourts,
            queuePlayers: mergedQueue,
            threePlayerMode: snapshot.threePlayerMode,
          );
          _rotationCache[sessionId] = finalSnapshot;
          return finalSnapshot;
        }

        return snapshot;
      }
    } catch (_) {}

    try {
      await getAttendance(sessionId);
      final courtCount = _getCourtCountSync(sessionId);
      return _syncRotationWithAttendance(sessionId, courtCount: courtCount);
    } catch (_) {
      if (_rotationCache.containsKey(sessionId)) {
        return _rotationCache[sessionId]!;
      }
      final courtCount = _getCourtCountSync(sessionId);
      return SessionRotationSnapshot(
        sessionId: sessionId,
        sessionStatus: 'PLAYING',
        rotationVersion: 1,
        serverTime: DateTime.now(),
        rotationStartedAt: DateTime.now(),
        canInitialize: false,
        canGenerateProposals: false,
        readyCandidateCount: 0,
        coolingDownCount: 0,
        courts: List.generate(
          courtCount,
          (i) => CourtMatch(
            matchId: 'empty-${i + 1}',
            courtNumber: i + 1,
            state: 'Empty',
            teamA: [],
            teamB: [],
          ),
        ),
        queuePlayers: [],
      );
    }
  }

  @override
  Future<SessionRotationSnapshot> initializeRotation(String sessionId) async {
    try {
      final res = await dio.post('/api/v1/sessions/$sessionId/rotation/initialize');
      if (res.statusCode == 200 && res.data != null) {
        return _rotationFromResponse(sessionId, res.data);
      }
      throw AppException(message: 'Không thể khởi tạo bàn xoay tua.');
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Không thể khởi tạo bàn xoay tua.');
    }
  }

  @override
  Future<SessionRotationSnapshot> generateProposals(String sessionId) async {
    try {
      final res = await dio.post('/api/v1/sessions/$sessionId/rotation/proposals');
      if (res.statusCode == 200 && res.data != null) {
        return _rotationFromResponse(sessionId, res.data);
      }
      throw AppException(message: 'Không thể tạo đề xuất đội hình.');
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        try {
          final initRes = await dio.post('/api/v1/sessions/$sessionId/rotation/initialize');
          if (initRes.statusCode == 200 && initRes.data != null) {
            return _rotationFromResponse(sessionId, initRes.data);
          }
        } on DioException catch (initErr) {
          throw _extractDioException(initErr, defaultMessage: 'Không thể tạo đề xuất đội hình.');
        }
      }
      throw _extractDioException(e, defaultMessage: 'Không thể tạo đề xuất đội hình.');
    }
  }

  @override
  Future<SessionRotationSnapshot> setThreePlayerMode({
    required String sessionId,
    required ThreePlayerMatchMode mode,
  }) async {
    _threePlayerModeCache[sessionId] = mode;
    final current = _rotationCache[sessionId];
    if (current != null) {
      final updated = SessionRotationSnapshot(
        sessionId: current.sessionId,
        sessionStatus: current.sessionStatus,
        rotationVersion: current.rotationVersion,
        serverTime: current.serverTime,
        rotationStartedAt: current.rotationStartedAt,
        canInitialize: current.canInitialize,
        canGenerateProposals: current.canGenerateProposals,
        reason: current.reason,
        readyCandidateCount: current.readyCandidateCount,
        coolingDownCount: current.coolingDownCount,
        courts: current.courts,
        queuePlayers: current.queuePlayers,
        threePlayerMode: mode,
      );
      _rotationCache[sessionId] = updated;
      return updated;
    }
    return getRotation(sessionId);
  }

  @override
  Future<SessionRotationSnapshot> startMatch({
    required String sessionId,
    required String matchId,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    final court = current.courts.where((c) => c.matchId == matchId).firstOrNull;
    if (court == null) {
      throw AppException(message: 'Không tìm thấy sân thi đấu.');
    }

    // 1. Kiểm tra tính hợp lệ của đội hình:
    // Cả 2 đội phải có ít nhất 1 người (1v1, 2v1, 1v2, 2v2). Tối đa 2 người mỗi đội.
    if (court.teamA.isEmpty || court.teamB.isEmpty || court.teamA.length > 2 || court.teamB.length > 2) {
      if (court.teamA.isEmpty && court.teamB.isEmpty) {
        throw AppException(message: 'Sân thi đấu chưa có người chơi. Vui lòng xếp người chơi vào cả hai đội trước khi bắt đầu.');
      } else if (court.teamA.isEmpty) {
        throw AppException(message: 'Đội 1 chưa có người chơi. Cần ít nhất 1 người mỗi đội để bắt đầu.');
      } else if (court.teamB.isEmpty) {
        throw AppException(message: 'Đội 2 chưa có người chơi. Cần ít nhất 1 người mỗi đội để bắt đầu.');
      } else {
        throw AppException(message: 'Mỗi đội chỉ được có tối đa 2 người chơi.');
      }
    }

    // 2. Kiểm tra không có người chơi nào thi đấu đồng thời cho cả hai đội:
    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();
    final teamAUserIds = court.teamA.map((p) => cleanId(p.userId)).toSet();
    if (court.teamB.any((p) => teamAUserIds.contains(cleanId(p.userId)))) {
      throw AppException(message: 'Người chơi không thể thi đấu cho cả hai đội cùng lúc.');
    }

    // 3. Nếu là match đã đồng bộ trên Backend (không phải placeholder empty-):
    if (!matchId.startsWith('empty-')) {
      final isManual = court.isManualSwapped;
      Response? res;
      if (isManual) {
        try {
          res = await dio.post(
            '/api/v1/sessions/$sessionId/matches/$matchId/confirm-manual-start',
            data: {'expectedRotationVersion': current.rotationVersion},
          );
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 409) {
            try {
              final freshRes = await dio.get('/api/v1/sessions/$sessionId/rotation');
              if (freshRes.statusCode == 200 && freshRes.data != null) {
                final fresh = _rotationFromResponse(sessionId, freshRes.data);
                res = await dio.post(
                  '/api/v1/sessions/$sessionId/matches/$matchId/confirm-manual-start',
                  data: {'expectedRotationVersion': fresh.rotationVersion},
                );
              }
            } catch (_) {}
          }
          if (res == null) rethrow;
        }
      } else {
        try {
          res = await dio.post('/api/v1/sessions/$sessionId/matches/$matchId/start');
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 409) {
            try {
              res = await dio.post(
                '/api/v1/sessions/$sessionId/matches/$matchId/confirm-manual-start',
                data: {'expectedRotationVersion': current.rotationVersion},
              );
            } on DioException catch (confirmErr) {
              if (confirmErr.response?.statusCode == 409) {
                try {
                  final freshRes = await dio.get('/api/v1/sessions/$sessionId/rotation');
                  if (freshRes.statusCode == 200 && freshRes.data != null) {
                    final fresh = _rotationFromResponse(sessionId, freshRes.data);
                    res = await dio.post(
                      '/api/v1/sessions/$sessionId/matches/$matchId/confirm-manual-start',
                      data: {'expectedRotationVersion': fresh.rotationVersion},
                    );
                  }
                } catch (_) {}
              }
            } catch (_) {}
          }
          if (res == null) rethrow;
        }
      }

      if ((res.statusCode == 200 || res.statusCode == 204) && res.data != null) {
        return _rotationFromResponse(sessionId, res.data);
      }
    }

    // 4. Cập nhật trạng thái sân sang Playing với đúng danh sách người đang trên sân (không lấy thêm người từ hàng chờ)
    final updatedCourts = current.courts.map((c) {
      if (c.matchId == matchId) {
        return CourtMatch(
          matchId: c.matchId,
          courtNumber: c.courtNumber,
          state: 'Playing',
          startedAt: DateTime.now(),
          teamA: c.teamA,
          teamB: c.teamB,
          isManualSwapped: c.isManualSwapped,
        );
      }
      return c;
    }).toList();

    // Đảm bảo những người đang trên sân không nằm trong hàng ghế dự bị (queuePlayers)
    final playingUserIds = {
      for (final c in updatedCourts) ...{
        for (final p in [...c.teamA, ...c.teamB]) cleanId(p.userId)
      }
    };

    final updatedQueue = current.queuePlayers
        .where((p) => !playingUserIds.contains(cleanId(p.userId)))
        .toList();

    final updated = SessionRotationSnapshot(
      sessionId: current.sessionId,
      sessionStatus: 'PLAYING',
      rotationVersion: current.rotationVersion + 1,
      serverTime: DateTime.now(),
      rotationStartedAt: current.rotationStartedAt ?? DateTime.now(),
      canInitialize: false,
      canGenerateProposals: true,
      readyCandidateCount: updatedQueue.where((p) => !p.isResting && !p.isPaused).length,
      coolingDownCount: updatedQueue.where((p) => p.isResting || p.isPaused).length,
      courts: updatedCourts,
      queuePlayers: updatedQueue,
      threePlayerMode: current.threePlayerMode,
    );
    _rotationCache[sessionId] = updated;
    return updated;
  }

  @override
  Future<SessionRotationSnapshot> finishMatch({
    required String sessionId,
    required String matchId,
  }) async {
    try {
      if (!matchId.startsWith('empty-')) {
        final res = await dio.post('/api/v1/sessions/$sessionId/matches/$matchId/finish');
        if (res.statusCode == 200 && res.data != null) {
          return _rotationFromResponse(sessionId, res.data);
        }
      }
    } catch (_) {}

    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    final court = current.courts.firstWhere(
      (c) => c.matchId == matchId,
      orElse: () => current.courts.first,
    );

    final finishedPlayers = [...court.teamA, ...court.teamB].map((p) => RotationPlayer(
      userId: p.userId,
      fullName: p.fullName,
      avatarUrl: p.avatarUrl,
      skillLevel: p.skillLevel,
      lastFinishedAt: DateTime.now(),
      restSecondsLeft: 300,
    )).toList();

    final updatedCourts = current.courts.map((c) {
      if (c.matchId == matchId) {
        return CourtMatch(
          matchId: c.matchId.startsWith('empty-') ? c.matchId : 'empty-',
          courtNumber: c.courtNumber,
          state: 'Empty',
          teamA: const [],
          teamB: const [],
        );
      }
      return c;
    }).toList();

    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();
    final existingUserIds = current.queuePlayers.map((p) => cleanId(p.userId)).toSet();
    final newQueue = [
      ...current.queuePlayers,
      ...finishedPlayers.where((p) => !existingUserIds.contains(cleanId(p.userId))),
    ];

    final updated = SessionRotationSnapshot(
      sessionId: current.sessionId,
      sessionStatus: current.sessionStatus,
      rotationVersion: current.rotationVersion,
      serverTime: DateTime.now(),
      rotationStartedAt: current.rotationStartedAt,
      canInitialize: false,
      canGenerateProposals: true,
      readyCandidateCount: newQueue.where((p) => !p.isResting && !p.isPaused).length,
      coolingDownCount: newQueue.where((p) => p.isResting || p.isPaused).length,
      courts: updatedCourts,
      queuePlayers: newQueue,
      threePlayerMode: current.threePlayerMode,
    );

    _rotationCache[sessionId] = updated;
    return updated;
  }

  @override
  Future<SessionRotationSnapshot> pausePlayer({
    required String sessionId,
    required String userId,
    required bool isPaused,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    try {
      final res = await dio.put(
        '/api/v1/sessions/$sessionId/rotation/players/$userId/pause',
        data: {'isPaused': isPaused, 'expectedRotationVersion': current.rotationVersion},
      );
      if (res.statusCode == 200 && res.data != null) {
        return _rotationFromResponse(sessionId, res.data);
      }
    } catch (_) {}

    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();
    final userCleanId = cleanId(userId);

    final updatedQueue = current.queuePlayers.map((p) {
      if (cleanId(p.userId) == userCleanId) {
        return RotationPlayer(
          userId: p.userId,
          fullName: p.fullName,
          avatarUrl: p.avatarUrl,
          skillLevel: p.skillLevel,
          lastFinishedAt: p.lastFinishedAt,
          restSecondsLeft: p.restSecondsLeft,
          isPaused: isPaused,
        );
      }
      return p;
    }).toList();

    final updated = SessionRotationSnapshot(
      sessionId: current.sessionId,
      sessionStatus: current.sessionStatus,
      rotationVersion: current.rotationVersion,
      serverTime: DateTime.now(),
      rotationStartedAt: current.rotationStartedAt,
      canInitialize: current.canInitialize,
      canGenerateProposals: current.canGenerateProposals,
      reason: current.reason,
      minRestMinutes: current.minRestMinutes,
      readyCandidateCount: updatedQueue.where((p) => !p.isResting && !p.isPaused).length,
      coolingDownCount: updatedQueue.where((p) => p.isResting || p.isPaused).length,
      courts: current.courts,
      queuePlayers: updatedQueue,
      threePlayerMode: current.threePlayerMode,
    );
    _rotationCache[sessionId] = updated;
    return updated;
  }

  @override
  Future<SessionRotationSnapshot> restoreProposal({
    required String sessionId,
    required String matchId,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    if (!matchId.startsWith('empty-')) {
      try {
        final res = await dio.post(
          '/api/v1/sessions/$sessionId/matches/$matchId/restore-proposal',
          data: {'expectedRotationVersion': current.rotationVersion},
        );
        if (res.statusCode == 200 && res.data != null) {
          return _rotationFromResponse(sessionId, res.data);
        }
      } catch (_) {}
    }
    return current;
  }

  bool _isValidLineupCounts(int teamACount, int teamBCount) =>
      (teamACount == 2 && teamBCount == 2) ||
      (teamACount == 2 && teamBCount == 1) ||
      (teamACount == 1 && teamBCount == 2) ||
      (teamACount == 1 && teamBCount == 1);

  Future<SessionRotationSnapshot> _executeWithRotationVersionRetry({
    required String sessionId,
    required Future<Response> Function(SessionRotationSnapshot? freshSnapshot) request,
    required String errorMessage,
  }) async {
    try {
      final res = await request(null);
      if (res.statusCode == 200 && res.data != null) {
        return _rotationFromResponse(sessionId, res.data);
      }
      throw AppException(message: errorMessage);
    } on DioException catch (dioErr) {
      if (dioErr.response?.statusCode == 409) {
        try {
          final freshRes = await dio.get('/api/v1/sessions/$sessionId/rotation');
          if (freshRes.statusCode == 200 && freshRes.data != null) {
            final fresh = _rotationFromResponse(sessionId, freshRes.data);
            final retryRes = await request(fresh);
            if (retryRes.statusCode == 200 && retryRes.data != null) {
              return _rotationFromResponse(sessionId, retryRes.data);
            }
          }
        } on DioException catch (retryErr) {
          throw _extractDioException(
            retryErr,
            defaultMessage: 'Đội hình hoặc phiên điều phối đã thay đổi. Hãy tải lại.',
          );
        }
      }
      throw _extractDioException(dioErr, defaultMessage: errorMessage);
    }
  }

  Future<SessionRotationSnapshot> _putManualLineupWithVersionRetry({
    required String sessionId,
    required CourtMatch targetCourt,
    required List<String> teamAUserIds,
    required List<String> teamBUserIds,
    required int expectedVersion,
  }) {
    return _executeWithRotationVersionRetry(
      sessionId: sessionId,
      errorMessage: 'Không thể cập nhật đội hình sân.',
      request: (fresh) {
        final court = fresh?.courts.where((c) => c.courtNumber == targetCourt.courtNumber).firstOrNull ?? targetCourt;
        final version = fresh?.rotationVersion ?? expectedVersion;
        final path = court.matchId.startsWith('empty-')
            ? '/api/v1/sessions/$sessionId/courts/${court.courtNumber}/manual-lineup'
            : '/api/v1/sessions/$sessionId/matches/${court.matchId}/manual-lineup';
        return dio.put(
          path,
          data: {
            'teamA': teamAUserIds,
            'teamB': teamBUserIds,
            'expectedRotationVersion': version,
          },
        );
      },
    );
  }

  SessionRotationSnapshot _stageLocalCourtPlayers({
    required String sessionId,
    required SessionRotationSnapshot current,
    required String matchId,
    required List<String> teamAUserIds,
    required List<String> teamBUserIds,
  }) {
    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();

    final allPlayersMap = <String, RotationPlayer>{};
    for (final c in current.courts) {
      for (final p in [...c.teamA, ...c.teamB]) {
        allPlayersMap[cleanId(p.userId)] = p;
      }
    }
    for (final p in current.queuePlayers) {
      allPlayersMap[cleanId(p.userId)] = p;
    }

    final newTeamA = teamAUserIds
        .map((id) => allPlayersMap[cleanId(id)])
        .whereType<RotationPlayer>()
        .toList();
    final newTeamB = teamBUserIds
        .map((id) => allPlayersMap[cleanId(id)])
        .whereType<RotationPlayer>()
        .toList();

    final updatedCourts = current.courts.map((c) {
      if (c.matchId == matchId) {
        final newState = (newTeamA.isNotEmpty || newTeamB.isNotEmpty)
            ? (c.isPlaying ? 'Playing' : 'Proposed')
            : 'Empty';
        return CourtMatch(
          matchId: c.matchId,
          courtNumber: c.courtNumber,
          state: newState,
          startedAt: c.startedAt,
          teamA: newTeamA,
          teamB: newTeamB,
          isManualSwapped: true,
        );
      }
      return c;
    }).toList();

    final usedUserCleanIds = <String>{
      for (final c in updatedCourts) ...{
        for (final p in [...c.teamA, ...c.teamB]) cleanId(p.userId)
      }
    };

    final updatedQueue = allPlayersMap.values
        .where((p) => !usedUserCleanIds.contains(cleanId(p.userId)))
        .toList();

    final updated = SessionRotationSnapshot(
      sessionId: current.sessionId,
      sessionStatus: current.sessionStatus,
      rotationVersion: current.rotationVersion,
      serverTime: DateTime.now(),
      rotationStartedAt: current.rotationStartedAt,
      canInitialize: current.canInitialize,
      canGenerateProposals: current.canGenerateProposals,
      readyCandidateCount: updatedQueue.where((p) => !p.isResting && !p.isPaused).length,
      coolingDownCount: updatedQueue.where((p) => p.isResting || p.isPaused).length,
      courts: updatedCourts,
      queuePlayers: updatedQueue,
      threePlayerMode: current.threePlayerMode,
    );
    _rotationCache[sessionId] = updated;
    return updated;
  }

  @override
  Future<SessionRotationSnapshot> swapMatchPlayers({
    required String sessionId,
    required String matchId,
    required List<String> teamAUserIds,
    required List<String> teamBUserIds,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    if (teamAUserIds.isEmpty && teamBUserIds.isEmpty) {
      return clearCourt(sessionId: sessionId, matchId: matchId);
    }

    final targetCourt = current.courts.where((c) => c.matchId == matchId).firstOrNull;
    if (targetCourt != null && _isValidLineupCounts(teamAUserIds.length, teamBUserIds.length)) {
      return _putManualLineupWithVersionRetry(
        sessionId: sessionId,
        targetCourt: targetCourt,
        teamAUserIds: teamAUserIds,
        teamBUserIds: teamBUserIds,
        expectedVersion: current.rotationVersion,
      );
    }

    return _stageLocalCourtPlayers(
      sessionId: sessionId,
      current: current,
      matchId: matchId,
      teamAUserIds: teamAUserIds,
      teamBUserIds: teamBUserIds,
    );
  }

  @override
  Future<SessionRotationSnapshot> movePlayer({
    required String sessionId,
    required DraggingPlayerPayload payload,
    String? targetCourtMatchId,
    String? targetTeam,
    int? targetSpotIndex,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);

    // TH1: Kéo người chơi từ trên sân về hàng ghế dự bị (targetCourtMatchId == null)
    if (targetCourtMatchId == null) {
      if (payload.sourceCourtMatchId == null) {
        return current;
      }
      final sourceCourt = current.courts.firstWhere(
        (c) => c.matchId == payload.sourceCourtMatchId,
        orElse: () => throw AppException(message: 'Không tìm thấy sân thi đấu ban đầu.'),
      );
      if (sourceCourt.isPlaying) {
        throw AppException(message: 'Không thể rút người chơi khi trận đấu đang diễn ra.');
      }
      final a = sourceCourt.teamA.where((p) => p.userId != payload.player.userId).map((p) => p.userId).toList();
      final b = sourceCourt.teamB.where((p) => p.userId != payload.player.userId).map((p) => p.userId).toList();

      return swapMatchPlayers(
        sessionId: sessionId,
        matchId: sourceCourt.matchId,
        teamAUserIds: a,
        teamBUserIds: b,
      );
    }

    final player = payload.player.userId;
    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();
    final playerCleanId = cleanId(player);

    // Xử lý chuyển người chơi giữa 2 sân khác nhau: xóa người chơi khỏi sân nguồn trước
    var activeCurrent = current;
    if (payload.sourceCourtMatchId != null && payload.sourceCourtMatchId != targetCourtMatchId) {
      final src = activeCurrent.courts.where((c) => c.matchId == payload.sourceCourtMatchId).firstOrNull;
      if (src != null) {
        final cleanSrcA = src.teamA.where((p) => cleanId(p.userId) != playerCleanId).map((p) => p.userId).toList();
        final cleanSrcB = src.teamB.where((p) => cleanId(p.userId) != playerCleanId).map((p) => p.userId).toList();
        activeCurrent = await swapMatchPlayers(
          sessionId: sessionId,
          matchId: src.matchId,
          teamAUserIds: cleanSrcA,
          teamBUserIds: cleanSrcB,
        );
      }
    }

    // TH2: Kéo người chơi vào một vị trí cụ thể trên sân (hoặc sân trống đang chờ xếp)
    if (payload.player.isResting) {
      final left = payload.player.restSecondsLeft;
      final m = left ~/ 60;
      final s = left % 60;
      final timeStr = m > 0 ? '$m phút $s giây' : '$s giây';
      throw AppException(
        message: 'Người chơi ${payload.player.fullName} đang trong thời gian hồi sức ($timeStr), chưa thể xếp vào sân thi đấu.',
      );
    }

    final target = activeCurrent.courts.where((c) => c.matchId == targetCourtMatchId && (c.isProposed || c.state == 'Empty' || (c.teamA.isEmpty && c.teamB.isEmpty))).firstOrNull;
    if (target == null || (targetTeam != 'A' && targetTeam != 'B')) {
      throw AppException(message: 'Hãy chọn một vị trí sân thi đấu hợp lệ.');
    }

    // Nếu người chơi này đang ở trạng thái tạm nghỉ (isPaused), tự động mở lại trạng thái sẵn sàng
    if (payload.player.isPaused && !target.matchId.startsWith('empty-')) {
      try {
        await dio.put(
          '/api/v1/sessions/$sessionId/rotation/players/$player/pause',
          data: {'isPaused': false, 'expectedRotationVersion': activeCurrent.rotationVersion},
        );
      } catch (_) {}
    }

    // Chuẩn hóa danh sách thành viên mỗi đội: đảm bảo có đúng 2 slot (null hoặc userId)
    final slotA = <String?>[
      target.teamA.isNotEmpty ? target.teamA[0].userId : null,
      target.teamA.length > 1 ? target.teamA[1].userId : null,
    ];
    final slotB = <String?>[
      target.teamB.isNotEmpty ? target.teamB[0].userId : null,
      target.teamB.length > 1 ? target.teamB[1].userId : null,
    ];
    final targetSlots = targetTeam == 'A' ? slotA : slotB;
    final otherSlots = targetTeam == 'A' ? slotB : slotA;

    // Nếu người chơi này đang nằm ở đội kia trên cùng sân này, xóa khỏi slot cũ để chuyển đội
    for (int i = 0; i < 2; i++) {
      if (otherSlots[i] != null && cleanId(otherSlots[i]!) == playerCleanId) {
        otherSlots[i] = null;
      }
    }

    if (targetSpotIndex != null && targetSpotIndex >= 0 && targetSpotIndex < 2) {
      // TH 2.1: Kéo thả trực tiếp vào một slot xác định (slot 0 hoặc slot 1)
      // Nếu chính người chơi này đang ở slot còn lại của cùng đội, xóa khỏi slot còn lại để di chuyển vị trí
      final otherSpotIndex = 1 - targetSpotIndex;
      if (targetSlots[otherSpotIndex] != null && cleanId(targetSlots[otherSpotIndex]!) == playerCleanId) {
        targetSlots[otherSpotIndex] = null;
      }
      // Gán người chơi vào đúng vị trí targetSpotIndex (nếu chỗ này đã có người khác thì thay thế người đó, người ở slot còn lại giữ nguyên)
      targetSlots[targetSpotIndex] = player;
    } else {
      // TH 2.2: Không chỉ định slot cụ thể (thả chung)
      // Ưu tiên điền vào slot còn trống (slot 0 rồi đến slot 1)
      if (targetSlots[0] == null) {
        targetSlots[0] = player;
      } else if (targetSlots[1] == null) {
        targetSlots[1] = player;
      } else {
        // Cả 2 slot đều đã có người -> chỉ thay thế người ở slot 1
        targetSlots[1] = player;
      }
    }

    final finalA = slotA.whereType<String>().toList();
    final finalB = slotB.whereType<String>().toList();

    if (_isValidLineupCounts(finalA.length, finalB.length)) {
      return _putManualLineupWithVersionRetry(
        sessionId: sessionId,
        targetCourt: target,
        teamAUserIds: finalA,
        teamBUserIds: finalB,
        expectedVersion: activeCurrent.rotationVersion,
      );
    }

    return swapMatchPlayers(
      sessionId: sessionId,
      matchId: target.matchId,
      teamAUserIds: finalA,
      teamBUserIds: finalB,
    );
  }

  @override
  Future<SessionRotationSnapshot> clearCourt({
    required String sessionId,
    required String matchId,
  }) async {
    final current = _rotationCache[sessionId] ?? await getRotation(sessionId);
    if (matchId.startsWith('empty-')) {
      return _stageLocalCourtPlayers(
        sessionId: sessionId,
        current: current,
        matchId: matchId,
        teamAUserIds: const [],
        teamBUserIds: const [],
      );
    }

    return _executeWithRotationVersionRetry(
      sessionId: sessionId,
      errorMessage: 'Không thể làm trống sân.',
      request: (fresh) {
        final version = fresh?.rotationVersion ?? current.rotationVersion;
        return dio.post(
          '/api/v1/sessions/$sessionId/matches/$matchId/clear',
          data: {'expectedRotationVersion': version},
        );
      },
    );
  }
  // ==========================================
  // FR18 - FR21: Hạch toán vật tư & Chia tiền VietQR
  // ==========================================

  @override
  void invalidateSettlementCache(String sessionId) {
    _settlementCache.remove(sessionId);
  }

  Options? _settlementRequestOptions(String sessionId, {String? groupId}) {
    final targetGroupId = (groupId != null && groupId.isNotEmpty)
        ? groupId
        : (_attendanceCache[sessionId]?.groupId ?? _sessionGroupIdCache[sessionId] ?? '');
    if (targetGroupId.isEmpty) return null;
    return Options(headers: {'X-Group-Id': targetGroupId});
  }

  SessionSettlement? _parseSettlementResponse(Response<dynamic> res) {
    if (res.statusCode != 200 || res.data == null) return null;
    final payload = res.data is Map<String, dynamic> && res.data.containsKey('result')
        ? res.data['result']
        : res.data;
    if (payload is! Map<String, dynamic>) return null;
    return SessionSettlementDto.fromJson(payload).toEntity();
  }

  @override
  Future<SessionSettlement> getSettlement(String sessionId) async {
    PaymentBankAccount? fetchedBank;
    SessionSettlement? apiSettlement;
    try {
      final res = await dio.get(
        '/api/v1/sessions/$sessionId/settlement',
        options: _settlementRequestOptions(sessionId),
      );
      final entity = _parseSettlementResponse(res);
      if (entity != null) {
        apiSettlement = entity;
        if (entity.bankAccount != null) {
          fetchedBank = entity.bankAccount;
        }
        if ((entity.memberFees.isNotEmpty || entity.isSettled || entity.isSessionCompleted) &&
            entity.sessionStatus.isNotEmpty) {
          _settlementCache[sessionId] = entity;
          return entity;
        }
      }
    } catch (_) {
      // Fallback local cache
    }

    if (apiSettlement != null && (apiSettlement.memberFees.isNotEmpty || apiSettlement.isSettled)) {
      try {
        final sessionRes = await dio.get('/api/v1/sessions/$sessionId');
        if (sessionRes.statusCode == 200 && sessionRes.data != null) {
          final payload = sessionRes.data is Map<String, dynamic> && sessionRes.data.containsKey('result')
              ? sessionRes.data['result']
              : sessionRes.data;
          if (payload is Map<String, dynamic>) {
            final detailDto = SessionDetailDto.fromJson(payload);
            if (detailDto.session.groupId.isNotEmpty) {
              _sessionGroupIdCache[sessionId] = detailDto.session.groupId;
            }
            final synced = SessionSettlement(
              sessionId: apiSettlement.sessionId,
              sessionStatus: detailDto.session.status,
              shuttlecockUsed: apiSettlement.shuttlecockUsed,
              shuttlecockPrice: apiSettlement.shuttlecockPrice,
              courtFee: apiSettlement.courtFee,
              extraFee: apiSettlement.extraFee,
              totalCost: apiSettlement.totalCost,
              totalCollected: apiSettlement.totalCollected,
              totalReceivable: apiSettlement.totalReceivable,
              monthlyFundCovered: apiSettlement.monthlyFundCovered,
              memberFees: apiSettlement.memberFees,
              isSettled: apiSettlement.isSettled,
              bankAccount: apiSettlement.bankAccount,
              completedAt: apiSettlement.completedAt,
              canConfirmBankReceipt: apiSettlement.canConfirmBankReceipt,
            );
            _settlementCache[sessionId] = synced;
            return synced;
          }
        }
      } catch (_) {}
      _settlementCache[sessionId] = apiSettlement;
      return apiSettlement;
    }

    if (!_settlementCache.containsKey(sessionId) || _settlementCache[sessionId]!.memberFees.isEmpty) {
      int totalCost = 0;
      String groupId = _attendanceCache[sessionId]?.groupId ?? _sessionGroupIdCache[sessionId] ?? '';
      String resolvedSessionStatus = apiSettlement?.sessionStatus ?? '';
      try {
        final sessionRes = await dio.get('/api/v1/sessions/$sessionId');
        if (sessionRes.statusCode == 200 && sessionRes.data != null) {
          final payload = sessionRes.data is Map<String, dynamic> && sessionRes.data.containsKey('result')
              ? sessionRes.data['result']
              : sessionRes.data;
          if (payload is Map<String, dynamic>) {
            final detailDto = SessionDetailDto.fromJson(payload);
            totalCost = detailDto.session.courtRentalCost.round();
            groupId = detailDto.session.groupId;
            if (groupId.isNotEmpty) {
              _sessionGroupIdCache[sessionId] = groupId;
            }
            if (resolvedSessionStatus.isEmpty) {
              resolvedSessionStatus = detailDto.session.status;
            }
          }
        }
      } catch (_) {}

      if (apiSettlement == null && groupId.isNotEmpty) {
        try {
          final retryRes = await dio.get(
            '/api/v1/sessions/$sessionId/settlement',
            options: _settlementRequestOptions(sessionId, groupId: groupId),
          );
          final retryEntity = _parseSettlementResponse(retryRes);
          if (retryEntity != null) {
            apiSettlement = retryEntity;
            fetchedBank ??= retryEntity.bankAccount;
            if (retryEntity.memberFees.isNotEmpty || retryEntity.isSettled || retryEntity.isSessionCompleted) {
              final synced = retryEntity.sessionStatus.isNotEmpty
                  ? retryEntity
                  : SessionSettlement(
                      sessionId: retryEntity.sessionId,
                      sessionStatus: resolvedSessionStatus,
                      shuttlecockUsed: retryEntity.shuttlecockUsed,
                      shuttlecockPrice: retryEntity.shuttlecockPrice,
                      courtFee: retryEntity.courtFee,
                      extraFee: retryEntity.extraFee,
                      totalCost: retryEntity.totalCost,
                      totalCollected: retryEntity.totalCollected,
                      totalReceivable: retryEntity.totalReceivable,
                      monthlyFundCovered: retryEntity.monthlyFundCovered,
                      memberFees: retryEntity.memberFees,
                      isSettled: retryEntity.isSettled,
                      bankAccount: retryEntity.bankAccount,
                      completedAt: retryEntity.completedAt,
                      canConfirmBankReceipt: retryEntity.canConfirmBankReceipt,
                    );
              _settlementCache[sessionId] = synced;
              return synced;
            }
          }
        } catch (_) {}
      }

      if (fetchedBank == null && groupId.isNotEmpty) {
        try {
          final bankRes = await dio.get('/api/v1/clubs/$groupId/payment-bank-account');
          if (bankRes.statusCode == 200 && bankRes.data != null) {
            final bData = bankRes.data is Map<String, dynamic> && bankRes.data.containsKey('result')
                ? bankRes.data['result']
                : bankRes.data;
            if (bData is Map<String, dynamic>) {
              final bankDto = PaymentBankAccountDto.fromJson(bData);
              fetchedBank = PaymentMapper.toBankAccount(bankDto);
            }
          }
        } catch (_) {}
      }

      if (totalCost == 0 && groupId.isNotEmpty) {
        try {
          final clubRes = await dio.get('/api/v1/clubs/$groupId');
          if (clubRes.statusCode == 200 && clubRes.data != null) {
            final cData = clubRes.data is Map<String, dynamic> && clubRes.data.containsKey('result')
                ? clubRes.data['result']
                : clubRes.data;
            if (cData is Map<String, dynamic>) {
              final clubDetail = ClubDetailDto.fromJson(cData);
              if (clubDetail.courtRentalCost > 0) {
                totalCost = clubDetail.courtRentalCost.round();
              }
            }
          }
        } catch (_) {}
        if (totalCost == 0) {
          final defaults = ClubScheduleLocalDatasource.getDefaultsSync(groupId);
          if (defaults.courtRentalCost > 0) {
            totalCost = defaults.courtRentalCost.round();
          }
        }
      }

      bool isSettled = false;
      MemberSettlementFee? myPersonalFee;
      int formCourtCost = 0;
      int formShuttlePrice = 25000;
      int formShuttleUsed = 0;
      int formExtraExpense = 0;
      final draftParticipants = <MemberSettlementFee>[];

      try {
        final formRes = await dio.get(
          '/api/v1/sessions/$sessionId/settlement/form',
          options: _settlementRequestOptions(sessionId, groupId: groupId),
        );
        if (formRes.statusCode == 200 && formRes.data != null) {
          final fPayload = formRes.data is Map<String, dynamic> && formRes.data.containsKey('result')
              ? formRes.data['result']
              : formRes.data;
          if (fPayload is Map<String, dynamic>) {
            final cCost = fPayload['courtRentalCost'] ?? fPayload['CourtRentalCost'];
            if (cCost is num) formCourtCost = cCost.toInt();
            final sPrice = fPayload['shuttlecockPrice'] ?? fPayload['ShuttlecockPrice'];
            if (sPrice is num && sPrice > 0) formShuttlePrice = sPrice.toInt();
            final sUsed = fPayload['shuttlecockUsed'] ?? fPayload['ShuttlecockUsed'];
            if (sUsed is num) formShuttleUsed = sUsed.toInt();
            final extra = fPayload['extraExpense'] ?? fPayload['ExtraExpense'];
            if (extra is num) formExtraExpense = extra.toInt();

            final rawParts = fPayload['participants'] ?? fPayload['Participants'];
            if (rawParts is List) {
              for (final p in rawParts) {
                if (p is Map<String, dynamic>) {
                  final uId = (p['userId'] ?? p['UserId'])?.toString() ?? '';
                  final name = (p['fullName'] ?? p['FullName'])?.toString() ?? '';
                  final mType = (p['memberType'] ?? p['MemberType'])?.toString().toUpperCase() ?? 'GUEST';
                  final roleName = mType == 'MONTHLY'
                      ? 'Hội viên tháng'
                      : (mType == 'DAILY' ? 'Hội viên ngày' : 'Khách vãng lai');
                  final rawGender = p['gender'] ?? p['Gender'];
                  final gender = (rawGender == 2 || rawGender?.toString().toUpperCase() == 'FEMALE') ? 'FEMALE' : 'MALE';
                  draftParticipants.add(MemberSettlementFee(
                    feeId: 'draft_$uId',
                    userId: uId,
                    fullName: name.isNotEmpty ? name : 'Hội viên',
                    roleName: roleName,
                    gender: gender,
                    baseFee: 0,
                    discount: 0,
                    finalFee: 0,
                    paymentStatus: 'DRAFT',
                    vietQrUrl: '',
                    paymentCode: '',
                    paidAmount: 0,
                  ));
                }
              }
            }
          }
        }
      } catch (_) {}

      if (draftParticipants.isEmpty && _attendanceCache.containsKey(sessionId)) {
        for (final p in _attendanceCache[sessionId]!.players.where((x) => x.isCheckedIn)) {
          draftParticipants.add(MemberSettlementFee(
            feeId: 'draft_${p.userId}',
            userId: p.userId,
            fullName: p.fullName,
            roleName: 'Hội viên ra sân',
            gender: 'MALE',
            baseFee: 0,
            discount: 0,
            finalFee: 0,
            paymentStatus: 'DRAFT',
            vietQrUrl: '',
            paymentCode: '',
            paidAmount: 0,
          ));
        }
      }

      if (totalCost == 0 && formCourtCost > 0) {
        totalCost = formCourtCost;
      }

      try {
        final myFeesRes = await dio.get(
          AppConfig.myFeesEndpoint,
          queryParameters: {
            'sessionId': sessionId,
            'pageSize': 1,
            'page': 1,
          },
        );
        if (myFeesRes.statusCode == 200 && myFeesRes.data != null) {
          final p = myFeesRes.data is Map<String, dynamic> && myFeesRes.data.containsKey('result')
              ? myFeesRes.data['result']
              : myFeesRes.data;
          if (p is Map<String, dynamic> && p['items'] is List && (p['items'] as List).isNotEmpty) {
            final firstItem = (p['items'] as List).first;
            if (firstItem is Map<String, dynamic>) {
              final pubState = firstItem['publicationState']?.toString().toUpperCase();
              if (pubState == 'PUBLISHED') {
                isSettled = true;
              }
              final payStatus = firstItem['paymentStatus']?.toString().toUpperCase() ?? 'PENDING';
              final rawAmount = firstItem['amount'];
              final amount = rawAmount is num ? rawAmount.toInt() : int.tryParse(rawAmount?.toString() ?? '0') ?? 0;
              final isExempt = payStatus == 'EXEMPT' || amount == 0;
              final isPaid = payStatus == 'PAID';
              final instructions = firstItem['paymentInstructions'] is Map ? firstItem['paymentInstructions'] as Map : null;
              final qrUrl = instructions?['qrCodePayload']?.toString() ?? '';
              final pCode = firstItem['paymentCode']?.toString() ?? '';

              myPersonalFee = MemberSettlementFee(
                feeId: firstItem['feeId']?.toString() ?? '',
                userId: firstItem['userId']?.toString() ?? '',
                fullName: (firstItem['fullName'] ?? firstItem['userName'])?.toString() ?? 'Khoản thu cá nhân',
                roleName: isExempt ? 'Hội viên tháng' : 'Hội viên ngày',
                gender: 'MALE',
                baseFee: amount,
                discount: isExempt ? amount : 0,
                finalFee: isExempt ? 0 : amount,
                paymentStatus: payStatus,
                vietQrUrl: qrUrl,
                paymentCode: pCode,
                paidAmount: isPaid ? amount : 0,
              );
            }
          }
        }
      } catch (_) {}

      _settlementCache[sessionId] = SessionSettlement(
        sessionId: sessionId,
        sessionStatus: resolvedSessionStatus,
        shuttlecockUsed: formShuttleUsed,
        shuttlecockPrice: formShuttlePrice,
        courtFee: totalCost,
        extraFee: formExtraExpense,
        totalCost: totalCost + (formShuttleUsed * formShuttlePrice) + formExtraExpense,
        totalCollected: 0,
        isSettled: isSettled,
        bankAccount: fetchedBank ?? _settlementCache[sessionId]?.bankAccount,
        memberFees: draftParticipants.isNotEmpty
            ? draftParticipants
            : (myPersonalFee != null ? [myPersonalFee] : const []),
      );
    }
    return _settlementCache[sessionId]!;
  }

  @override
  Future<SessionSettlement> calculateSettlement({
    required String sessionId,
    required int shuttlecockUsed,
    required int extraFee,
    int? courtRentalCost,
    bool monthlyExemptCourtOnly = false,
    Future<bool> Function(List<SettlementAdvanceLine>)? confirmAdvances,
  }) async {
    final current = await getSettlement(sessionId);
    final courtCost = courtRentalCost ?? current.courtFee;
    final shuttlePrice = current.shuttlecockPrice > 0 ? current.shuttlecockPrice : 25000;

    try {
      final previewRes = await dio.post(
        '/api/v1/sessions/$sessionId/settlement/preview',
        options: _settlementRequestOptions(sessionId),
        data: {
          'shuttlecockUsed': shuttlecockUsed,
          'shuttlecockPrice': shuttlePrice,
          'courtRentalCost': courtCost,
          'extraExpense': extraFee,
          'overrides': [],
          'confirmRemainingNoShows': true,
          'monthlyExemptCourtOnly': monthlyExemptCourtOnly,
        },
      );
      if (previewRes.statusCode == 200 && previewRes.data != null) {
        final pData = previewRes.data is Map<String, dynamic> && previewRes.data.containsKey('result')
            ? previewRes.data['result']
            : previewRes.data;
        final previewToken = pData is Map<String, dynamic>
            ? (pData['previewToken'] ?? pData['PreviewToken'])
            : null;
        if (previewToken is String) {
          final allocation = pData is Map ? pData['allocation'] : null;
          final rawLines = allocation is Map ? allocation['members'] : null;
          final outside = allocation is Map ? allocation['otherAdvances'] : null;
          final advances = <SettlementAdvanceLine>[
            if (rawLines is List)
              for (final row in rawLines.whereType<Map>())
                if (row['advancePending'] == true || (row['advanceReceived'] is num && (row['advanceReceived'] as num) > 0))
                  SettlementAdvanceLine(
                    row['playerName']?.toString() ?? row['userId']?.toString() ?? '',
                    row['finalAmount'] as num? ?? 0, row['advanceApplied'] as num? ?? 0,
                    row['amountDue'] as num? ?? 0, row['advanceRefund'] as num? ?? 0,
                    row['advancePending'] == true,
                  ),
            if (outside is List)
              for (final row in outside.whereType<Map>())
                SettlementAdvanceLine(row['playerName']?.toString() ?? row['userId']?.toString() ?? '',
                  0, 0, 0, row['advanceRefund'] as num? ?? 0, row['advancePending'] == true),
          ];
          if (advances.isNotEmpty && confirmAdvances != null && !await confirmAdvances(advances)) return current;
          final approveRes = await dio.post(
            '/api/v1/sessions/$sessionId/settlement/approve',
            options: _settlementRequestOptions(sessionId),
            data: {
              'input': {
                'shuttlecockUsed': shuttlecockUsed,
                'shuttlecockPrice': shuttlePrice,
                'courtRentalCost': courtCost,
                'extraExpense': extraFee,
                'overrides': [],
                'confirmRemainingNoShows': true,
                'monthlyExemptCourtOnly': monthlyExemptCourtOnly,
              },
              'previewToken': previewToken,
            },
          );
          if (approveRes.statusCode == 200 && approveRes.data != null) {
            final payload = approveRes.data is Map<String, dynamic> && approveRes.data.containsKey('result')
                ? approveRes.data['result']
                : approveRes.data;
            if (payload is Map<String, dynamic>) {
              final entity = SessionSettlementDto.fromJson(payload).toEntity();
              _settlementCache[sessionId] = entity;
              return entity;
            }
          }
        }
      }
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Lỗi tính toán quyết toán từ máy chủ (${e.response?.statusCode}).');
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(
        message: e.toString(),
        originalError: e,
      );
    }

    throw AppException(
      message: 'Không thể nhận dữ liệu quyết toán từ máy chủ.',
    );
  }

  @override
  Future<SessionSettlement> prepareMemberBankTransfer({required String sessionId, required String userId}) async {
    try {
      final res = await dio.post(
        '/api/v1/sessions/$sessionId/settlement/members/$userId/bank-transfer',
        options: _settlementRequestOptions(sessionId),
      );
      final payload = res.data is Map<String, dynamic> && res.data.containsKey('result') ? res.data['result'] : res.data;
      final entity = SessionSettlementDto.fromJson(payload as Map<String, dynamic>).toEntity();
      _settlementCache[sessionId] = entity;
      return entity;
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Không thể tạo mã QR.');
    }
  }

  @override
  Future<SessionSettlement> markMemberPaid({
    required String sessionId,
    required String userId,
    int? bankReceiptAmount,
  }) async {
    try {
      final action = bankReceiptAmount == null ? 'pay' : 'bank-confirmation';
      final res = await dio.post(
        '/api/v1/sessions/$sessionId/settlement/members/$userId/$action',
        options: _settlementRequestOptions(sessionId),
        data: bankReceiptAmount == null ? null : {'amount': bankReceiptAmount},
      );
      if (res.statusCode == 200 && res.data != null) {
        final payload = res.data is Map<String, dynamic> && res.data.containsKey('result') ? res.data['result'] : res.data;
        if (payload is Map<String, dynamic>) {
          final entity = SessionSettlementDto.fromJson(payload).toEntity();
          _settlementCache[sessionId] = entity;
          return entity;
        }
      }
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Lỗi xác nhận thanh toán (${e.response?.statusCode}).');
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(message: e.toString(), originalError: e);
    }

    throw AppException(message: 'Không thể xác nhận thanh toán từ máy chủ.');
  }

  @override
  Future<SessionSettlement> requestCashPayment({
    required String sessionId,
    required String userId,
    String? feeId,
  }) async {
    try {
      final res = await dio.post(
        '/api/v1/sessions/$sessionId/settlement/members/$userId/cash-request',
        options: _settlementRequestOptions(sessionId),
      );
      if (res.statusCode == 200 && res.data != null) {
        final payload = res.data is Map<String, dynamic> && res.data.containsKey('result') ? res.data['result'] : res.data;
        if (payload is Map<String, dynamic>) {
          final entity = SessionSettlementDto.fromJson(payload).toEntity();
          _settlementCache[sessionId] = entity;
          return entity;
        }
      }
    } on DioException catch (e) {
      throw _extractDioException(e, defaultMessage: 'Không thể gửi yêu cầu tiền mặt.');
    }
    throw AppException(message: 'Không thể gửi yêu cầu tiền mặt.');
  }


}
