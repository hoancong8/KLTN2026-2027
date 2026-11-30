// lib/data/dto/session/session_dto.dart

class SessionDto {
  final String id;
  final String groupId;
  final String clubName;
  final String title;
  final String startTime;
  final String endTime;
  final String courtLocation;
  final String? address;
  final double? lat;
  final double? lng;
  final int courtCount;
  final int playersPerTeam;
  final int targetPlayerPerCourt;
  final int maxPlayers;
  final String deadlineBooking;
  final double courtRentalCost;
  final String status;
  final int confirmedCount;
  final int waitingCount;
  final int? minimumPlayers;
  final int? shortageCheckMinutes;
  final DateTime? shortageReminderAt;
  final bool shortageReminderSent;
  final bool advanceEnabled;
  final int? advanceAmount;
  final bool earlyBookingEnabled;
  final DateTime? publicBookingOpenAt;
  final DateTime? earlyBookingStartedAt;
  final int? earlyBookingMinutes;
  final bool isBookedByCurrentUser;
  final String? currentUserBookingStatus;
  final int currentUserQueueOrder;

  SessionDto({
    required this.id,
    required this.groupId,
    required this.clubName,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.courtLocation,
    this.address,
    this.lat,
    this.lng,
    required this.courtCount,
    this.playersPerTeam = 2,
    required this.targetPlayerPerCourt,
    required this.maxPlayers,
    required this.deadlineBooking,
    required this.courtRentalCost,
    required this.status,
    required this.confirmedCount,
    required this.waitingCount,
    this.minimumPlayers,
    this.shortageCheckMinutes,
    this.shortageReminderAt,
    this.shortageReminderSent = false,
    this.advanceEnabled = false,
    this.advanceAmount,
    this.earlyBookingEnabled = false,
    this.publicBookingOpenAt,
    this.earlyBookingStartedAt,
    this.earlyBookingMinutes,
    this.isBookedByCurrentUser = false,
    this.currentUserBookingStatus,
    this.currentUserQueueOrder = 0,
  });

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _parseDouble(dynamic value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static bool _parseBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }

  factory SessionDto.fromJson(dynamic rawJson) {
    if (rawJson is! Map) {
      return SessionDto(
        id: '',
        groupId: '',
        clubName: '',
        title: '',
        startTime: '',
        endTime: '',
        courtLocation: '',
        courtCount: 0,
        targetPlayerPerCourt: 0,
        maxPlayers: 0,
        deadlineBooking: '',
        courtRentalCost: 0.0,
        status: '1',
        confirmedCount: 0,
        waitingCount: 0,
      );
    }
    final json = rawJson;
    return SessionDto(
      id: json['id']?.toString() ?? '',
      groupId: json['groupId']?.toString() ?? '',
      clubName: json['clubName']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      courtLocation: json['courtLocation']?.toString() ?? '',
      address: json['address']?.toString(),
      lat: json['lat'] != null ? _parseDouble(json['lat']) : null,
      lng: json['lng'] != null ? _parseDouble(json['lng']) : null,
      courtCount: _parseInt(json['courtCount']),
      playersPerTeam: json['playersPerTeam'] == null ? 2 : _parseInt(json['playersPerTeam']),
      targetPlayerPerCourt: _parseInt(json['targetPlayerPerCourt']),
      maxPlayers: _parseInt(json['maxPlayers']),
      deadlineBooking: json['deadlineBooking']?.toString() ?? '',
      courtRentalCost: _parseDouble(
        json['courtRentalCost'] ??
            json['CourtRentalCost'] ??
            json['court_rental_cost'] ??
            json['courtCost'] ??
            json['CourtCost'] ??
            json['courtFee'] ??
            json['CourtFee'],
      ),
      status: json['status']?.toString() ?? '1',
      confirmedCount: _parseInt(json['confirmedCount']),
      waitingCount: _parseInt(json['waitingCount']),
      minimumPlayers: json['minimumPlayers'] == null ? null : _parseInt(json['minimumPlayers']),
      shortageCheckMinutes: json['shortageCheckMinutes'] == null ? null : _parseInt(json['shortageCheckMinutes']),
      shortageReminderAt: DateTime.tryParse(json['shortageReminderAt']?.toString() ?? ''),
      shortageReminderSent: _parseBool(json['shortageReminderSent']),
      advanceEnabled: _parseBool(json['advanceEnabled']),
      earlyBookingEnabled: _parseBool(json['earlyBookingEnabled']),
      publicBookingOpenAt: DateTime.tryParse(json['publicBookingOpenAt']?.toString() ?? ''),
      earlyBookingStartedAt: DateTime.tryParse(json['earlyBookingStartedAt']?.toString() ?? ''),
      earlyBookingMinutes: json['earlyBookingMinutes'] == null ? null : _parseInt(json['earlyBookingMinutes']),
      advanceAmount: json['advanceAmount'] == null ? null : _parseInt(json['advanceAmount']),
      isBookedByCurrentUser: _parseBool(json['isBookedByCurrentUser']),
      currentUserBookingStatus: json['currentUserBookingStatus']?.toString(),
      currentUserQueueOrder: _parseInt(json['currentUserQueueOrder']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'groupId': groupId,
    'clubName': clubName,
    'title': title,
    'startTime': startTime,
    'endTime': endTime,
    'courtLocation': courtLocation,
    if (address != null) 'address': address,
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
    'courtCount': courtCount,
    'playersPerTeam': playersPerTeam,
    'targetPlayerPerCourt': targetPlayerPerCourt,
    'maxPlayers': maxPlayers,
    'deadlineBooking': deadlineBooking,
    'courtRentalCost': courtRentalCost,
    'status': status,
    'confirmedCount': confirmedCount,
    'waitingCount': waitingCount,
    if (minimumPlayers != null) 'minimumPlayers': minimumPlayers,
    if (shortageCheckMinutes != null) 'shortageCheckMinutes': shortageCheckMinutes,
    if (shortageReminderAt != null) 'shortageReminderAt': shortageReminderAt!.toIso8601String(),
    'shortageReminderSent': shortageReminderSent,
    'earlyBookingEnabled': earlyBookingEnabled,
    if (publicBookingOpenAt != null) 'publicBookingOpenAt': publicBookingOpenAt!.toUtc().toIso8601String(),
    if (earlyBookingStartedAt != null) 'earlyBookingStartedAt': earlyBookingStartedAt!.toUtc().toIso8601String(),
    if (earlyBookingMinutes != null) 'earlyBookingMinutes': earlyBookingMinutes,
    'isBookedByCurrentUser': isBookedByCurrentUser,
    'currentUserBookingStatus': currentUserBookingStatus,
    'currentUserQueueOrder': currentUserQueueOrder,
  };
}
