import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../app/provider.dart';
import '../../../../domain/entities/club/club_detail.dart';
import '../../../../domain/entities/club/club_fee_rule.dart';
import '../../../../domain/enums/session_enums.dart';
import '../../../../domain/exceptions/app_exception.dart';
import '../../../../domain/usecases/club/club_fee_rule_usecases.dart';
import '../../../../domain/usecases/club/get_club_detail_usecase.dart';
import '../../../../domain/usecases/club/join_request_usecases.dart';
import '../../../../domain/usecases/club/switch_club_context_usecase.dart';
import '../../../../domain/usecases/club/update_club_info_usecase.dart';
import '../../../../domain/usecases/club/update_club_schedules_usecase.dart';
import '../../club/club_vm/club_context_vm.dart';
import '../../club/session_vm/club_sessions_vm.dart';
import 'club_detail_state.dart';

final clubDetailViewModelProvider = StateNotifierProvider.autoDispose
    .family<ClubDetailViewModel, ClubDetailState, String>((ref, clubId) {
  return ClubDetailViewModel(
    ref: ref,
    clubId: clubId,
    getClubDetailUseCase: ref.watch(getClubDetailUseCaseProvider),
    createJoinRequestUseCase: ref.watch(createJoinRequestUseCaseProvider),
    switchClubContextUseCase: ref.watch(switchClubContextUseCaseProvider),
    updateClubInfoUseCase: ref.watch(updateClubInfoUseCaseProvider),
    updateClubSchedulesUseCase: ref.watch(updateClubSchedulesUseCaseProvider),
    getClubFeeRuleUseCase: ref.watch(getClubFeeRuleUseCaseProvider),
    updateClubFeeRuleUseCase: ref.watch(updateClubFeeRuleUseCaseProvider),
  );
});

class ClubDetailViewModel extends StateNotifier<ClubDetailState> {
  final Ref ref;
  final String clubId;
  final GetClubDetailUseCase getClubDetailUseCase;
  final CreateJoinRequestUseCase createJoinRequestUseCase;
  final SwitchClubContextUseCase switchClubContextUseCase;
  final UpdateClubInfoUseCase updateClubInfoUseCase;
  final UpdateClubSchedulesUseCase updateClubSchedulesUseCase;
  final GetClubFeeRuleUseCase getClubFeeRuleUseCase;
  final UpdateClubFeeRuleUseCase updateClubFeeRuleUseCase;

  ClubDetailViewModel({
    required this.ref,
    required this.clubId,
    required this.getClubDetailUseCase,
    required this.createJoinRequestUseCase,
    required this.switchClubContextUseCase,
    required this.updateClubInfoUseCase,
    required this.updateClubSchedulesUseCase,
    required this.getClubFeeRuleUseCase,
    required this.updateClubFeeRuleUseCase,
  }) : super(const ClubDetailState()) {
    loadDetail();
  }

  void _setState(ClubDetailState Function(ClubDetailState) update) {
    if (mounted) {
      state = update(state);
    }
  }

  Future<void> loadDetail() async {
    _setState((s) => s.copyWith(isLoading: true, error: null));
    try {
      final club = await getClubDetailUseCase.execute(clubId);
      if (!mounted) return;
      ClubFeeRule? feeRule;
      try {
        feeRule = await getClubFeeRuleUseCase.execute(clubId);
      } catch (_) {}
      _setState((s) => s.copyWith(isLoading: false, club: club, feeRule: feeRule));
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isLoading: false, error: e));
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isLoading: false,
          error: AppException(message: e.toString()),
        ),
      );
    }
  }

  Future<bool> sendJoinRequest(String? introduction) async {
    _setState((s) => s.copyWith(isSubmitting: true, error: null, successMessage: null));
    try {
      await createJoinRequestUseCase.execute(clubId, introduction: introduction);
      if (!mounted) return true;
      await loadDetail();
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          successMessage: 'Đã gửi yêu cầu gia nhập CLB thành công! Chờ duyệt nhé!',
        ),
      );
      return true;
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isSubmitting: false, error: e));
      return false;
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          error: AppException(message: e.toString()),
        ),
      );
      return false;
    }
  }

  Future<bool> switchContext() async {
    _setState((s) => s.copyWith(isSubmitting: true, error: null));
    try {
      final success = await ref.read(clubContextViewModelProvider.notifier).switchClub(clubId);
      _setState((s) => s.copyWith(isSubmitting: false));
      return success;
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isSubmitting: false, error: e));
      return false;
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          error: AppException(message: e.toString()),
        ),
      );
      return false;
    }
  }

  Future<bool> updateInfo({
    required String groupName,
    String? description,
    String? avatarUrl,
    String? fixedVenueName,
    String? fixedAddress,
    double? lat,
    double? lng,
    SkillLevel? minSkillLevel,
    SkillLevel? maxSkillLevel,
    required bool isRecruiting,
  }) async {
    _setState((s) => s.copyWith(isSubmitting: true, error: null, successMessage: null));
    try {
      await updateClubInfoUseCase.execute(UpdateClubInfoParams(
        clubId: clubId,
        groupName: groupName,
        description: description,
        avatarUrl: avatarUrl,
        fixedVenueName: fixedVenueName,
        fixedAddress: fixedAddress,
        lat: lat,
        lng: lng,
        minSkillLevel: minSkillLevel,
        maxSkillLevel: maxSkillLevel,
        isRecruiting: isRecruiting,
      ));
      if (!mounted) return true;
      await loadDetail();
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          successMessage: 'Cập nhật thông tin CLB thành công!',
        ),
      );
      return true;
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isSubmitting: false, error: e));
      return false;
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          error: AppException(message: e.toString()),
        ),
      );
      return false;
    }
  }

  Future<bool> updateSchedules(
    List<ClubScheduleInput> schedules, {
    int? courtCount,
    double? courtRentalCost,
  }) async {
    _setState((s) => s.copyWith(isSubmitting: true, error: null, successMessage: null));
    try {
      await updateClubSchedulesUseCase.execute(
        clubId,
        schedules,
        courtCount: courtCount,
        courtRentalCost: courtRentalCost,
      );
      if (!mounted) return true;
      await loadDetail();
      if (!mounted) return true;
      ref.invalidate(clubSessionsViewModelProvider(clubId));
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          successMessage: 'Cập nhật lịch tuần CLB thành công!',
        ),
      );
      return true;
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isSubmitting: false, error: e));
      return false;
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          error: AppException(message: e.toString()),
        ),
      );
      return false;
    }
  }

  Future<bool> updateFeeRule({
    required int feeMode,
    required double monthlyFee,
    required double dailyMemberFee,
    required double guestFee,
    required double femaleDiscountMonthly,
    required double femaleDiscountDaily,
    required double femaleDiscountGuest,
    required int roundRule,
  }) async {
    _setState((s) => s.copyWith(isSubmitting: true, error: null, successMessage: null));
    try {
      final updatedRule = await updateClubFeeRuleUseCase.execute(
        clubId,
        feeMode: feeMode,
        monthlyFee: monthlyFee,
        dailyMemberFee: dailyMemberFee,
        guestFee: guestFee,
        femaleDiscountMonthly: femaleDiscountMonthly,
        femaleDiscountDaily: femaleDiscountDaily,
        femaleDiscountGuest: femaleDiscountGuest,
        roundRule: roundRule,
      );
      if (!mounted) return true;
      ref.invalidate(clubFeeRuleProvider(clubId));
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          feeRule: updatedRule,
          successMessage: 'Cập nhật biểu phí câu lạc bộ thành công!',
        ),
      );
      return true;
    } on AppException catch (e) {
      _setState((s) => s.copyWith(isSubmitting: false, error: e));
      return false;
    } catch (e) {
      _setState(
        (s) => s.copyWith(
          isSubmitting: false,
          error: AppException(message: e.toString()),
        ),
      );
      return false;
    }
  }
}
