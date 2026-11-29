// lib/ui/screen/club/session_operations/session_rotation_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/consts/app_dimens.dart';
import '../../../../app/provider.dart';
import '../../../../app/theme/theme.dart';
import '../../../../domain/entities/session/session_rotation.dart';
import '../../../../domain/enums/club_role.dart';
import '../../../../widget/app_shimmer.dart';
import '../../../../widget/badminton_court_widget.dart';
import '../../../../app/services/realtime_hub_service.dart';
import '../club_vm/club_context_vm.dart';
import '../session_vm/session_detail_vm.dart';

final sessionRotationNotifierProvider = StateNotifierProvider.autoDispose
    .family<
      SessionRotationNotifier,
      AsyncValue<SessionRotationSnapshot>,
      String
    >((ref, sessionId) {
      final repo = ref.watch(sessionOperationsRepositoryProvider);
      return SessionRotationNotifier(repo, sessionId);
    });

class SessionRotationNotifier
    extends StateNotifier<AsyncValue<SessionRotationSnapshot>> {
  final dynamic _repo;
  final String sessionId;

  SessionRotationNotifier(this._repo, this.sessionId)
    : super(const AsyncValue.loading()) {
    loadRotation();
  }

  Future<void> loadRotation({bool silent = false}) async {
    try {
      if (!silent) {
        state = const AsyncValue.loading();
      }
      final data = await _repo.getRotation(sessionId);
      state = AsyncValue.data(data);
    } catch (e, st) {
      if (!silent) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  Future<void> startMatch(String matchId) async {
    try {
      final updated = await _repo.startMatch(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> finishMatch(String matchId) async {
    try {
      final updated = await _repo.finishMatch(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> generateProposals() async {
    try {
      final updated = await _repo.generateProposals(sessionId);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> initializeRotation() async {
    try {
      final updated = await _repo.initializeRotation(sessionId);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> restoreProposal(String matchId) async {
    try {
      final updated = await _repo.restoreProposal(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> pausePlayer(String userId, bool isPaused) async {
    try {
      final updated = await _repo.pausePlayer(
        sessionId: sessionId,
        userId: userId,
        isPaused: isPaused,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> swapPlayers(
    String matchId,
    List<String> teamAUserIds,
    List<String> teamBUserIds,
  ) async {
    try {
      final updated = await _repo.swapMatchPlayers(
        sessionId: sessionId,
        matchId: matchId,
        teamAUserIds: teamAUserIds,
        teamBUserIds: teamBUserIds,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> setThreePlayerMode(ThreePlayerMatchMode mode) async {
    try {
      final updated = await _repo.setThreePlayerMode(
        sessionId: sessionId,
        mode: mode,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> movePlayer({
    required DraggingPlayerPayload payload,
    String? targetCourtMatchId,
    String? targetTeam,
    int? targetSpotIndex,
  }) async {
    try {
      final updated = await _repo.movePlayer(
        sessionId: sessionId,
        payload: payload,
        targetCourtMatchId: targetCourtMatchId,
        targetTeam: targetTeam,
        targetSpotIndex: targetSpotIndex,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> clearCourt(String matchId) async {
    try {
      final updated = await _repo.clearCourt(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> swapCourtTeams(CourtMatch court) async {
    final teamAIds = court.teamB.map((p) => p.userId).toList();
    final teamBIds = court.teamA.map((p) => p.userId).toList();
    await swapPlayers(court.matchId, teamAIds, teamBIds);
  }
}

class SessionRotationScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const SessionRotationScreen({super.key, required this.sessionId});

  @override
  ConsumerState<SessionRotationScreen> createState() =>
      _SessionRotationScreenState();
}

class _SessionRotationScreenState extends ConsumerState<SessionRotationScreen> {
  RotationMode _mode = RotationMode.auto;
  Timer? _pollingTimer;
  StreamSubscription? _rotationSub;
  StreamSubscription? _bookingSub;
  StreamSubscription? _reconnectSub;

  @override
  void initState() {
    super.initState();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
    try {
      await RealtimeHubService.instance.start();
      await RealtimeHubService.instance.joinSession(widget.sessionId);
    } catch (_) {}

    _rotationSub = RealtimeHubService.instance.onRotationChanged.listen((data) {
      final sid = data['sessionId']?.toString() ?? data['SessionId']?.toString();
      if (sid == null || sid.toLowerCase() == widget.sessionId.toLowerCase()) {
        if (mounted) {
          ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
        }
      }
    });

    _bookingSub = RealtimeHubService.instance.onBookingUpdated.listen((data) {
      final sid = data['sessionId']?.toString() ?? data['SessionId']?.toString();
      if (sid == null || sid.toLowerCase() == widget.sessionId.toLowerCase()) {
        if (mounted) {
          ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
        }
      }
    });

    _reconnectSub = RealtimeHubService.instance.onReconnected.listen((_) {
      RealtimeHubService.instance.joinSession(widget.sessionId);
      if (mounted) {
        ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
      }
    });

    // Fallback an toàn chỉ chạy khi socket mất kết nối để tránh tự reload giật màn hình
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && !RealtimeHubService.instance.isConnected) {
        ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _rotationSub?.cancel();
    _bookingSub?.cancel();
    _reconnectSub?.cancel();
    _pollingTimer?.cancel();
    RealtimeHubService.instance.leaveSession(widget.sessionId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final detail = ref.watch(sessionDetailViewModelProvider(widget.sessionId)).detail;
    final activeContext = ref.watch(activeClubContextProvider);
    final isSameClub = detail != null && activeContext?.clubId == detail.session.groupId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final isDeputy = isSameClub && activeContext?.role == ClubRole.deputy;
    final canOperateRotation = isHost || isDeputy || (isSameClub && ref.hasClubPermission('OPERATIONS.MATCH.MANAGE'));
    final userProfile = ref.watch(currentUserProfileProvider);
    final currentUserId = userProfile?.id ?? ref.watch(authTokenProvider)?.userId;
    final currentUserName = userProfile?.userName;

    final effectiveMode = canOperateRotation ? _mode : RotationMode.auto;

    final asyncState = ref.watch(
      sessionRotationNotifierProvider(widget.sessionId),
    );
    final vm = ref.read(
      sessionRotationNotifierProvider(widget.sessionId).notifier,
    );

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              canOperateRotation
                  ? 'Điều Phối Trận Đấu & Xoay Tua Sân'
                  : 'Lịch Thi Đấu & Xoay Tua Sân',
              style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
            ),
            Text(
              canOperateRotation
                  ? (effectiveMode == RotationMode.auto
                      ? 'Tự động ghép cặp theo thời gian hồi sức & trình độ'
                      : 'Xếp thủ công linh hoạt bằng cách kéo thả')
                  : 'Theo dõi trực tiếp lượt thi đấu và vị trí sân của bạn',
              style: AppTypography.labelSmall.colored(colors.textMuted),
            ),
          ],
        ),
        backgroundColor: colors.surface,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: colors.textPrimary,
          ),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: colors.primary),
            onPressed: vm.loadRotation,
            tooltip: 'Làm mới',
          ),
        ],
      ),
      bottomNavigationBar: canOperateRotation
          ? Container(
              padding: AppSpacing.allBase,
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.cardBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        side: BorderSide(color: colors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        minimumSize: const Size(0, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.button,
                        ),
                      ),
                      icon: const Icon(Icons.how_to_reg_rounded),
                      label: const Text('Check-in Ra Sân'),
                      onPressed: () =>
                          context.push('/session/${widget.sessionId}/attendance'),
                    ),
                  ),
                  AppSpacing.gapW12,
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        minimumSize: const Size(0, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.button,
                        ),
                      ),
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: const Text('Tổng Kết Chi Phí'),
                      onPressed: () =>
                          context.push('/session/${widget.sessionId}/settlement'),
                    ),
                  ),
                ],
              ),
            )
          : null,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isTablet = constraints.maxWidth >= AppDimens.tabletBreakpoint;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: asyncState.when(
                loading: () => ListView(
                  padding: AppSpacing.allBase,
                  children: [
                    AppShimmer.card(height: 90),
                    AppSpacing.gapH16,
                    AppShimmer.line(width: 220, height: 20),
                    AppSpacing.gapH12,
                    AppShimmer.card(height: 180),
                    AppSpacing.gapH16,
                    AppShimmer.card(height: 180),
                  ],
                ),
                error: (err, _) => Padding(
                  padding: AppSpacing.allXl,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: colors.error,
                      ),
                      AppSpacing.gapH12,
                      Text(
                        'Không thể tải bàn xoay tua',
                        style: AppTypography.titleMedium.bold.colored(
                          colors.textPrimary,
                        ),
                      ),
                      AppSpacing.gapH4,
                      Text(
                        '$err',
                        style: AppTypography.bodySmall.colored(
                          colors.textMuted,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      AppSpacing.gapH16,
                      ElevatedButton.icon(
                        onPressed: vm.loadRotation,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Thử lại'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: AppColors.white,
                          minimumSize: const Size(120, 44),
                        ),
                      ),
                    ],
                  ),
                ),
                data: (snapshot) {
                  return RefreshIndicator(
                    onRefresh: vm.loadRotation,
                    color: colors.primary,
                    child: ListView(
                      padding: AppSpacing.allBase,
                      children: [
                        // 1. Mode Switcher (Auto Rotation vs Manual Drag & Drop) - Chỉ cho Host / Quản lý
                        if (canOperateRotation) ...[
                          _buildModeSwitcher(context),
                          AppSpacing.gapH12,
                        ],

                        // 2. Active Mode Status Banner
                        if (effectiveMode == RotationMode.auto)
                          _buildLiveStatusBanner(
                            context,
                            snapshot,
                            vm,
                            canManage: canOperateRotation,
                          )
                        else
                          _buildManualModeBanner(context, snapshot, vm),
                        AppSpacing.gapH12,

                        // 3. Card Tổng Quan Lượt Thi Đấu Của Bạn (cho mọi người tham gia & host) - Tạm ẩn theo yêu cầu
                        // _buildMyMatchOverviewCard(
                        //   context,
                        //   snapshot,
                        //   currentUserId: currentUserId,
                        //   currentUserName: currentUserName,
                        // ),
                        // AppSpacing.gapH16,

                        // 4. Courts & Matches
                        Text(
                          'Trạng thái các sân thi đấu (${snapshot.courts.length} sân)',
                          style: AppTypography.titleSmall.bold.colored(
                            colors.textPrimary,
                          ),
                        ),
                        AppSpacing.gapH8,

                        if (canOperateRotation && snapshot.courts.every((c) => c.state == 'Empty'))
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.08),
                              borderRadius: AppRadius.card,
                              border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
                                AppSpacing.gapW8,
                                Expanded(
                                  child: Text(
                                    snapshot.queuePlayers.isEmpty
                                        ? 'Chưa có tay vợt nào ra sân. Vui lòng bấm "Check-in Ra Sân" bên dưới để điểm danh trước khi tạo lượt đấu.'
                                        : 'Đã có ${snapshot.queuePlayers.length} tay vợt sẵn sàng. Bấm "Tạo Lượt Đấu Mới" hoặc "Khởi Tạo Lại Lượt Đấu" để xếp sân!',
                                    style: AppTypography.bodySmall.colored(colors.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (snapshot.courts.isEmpty)
                          Container(
                            padding: AppSpacing.allXl,
                            alignment: Alignment.center,
                            child: Column(
                              children: [
                                Icon(
                                  Icons.sports_tennis_rounded,
                                  size: 48,
                                  color: colors.textMuted,
                                ),
                                AppSpacing.gapH12,
                                Text(
                                  'Chưa có sân thi đấu nào được thiết lập cho buổi chơi này',
                                  style: AppTypography.bodyMedium.colored(
                                    colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (isTablet && snapshot.courts.length > 1)
                          Wrap(
                            spacing: 16,
                            runSpacing: 16,
                            children: snapshot.courts.map((court) {
                              final cardWidth = (constraints.maxWidth - 48) / 2;
                              return SizedBox(
                                width: cardWidth,
                                child: _buildCourtCard(
                                  context,
                                  court,
                                  snapshot.queuePlayers,
                                  vm,
                                  canManage: canOperateRotation,
                                  currentUserId: currentUserId,
                                  currentUserName: currentUserName,
                                ),
                              );
                            }).toList(),
                          )
                        else
                          ...snapshot.courts.map(
                            (court) => _buildCourtCard(
                              context,
                              court,
                              snapshot.queuePlayers,
                              vm,
                              canManage: canOperateRotation,
                              currentUserId: currentUserId,
                              currentUserName: currentUserName,
                            ),
                          ),
                        AppSpacing.gapH16,

                        // 4. Resting / Waiting Queue Section
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Hàng ghế dự bị sẵn sàng (${snapshot.queuePlayers.length} tay vợt)',
                              style: AppTypography.titleSmall.bold.colored(
                                colors.textPrimary,
                              ),
                            ),
                            if (canOperateRotation && effectiveMode == RotationMode.manual)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.1),
                                  borderRadius: AppRadius.tag,
                                ),
                                child: Text(
                                  'Kéo thả để xếp sân',
                                  style: AppTypography.labelSmall.bold.colored(
                                    colors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        _buildQueueSection(
                          context,
                          snapshot,
                          vm,
                          canManage: canOperateRotation,
                          currentUserId: currentUserId,
                          currentUserName: currentUserName,
                        ),

                        AppSpacing.gapH48,
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildModeSwitcher(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: AppRadius.button,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() => _mode = RotationMode.auto);
              },
              borderRadius: AppRadius.button,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mode == RotationMode.auto
                      ? colors.primary
                      : Colors.transparent,
                  borderRadius: AppRadius.button,
                  boxShadow: _mode == RotationMode.auto ? AppShadows.sm : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: _mode == RotationMode.auto
                          ? AppColors.white
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Xoay tua tự động',
                      style: AppTypography.labelMedium.bold.colored(
                        _mode == RotationMode.auto
                            ? AppColors.white
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() => _mode = RotationMode.manual);
              },
              borderRadius: AppRadius.button,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mode == RotationMode.manual
                      ? colors.primary
                      : Colors.transparent,
                  borderRadius: AppRadius.button,
                  boxShadow: _mode == RotationMode.manual
                      ? AppShadows.sm
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.drag_indicator_rounded,
                      size: 16,
                      color: _mode == RotationMode.manual
                          ? AppColors.white
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Xếp thủ công (Kéo thả)',
                      style: AppTypography.labelMedium.bold.colored(
                        _mode == RotationMode.manual
                            ? AppColors.white
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualModeBanner(
    BuildContext context,
    SessionRotationSnapshot snapshot,
    SessionRotationNotifier vm,
  ) {
    final colors = context.colors;

    return Container(
      padding: AppSpacing.allBase,
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.primary.withValues(alpha: 0.5)),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.touch_app_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  AppSpacing.gapW8,
                  Text(
                    'Chế Độ Xếp Thủ Công Bằng Kéo Thả',
                    style: AppTypography.labelLarge.bold.colored(
                      colors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  borderRadius: AppRadius.tag,
                ),
                child: Text(
                  'Tự do xếp sân',
                  style: AppTypography.labelSmall.bold.colored(colors.primary),
                ),
              ),
            ],
          ),
          AppSpacing.gapH8,
          Text(
            'Nhấn giữ tay vợt từ hàng ghế dự bị rồi kéo thả trực tiếp vào Đội 1 hoặc Đội 2 trên sân. Bạn cũng có thể kéo tay vợt trên sân thả về hàng dự bị để nghỉ.',
            style: AppTypography.bodySmall.colored(colors.textMuted),
          ),
          AppSpacing.gapH12,
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(
                      color: colors.primary.withValues(alpha: 0.5),
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.button,
                    ),
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Gợi Ý Lượt Đấu Mới'),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    vm.generateProposals();
                  },
                ),
              ),
              AppSpacing.gapW8,
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  side: BorderSide(color: colors.cardBorder),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadius.button,
                  ),
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Khởi Tạo Lại'),
                onPressed: () => _confirmInitializeRotation(context, vm),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStatusBanner(
    BuildContext context,
    SessionRotationSnapshot snapshot,
    SessionRotationNotifier vm, {
    required bool canManage,
  }) {
    final colors = context.colors;

    return Container(
      padding: AppSpacing.allBase,
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.cardBorder),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppColors.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  AppSpacing.gapW8,
                  Text(
                    'Điều Phối Trận Đấu Tự Động',
                    style: AppTypography.labelLarge.bold.colored(
                      colors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  borderRadius: AppRadius.tag,
                ),
                child: Text(
                  'Hồi sức tối thiểu 5 phút',
                  style: AppTypography.labelSmall.bold.colored(colors.primary),
                ),
              ),
            ],
          ),
          AppSpacing.gapH12,
          Text(
            'Hệ thống xếp người đã điểm danh theo chế độ đã chọn khi bắt đầu buổi chơi.',
            style: AppTypography.bodySmall.colored(colors.textMuted),
          ),
          if (canManage) ...[
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: AppRadius.borderSm,
                border: Border.all(color: colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Hình thức chia đội:',
                        style: AppTypography.labelSmall.bold.colored(
                          colors.textPrimary,
                        ),
                      ),
                      Text(
                        snapshot.threePlayerMode == ThreePlayerMatchMode.twoVsOne
                            ? '2 vs 2'
                            : '1 vs 1',
                        style: AppTypography.labelSmall.bold.colored(
                          colors.primary,
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapH8,
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            vm.setThreePlayerMode(ThreePlayerMatchMode.twoVsOne);
                          },
                          borderRadius: AppRadius.borderSm,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color:
                                  snapshot.threePlayerMode ==
                                      ThreePlayerMatchMode.twoVsOne
                                  ? colors.primary
                                  : colors.cardBackground,
                              borderRadius: AppRadius.borderSm,
                              border: Border.all(
                                color:
                                    snapshot.threePlayerMode ==
                                        ThreePlayerMatchMode.twoVsOne
                                    ? colors.primary
                                    : colors.cardBorder,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '2 vs 2',
                              style: AppTypography.labelSmall.bold.colored(
                                snapshot.threePlayerMode ==
                                        ThreePlayerMatchMode.twoVsOne
                                    ? AppColors.white
                                    : colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      AppSpacing.gapW8,
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            vm.setThreePlayerMode(
                              ThreePlayerMatchMode.singlesRotation,
                            );
                          },
                          borderRadius: AppRadius.borderSm,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color:
                                  snapshot.threePlayerMode ==
                                      ThreePlayerMatchMode.singlesRotation
                                  ? colors.primary
                                  : colors.cardBackground,
                              borderRadius: AppRadius.borderSm,
                              border: Border.all(
                                color:
                                    snapshot.threePlayerMode ==
                                        ThreePlayerMatchMode.singlesRotation
                                    ? colors.primary
                                    : colors.cardBorder,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '1 vs 1',
                              style: AppTypography.labelSmall.bold.colored(
                                snapshot.threePlayerMode ==
                                        ThreePlayerMatchMode.singlesRotation
                                    ? AppColors.white
                                    : colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AppSpacing.gapH12,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.primary,
                      side: BorderSide(
                        color: colors.primary.withValues(alpha: 0.5),
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.button,
                      ),
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Tạo Lượt Đấu Mới'),
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      final scaffoldMessenger = ScaffoldMessenger.of(context);
                      await vm.generateProposals();
                      if (context.mounted) {
                        final currentSnapshot = ref.read(sessionRotationNotifierProvider(widget.sessionId)).asData?.value;
                        final hasActive = currentSnapshot?.courts.any((c) => c.state != 'Empty') ?? false;
                        if (hasActive) {
                          scaffoldMessenger.showSnackBar(
                            SnackBar(
                              content: const Text('Đã phân bổ lượt thi đấu mới lên sân!'),
                              backgroundColor: colors.success,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        } else if (snapshot.queuePlayers.length < 2) {
                          scaffoldMessenger.showSnackBar(
                            SnackBar(
                              content: const Text('Cần ít nhất 2 tay vợt đã Check-in để tạo lượt đấu!'),
                              backgroundColor: colors.warning,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        } else if (currentSnapshot?.sessionStatus != 'PLAYING') {
                          scaffoldMessenger.showSnackBar(
                            SnackBar(
                              content: const Text('Ca chơi chưa bắt đầu. Vui lòng quay lại màn hình chi tiết và bấm "Bắt Đầu Luôn" trước khi xếp sân!'),
                              backgroundColor: colors.warning,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                        } else {
                          scaffoldMessenger.showSnackBar(
                            SnackBar(
                              content: const Text('Chưa thể xếp sân tự động. Bạn có thể chuyển sang tab "Xếp thủ công" để kéo thả tay vợt vào sân ngay!'),
                              backgroundColor: colors.info,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
                AppSpacing.gapW8,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textSecondary,
                    side: BorderSide(color: colors.cardBorder),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.button,
                    ),
                  ),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Khởi Tạo Lại Lượt Đấu'),
                  onPressed: () => _confirmInitializeRotation(context, vm),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _confirmInitializeRotation(
    BuildContext context,
    SessionRotationNotifier vm,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khởi tạo lại bảng xoay tua?'),
        content: const Text(
          'Hệ thống sẽ đồng bộ lại toàn bộ danh sách ra sân và phân bổ sân từ đầu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: AppColors.white,
            ),
            onPressed: () async {
              HapticFeedback.mediumImpact();
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              Navigator.of(ctx).pop();
              await vm.initializeRotation();
              if (context.mounted) {
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: const Text('Đã khởi tạo và đồng bộ bảng xoay tua sân!'),
                    backgroundColor: context.colors.success,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
            child: const Text('Đồng ý'),
          ),
        ],
      ),
    );
  }

  Widget _buildCourtCard(
    BuildContext context,
    CourtMatch court,
    List<RotationPlayer> queuePlayers,
    SessionRotationNotifier vm, {
    required bool canManage,
    required String? currentUserId,
    String? currentUserName,
  }) {
    return BadmintonCourtWidget(
      court: court,
      isManualMode: canManage && _mode == RotationMode.manual,
      currentUserId: currentUserId,
      currentUserName: currentUserName,
      onStartMatch: canManage
          ? () {
              HapticFeedback.mediumImpact();
              vm.startMatch(court.matchId);
            }
          : null,
      onFinishMatch: canManage
          ? () => _confirmFinishMatch(context, court, vm)
          : null,
      onSwapLineup: canManage
          ? () => _showSwapLineupDialog(context, court, queuePlayers, vm)
          : null,
      onRestoreProposal: canManage && court.isManualSwapped
          ? () {
              HapticFeedback.lightImpact();
              vm.restoreProposal(court.matchId);
            }
          : null,
      onPlayerDropped: canManage
          ? (payload, targetTeam, spotIndex) {
              HapticFeedback.mediumImpact();
              vm.movePlayer(
                payload: payload,
                targetCourtMatchId: court.matchId,
                targetTeam: targetTeam,
                targetSpotIndex: spotIndex,
              );
            }
          : null,
      onClearCourt: canManage
          ? () {
              HapticFeedback.lightImpact();
              vm.clearCourt(court.matchId);
            }
          : null,
      onSwapTeams: canManage
          ? () {
              HapticFeedback.lightImpact();
              vm.swapCourtTeams(court);
            }
          : null,
    );
  }

  void _confirmFinishMatch(
    BuildContext context,
    CourtMatch court,
    SessionRotationNotifier vm,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kết thúc trận sân ${court.courtNumber}?'),
        content: const Text(
          'Hệ thống sẽ giải phóng sân và tự động kích hoạt thời gian hồi sức 5 phút cho các tay vợt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.success,
              foregroundColor: AppColors.white,
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              vm.finishMatch(court.matchId);
              Navigator.of(ctx).pop();
            },
            child: const Text('Kết thúc trận'),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueSection(
    BuildContext context,
    SessionRotationSnapshot snapshot,
    SessionRotationNotifier vm, {
    required bool canManage,
    required String? currentUserId,
    String? currentUserName,
  }) {
    final colors = context.colors;
    final queue = snapshot.queuePlayers;
    final hasActiveMatch = snapshot.courts.any(
      (c) => c.isPlaying || c.isProposed,
    );

    final myIdClean = currentUserId != null && currentUserId.isNotEmpty
        ? currentUserId.replaceAll('-', '').toLowerCase()
        : null;
    final myNameClean = currentUserName?.trim().toLowerCase();

    Widget buildQueueContent(bool isHovered) {
      if (queue.isEmpty) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isHovered
                ? colors.primary.withValues(alpha: 0.12)
                : colors.cardBackground,
            borderRadius: AppRadius.card,
            border: Border.all(
              color: isHovered ? colors.primary : colors.cardBorder,
              width: isHovered ? 2 : 1,
            ),
          ),
          child: Center(
            child: Text(
              isHovered
                  ? 'Thả vào đây để đưa tay vợt về hàng ghế dự bị'
                  : (hasActiveMatch
                        ? 'Tất cả hội viên đều đang thi đấu trên sân'
                        : 'Chưa có hội viên check-in ra sân. Cần tối thiểu 2 người để hệ thống tự động ghép cặp thi đấu (1vs1, 2vs1 hoặc 2vs2).'),
              style: AppTypography.bodySmall.colored(
                isHovered ? colors.primary : colors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        );
      }

      return Container(
        padding: isHovered ? const EdgeInsets.all(8) : EdgeInsets.zero,
        decoration: isHovered
            ? BoxDecoration(
                color: colors.primary.withValues(alpha: 0.08),
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.primary, width: 1.5),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isHovered) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.arrow_downward_rounded,
                      size: 14,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Thả vào đây để đưa tay vợt về hàng ghế dự bị',
                      style: AppTypography.labelSmall.bold.colored(
                        colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: queue.map((p) {
                final isMe = (myIdClean != null &&
                        p.userId.isNotEmpty &&
                        p.userId.replaceAll('-', '').toLowerCase() == myIdClean) ||
                    (myNameClean != null &&
                        myNameClean.isNotEmpty &&
                        p.fullName.isNotEmpty &&
                        p.fullName.trim().toLowerCase() == myNameClean);

                final chipWidget = Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isMe
                        ? colors.primary.withValues(alpha: 0.15)
                        : (p.isPaused
                            ? colors.cardBorder.withValues(alpha: 0.3)
                            : colors.surfaceSubtle),
                    borderRadius: AppRadius.tag,
                    border: Border.all(
                      color: isMe
                          ? colors.primary
                          : (p.isPaused
                              ? colors.warning.withValues(alpha: 0.6)
                              : colors.cardBorder),
                      width: isMe ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        p.isPaused
                            ? Icons.pause_circle_outline_rounded
                            : (isMe ? Icons.person_rounded : Icons.sports_tennis_rounded),
                        size: 14,
                        color: p.isPaused
                            ? colors.warning
                            : (isMe ? colors.primary : colors.primary),
                      ),
                      AppSpacing.gapW4,
                      Text(
                        p.fullName,
                        style: AppTypography.labelSmall.bold.colored(
                          isMe
                              ? colors.primary
                              : (p.isPaused ? colors.textMuted : colors.textPrimary),
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: AppRadius.tag,
                          ),
                          child: const Text(
                            'Bạn',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isMe
                              ? colors.primary.withValues(alpha: 0.25)
                              : colors.primary.withValues(alpha: 0.15),
                          borderRadius: AppRadius.tag,
                        ),
                        child: Text(
                          'L${p.skillLevel}',
                          style: AppTypography.labelSmall.bold.colored(
                            colors.primary,
                          ),
                        ),
                      ),
                      if (p.isPaused) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.warning.withValues(alpha: 0.15),
                            borderRadius: AppRadius.tag,
                          ),
                          child: Text(
                            'Tạm nghỉ',
                            style: AppTypography.labelSmall.bold.colored(
                              colors.warning,
                            ),
                          ),
                        ),
                      ] else if (p.isResting) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.warning.withValues(alpha: 0.15),
                            borderRadius: AppRadius.tag,
                          ),
                          child: Text(
                            'Hồi sức 5p',
                            style: AppTypography.labelSmall.colored(
                              colors.warning,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );

                if (!canManage) {
                  return chipWidget;
                }

                return LongPressDraggable<DraggingPlayerPayload>(
                  data: DraggingPlayerPayload(player: p),
                  delay: const Duration(milliseconds: 150),
                  hapticFeedbackOnStart: true,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                        border: Border.all(
                          color: AppColors.primary,
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: AppColors.courtGreen,
                            child: Text(
                              p.fullName.isNotEmpty
                                  ? p.fullName[0].toUpperCase()
                                  : 'P',
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            p.fullName,
                            style: const TextStyle(
                              color: AppColors.neutral900,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'L${p.skillLevel}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.35,
                    child: chipWidget,
                  ),
                  child: InkWell(
                    borderRadius: AppRadius.tag,
                    onTap: () => _showPlayerPauseDialog(context, p, vm),
                    child: chipWidget,
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    if (!canManage) {
      return buildQueueContent(false);
    }

    return DragTarget<DraggingPlayerPayload>(
      onWillAcceptWithDetails: (details) =>
          details.data.sourceCourtMatchId != null,
      onAcceptWithDetails: (details) {
        HapticFeedback.mediumImpact();
        vm.movePlayer(payload: details.data, targetCourtMatchId: null);
      },
      builder: (ctx, candidates, rejected) {
        return buildQueueContent(candidates.isNotEmpty);
      },
    );
  }

  void _showPlayerPauseDialog(
    BuildContext context,
    RotationPlayer player,
    SessionRotationNotifier vm,
  ) {
    final colors = context.colors;
    final isPaused = player.isPaused;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(player.fullName),
        content: Text(
          isPaused
              ? 'Chuyển trạng thái người chơi sang "Sẵn sàng" để tiếp tục nhận lượt thi đấu?'
              : 'Chuyển trạng thái sang "Tạm nghỉ"? Thuật toán sẽ bỏ qua người chơi này khi đề xuất trận.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đóng'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isPaused ? colors.primary : colors.warning,
              foregroundColor: AppColors.white,
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              vm.pausePlayer(player.userId, !isPaused);
              Navigator.of(ctx).pop();
            },
            child: Text(isPaused ? 'Sẵn sàng thi đấu' : 'Đặt tạm nghỉ'),
          ),
        ],
      ),
    );
  }

  void _showSwapLineupDialog(
    BuildContext context,
    CourtMatch court,
    List<RotationPlayer> queuePlayers,
    SessionRotationNotifier vm,
  ) {
    final courtPlayers = [...court.teamA, ...court.teamB];
    if (courtPlayers.length < 2) return;

    final candidatePool = [
      ...courtPlayers,
      ...queuePlayers.where((q) => !q.isPaused),
    ];

    final uniqueCandidates = <String, RotationPlayer>{};
    for (final p in candidatePool) {
      uniqueCandidates[p.userId] = p;
    }
    final candidateList = uniqueCandidates.values.toList();

    String a1 = court.teamA.isNotEmpty ? court.teamA[0].userId : '';
    String? a2 = court.teamA.length > 1 ? court.teamA[1].userId : null;
    String b1 = court.teamB.isNotEmpty ? court.teamB[0].userId : '';
    String? b2 = court.teamB.length > 1 ? court.teamB[1].userId : null;
    final int requiredCount = courtPlayers.length;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setStateDialog) {
            final colors = dialogContext.colors;

            Widget buildDropdown(
              String label,
              String currentVal,
              ValueChanged<String?> onChanged,
            ) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTypography.labelSmall.bold.colored(
                      colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.cardBorder),
                      borderRadius: AppRadius.borderSm,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: currentVal.isNotEmpty ? currentVal : null,
                        isExpanded: true,
                        items: candidateList.map((p) {
                          return DropdownMenuItem(
                            value: p.userId,
                            child: Text(
                              '${p.fullName} (L${p.skillLevel})',
                              style: AppTypography.bodySmall.colored(
                                colors.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: onChanged,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            }

            return AlertDialog(
              title: Text('Đổi Đội Hình Sân ${court.courtNumber}'),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 380,
                    minWidth: MediaQuery.sizeOf(context).width < 400
                        ? MediaQuery.sizeOf(context).width * 0.8
                        : 360,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chọn $requiredCount tay vợt cho 2 đội (có thể đổi từ hàng đợi):',
                        style: AppTypography.bodySmall.colored(
                          colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'ĐỘI 1',
                        style: AppTypography.labelMedium.bold.colored(
                          colors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      buildDropdown('Tay vợt 1A', a1, (v) {
                        if (v != null) setStateDialog(() => a1 = v);
                      }),
                      if (a2 != null)
                        buildDropdown('Tay vợt 2A', a2!, (v) {
                          if (v != null) setStateDialog(() => a2 = v);
                        }),
                      const Divider(),
                      Text(
                        'ĐỘI 2',
                        style: AppTypography.labelMedium.bold.colored(
                          colors.warning,
                        ),
                      ),
                      const SizedBox(height: 6),
                      buildDropdown('Tay vợt 1B', b1, (v) {
                        if (v != null) setStateDialog(() => b1 = v);
                      }),
                      if (b2 != null)
                        buildDropdown('Tay vợt 2B', b2!, (v) {
                          if (v != null) setStateDialog(() => b2 = v);
                        }),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Hủy'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                  ),
                  onPressed: () {
                    final selectedList = [
                      a1,
                      if (a2 != null) a2!,
                      b1,
                      if (b2 != null) b2!,
                    ];
                    final selectedSet = selectedList.toSet();
                    if (selectedSet.length < requiredCount) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Vui lòng chọn $requiredCount tay vợt khác nhau',
                          ),
                        ),
                      );
                      return;
                    }
                    HapticFeedback.mediumImpact();
                    final teamAIds = [a1, if (a2 != null) a2!];
                    final teamBIds = [b1, if (b2 != null) b2!];
                    vm.swapPlayers(court.matchId, teamAIds, teamBIds);
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Lưu thay đổi'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildMyMatchOverviewCard(
    BuildContext context,
    SessionRotationSnapshot snapshot, {
    required String? currentUserId,
    String? currentUserName,
  }) {
    final colors = context.colors;
    final myIdClean = currentUserId != null && currentUserId.isNotEmpty
        ? currentUserId.replaceAll('-', '').toLowerCase()
        : null;
    final myNameClean = currentUserName?.trim().toLowerCase();

    bool isMe(RotationPlayer p) {
      if (myIdClean != null && p.userId.isNotEmpty) {
        if (p.userId.replaceAll('-', '').toLowerCase() == myIdClean) return true;
      }
      if (myNameClean != null && myNameClean.isNotEmpty && p.fullName.isNotEmpty) {
        if (p.fullName.trim().toLowerCase() == myNameClean) return true;
      }
      return false;
    }

    // 1. Kiểm tra xem người dùng có trên sân đấu không
    CourtMatch? myCourt;
    bool amInTeamA = false;
    RotationPlayer? meOnCourt;
    for (final court in snapshot.courts) {
      final inA = court.teamA.where(isMe).firstOrNull;
      if (inA != null) {
        myCourt = court;
        amInTeamA = true;
        meOnCourt = inA;
        break;
      }
      final inB = court.teamB.where(isMe).firstOrNull;
      if (inB != null) {
        myCourt = court;
        amInTeamA = false;
        meOnCourt = inB;
        break;
      }
    }

    // TRƯỜNG HỢP 1: ĐANG CÓ TRẬN TRÊN SÂN (ĐANG THI ĐẤU HOẶC ĐỀ XUẤT)
    if (myCourt != null && meOnCourt != null) {
      final isPlaying = myCourt.isPlaying;
      final myTeam = amInTeamA ? myCourt.teamA : myCourt.teamB;
      final opponentTeam = amInTeamA ? myCourt.teamB : myCourt.teamA;
      final myTeammates = myTeam.where((p) => !isMe(p)).toList();

      return Container(
        padding: AppSpacing.allBase,
        decoration: BoxDecoration(
          color: isPlaying
              ? colors.primary.withValues(alpha: 0.08)
              : colors.warning.withValues(alpha: 0.08),
          borderRadius: AppRadius.card,
          border: Border.all(
            color: isPlaying ? colors.primary : colors.warning,
            width: 1.5,
          ),
          boxShadow: isPlaying ? AppShadows.primaryGlow() : AppShadows.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isPlaying ? colors.primary : colors.warning,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.sports_tennis_rounded,
                        size: 16,
                        color: AppColors.white,
                      ),
                    ),
                    AppSpacing.gapW8,
                    Text(
                      'LƯỢT ĐẤU CỦA BẠN: SÂN SỐ ${myCourt.courtNumber}',
                      style: AppTypography.titleSmall.bold.colored(
                        isPlaying ? colors.primary : colors.warning,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isPlaying ? AppColors.success : colors.warning,
                    borderRadius: AppRadius.tag,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isPlaying) ...[
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: const BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                      Text(
                        isPlaying ? 'Đang thi đấu' : 'Sắp vào sân',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.shield_rounded, size: 14, color: colors.primary),
                            const SizedBox(width: 4),
                            Text(
                              'ĐỘI CỦA BẠN',
                              style: AppTypography.labelSmall.bold.colored(colors.primary),
                            ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        _buildPlayerRow(context, meOnCourt, isMe: true),
                        if (myTeammates.isNotEmpty) ...[
                          AppSpacing.gapH8,
                          for (final mate in myTeammates)
                            _buildPlayerRow(context, mate, isMe: false),
                        ] else ...[
                          AppSpacing.gapH8,
                          Text(
                            opponentTeam.length <= 1 ? '• Đánh đơn 1 vs 1' : '• Đánh đơn chấp 1 vs 2',
                            style: AppTypography.labelSmall.colored(colors.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: Text(
                        'VS',
                        style: AppTypography.labelSmall.bold.colored(colors.textMuted),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.sports_kabaddi_rounded, size: 14, color: colors.textSecondary),
                            const SizedBox(width: 4),
                            Text(
                              'ĐỐI THỦ',
                              style: AppTypography.labelSmall.bold.colored(colors.textSecondary),
                            ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        if (opponentTeam.isNotEmpty) ...[
                          for (final opp in opponentTeam) ...[
                            _buildPlayerRow(context, opp, isMe: false),
                            AppSpacing.gapH8,
                          ],
                        ] else ...[
                          Text(
                            '• Đang chờ xếp đối thủ',
                            style: AppTypography.labelSmall.colored(colors.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.gapH8,
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 13,
                  color: isPlaying ? colors.primary : colors.warning,
                ),
                AppSpacing.gapW4,
                Expanded(
                  child: Text(
                    isPlaying
                        ? 'Trận đấu đang diễn ra tại Sân số ${myCourt.courtNumber}. Hãy tập trung thi đấu hết mình!'
                        : 'Lượt đấu của bạn đã sẵn sàng tại Sân số ${myCourt.courtNumber}. Hãy chuẩn bị vợt và khởi động nhẹ.',
                    style: AppTypography.labelSmall.colored(
                      isPlaying ? colors.textSecondary : colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // TRƯỜNG HỢP 2: ĐANG Ở HÀNG GHẾ DỰ BỊ
    final queueIndex = snapshot.queuePlayers.indexWhere(isMe);
    if (queueIndex != -1) {
      final meInQueue = snapshot.queuePlayers[queueIndex];
      final isPaused = meInQueue.isPaused;
      final isResting = meInQueue.isResting;

      return Container(
        padding: AppSpacing.allBase,
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: AppRadius.card,
          border: Border.all(
            color: isPaused
                ? colors.warning.withValues(alpha: 0.6)
                : colors.cardBorder,
            width: 1.2,
          ),
          boxShadow: AppShadows.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: Icon(
                        isPaused
                            ? Icons.pause_circle_outline_rounded
                            : (isResting ? Icons.timelapse_rounded : Icons.airline_seat_recline_normal_rounded),
                        size: 16,
                        color: isPaused
                            ? colors.warning
                            : (isResting ? colors.primary : colors.primary),
                      ),
                    ),
                    AppSpacing.gapW8,
                    Text(
                      'VỊ TRÍ CHỜ: HÀNG GHẾ DỰ BỊ (#${queueIndex + 1})',
                      style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPaused
                        ? colors.warning.withValues(alpha: 0.15)
                        : (isResting
                            ? colors.primary.withValues(alpha: 0.12)
                            : AppColors.success.withValues(alpha: 0.15)),
                    borderRadius: AppRadius.tag,
                  ),
                  child: Text(
                    isPaused
                        ? 'Đang tạm nghỉ'
                        : (isResting
                            ? 'Hồi sức ${meInQueue.restSecondsLeft > 0 ? "${meInQueue.restSecondsLeft}s" : ""}'
                            : 'Sẵn sàng vào sân'),
                    style: AppTypography.labelSmall.bold.colored(
                      isPaused
                          ? colors.warning
                          : (isResting ? colors.primary : AppColors.success),
                    ),
                  ),
                ),
              ],
            ),
            AppSpacing.gapH8,
            Text(
              isPaused
                  ? 'Bạn đang tạm dừng nhận lượt thi đấu. Khi muốn tiếp tục, vui lòng báo Host để mở lại trạng thái sẵn sàng.'
                  : (isResting
                      ? 'Bạn vừa hoàn thành lượt thi đấu và đang trong thời gian hồi phục thể lực 5 phút. Hết thời gian hồi sức, bạn sẽ tự động chuyển sang sẵn sàng.'
                      : 'Bạn đang đứng thứ ${queueIndex + 1} trong hàng chờ. Khi có sân trống tiếp theo, thuật toán sẽ tự động ghép cặp đưa bạn vào sân thi đấu!'),
              style: AppTypography.bodySmall.colored(colors.textMuted),
            ),
          ],
        ),
      );
    }

    // TRƯỜNG HỢP 3: CHƯA CHECK-IN RA SÂN HOẶC KHÁCH XEM
    return Container(
      padding: AppSpacing.allBase,
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: colors.textSecondary),
          AppSpacing.gapW12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bạn chưa điểm danh ra sân',
                  style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  'Vui lòng báo Host để được điểm danh check-in ra sân và bắt đầu nhận lượt thi đấu tự động.',
                  style: AppTypography.bodySmall.colored(colors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerRow(BuildContext context, RotationPlayer p, {required bool isMe}) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isMe ? Icons.person_rounded : Icons.sports_tennis_rounded,
          size: 13,
          color: isMe ? colors.primary : colors.textSecondary,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            p.fullName,
            style: AppTypography.labelSmall.bold.colored(
              isMe ? colors.primary : colors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'Bạn',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: AppColors.white,
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'L${p.skillLevel}',
            style: AppTypography.labelSmall.bold.colored(colors.primary),
          ),
        ),
      ],
    );
  }
}
