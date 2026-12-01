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
import '../../../../domain/exceptions/app_exception.dart';
import '../session_vm/session_detail_vm.dart';

String _formatRotationErrorMessage(dynamic e) {
  String str = '';
  if (e is AppException && e.message != null && e.message!.isNotEmpty) {
    str = e.message!.trim();
  } else {
    str = e.toString().replaceAll('Exception: ', '').trim();
  }

  final isTechnicalDio = str.contains('DioException') ||
      str.contains('RequestOptions') ||
      str.contains('validateStatus') ||
      str.contains('status code of');

  if (isTechnicalDio ||
      str.contains('409') ||
      str.contains('Conflict') ||
      str.contains('VersionConflict') ||
      str.contains('StaleProposal')) {
    if (str.contains('409') ||
        str.contains('Conflict') ||
        str.contains('VersionConflict') ||
        str.contains('StaleProposal')) {
      return 'Đội hình hoặc phiên điều phối đã có thay đổi. Hệ thống đã tự động cập nhật.';
    }
    if (str.contains('400')) {
      return 'Dữ liệu không hợp lệ. Vui lòng kiểm tra lại đội hình.';
    }
    if (str.contains('404')) {
      return 'Không tìm thấy dữ liệu yêu cầu.';
    }
    if (str.contains('403')) {
      return 'Bạn không có quyền thực hiện thao tác này.';
    }
    return 'Lỗi kết nối máy chủ. Vui lòng kiểm tra lại mạng.';
  }

  if (str.startsWith('DioException') ||
      str.contains('SocketException') ||
      str.contains('TimeoutException')) {
    return 'Lỗi kết nối máy chủ. Vui lòng kiểm tra lại mạng.';
  }

  if (str.isNotEmpty) {
    return str;
  }
  return 'Đã xảy ra lỗi nghiệp vụ.';
}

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
      if (!silent && !state.hasValue) {
        state = const AsyncValue.loading();
      }
      final data = await _repo.getRotation(sessionId);
      state = AsyncValue.data(data);
    } catch (e, st) {
      if (state.hasValue) {
        return;
      }
      if (!silent) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  Future<void> startMatch(String matchId, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.startMatch(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> finishMatch(String matchId, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.finishMatch(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> generateProposals({bool silent = false, void Function(String message)? onError}) async {
    try {
      final updated = await _repo.generateProposals(sessionId);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      if (!silent) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  Future<void> initializeRotation({void Function(String message)? onError}) async {
    try {
      final updated = await _repo.initializeRotation(sessionId);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> restoreProposal(String matchId, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.restoreProposal(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> pausePlayer(String userId, bool isPaused, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.pausePlayer(
        sessionId: sessionId,
        userId: userId,
        isPaused: isPaused,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> swapPlayers(
    String matchId,
    List<String> teamAUserIds,
    List<String> teamBUserIds, {
    void Function(String message)? onError,
  }) async {
    try {
      final updated = await _repo.swapMatchPlayers(
        sessionId: sessionId,
        matchId: matchId,
        teamAUserIds: teamAUserIds,
        teamBUserIds: teamBUserIds,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> setThreePlayerMode(ThreePlayerMatchMode mode, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.setThreePlayerMode(
        sessionId: sessionId,
        mode: mode,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
      state = AsyncValue.error(e, st);
    }
  }

  Future<bool> movePlayer({
    required DraggingPlayerPayload payload,
    String? targetCourtMatchId,
    String? targetTeam,
    int? targetSpotIndex,
    void Function(String message)? onError,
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
      return true;
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return false;
      }
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<void> clearCourt(String matchId, {void Function(String message)? onError}) async {
    try {
      final updated = await _repo.clearCourt(
        sessionId: sessionId,
        matchId: matchId,
      );
      state = AsyncValue.data(updated);
    } catch (e, st) {
      if (state.hasValue) {
        final message = _formatRotationErrorMessage(e);
        onError?.call(message);
        return;
      }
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
  Timer? _pollingTimer;
  StreamSubscription? _rotationSub;
  StreamSubscription? _bookingSub;
  StreamSubscription? _reconnectSub;
  bool _hasAutoProposed = false;

  @override
  void initState() {
    super.initState();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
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

    DateTime? lastReconnectSync;
    _reconnectSub = RealtimeHubService.instance.onReconnected.listen((_) {
      final now = DateTime.now();
      if (lastReconnectSync == null || now.difference(lastReconnectSync!) > const Duration(seconds: 5)) {
        lastReconnectSync = now;
        if (mounted) {
          ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
        }
      }
    });

    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !RealtimeHubService.instance.isConnected) {
        unawaited(RealtimeHubService.instance.start());
        ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
      }
    });

    try {
      await RealtimeHubService.instance.start();
      await RealtimeHubService.instance.joinSession(widget.sessionId);
      if (mounted) {
        ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
      }
    } catch (_) {}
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
    final isSameClub = detail == null || activeContext?.clubId == detail.session.groupId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final isDeputy = isSameClub && activeContext?.role == ClubRole.deputy;
    final canOperateRotation = isHost || isDeputy || (isSameClub && ref.hasClubPermission('OPERATIONS.MATCH.MANAGE'));
    final userProfile = ref.watch(currentUserProfileProvider);
    final currentUserId = userProfile?.id ?? ref.watch(authTokenProvider)?.userId;
    final currentUserName = userProfile?.userName;

    final asyncState = ref.watch(
      sessionRotationNotifierProvider(widget.sessionId),
    );
    final vm = ref.read(
      sessionRotationNotifierProvider(widget.sessionId).notifier,
    );

    // Tu dong de xuat doi hinh khi mo man hinh lan dau neu tat ca cac san dang trong
    void checkAndAutoPropose(SessionRotationSnapshot snapshot) {
      final readyCount = snapshot.queuePlayers.where((p) => !p.isPaused && !p.isResting).length;
      if (!_hasAutoProposed &&
          canOperateRotation &&
          snapshot.courts.isNotEmpty &&
          snapshot.courts.every((c) => c.state == 'Empty') &&
          readyCount >= 2) {
        final hasAnyActiveMatch = snapshot.courts.any(
          (c) => c.isPlaying || c.isProposed || c.teamA.isNotEmpty || c.teamB.isNotEmpty,
        );
        if (!hasAnyActiveMatch) {
          _hasAutoProposed = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              vm.generateProposals(silent: true);
            }
          });
        }
      }
    }

    ref.listen<AsyncValue<SessionRotationSnapshot>>(
      sessionRotationNotifierProvider(widget.sessionId),
      (prev, next) {
        final snapshot = next.asData?.value;
        if (snapshot != null) {
          checkAndAutoPropose(snapshot);
        }
      },
    );

    final currentSnapshot = asyncState.asData?.value;
    if (currentSnapshot != null) {
      checkAndAutoPropose(currentSnapshot);
    }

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
                  ? 'Kéo thả xếp sân linh hoạt hoặc bấm đề xuất đội hình tự động'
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
                error: (err, _) {
                  final isNotFound = err.toString().contains('404') || err.toString().toLowerCase().contains('not found');
                  return Padding(
                    padding: AppSpacing.allXl,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isNotFound ? Icons.event_busy_rounded : Icons.error_outline_rounded,
                          size: 48,
                          color: isNotFound ? colors.textMuted : colors.error,
                        ),
                        AppSpacing.gapH12,
                        Text(
                          isNotFound ? 'Buổi chơi không khả dụng hoặc đã kết thúc' : 'Không thể tải bàn xoay tua',
                          style: AppTypography.titleMedium.bold.colored(
                            colors.textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapH4,
                        Text(
                          isNotFound
                              ? 'Buổi chơi có thể đã được tổng kết hoặc chưa khởi tạo bàn xoay tua.'
                              : _formatRotationErrorMessage(err),
                          style: AppTypography.bodySmall.colored(
                            colors.textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapH16,
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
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
                            AppSpacing.gapW12,
                            OutlinedButton.icon(
                              onPressed: () => context.go('/home'),
                              icon: const Icon(Icons.home_rounded, size: 18),
                              label: const Text('Về trang chủ'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.textPrimary,
                                side: BorderSide(color: colors.cardBorder),
                                minimumSize: const Size(120, 44),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
                data: (snapshot) {
                  final readyCount = snapshot.queuePlayers.where((p) => !p.isPaused && !p.isResting).length;
                  final pausedCount = snapshot.queuePlayers.where((p) => p.isPaused).length;
                  final restingCount = snapshot.queuePlayers.where((p) => p.isResting).length;

                  return RefreshIndicator(
                    onRefresh: vm.loadRotation,
                    color: colors.primary,
                    child: ListView(
                      padding: AppSpacing.allBase,
                      children: [
                        if (_buildMyMatchOverviewCard(
                          context,
                          snapshot,
                          currentUserId: currentUserId,
                          currentUserName: currentUserName,
                          showWhenNotCheckedIn: !canOperateRotation,
                        )
                            case final Widget myCard) ...[
                          myCard,
                          AppSpacing.gapH16,
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Trạng thái các sân thi đấu (${snapshot.courts.length} sân)',
                              style: AppTypography.titleSmall.bold.colored(
                                colors.textPrimary,
                              ),
                            ),
                            if (canOperateRotation)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colors.primary,
                                  side: BorderSide(
                                    color: colors.primary.withValues(alpha: 0.6),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: AppRadius.button,
                                  ),
                                ),
                                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                                label: const Text(
                                  'Đề xuất đội hình',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                 onPressed: () async {
                                   HapticFeedback.lightImpact();
                                   final scaffoldMessenger = ScaffoldMessenger.of(context);
                                   var hadError = false;
                                   await vm.generateProposals(
                                     onError: (msg) {
                                       hadError = true;
                                       scaffoldMessenger.showSnackBar(
                                         SnackBar(
                                           content: Text(msg),
                                           backgroundColor: context.colors.error,
                                           duration: const Duration(seconds: 3),
                                         ),
                                       );
                                     },
                                   );
                                   if (hadError || !context.mounted) return;
                                   if (context.mounted) {
                                     final updatedSnapshot = ref.read(
                                       sessionRotationNotifierProvider(widget.sessionId),
                                     ).asData?.value;
                                     final hasProposedMatch = updatedSnapshot?.courts.any(
                                       (c) => c.isProposed || c.isPlaying || c.teamA.isNotEmpty,
                                     ) ?? false;

                                     if (hasProposedMatch) {
                                       scaffoldMessenger.showSnackBar(
                                         SnackBar(
                                           content: const Text(
                                             'Đã tạo gợi ý đội hình mới dựa trên thời gian hồi sức & trình độ!',
                                           ),
                                           backgroundColor: context.colors.success,
                                           duration: const Duration(seconds: 2),
                                         ),
                                       );
                                     } else {
                                       final queue = updatedSnapshot?.queuePlayers ?? snapshot.queuePlayers;
                                       final latestReadyCount = queue.where((p) => !p.isPaused && !p.isResting).length;
                                       final pausedPlayers = queue.where((p) => p.isPaused).toList();

                                       if (latestReadyCount < 2 && (latestReadyCount + pausedPlayers.length >= 2)) {
                                         showDialog(
                                           context: context,
                                           builder: (ctx) => AlertDialog(
                                             title: const Text('Kích hoạt tay vợt tạm nghỉ?'),
                                             content: Text('Có ${pausedPlayers.length} tay vợt đang tạm nghỉ. Bạn có muốn đưa tất cả vào trạng thái sẵn sàng để xếp sân không?'),
                                             actions: [
                                               TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
                                               ElevatedButton(
                                                 style: ElevatedButton.styleFrom(
                                                   backgroundColor: context.colors.primary,
                                                   foregroundColor: AppColors.white,
                                                 ),
                                                 onPressed: () async {
                                                   Navigator.pop(ctx);
                                                   for (final p in pausedPlayers) {
                                                     await vm.pausePlayer(p.userId, false);
                                                   }
                                                   await vm.generateProposals(
                                                     onError: (msg) {
                                                       scaffoldMessenger.showSnackBar(
                                                         SnackBar(
                                                           content: Text(msg),
                                                           backgroundColor: context.colors.error,
                                                           duration: const Duration(seconds: 3),
                                                         ),
                                                       );
                                                     },
                                                   );
                                                 },
                                                 child: const Text('Kích hoạt & Xếp sân'),
                                               ),
                                             ],
                                           ),
                                         );
                                       } else {
                                         scaffoldMessenger.showSnackBar(
                                           SnackBar(
                                             content: const Text(
                                               'Cần ít nhất 2 tay vợt sẵn sàng để tạo trận đấu (1vs1, 2vs1 hoặc 2vs2)!',
                                             ),
                                             backgroundColor: context.colors.warning,
                                             duration: const Duration(seconds: 3),
                                           ),
                                         );
                                       }
                                     }
                                   }
                                 },
                              ),
                          ],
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
                                        : readyCount >= 4
                                            ? 'Đã có $readyCount tay vợt sẵn sàng (ưu tiên ghép đôi 2 vs 2).'
                                            : readyCount == 3
                                                ? 'Có 3 tay vợt sẵn sàng. Có thể tự động đề xuất trận chấp đôi 2 vs 1 hoặc kéo thả.'
                                                : readyCount == 2
                                                    ? 'Có 2 tay vợt sẵn sàng. Có thể tự động đề xuất trận đơn 1 vs 1 hoặc kéo thả.'
                                                    : 'Cần tối thiểu 2 tay vợt sẵn sàng để tạo trận đấu${pausedCount > 0 ? ' (có $pausedCount người đang tạm nghỉ)' : ''}${restingCount > 0 ? ' (có $restingCount người đang hồi sức)' : ''}.',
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
                              'Hàng ghế dự bị ($readyCount/${snapshot.queuePlayers.length} sẵn sàng)',
                              style: AppTypography.titleSmall.bold.colored(
                                colors.textPrimary,
                              ),
                            ),
                            if (canOperateRotation)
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
      isManualMode: canManage,
      currentUserId: currentUserId,
      currentUserName: currentUserName,
      onStartMatch: canManage
          ? () => _handleStartMatch(context, court, vm)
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
              if (payload.player.isResting) {
                final scaffoldMessenger = ScaffoldMessenger.of(context);
                final left = payload.player.restSecondsLeft;
                final m = left ~/ 60;
                final s = left % 60;
                final timeStr = m > 0 ? '$m phút $s giây' : '$s giây';
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text('Người chơi ${payload.player.fullName} đang trong thời gian hồi sức ($timeStr), chưa thể xếp vào sân thi đấu.'),
                    backgroundColor: context.colors.warning,
                    duration: const Duration(seconds: 3),
                  ),
                );
                return;
              }
              HapticFeedback.mediumImpact();
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              vm.movePlayer(
                payload: payload,
                targetCourtMatchId: court.matchId,
                targetTeam: targetTeam,
                targetSpotIndex: spotIndex,
                onError: (msg) {
                  scaffoldMessenger.showSnackBar(
                    SnackBar(
                      content: Text(msg),
                      backgroundColor: context.colors.error,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                },
              );
            }
          : null,
      onClearCourt: canManage
          ? () {
              HapticFeedback.lightImpact();
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              vm.clearCourt(
                court.matchId,
                onError: (msg) {
                  scaffoldMessenger.showSnackBar(
                    SnackBar(
                      content: Text(msg),
                      backgroundColor: context.colors.error,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                },
              );
            }
          : null,
      onSwapTeams: null,
    );
  }

  void _handleStartMatch(
    BuildContext context,
    CourtMatch court,
    SessionRotationNotifier vm,
  ) {
    if (court.teamA.isEmpty && court.teamB.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Chưa có người chơi trên sân. Hãy kéo thả người chơi vào 2 đội để bắt đầu!',
          ),
          backgroundColor: context.colors.warning,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    if (court.teamA.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Đội 1 chưa có người chơi. Cần ít nhất 1 người mỗi đội để bắt đầu!',
          ),
          backgroundColor: context.colors.warning,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    if (court.teamB.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Đội 2 chưa có người chơi. Cần ít nhất 1 người mỗi đội để bắt đầu!',
          ),
          backgroundColor: context.colors.warning,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    if (court.teamA.length > 2 || court.teamB.length > 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Mỗi đội chỉ được có tối đa 2 người chơi.'),
          backgroundColor: context.colors.error,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    String cleanId(String id) => id.replaceAll('-', '').toLowerCase().trim();
    final teamAIds = court.teamA.map((p) => cleanId(p.userId)).toSet();
    if (court.teamB.any((p) => teamAIds.contains(cleanId(p.userId)))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Người chơi không thể thi đấu cho cả hai đội cùng lúc.'),
          backgroundColor: context.colors.error,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    vm.startMatch(
      court.matchId,
      onError: (msg) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: context.colors.error,
            duration: const Duration(seconds: 3),
          ),
        );
      },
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
        constraints: const BoxConstraints(minHeight: 80),
        width: double.infinity,
        padding: isHovered ? const EdgeInsets.all(12) : const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: isHovered
              ? colors.primary.withValues(alpha: 0.12)
              : colors.surfaceSubtle.withValues(alpha: 0.5),
          borderRadius: AppRadius.card,
          border: Border.all(
            color: isHovered ? colors.primary : colors.cardBorder,
            width: isHovered ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    isHovered ? Icons.arrow_downward_rounded : Icons.move_to_inbox_rounded,
                    size: 14,
                    color: isHovered ? colors.primary : colors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isHovered
                        ? 'Thả vào đây để đưa tay vợt về hàng ghế dự bị'
                        : 'Kéo tay vợt trên sân thả vào đây để về hàng dự bị',
                    style: AppTypography.labelSmall.bold.colored(
                      isHovered ? colors.primary : colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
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
                  child: DragTarget<DraggingPlayerPayload>(
                    onWillAcceptWithDetails: (details) =>
                        details.data.sourceCourtMatchId != null &&
                        details.data.player.userId != p.userId,
                    onAcceptWithDetails: (details) {
                      if (p.isResting) {
                        final scaffoldMessenger = ScaffoldMessenger.of(context);
                        final left = p.restSecondsLeft;
                        final m = left ~/ 60;
                        final s = left % 60;
                        final timeStr = m > 0 ? '$m phút $s giây' : '$s giây';
                        scaffoldMessenger.showSnackBar(
                          SnackBar(
                            content: Text('Người chơi ${p.fullName} đang trong thời gian hồi sức ($timeStr), chưa thể xếp vào sân thi đấu.'),
                            backgroundColor: context.colors.warning,
                            duration: const Duration(seconds: 3),
                          ),
                        );
                        return;
                      }
                      HapticFeedback.mediumImpact();
                      final scaffoldMessenger = ScaffoldMessenger.of(context);
                      final sourceCourt = snapshot.courts.firstWhere(
                        (c) => c.matchId == details.data.sourceCourtMatchId,
                        orElse: () => snapshot.courts.first,
                      );
                      final isTeamA = sourceCourt.teamA.any((x) => x.userId == details.data.player.userId);
                      final teamLetter = isTeamA ? 'A' : 'B';
                      final spotIndex = isTeamA
                          ? sourceCourt.teamA.indexWhere((x) => x.userId == details.data.player.userId)
                          : sourceCourt.teamB.indexWhere((x) => x.userId == details.data.player.userId);
                      vm.movePlayer(
                        payload: DraggingPlayerPayload(player: p),
                        targetCourtMatchId: details.data.sourceCourtMatchId,
                        targetTeam: teamLetter,
                        targetSpotIndex: spotIndex >= 0 ? spotIndex : null,
                        onError: (msg) {
                          scaffoldMessenger.showSnackBar(
                            SnackBar(
                              content: Text(msg),
                              backgroundColor: context.colors.error,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        },
                      );
                    },
                    builder: (ctx, candidates, rejected) {
                      final isHoveredOnChip = candidates.isNotEmpty;
                      return Container(
                        decoration: isHoveredOnChip
                            ? BoxDecoration(
                                borderRadius: AppRadius.tag,
                                border: Border.all(color: colors.primary, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.primary.withValues(alpha: 0.4),
                                    blurRadius: 6,
                                  ),
                                ],
                              )
                            : null,
                        child: InkWell(
                          borderRadius: AppRadius.tag,
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            final newPaused = !p.isPaused;
                            await vm.pausePlayer(p.userId, newPaused);
                            if (context.mounted) {
                              final scaffoldMessenger = ScaffoldMessenger.of(context);
                              scaffoldMessenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    newPaused
                                        ? 'Đã chuyển ${p.fullName} sang Tạm nghỉ'
                                        : 'Đã chuyển ${p.fullName} sang Sẵn sàng thi đấu',
                                  ),
                                  backgroundColor: newPaused
                                      ? context.colors.warning
                                      : context.colors.success,
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                          child: chipWidget,
                        ),
                      );
                    },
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
        final scaffoldMessenger = ScaffoldMessenger.of(context);
        vm.movePlayer(
          payload: details.data,
          targetCourtMatchId: null,
          onError: (msg) {
            scaffoldMessenger.showSnackBar(
              SnackBar(
                content: Text(msg),
                backgroundColor: context.colors.error,
                duration: const Duration(seconds: 3),
              ),
            );
          },
        );
      },
      builder: (ctx, candidates, rejected) {
        return buildQueueContent(candidates.isNotEmpty);
      },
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

  Widget? _buildMyMatchOverviewCard(
    BuildContext context,
    SessionRotationSnapshot snapshot, {
    required String? currentUserId,
    String? currentUserName,
    bool showWhenNotCheckedIn = true,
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
                Expanded(
                  child: Row(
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
                      Flexible(
                        child: Text(
                          'LƯỢT ĐẤU CỦA BẠN: SÂN SỐ ${myCourt.courtNumber}',
                          style: AppTypography.titleSmall.bold.colored(
                            isPlaying ? colors.primary : colors.warning,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapW8,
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
                Expanded(
                  child: Row(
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
                          color: isPaused ? colors.warning : colors.primary,
                        ),
                      ),
                      AppSpacing.gapW8,
                      Flexible(
                        child: Text(
                          'VỊ TRÍ CHỜ: HÀNG GHẾ DỰ BỊ (#${queueIndex + 1})',
                          style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapW8,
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

    if (!showWhenNotCheckedIn) {
      return null;
    }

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
