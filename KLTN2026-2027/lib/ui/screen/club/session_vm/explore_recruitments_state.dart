// lib/ui/screen/club/session_vm/explore_recruitments_state.dart

import '../../../../domain/entities/session/guest_recruitment.dart';
import '../../../../domain/exceptions/app_exception.dart';
import '../../../../widget/explore_area_skill_filter.dart';

class ExploreRecruitmentsState {
  final bool isLoading;
  final bool isJoining;
  final List<GuestRecruitment> recruitments;
  final double radiusKm;
  final String? selectedSkillLevel;
  final String? selectedArea;
  final String searchTerm;
  final double? latitude;
  final double? longitude;
  final bool isLocating;
  final AppException? error;
  final String? errorMessage;
  final String? successMessage;
  final Set<String> joinedSessionIds;
  final Set<String> waitingSessionIds;
  final Set<String> myClubNames;

  const ExploreRecruitmentsState({
    this.isLoading = false,
    this.isJoining = false,
    this.recruitments = const [],
    this.radiusKm = 10.0,
    this.selectedSkillLevel,
    this.selectedArea,
    this.searchTerm = '',
    this.latitude,
    this.longitude,
    this.isLocating = false,
    this.error,
    this.errorMessage,
    this.successMessage,
    this.joinedSessionIds = const {},
    this.waitingSessionIds = const {},
    this.myClubNames = const {},
  });

  List<String> get availableAreas =>
      buildAreaFilterOptions(recruitments.map((r) => r.cleanCourtLocation));

  List<GuestRecruitment> get filteredRecruitments {
    final areaQuery = selectedArea?.trim() ?? '';
    final q = searchTerm.trim().toLowerCase();
    if (areaQuery.isEmpty && q.isEmpty) return recruitments;

    return recruitments.where((r) {
      if (!matchesAreaFilter(areaQuery, [r.cleanCourtLocation, r.courtLocation])) {
        return false;
      }

      if (q.isEmpty) return true;
      return r.clubName.toLowerCase().contains(q) ||
          r.courtLocation.toLowerCase().contains(q);
    }).toList();
  }

  ExploreRecruitmentsState copyWith({
    bool? isLoading,
    bool? isJoining,
    List<GuestRecruitment>? recruitments,
    double? radiusKm,
    String? selectedSkillLevel,
    bool clearSkillLevel = false,
    String? selectedArea,
    bool clearArea = false,
    String? searchTerm,
    double? latitude,
    double? longitude,
    bool? isLocating,
    AppException? error,
    String? errorMessage,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
    Set<String>? joinedSessionIds,
    Set<String>? waitingSessionIds,
    Set<String>? myClubNames,
  }) {
    return ExploreRecruitmentsState(
      isLoading: isLoading ?? this.isLoading,
      isJoining: isJoining ?? this.isJoining,
      recruitments: recruitments ?? this.recruitments,
      radiusKm: radiusKm ?? this.radiusKm,
      selectedSkillLevel: clearSkillLevel ? null : (selectedSkillLevel ?? this.selectedSkillLevel),
      selectedArea: clearArea ? null : (selectedArea ?? this.selectedArea),
      searchTerm: searchTerm ?? this.searchTerm,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isLocating: isLocating ?? this.isLocating,
      error: clearError ? null : (error ?? this.error),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess ? null : (successMessage ?? this.successMessage),
      joinedSessionIds: joinedSessionIds ?? this.joinedSessionIds,
      waitingSessionIds: waitingSessionIds ?? this.waitingSessionIds,
      myClubNames: myClubNames ?? this.myClubNames,
    );
  }
}
