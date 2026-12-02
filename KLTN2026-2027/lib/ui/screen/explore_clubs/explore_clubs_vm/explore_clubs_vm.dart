import 'package:flutter_riverpod/legacy.dart';
import '../../../../app/provider.dart';
import '../../../../domain/entities/club/explore_club.dart';
import '../../../../domain/enums/session_enums.dart';
import '../../../../domain/exceptions/app_exception.dart';
import '../../../../domain/services/i_location_service.dart';
import '../../../../domain/usecases/club/explore_clubs_usecase.dart';
import '../../../../domain/usecases/club/get_my_clubs_usecase.dart';
import 'explore_clubs_state.dart';

class _JoinedClubIdentifiers {
  final Set<String> ids;
  final Set<String> codes;
  final Set<String> names;

  const _JoinedClubIdentifiers({
    required this.ids,
    required this.codes,
    required this.names,
  });
}

final exploreClubsViewModelProvider =
    StateNotifierProvider<ExploreClubsViewModel, ExploreClubsState>((ref) {
  return ExploreClubsViewModel(
    exploreClubsUseCase: ref.watch(exploreClubsUseCaseProvider),
    getMyClubsUseCase: ref.watch(getMyClubsUseCaseProvider),
    locationService: ref.watch(locationServiceProvider),
  );
});

class ExploreClubsViewModel extends StateNotifier<ExploreClubsState> {
  final ExploreClubsUseCase exploreClubsUseCase;
  final GetMyClubsUseCase getMyClubsUseCase;
  final ILocationService? locationService;

  ExploreClubsViewModel({
    required this.exploreClubsUseCase,
    required this.getMyClubsUseCase,
    this.locationService,
  }) : super(const ExploreClubsState()) {
    loadClubs();
  }

  Future<void> loadClubs() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      double? lat;
      double? lng;

      if (locationService != null) {
        try {
          final hasPerm = await locationService!.hasPermission();
          if (hasPerm) {
            final loc = await locationService!.getCurrentLocation();
            lat = loc.latitude;
            lng = loc.longitude;
            state = state.copyWith(latitude: lat, longitude: lng);
          }
        } catch (_) {
          lat = null;
          lng = null;
        }
      }

      final results = await Future.wait([
        exploreClubsUseCase.execute(ExploreClubsParams(
          latitude: lat,
          longitude: lng,
          radiusKm: null,
          skillLevel: state.selectedSkillLevel,
          isRecruiting: state.isRecruitingOnly,
          searchTerm: state.searchTerm.trim().isNotEmpty ? state.searchTerm.trim() : null,
        )),
        _fetchJoinedClubIdentifiers(),
      ]);

      final clubs = results[0] as List<ExploreClub>;
      final joined = results[1] as _JoinedClubIdentifiers;

      final availableClubs = clubs.where((c) {
        final id = c.id.trim().toLowerCase();
        final code = c.code.trim().toUpperCase();
        final name = c.groupName.trim().toLowerCase();

        if (id.isNotEmpty && joined.ids.contains(id)) return false;
        if (code.isNotEmpty && joined.codes.contains(code)) return false;
        if (name.isNotEmpty && joined.names.contains(name)) return false;
        return true;
      }).toList();

      availableClubs.sort((a, b) {
        if (lat != null && lng != null) {
          final distA = a.distanceKm ?? double.infinity;
          final distB = b.distanceKm ?? double.infinity;
          if (distA != distB) {
            return distA.compareTo(distB);
          }
        }
        final scoreCompare = b.qualityScore.compareTo(a.qualityScore);
        if (scoreCompare != 0) {
          return scoreCompare;
        }
        return a.groupName.compareTo(b.groupName);
      });

      state = state.copyWith(isLoading: false, clubs: availableClubs);
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: AppException(message: e.toString()),
      );
    }
  }

  Future<_JoinedClubIdentifiers> _fetchJoinedClubIdentifiers() async {
    try {
      final myClubs = await getMyClubsUseCase.execute();
      return _JoinedClubIdentifiers(
        ids: myClubs
            .map((c) => c.clubId.trim().toLowerCase())
            .where((s) => s.isNotEmpty)
            .toSet(),
        codes: myClubs
            .map((c) => c.clubCode.trim().toUpperCase())
            .where((s) => s.isNotEmpty)
            .toSet(),
        names: myClubs
            .map((c) => c.clubName.trim().toLowerCase())
            .where((s) => s.isNotEmpty)
            .toSet(),
      );
    } catch (_) {
      return const _JoinedClubIdentifiers(ids: {}, codes: {}, names: {});
    }
  }

  void setSearchTerm(String term) {
    state = state.copyWith(searchTerm: term);
    loadClubs();
  }

  void setSkillLevel(SkillLevel? skillLevel) {
    if (skillLevel == null) {
      state = state.copyWith(clearSkillLevel: true);
    } else {
      state = state.copyWith(selectedSkillLevel: skillLevel);
    }
    loadClubs();
  }

  void toggleRecruitingOnly([bool? value]) {
    final nextValue = value ?? !(state.isRecruitingOnly ?? false);
    if (!nextValue) {
      state = state.copyWith(clearRecruitingOnly: true);
    } else {
      state = state.copyWith(isRecruitingOnly: true);
    }
    loadClubs();
  }

  void setArea(String? area) {
    final normalized = area?.trim();
    if (normalized == null || normalized.isEmpty) {
      state = state.copyWith(clearArea: true);
    } else {
      state = state.copyWith(selectedArea: normalized);
    }
  }

  void clearFilters() {
    final needsReload = state.searchTerm.trim().isNotEmpty ||
        state.selectedSkillLevel != null ||
        state.isRecruitingOnly == true;
    state = state.copyWith(
      searchTerm: '',
      clearArea: true,
      clearSkillLevel: true,
      clearRecruitingOnly: true,
    );
    if (needsReload) {
      loadClubs();
    }
  }
}
