// lib/domain/entities/session/session.dart

import '../../enums/session_enums.dart';

class Session {
  final String id;
  final String groupId;
  final String clubName;
  final String title;
  final DateTime startTime;
  final DateTime endTime;
  final String courtLocation;
  final String? address;
  final double? lat;
  final double? lng;
  final int courtCount;
  final int playersPerTeam;
  final int targetPlayerPerCourt;
  final int maxPlayers;
  final DateTime deadlineBooking;
  final double courtRentalCost;
  final SessionStatus status;
  final int confirmedCount;
  final int waitingCount;
  final int? minimumPlayers;
  final int? shortageCheckMinutes;
  final DateTime? shortageReminderAt;
  final bool shortageReminderSent;
  final bool advanceEnabled;
  final bool earlyBookingEnabled;
  final DateTime? publicBookingOpenAt;
  final DateTime? earlyBookingStartedAt;
  final int? earlyBookingMinutes;
  final int? advanceAmount;
  final bool isBookedByCurrentUser;
  final BookingStatus? currentUserBookingStatus;
  final int currentUserQueueOrder;

  const Session({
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
    this.earlyBookingEnabled = false,
    this.publicBookingOpenAt,
    this.earlyBookingStartedAt,
    this.earlyBookingMinutes,
    this.advanceAmount,
    this.isBookedByCurrentUser = false,
    this.currentUserBookingStatus,
    this.currentUserQueueOrder = 0,
  });

  bool get isFull => confirmedCount >= maxPlayers;
  int get slotsRemaining => (maxPlayers - confirmedCount).clamp(0, maxPlayers);
  bool get isExpired => DateTime.now().toUtc().isAfter(deadlineBooking);

  bool get isCourtPass =>
      title.toUpperCase().contains('[PASS SÂN]') ||
      title.toUpperCase().contains('PASS SÂN') ||
      courtLocation.toUpperCase().contains('PASS SÂN') ||
      courtLocation.toUpperCase().contains('[PASS');

  String get cleanCourtLocation {
    var loc = courtLocation;
    loc = loc.replaceAll(RegExp(r'\(LH:\s*[^\)]+\)'), '').trim();
    if (loc.toUpperCase().startsWith('[PASS SÂN]')) {
      loc = loc.substring('[PASS SÂN]'.length).trim();
    }
    return loc.isEmpty ? courtLocation : loc;
  }

  String? get contactPhone {
    final match = RegExp(r'\(LH:\s*([^\)]+)\)').firstMatch(courtLocation);
    if (match != null) return match.group(1)?.trim();
    return null;
  }

  Session copyWith({
    String? id,
    String? groupId,
    String? clubName,
    String? title,
    DateTime? startTime,
    DateTime? endTime,
    String? courtLocation,
    String? address,
    double? lat,
    double? lng,
    int? courtCount,
    int? playersPerTeam,
    int? targetPlayerPerCourt,
    int? maxPlayers,
    DateTime? deadlineBooking,
    double? courtRentalCost,
    SessionStatus? status,
    int? confirmedCount,
    int? waitingCount,
    bool? isBookedByCurrentUser,
    BookingStatus? currentUserBookingStatus,
    int? currentUserQueueOrder,
    bool? shortageReminderSent,
  }) {
    return Session(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      clubName: clubName ?? this.clubName,
      title: title ?? this.title,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      courtLocation: courtLocation ?? this.courtLocation,
      address: address ?? this.address,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      courtCount: courtCount ?? this.courtCount,
      playersPerTeam: playersPerTeam ?? this.playersPerTeam,
      targetPlayerPerCourt: targetPlayerPerCourt ?? this.targetPlayerPerCourt,
      maxPlayers: maxPlayers ?? this.maxPlayers,
      deadlineBooking: deadlineBooking ?? this.deadlineBooking,
      courtRentalCost: courtRentalCost ?? this.courtRentalCost,
      status: status ?? this.status,
      confirmedCount: confirmedCount ?? this.confirmedCount,
      waitingCount: waitingCount ?? this.waitingCount,
      minimumPlayers: minimumPlayers,
      shortageCheckMinutes: shortageCheckMinutes,
      shortageReminderAt: shortageReminderAt,
      shortageReminderSent: shortageReminderSent ?? this.shortageReminderSent,
      advanceEnabled: advanceEnabled,
      earlyBookingEnabled: earlyBookingEnabled,
      publicBookingOpenAt: publicBookingOpenAt,
      earlyBookingStartedAt: earlyBookingStartedAt,
      earlyBookingMinutes: earlyBookingMinutes,
      advanceAmount: advanceAmount,
      isBookedByCurrentUser: isBookedByCurrentUser ?? this.isBookedByCurrentUser,
      currentUserBookingStatus: currentUserBookingStatus ?? this.currentUserBookingStatus,
      currentUserQueueOrder: currentUserQueueOrder ?? this.currentUserQueueOrder,
    );
  }
}
