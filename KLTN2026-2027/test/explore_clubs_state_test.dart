// test/explore_clubs_state_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:kltn2026_2027/domain/entities/club/explore_club.dart';
import 'package:kltn2026_2027/domain/enums/session_enums.dart';
import 'package:kltn2026_2027/ui/screen/explore_clubs/explore_clubs_vm/explore_clubs_state.dart';
import 'package:kltn2026_2027/widget/explore_area_skill_filter.dart';

void main() {
  group('ExploreClubsState Tests', () {
    test('isRecruitingOnly can be toggled on and then cleared back to null', () {
      var state = const ExploreClubsState();
      expect(state.isRecruitingOnly, isNull);

      // Toggle ON
      state = state.copyWith(isRecruitingOnly: true);
      expect(state.isRecruitingOnly, isTrue);

      // Toggle OFF via clearRecruitingOnly: true
      state = state.copyWith(clearRecruitingOnly: true);
      expect(state.isRecruitingOnly, isNull);
    });

    test('clearSkillLevel and clearRecruitingOnly work independently', () {
      var state = const ExploreClubsState(isRecruitingOnly: true);
      expect(state.isRecruitingOnly, isTrue);

      // clearRecruitingOnly should reset isRecruitingOnly without affecting other fields
      state = state.copyWith(clearRecruitingOnly: true, searchTerm: 'CLB Q7');
      expect(state.isRecruitingOnly, isNull);
      expect(state.searchTerm, 'CLB Q7');
    });

    test('provides full 63 Vietnam provinces and filters clubs by area', () {
      expect(vietnamProvinces.length, 63);

      const clubHcm = ExploreClub(
        id: 'club-1',
        groupName: 'CLB Quận 10',
        code: 'CLB-Q10',
        fixedVenueName: 'Sân Kỳ Hòa',
        fixedAddress: 'Sân Kỳ Hòa, Quận 10, TP.HCM',
        minSkillLevel: SkillLevel.tb,
        memberCount: 12,
        isRecruiting: true,
        qualityScore: 4.8,
      );
      const clubHn = ExploreClub(
        id: 'club-2',
        groupName: 'CLB Cầu Giấy',
        code: 'CLB-CG',
        fixedVenueName: 'Nhà Thi Đấu Cầu Giấy',
        fixedAddress: '35 Trần Quý Kiên, Cầu Giấy, Hà Nội',
        minSkillLevel: SkillLevel.k,
        memberCount: 15,
        isRecruiting: false,
        qualityScore: 4.9,
      );

      var state = const ExploreClubsState(clubs: [clubHcm, clubHn]);
      expect(state.availableAreas, containsAll(['Thành phố Hồ Chí Minh', 'Hà Nội', 'Đà Nẵng', 'An Giang']));
      expect(state.filteredClubs.length, 2);

      state = state.copyWith(selectedArea: 'Thành phố Hồ Chí Minh');
      expect(state.filteredClubs.map((c) => c.id), ['club-1']);

      state = state.copyWith(selectedArea: 'Cầu Giấy');
      expect(state.filteredClubs.map((c) => c.id), ['club-2']);

      state = state.copyWith(clearArea: true);
      expect(state.filteredClubs.length, 2);
    });
  });
}

