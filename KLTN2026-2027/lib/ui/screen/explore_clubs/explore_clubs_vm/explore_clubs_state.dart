import '../../../../domain/entities/club/explore_club.dart';
import '../../../../domain/enums/session_enums.dart';
import '../../../../domain/exceptions/app_exception.dart';
import '../../../../widget/explore_area_skill_filter.dart';

class ExploreClubsState {
  final bool isLoading;
  final AppException? error;
  final List<ExploreClub> clubs;
  final double radiusKm;
  final SkillLevel? selectedSkillLevel;
  final String? selectedArea;
  final bool? isRecruitingOnly;
  final String searchTerm;
  final double? latitude;
  final double? longitude;

  const ExploreClubsState({
    this.isLoading = false,
    this.error,
    this.clubs = const [],
    this.radiusKm = 10.0,
    this.selectedSkillLevel,
    this.selectedArea,
    this.isRecruitingOnly,
    this.searchTerm = '',
    this.latitude,
    this.longitude,
  });

  List<String> get availableAreas =>
      buildAreaFilterOptions(clubs.map((c) => c.fixedAddress));

  List<ExploreClub> get filteredClubs {
    final areaQuery = selectedArea?.trim() ?? '';
    if (areaQuery.isEmpty) return clubs;
    return clubs
        .where((c) => matchesAreaFilter(areaQuery, [c.fixedAddress, c.fixedVenueName]))
        .toList();
  }

  ExploreClubsState copyWith({
    bool? isLoading,
    AppException? error,
    List<ExploreClub>? clubs,
    double? radiusKm,
    SkillLevel? selectedSkillLevel,
    bool clearSkillLevel = false,
    String? selectedArea,
    bool clearArea = false,
    bool? isRecruitingOnly,
    bool clearRecruitingOnly = false,
    String? searchTerm,
    double? latitude,
    double? longitude,
  }) {
    return ExploreClubsState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      clubs: clubs ?? this.clubs,
      radiusKm: radiusKm ?? this.radiusKm,
      selectedSkillLevel: clearSkillLevel ? null : (selectedSkillLevel ?? this.selectedSkillLevel),
      selectedArea: clearArea ? null : (selectedArea ?? this.selectedArea),
      isRecruitingOnly: clearRecruitingOnly ? null : (isRecruitingOnly ?? this.isRecruitingOnly),
      searchTerm: searchTerm ?? this.searchTerm,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }
}
