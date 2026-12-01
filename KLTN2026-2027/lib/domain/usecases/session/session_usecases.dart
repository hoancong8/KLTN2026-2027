// lib/domain/usecases/session/session_usecases.dart

import '../../entities/session/create_court_pass_params.dart';
import '../../entities/session/guest_recruitment.dart';
import '../../entities/session/session.dart';
import '../../entities/session/session_booking.dart';
import '../../entities/session/session_detail.dart';
import '../../repositories/session_repository.dart';

class CreateSessionParams {
  final String clubId;
  final String title;
  final DateTime startTime;
  final DateTime endTime;
  final String courtLocation;
  final int courtCount;
  final int playersPerTeam;
  final int targetPlayerPerCourt;
  final int? maxPlayers;
  final DateTime? deadlineBooking;
  final double courtRentalCost;
  final String? address;
  final double? lat;
  final double? lng;
  final int? minimumPlayers;
  final int? shortageCheckMinutes;
  final bool? advanceEnabled;
  final int? advanceAmount;
  final bool earlyBookingEnabled;
  final int? earlyBookingMinutes;

  const CreateSessionParams({
    required this.clubId,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.courtLocation,
    this.courtCount = 1,
    this.playersPerTeam = 2,
    this.targetPlayerPerCourt = 6,
    this.maxPlayers,
    this.deadlineBooking,
    this.courtRentalCost = 0.0,
    this.address,
    this.lat,
    this.lng,
    this.minimumPlayers,
    this.shortageCheckMinutes,
    this.advanceEnabled,
    this.advanceAmount,
    this.earlyBookingEnabled = false,
    this.earlyBookingMinutes,
  });
}

class CreateSessionUseCase {
  final SessionRepository repository;
  CreateSessionUseCase(this.repository);

  Future<String> execute(CreateSessionParams params) {
    return repository.createSession(
      clubId: params.clubId,
      title: params.title,
      startTime: params.startTime,
      endTime: params.endTime,
      courtLocation: params.courtLocation,
      courtCount: params.courtCount,
      playersPerTeam: params.playersPerTeam,
      targetPlayerPerCourt: params.targetPlayerPerCourt,
      maxPlayers: params.maxPlayers,
      deadlineBooking: params.deadlineBooking,
      courtRentalCost: params.courtRentalCost,
      address: params.address,
      lat: params.lat,
      lng: params.lng,
      minimumPlayers: params.minimumPlayers,
      shortageCheckMinutes: params.shortageCheckMinutes,
      advanceEnabled: params.advanceEnabled,
      advanceAmount: params.advanceAmount,
      earlyBookingEnabled: params.earlyBookingEnabled,
      earlyBookingMinutes: params.earlyBookingMinutes,
    );
  }
}

class GetClubSessionsUseCase {
  final SessionRepository repository;
  GetClubSessionsUseCase(this.repository);

  Future<List<Session>> execute(String clubId) => repository.getClubSessions(clubId);
}

class GetSessionDetailUseCase {
  final SessionRepository repository;
  GetSessionDetailUseCase(this.repository);

  Future<SessionDetail> execute(String sessionId) => repository.getSessionDetail(sessionId);
}

class UpdateSessionParams {
  final String sessionId;
  final String title;
  final DateTime startTime;
  final DateTime endTime;
  final String courtLocation;
  final int courtCount;
  final int maxPlayers;
  final DateTime deadlineBooking;
  final int? minimumPlayers;
  final int? shortageCheckMinutes;
  final bool? advanceEnabled;
  final int? advanceAmount;
  final bool? earlyBookingEnabled;
  final int? earlyBookingMinutes;

  const UpdateSessionParams({
    required this.sessionId,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.courtLocation,
    required this.courtCount,
    required this.maxPlayers,
    required this.deadlineBooking,
    this.minimumPlayers,
    this.shortageCheckMinutes,
    this.advanceEnabled,
    this.advanceAmount,
    this.earlyBookingEnabled,
    this.earlyBookingMinutes,
  });
}

class UpdateSessionUseCase {
  final SessionRepository repository;
  UpdateSessionUseCase(this.repository);

  Future<void> execute(UpdateSessionParams params) {
    return repository.updateSession(
      sessionId: params.sessionId,
      title: params.title,
      startTime: params.startTime,
      endTime: params.endTime,
      courtLocation: params.courtLocation,
      courtCount: params.courtCount,
      maxPlayers: params.maxPlayers,
      deadlineBooking: params.deadlineBooking,
      minimumPlayers: params.minimumPlayers,
      shortageCheckMinutes: params.shortageCheckMinutes,
      advanceEnabled: params.advanceEnabled,
      advanceAmount: params.advanceAmount,
      earlyBookingEnabled: params.earlyBookingEnabled,
      earlyBookingMinutes: params.earlyBookingMinutes,
    );
  }
}

class SetShortageReminderUseCase {
  final SessionRepository repository;
  SetShortageReminderUseCase(this.repository);

  Future<void> execute(String sessionId, int? delayMinutes) =>
      repository.setShortageReminder(sessionId, delayMinutes);
}

class UpdateSessionStatusUseCase {
  final SessionRepository repository;
  UpdateSessionStatusUseCase(this.repository);

  Future<void> execute(
    String sessionId,
    String status, {
    bool confirmRemainingNoShows = true,
    int playersPerTeam = 2,
  }) =>
      repository.updateSessionStatus(
        sessionId,
        status,
        confirmRemainingNoShows: confirmRemainingNoShows,
        playersPerTeam: playersPerTeam,
      );
}

class DeleteSessionUseCase {
  final SessionRepository repository;
  DeleteSessionUseCase(this.repository);

  Future<void> execute(String sessionId) => repository.deleteSession(sessionId);
}

class VoteBookingUseCase {
  final SessionRepository repository;
  VoteBookingUseCase(this.repository);

  Future<SessionBooking> execute(String sessionId) => repository.voteBooking(sessionId);
}

class CancelBookingUseCase {
  final SessionRepository repository;
  CancelBookingUseCase(this.repository);

  Future<void> execute(String sessionId) => repository.cancelBooking(sessionId);
}

class ConfirmBookingUseCase {
  final SessionRepository repository;
  ConfirmBookingUseCase(this.repository);

  Future<void> execute(String sessionId, String bookingId) =>
      repository.confirmBooking(sessionId, bookingId);
}

class RejectBookingUseCase {
  final SessionRepository repository;
  RejectBookingUseCase(this.repository);

  Future<void> execute(String sessionId, String bookingId, {String? reason}) =>
      repository.rejectBooking(sessionId, bookingId, reason: reason);
}

class GetSessionBookingsUseCase {
  final SessionRepository repository;
  GetSessionBookingsUseCase(this.repository);

  Future<List<SessionBooking>> execute(String sessionId) =>
      repository.getSessionBookings(sessionId);
}

class GetMyBookingUseCase {
  final SessionRepository repository;
  GetMyBookingUseCase(this.repository);

  Future<SessionBooking?> execute(String sessionId) => repository.getMyBooking(sessionId);
}

class CreateRecruitmentParams {
  final String sessionId;
  final int slotsNeeded;
  final String minSkillLevel;
  final double sharedCost;
  final double scanRadiusKm;
  final bool hidePlayerList;
  final double? femaleDiscount;
  final double? femaleSharedCost;

  const CreateRecruitmentParams({
    required this.sessionId,
    required this.slotsNeeded,
    this.minSkillLevel = 'NB',
    this.sharedCost = 0.0,
    this.scanRadiusKm = 5.0,
    this.hidePlayerList = false,
    this.femaleDiscount,
    this.femaleSharedCost,
  });
}

class CreateRecruitmentUseCase {
  final SessionRepository repository;
  CreateRecruitmentUseCase(this.repository);

  Future<String> execute(CreateRecruitmentParams params) {
    return repository.createRecruitment(
      sessionId: params.sessionId,
      slotsNeeded: params.slotsNeeded,
      minSkillLevel: params.minSkillLevel,
      sharedCost: params.sharedCost,
      scanRadiusKm: params.scanRadiusKm,
      hidePlayerList: params.hidePlayerList,
      femaleDiscount: params.femaleDiscount,
      femaleSharedCost: params.femaleSharedCost,
    );
  }
}

class GetSessionRecruitmentUseCase {
  final SessionRepository repository;
  GetSessionRecruitmentUseCase(this.repository);

  Future<GuestRecruitment?> execute(String sessionId) =>
      repository.getSessionRecruitment(sessionId);
}

class DeleteRecruitmentUseCase {
  final SessionRepository repository;
  DeleteRecruitmentUseCase(this.repository);

  Future<void> execute(String sessionId) => repository.deleteRecruitment(sessionId);
}

class ExploreRecruitmentsUseCase {
  final SessionRepository repository;
  ExploreRecruitmentsUseCase(this.repository);

  Future<List<GuestRecruitment>> execute({
    double? latitude,
    double? longitude,
    double? radiusKm,
    String? minSkillLevel,
  }) =>
      repository.exploreRecruitments(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        minSkillLevel: minSkillLevel,
      );
}

class JoinRecruitmentUseCase {
  final SessionRepository repository;
  JoinRecruitmentUseCase(this.repository);

  Future<SessionBooking> execute(String recruitmentId) =>
      repository.joinRecruitment(recruitmentId);
}

class CancelRecruitmentBookingUseCase {
  final SessionRepository repository;
  CancelRecruitmentBookingUseCase(this.repository);

  Future<void> execute(String recruitmentId) =>
      repository.cancelRecruitmentBooking(recruitmentId);
}

class CreateCourtPassUseCase {
  final SessionRepository repository;
  CreateCourtPassUseCase(this.repository);

  Future<String> execute(CreateCourtPassParams params) =>
      repository.createCourtPass(params);
}
