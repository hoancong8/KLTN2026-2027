import 'dart:async';
import 'package:go_router/go_router.dart';
// lib/ui/screen/club/session_detail_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kltn2026_2027/app/provider/localization_provider.dart';
import 'widgets/session_shortage_settings.dart';
import 'widgets/session_advance_settings.dart';
import 'widgets/session_early_booking_settings.dart';
import '../payment/advance/session_advance_ui.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import '../../../app/consts/app_config.dart';
import '../../../app/provider.dart';
import '../../../app/provider/reputation_provider.dart';
import '../../../app/services/realtime_hub_service.dart';
import '../../../domain/enums/club_role.dart';
import '../../../domain/entities/session/create_court_pass_params.dart';
import '../../../domain/entities/session/guest_recruitment.dart';
import '../../../domain/entities/club/club_fee_rule.dart';
import '../../../domain/entities/session/session.dart';
import '../../../domain/entities/session/session_detail.dart';
import '../../../domain/entities/session/session_booking.dart';
import '../../common/player_gender_helper.dart';
import '../../../domain/enums/session_enums.dart';
import '../../../domain/usecases/session/session_usecases.dart';
import 'club_vm/club_context_vm.dart';
import '../club_detail/club_detail_vm/club_detail_vm.dart';
import 'session_vm/session_detail_vm.dart';
import 'session_vm/explore_recruitments_vm.dart';
import '../../../domain/entities/session/session_rotation.dart';
import 'session_operations/session_rotation_screen.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  final String sessionId;

  final bool fromShortageNotice;

  const SessionDetailScreen({super.key, required this.sessionId, this.fromShortageNotice = false});

  @override
  ConsumerState<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  StreamSubscription? _bookingSubscription;
  StreamSubscription? _rotationSubscription;
  StreamSubscription? _ledgerSubscription;
  StreamSubscription? _reconnectedSubscription;
  bool _noticeClubSwitchScheduled = false;
  final Set<String> _notifiedBookingEvents = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    RealtimeHubService.instance.joinSession(widget.sessionId);
    _reconnectedSubscription = RealtimeHubService.instance.onReconnected.listen((_) {
      if (mounted) {
        ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).loadDetail(silent: true);
      }
    });

    _rotationSubscription = RealtimeHubService.instance.onRotationChanged.listen((event) {
      final sId = (event['sessionId'] ?? event['SessionId'])?.toString();
      if (sId == null || sId.toLowerCase() == widget.sessionId.toLowerCase()) {
        if (mounted) {
          ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).loadDetail(silent: true);
          ref.read(sessionRotationNotifierProvider(widget.sessionId).notifier).loadRotation(silent: true);
        }
      }
    });

    _ledgerSubscription = RealtimeHubService.instance.onLedgerUpdated.listen((event) {
      final sId = (event['sessionId'] ?? event['SessionId'])?.toString();
      if (sId == null || sId.toLowerCase() == widget.sessionId.toLowerCase()) {
        if (mounted) {
          ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).loadDetail(silent: true);
        }
      }
    });

    _bookingSubscription = RealtimeHubService.instance.onBookingUpdated.listen((event) {
      final sId = (event['sessionId'] ?? event['SessionId'])?.toString();
      if (sId != null && sId.toLowerCase() == widget.sessionId.toLowerCase()) {
        final targetUserId = (event['userId'] ?? event['UserId'])?.toString() ?? '';
        final action = (event['action'] ?? event['Action'])?.toString() ?? '';
        final currentUserId = ref.read(currentUserProfileProvider)?.id ?? ref.read(authTokenProvider)?.userId ?? '';
        final isMe = currentUserId.isNotEmpty && targetUserId.toLowerCase() == currentUserId.toLowerCase();

        // Xử lý đồng bộ realtime khi trạng thái buổi chơi thay đổi (ví dụ Host bấm Bắt Đầu Luôn)
        if (action.startsWith('STATUS_')) {
          if (mounted) {
            ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).loadDetail(silent: true);
            ref.invalidate(sessionRotationNotifierProvider(widget.sessionId));
            if (action == 'STATUS_PLAYING') {
              final colors = context.colors;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Row(
                    children: [
                      Icon(Icons.sports_tennis_rounded, color: AppColors.white, size: 20),
                      AppSpacing.gapW8,
                      Expanded(
                        child: Text(
                          'Buổi chơi đã chính thức bắt đầu!',
                          style: TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: colors.success,
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          }
          return;
        }

        // Khử trùng lặp: chỉ thông báo duy nhất 1 lần cho cùng một sự kiện tham gia
        final eventKey = '$sId-$targetUserId-$action';
        final isAlreadyNotified = _notifiedBookingEvents.contains(eventKey);
        if (!isAlreadyNotified) {
          _notifiedBookingEvents.add(eventKey);
        }

        ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).silentRefresh();

        if (isMe && action.toUpperCase() == 'CONFIRMED' && !isAlreadyNotified) {
          if (_tabController.index != 0) {
            _tabController.animateTo(0);
          }
          if (mounted) {
            final colors = context.colors;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: AppColors.white, size: 20),
                    AppSpacing.gapW8,
                    Expanded(
                      child: Text(
                        'Bạn đã được Host duyệt vào danh sách chính thức!',
                        style: TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                backgroundColor: colors.success,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else if (isMe && action.toUpperCase() == 'REJECTED' && !isAlreadyNotified && mounted) {
          final colors = context.colors;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: AppColors.white, size: 20),
                  AppSpacing.gapW8,
                  Expanded(
                    child: Text(
                      'Yêu cầu tham gia buổi chơi của bạn đã bị từ chối.',
                      style: TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              backgroundColor: colors.warning,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else if (!isMe && !isAlreadyNotified && mounted) {
          // Thông báo cho Chủ Host / Ban quản lý khi có người tham gia
          final detail = ref.read(sessionDetailViewModelProvider(widget.sessionId)).detail;
          final activeContext = ref.read(activeClubContextProvider);
          final isHost = activeContext?.role == ClubRole.host ||
              (detail != null &&
                  activeContext?.clubId == detail.session.groupId &&
                  (activeContext?.role == ClubRole.host || activeContext?.role == ClubRole.deputy));
          final canManage = isHost ||
              (detail != null &&
                  activeContext?.clubId == detail.session.groupId &&
                  ref.hasClubPermission('OPERATIONS.SESSION.UPDATE'));

          if (canManage) {
            final colors = context.colors;
            final isWaiting = action.toUpperCase() == 'WAITING';

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(
                      isWaiting ? Icons.person_add_rounded : Icons.group_add_rounded,
                      color: AppColors.white,
                      size: 20,
                    ),
                    AppSpacing.gapW8,
                    Expanded(
                      child: Text(
                        isWaiting
                            ? 'Có khách vãng lai vừa đăng ký giữ chỗ cần duyệt!'
                            : 'Có người chơi vừa tham gia buổi chơi!',
                        style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                backgroundColor: isWaiting ? colors.warning : colors.primary,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 4),
                action: isWaiting
                    ? SnackBarAction(
                        label: 'Duyệt ngay',
                        textColor: AppColors.white,
                        onPressed: () {
                          if (_tabController.index != 1) {
                            _tabController.animateTo(1);
                          }
                        },
                      )
                    : null,
              ),
            );
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    _rotationSubscription?.cancel();
    _ledgerSubscription?.cancel();
    _reconnectedSubscription?.cancel();
    RealtimeHubService.instance.leaveSession(widget.sessionId);
    _tabController.dispose();
    super.dispose();
  }

  String _getWeekdayName(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Thứ Hai';
      case DateTime.tuesday:
        return 'Thứ Ba';
      case DateTime.wednesday:
        return 'Thứ Tư';
      case DateTime.thursday:
        return 'Thứ Năm';
      case DateTime.friday:
        return 'Thứ Sáu';
      case DateTime.saturday:
        return 'Thứ Bảy';
      case DateTime.sunday:
        return 'Chủ Nhật';
      default:
        return '';
    }
  }

  Future<void> _handleVote() async {
    final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
    final booking = await vm.voteBooking();

    if (!mounted) return;
    final colors = context.colors;

    if (booking != null) {
      if (booking.isConfirmed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.session_join_success),
            backgroundColor: colors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: colors.cardBackground,
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
            title: Row(
              children: [
                Icon(Icons.hourglass_top_rounded, color: colors.warning),
                AppSpacing.gapW8,
                Text(
                  context.l10n.booking_status_pending,
                  style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
                ),
              ],
            ),
            content: Text(
              'Yêu cầu của bạn đang ở vị trí chờ số #${booking.queueOrder} trong hàng đợi.\nNgười quản trị sẽ xét duyệt bạn vào danh sách tham gia chính thức.',
              style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: AppColors.white,
                  shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                ),
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(context.l10n.com_confirm),
              ),
            ],
          ),
        );
      }
    } else {
      final error = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
      if (error != null && error.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: colors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _handleCancelBooking() async {
    final colors = context.colors;
    final detail = ref.read(sessionDetailViewModelProvider(widget.sessionId)).detail;
    final session = detail?.session;
    final now = DateTime.now();
    final isEnded = session?.status == SessionStatus.completed ||
        session?.status == SessionStatus.calculated ||
        (session != null && session.endTime.isBefore(now));
    final isPlaying = !isEnded && (session?.status == SessionStatus.playing ||
        (session != null && session.startTime.isBefore(now) && session.endTime.isAfter(now)));
    final isExpired = session?.isExpired == true ||
        (session != null && session.deadlineBooking.isBefore(now));
    final isOpen = session?.status == SessionStatus.open;
    final canCancel = isOpen && !isEnded && !isPlaying && !isExpired;

    if (!canCancel) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPlaying
                ? 'Buổi chơi đang diễn ra, không thể hủy giữ chỗ.'
                : 'Đã hết hạn thay đổi đăng ký. Vui lòng liên hệ Host.',
          ),
          backgroundColor: colors.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final dialogTitle = 'Hủy giữ chỗ tham gia';
    final dialogContent = 'Bạn có chắc chắn muốn hủy xác nhận tham gia buổi chơi này? Suất của bạn sẽ tự động được nhường cho người tiếp theo trong hàng đợi.';
    final confirmBtnLabel = 'Hủy giữ chỗ';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: colors.error),
            AppSpacing.gapW8,
            Text(
              dialogTitle,
              style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
            ),
          ],
        ),
        content: Text(
          dialogContent,
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmBtnLabel),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
      final ok = await vm.cancelBooking();
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isOpen ? 'Đã hủy xác nhận tham gia thành công' : context.l10n.com_success),
            backgroundColor: colors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted) {
        final error = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
        if (error != null && error.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error),
              backgroundColor: colors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleConfirmBooking(SessionBooking player) async {
    final colors = context.colors;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.how_to_reg_rounded, color: colors.success),
            AppSpacing.gapW8,
            Expanded(
              child: Text(
                'Duyệt người chơi vào sân',
                style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
              ),
            ),
          ],
        ),
        content: Text(
          'Xác nhận duyệt người chơi "${player.fullName}" từ hàng đợi vào danh sách tham gia chính thức?',
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.success,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Duyệt ngay'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
      final ok = await vm.confirmBooking(player.bookingId);
      if (mounted) {
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã duyệt "${player.fullName}" vào danh sách chính thức!'),
              backgroundColor: colors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          final error = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error ?? 'Không thể duyệt người chơi'),
              backgroundColor: colors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleRejectBooking(SessionBooking player) async {
    final colors = context.colors;
    var reason = '';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.person_remove_rounded, color: colors.error),
            AppSpacing.gapW8,
            Expanded(
              child: Text(
                'Từ chối khỏi hàng đợi',
                style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Xác nhận từ chối "${player.fullName}" khỏi hàng đợi? Người chơi sẽ được thông báo và không bị trừ điểm uy tín.',
                style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
              ),
              AppSpacing.gapH12,
              TextField(
                maxLength: 300,
                maxLines: 2,
                onChanged: (value) => reason = value,
                style: AppTypography.bodySmall.copyWith(color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Lý do từ chối (không bắt buộc)',
                  hintStyle: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                  filled: true,
                  fillColor: colors.inputFill,
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.input,
                    borderSide: BorderSide(color: colors.inputBorder),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );
    final trimmedReason = reason.trim();

    if (confirm == true && mounted) {
      final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
      final ok = await vm.rejectBooking(
        player.bookingId,
        reason: trimmedReason.isEmpty ? null : trimmedReason,
      );
      if (mounted) {
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã từ chối "${player.fullName}" khỏi hàng đợi.'),
              backgroundColor: colors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          final error = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error ?? 'Không thể từ chối người chơi'),
              backgroundColor: colors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _lockSession() async {
    final messenger = ScaffoldMessenger.of(context);
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final success = await ref.read(provider.notifier).updateStatus('LOCKED');
    if (!mounted || success) return;
    messenger.showSnackBar(SnackBar(content: Text(ref.read(provider).errorMessage ?? context.l10n.com_retry)));
  }

  Future<void> _confirmStartSessionEarly(BuildContext context) async {
    final colors = context.colors;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final detail = ref.read(provider).detail;
    if (detail == null) return;
    final session = detail.session;
    final confirmedCount = session.confirmedCount;
    final active = ref.read(activeClubContextProvider);
    final sameClub = active?.clubId == session.groupId;
    final isHost = sameClub && active?.role == ClubRole.host;
    final canManage = sameClub && (isHost || ref.read(hasClubPermissionProvider('OPERATIONS.SESSION.UPDATE')));
    final canRecruit = sameClub && (isHost || ref.read(hasClubPermissionProvider('OPERATIONS.RECRUIT.MANAGE')) ||
        ref.read(hasClubPermissionProvider('OPERATIONS.SESSION.UPDATE')));
    final canDelete = sameClub && (isHost || ref.read(hasClubPermissionProvider('OPERATIONS.SESSION.DELETE')));
    var selectedMode = session.playersPerTeam;
    String? validationError;

    final chosenMode = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: colors.cardBackground,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
          title: Row(
            children: [
              Icon(Icons.sports_tennis_rounded, color: colors.success),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  'Bắt Đầu Buổi Chơi Ngay',
                  style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Chuyển trạng thái ca chơi sang Đang thi đấu (PLAYING) ngay bây giờ để mở Bàn điều phối, điểm danh và xoay tua sân mà không cần chờ đến giờ thi đấu.',
                  style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
                ),
                AppSpacing.gapH12,
                Text(
                  context.l10n.session_match_mode,
                  style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
                ),
                AppSpacing.gapH8,
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selectedMode == 1
                              ? colors.primary.withValues(alpha: 0.12)
                              : colors.surfaceSubtle,
                          foregroundColor:
                              selectedMode == 1 ? colors.primary : colors.textPrimary,
                          side: BorderSide(
                            color: selectedMode == 1 ? colors.primary : colors.cardBorder,
                          ),
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                        ),
                        onPressed: () => setDialogState(() {
                          selectedMode = 1;
                          validationError = null;
                        }),
                        child: Text(selectedMode == 1 ? '1v1 (đã chọn)' : 'Chọn 1v1'),
                      ),
                    ),
                    AppSpacing.gapW8,
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selectedMode == 2
                              ? colors.primary.withValues(alpha: 0.12)
                              : colors.surfaceSubtle,
                          foregroundColor:
                              selectedMode == 2 ? colors.primary : colors.textPrimary,
                          side: BorderSide(
                            color: selectedMode == 2 ? colors.primary : colors.cardBorder,
                          ),
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                        ),
                        onPressed: () => setDialogState(() {
                          selectedMode = 2;
                          validationError = null;
                        }),
                        child: Text(selectedMode == 2 ? '2v2 (đã chọn)' : 'Chọn 2v2'),
                      ),
                    ),
                  ],
                ),
                if (confirmedCount < selectedMode * 2) ...[
                  AppSpacing.gapH12,
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.08),
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.warning.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: colors.warning.withValues(alpha: 0.16),
                                borderRadius: AppRadius.borderSm,
                              ),
                              child: Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: colors.warning,
                              ),
                            ),
                            AppSpacing.gapW8,
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.l10n.session_shortage_warning_title,
                                    style: AppTypography.titleSmall.bold.colored(colors.warning),
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    'Đã xác nhận $confirmedCount/${selectedMode * 2} người. Còn thiếu ${selectedMode * 2 - confirmedCount} người để chơi ${selectedMode == 1 ? '1v1' : '2v2'}.',
                                    style: AppTypography.bodySmall.semiBold.colored(colors.textPrimary),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: colors.warning.withValues(alpha: 0.15),
                                borderRadius: AppRadius.tag,
                              ),
                              child: Text(
                                '$confirmedCount/${selectedMode * 2}',
                                style: AppTypography.labelSmall.bold.colored(colors.warning),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapH12,
                        Text(
                          context.l10n.session_shortage_solutions_header,
                          style: AppTypography.labelSmall.bold.colored(colors.textSecondary),
                        ),
                        AppSpacing.gapH8,
                        Builder(
                          builder: (context) {
                            final showRecruit = canRecruit && session.status == SessionStatus.open;
                            final showPass = isHost && session.status == SessionStatus.open;
                            final showWait = canManage && session.minimumPlayers != null && !session.shortageReminderSent &&
                                DateTime.now().isBefore(session.startTime.subtract(const Duration(minutes: 30)));

                            final primaryActions = <Widget>[
                              if (showRecruit)
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: colors.primary,
                                      foregroundColor: AppColors.white,
                                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                                      visualDensity: VisualDensity.compact,
                                      elevation: 0,
                                    ),
                                    icon: const Icon(Icons.radar_rounded, size: 14),
                                    label: Text(
                                      context.l10n.session_shortage_recruit,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () => Navigator.of(ctx).pop(3),
                                  ),
                                ),
                              if (showPass) ...[
                                if (showRecruit) AppSpacing.gapW8,
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.accent,
                                      side: BorderSide(color: colors.accent.withValues(alpha: 0.5)),
                                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.swap_horiz_rounded, size: 14),
                                    label: Text(
                                      context.l10n.session_shortage_pass,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () => Navigator.of(ctx).pop(4),
                                  ),
                                ),
                              ],
                              if (showWait) ...[
                                if (showRecruit || showPass) AppSpacing.gapW8,
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.warning,
                                      side: BorderSide(color: colors.warning.withValues(alpha: 0.5)),
                                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.schedule_rounded, size: 14),
                                    label: Text(
                                      context.l10n.session_shortage_wait,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () => Navigator.of(ctx).pop(5),
                                  ),
                                ),
                              ],
                            ];

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (primaryActions.isNotEmpty)
                                  Row(children: primaryActions),
                                if (canDelete) ...[
                                  if (primaryActions.isNotEmpty) AppSpacing.gapH8,
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.error,
                                      backgroundColor: colors.error.withValues(alpha: 0.05),
                                      side: BorderSide(color: colors.error.withValues(alpha: 0.35)),
                                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(Icons.cancel_outlined, size: 14),
                                    label: Text(
                                      context.l10n.session_shortage_cancel_session,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    onPressed: () => Navigator.of(ctx).pop(6),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
                if (validationError != null) ...[
                  AppSpacing.gapH8,
                  Text(
                    validationError!,
                    style: AppTypography.bodySmall.colored(colors.error),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.success,
                foregroundColor: AppColors.white,
                shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
              ),
              onPressed: () {
                final requiredPlayers = selectedMode * 2;
                if (confirmedCount < requiredPlayers) {
                  setDialogState(() {
                    validationError =
                        'Chưa đủ người để bắt đầu chế độ ${selectedMode == 1 ? '1v1' : '2v2'} (cần tối thiểu $requiredPlayers người, hiện có $confirmedCount).';
                  });
                  return;
                }
                Navigator.of(ctx).pop(selectedMode);
              },
              child: const Text('Bắt đầu buổi chơi'),
            ),
          ],
        ),
      ),
    );

    if (!mounted || !context.mounted) return;
    if (chosenMode == 3) {
      _showRecruitmentModal(context, session, activeRecruitment: detail.activeRecruitment);
      return;
    }
    if (chosenMode == 4) {
      _showPassCourtModal(context, session, isHost: isHost);
      return;
    }
    if (chosenMode == 5) {
      await _saveShortageReminder(session);
      return;
    }
    if (chosenMode == 6) {
      await _confirmDeleteSession(context, ref.read(provider.notifier));
      return;
    }
    if (chosenMode == 1 || chosenMode == 2) {
      final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
      final ok = await vm.updateStatus('PLAYING', playersPerTeam: chosenMode!);
      if (ok && mounted) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: const Text('Đã bắt đầu ca thi đấu! Các chức năng Check-in và Xoay tua sân đã sẵn sàng.'),
            backgroundColor: colors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted && context.mounted) {
        final message = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
        scaffoldMessenger.showSnackBar(SnackBar(content: Text(message ?? context.l10n.com_retry)));
      }
    }
  }

  void _showRecruitmentModal(BuildContext context, Session session, {GuestRecruitment? activeRecruitment}) {
    final colors = context.colors;
    final feeRule = ref.read(clubFeeRuleProvider(session.groupId)).asData?.value;
    final isDynamic = feeRule?.feeMode.toUpperCase() == 'DYNAMIC';
    final slotsNeeded = activeRecruitment?.slotsNeeded ??
        (session.maxPlayers - session.confirmedCount).clamp(1, session.maxPlayers);
    final slotsCtl = TextEditingController(text: slotsNeeded.toString());
    final dynamicSuggested = session.maxPlayers > 0 && session.courtRentalCost > 0
        ? ((session.courtRentalCost / session.maxPlayers) / 1000).ceil() * 1000
        : 30000;
    final suggestedCost = activeRecruitment != null
        ? activeRecruitment.maleCost.toInt()
        : (isDynamic
            ? dynamicSuggested
            : (feeRule?.guestFee.toInt() ?? (session.maxPlayers > 0 && session.courtRentalCost > 0
                ? ((session.courtRentalCost / session.maxPlayers) / 1000).ceil() * 1000
                : 50000)));
    final costCtl = TextEditingController(text: suggestedCost.toString());
    final femDiscount = feeRule?.femaleDiscountDaily.toInt() ?? 5000;
    final suggestedFemaleCost = activeRecruitment != null
        ? activeRecruitment.femaleCost.toInt()
        : (suggestedCost - femDiscount).clamp(0, suggestedCost);
    final femaleCostCtl = TextEditingController(text: suggestedFemaleCost.toString());
    bool isFreeGuest = activeRecruitment != null && activeRecruitment.maleCost == 0 && activeRecruitment.femaleCost == 0;
    SkillLevel selectedLevel = activeRecruitment?.minSkillLevel ?? SkillLevel.tb;
    double radiusKm = activeRecruitment?.scanRadiusKm.toDouble() ?? 5.0;
    bool hidePlayerList = activeRecruitment?.hidePlayerList ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.bottomSheet,
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              top: AppSpacing.base,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.base,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                AppSpacing.gapH16,
                Row(
                  children: [
                    Icon(Icons.radar_rounded, color: colors.primary, size: 24),
                    AppSpacing.gapW8,
                    Text(
                      activeRecruitment != null ? 'Cập Nhật Tin Tuyển Khách' : 'Tuyển Người Chơi Vãng Lai',
                      style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
                    ),
                  ],
                ),
                AppSpacing.gapH8,
                Text(
                  'Đăng tin tìm thêm người chơi cùng cho buổi cầu lông.',
                  style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                ),
                AppSpacing.gapH16,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Số người cần tuyển',
                      style: AppTypography.labelMedium.copyWith(color: colors.textPrimary),
                    ),
                    AppSpacing.gapH4,
                    TextFormField(
                      controller: slotsCtl,
                      keyboardType: TextInputType.number,
                      style: AppTypography.bodyMedium.copyWith(color: colors.textPrimary),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colors.inputFill,
                        prefixIcon: Icon(Icons.group_add_rounded, size: 20, color: colors.textMuted),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.input,
                          borderSide: BorderSide(color: colors.inputBorder),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapH12,
                // Switch: Tuyển khách miễn phí (CLB bao)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isFreeGuest ? colors.primary.withValues(alpha: 0.1) : colors.surfaceSubtle,
                    borderRadius: AppRadius.card,
                    border: Border.all(
                      color: isFreeGuest ? colors.primary.withValues(alpha: 0.4) : colors.cardBorder,
                    ),
                  ),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Row(
                      children: [
                        Icon(
                          Icons.card_giftcard_rounded,
                          size: 18,
                          color: isFreeGuest ? colors.primary : colors.textPrimary,
                        ),
                        AppSpacing.gapW8,
                        Text(
                          'Tuyển khách miễn phí (CLB bao)',
                          style: AppTypography.labelMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isFreeGuest ? colors.primary : colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      'Khách vãng lai tham gia với chi phí 0 đ. Toàn bộ tiền sân do CLB hoặc Host chi trả.',
                      style: AppTypography.bodySmall.copyWith(color: colors.textMuted, fontSize: 11),
                    ),
                    value: isFreeGuest,
                    activeTrackColor: colors.primary,
                    onChanged: (val) {
                      setModalState(() {
                        isFreeGuest = val;
                        if (val) {
                          costCtl.text = '0';
                          femaleCostCtl.text = '0';
                        } else {
                          costCtl.text = suggestedCost.toString();
                          femaleCostCtl.text = suggestedFemaleCost.toString();
                        }
                      });
                    },
                  ),
                ),
                AppSpacing.gapH12,
                if (isFreeGuest)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.success.withValues(alpha: 0.1),
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 20, color: colors.success),
                        AppSpacing.gapW8,
                        Expanded(
                          child: Text(
                            'Khách giao lưu (Nam & Nữ): 0 đ/buổi (Miễn phí hoàn toàn).',
                            style: AppTypography.labelSmall.bold.colored(colors.success),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isDynamic)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.08),
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.pie_chart_rounded, size: 20, color: colors.primary),
                        AppSpacing.gapW8,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Buổi chơi áp dụng chia đều chi phí thực tế',
                                style: AppTypography.labelSmall.bold.colored(colors.primary),
                              ),
                              AppSpacing.gapH4,
                              Text(
                                'Chi phí ước tính ~${NumberFormat('#,###').format(dynamicSuggested)} đ/người (chia theo đầu người thực tế sau buổi chơi, Nữ ưu đãi: -${NumberFormat('#,###').format(femDiscount)} đ).',
                                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.male_rounded, size: 16, color: colors.primary),
                                AppSpacing.gapW4,
                                Text(
                                  'Phí Nam (VNĐ)',
                                  style: AppTypography.labelMedium.copyWith(color: colors.textPrimary),
                                ),
                              ],
                            ),
                            AppSpacing.gapH4,
                            TextFormField(
                              controller: costCtl,
                              keyboardType: TextInputType.number,
                              style: AppTypography.bodyMedium.copyWith(color: colors.textPrimary),
                              decoration: InputDecoration(
                                hintText: '50,000',
                                hintStyle: AppTypography.bodyMedium.copyWith(color: colors.textPlaceholder),
                                filled: true,
                                fillColor: colors.inputFill,
                                border: OutlineInputBorder(
                                  borderRadius: AppRadius.input,
                                  borderSide: BorderSide(color: colors.inputBorder),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                              onChanged: (val) {
                                final maleCost = int.tryParse(val.replaceAll(',', '').trim()) ?? 0;
                                final femCost = (maleCost - femDiscount).clamp(0, maleCost);
                                femaleCostCtl.text = femCost.toString();
                              },
                            ),
                          ],
                        ),
                      ),
                      AppSpacing.gapW12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.female_rounded, size: 16, color: colors.secondary),
                                AppSpacing.gapW4,
                                Text(
                                  'Phí Nữ (VNĐ)',
                                  style: AppTypography.labelMedium.copyWith(color: colors.textPrimary),
                                ),
                              ],
                            ),
                            AppSpacing.gapH4,
                            TextFormField(
                              controller: femaleCostCtl,
                              keyboardType: TextInputType.number,
                              style: AppTypography.bodyMedium.copyWith(color: colors.textPrimary),
                              decoration: InputDecoration(
                                hintText: '40,000',
                                hintStyle: AppTypography.bodyMedium.copyWith(color: colors.textPlaceholder),
                                filled: true,
                                fillColor: colors.inputFill,
                                border: OutlineInputBorder(
                                  borderRadius: AppRadius.input,
                                  borderSide: BorderSide(color: colors.inputBorder),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                AppSpacing.gapH16,
                Text(
                  'Trình độ tối thiểu yêu cầu',
                  style: AppTypography.labelMedium.copyWith(color: colors.textPrimary),
                ),
                AppSpacing.gapH8,
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SkillLevel.values.map((s) {
                    final isSelected = selectedLevel == s;
                    return ChoiceChip(
                      label: Text('${s.code} • ${s.displayName}'),
                      selected: isSelected,
                      selectedColor: colors.primary,
                      backgroundColor: colors.surfaceSubtle,
                      labelStyle: AppTypography.bodySmall.copyWith(
                        color: isSelected ? AppColors.white : colors.textPrimary,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                      side: BorderSide(
                        color: isSelected ? colors.primary : colors.cardBorder,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setModalState(() => selectedLevel = s);
                        }
                      },
                    );
                  }).toList(),
                ),
                AppSpacing.gapH16,
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Khu vực tìm quanh sân:',
                      style: AppTypography.labelMedium.copyWith(color: colors.textPrimary),
                    ),
                    Text(
                      '${radiusKm.toStringAsFixed(1)} km',
                      style: AppTypography.labelMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: radiusKm,
                  min: 1.0,
                  max: 20.0,
                  divisions: 19,
                  activeColor: colors.primary,
                  onChanged: (val) => setModalState(() => radiusKm = val),
                ),
                AppSpacing.gapH8,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: AppRadius.card,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Ẩn danh sách người chơi',
                      style: AppTypography.labelMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Khách chỉ thấy số chỗ còn trống, không xem danh sách thành viên.',
                      style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                    ),
                    value: hidePlayerList,
                    activeTrackColor: colors.primary,
                    onChanged: (val) => setModalState(() => hidePlayerList = val),
                  ),
                ),
                AppSpacing.gapH16,
                ElevatedButton(
                  onPressed: () async {
                    final slots = int.tryParse(slotsCtl.text) ?? 1;
                    final cost = double.tryParse(costCtl.text.replaceAll(',', '')) ?? 0.0;
                    final femCost = double.tryParse(femaleCostCtl.text.replaceAll(',', '')) ?? (cost - 10000).clamp(0.0, cost);
                    final femDiscount = (cost - femCost).clamp(0.0, cost);
                    Navigator.of(ctx).pop();

                    final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
                    final ok = await vm.createRecruitment(
                      CreateRecruitmentParams(
                        sessionId: widget.sessionId,
                        slotsNeeded: slots,
                        minSkillLevel: selectedLevel.code,
                        sharedCost: cost,
                        femaleSharedCost: femCost,
                        femaleDiscount: femDiscount,
                        scanRadiusKm: radiusKm,
                        hidePlayerList: hidePlayerList,
                      ),
                    );

                    if (ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(activeRecruitment != null
                              ? 'Đã cập nhật tin tuyển người chơi thành công!'
                              : 'Đã đăng tin tuyển người chơi thành công!'),
                          backgroundColor: colors.primary,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                  ),
                  child: Text(
                    activeRecruitment != null ? 'Cập Nhật Tin Tuyển Vãng Lai' : 'Đăng Tin Tuyển Vãng Lai',
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickPassChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? colors.primary.withValues(alpha: 0.15) : colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? colors.primary : colors.cardBorder,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? colors.primary : colors.textMuted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  void _showPassCourtModal(BuildContext context, Session session, {required bool isHost}) {
    final colors = context.colors;
    if (!isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Chỉ người tạo buổi chơi mới có quyền chuyển nhượng / pass sân.'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final totalCourts = session.courtCount > 0 ? session.courtCount : 1;
    final playersPerCourt = session.targetPlayerPerCourt > 0
        ? session.targetPlayerPerCourt
        : (totalCourts > 0 ? (session.maxPlayers / totalCourts).round() : 6);
    final club = ref.read(clubDetailViewModelProvider(session.groupId)).club;
    final courtRentalCost = session.courtRentalCost > 0
        ? session.courtRentalCost.toInt()
        : ((club != null && club.courtRentalCost > 0) ? club.courtRentalCost.toInt() : 0);

    int calculateBasePrice(int count) {
      if (totalCourts <= 0) return courtRentalCost;
      return ((courtRentalCost * count) / totalCourts).round();
    }

    int passCourtCount = (totalCourts > 1 && session.confirmedCount > 0) ? 1 : totalCourts;

    final passPriceCtl = TextEditingController(
      text: calculateBasePrice(passCourtCount).toString(),
    );
    final contactPhoneCtl = TextEditingController();
    final userProfile = ref.read(currentUserProfileProvider);
    if (userProfile?.phoneNumber != null && userProfile!.phoneNumber!.isNotEmpty) {
      contactPhoneCtl.text = userProfile.phoneNumber!;
    }
    final noteCtl = TextEditingController(
      text: passCourtCount == totalCourts
          ? 'Pass lại giờ sân của CLB ${session.clubName}. Sân thảm đẹp, ánh sáng chuẩn.'
          : 'Pass lại $passCourtCount sân của CLB ${session.clubName}. Sân thảm đẹp, ánh sáng chuẩn.',
    );

    int discountPercent = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.bottomSheet,
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              top: AppSpacing.base,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.base,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  AppSpacing.gapH16,
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.accent.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.swap_horiz_rounded, color: colors.accent, size: 22),
                      ),
                      AppSpacing.gapW8,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              totalCourts > 1 ? 'Chuyển Nhượng / Pass Sân' : 'Chuyển Nhượng / Pass Sân Cố Định',
                              style: AppTypography.titleMedium.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              passCourtCount == totalCourts
                                  ? 'Sang nhượng toàn bộ giờ sân và hủy lịch ca chơi của CLB'
                                  : 'Pass $passCourtCount sân lẻ và giữ lại ${totalCourts - passCourtCount} sân cho CLB',
                              style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (totalCourts > 1) ...[
                    AppSpacing.gapH16,
                    Text(
                      'Số lượng sân muốn pass',
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapH8,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (int i = 1; i <= totalCourts; i++)
                          ChoiceChip(
                            label: Text(
                              i == totalCourts
                                  ? 'Tất cả ($i sân - Hủy ca)'
                                  : 'Pass $i sân (Giữ lại ${totalCourts - i} sân)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: passCourtCount == i ? AppColors.white : colors.textPrimary,
                              ),
                            ),
                            selected: passCourtCount == i,
                            selectedColor: colors.primary,
                            backgroundColor: colors.surfaceSubtle,
                            side: BorderSide(
                              color: passCourtCount == i ? colors.primary : colors.cardBorder,
                            ),
                            onSelected: (selected) {
                              if (selected) {
                                setModalState(() {
                                  passCourtCount = i;
                                  discountPercent = 0;
                                  final base = calculateBasePrice(i);
                                  passPriceCtl.text = base.toString();
                                  noteCtl.text = i == totalCourts
                                      ? 'Pass lại giờ sân của CLB ${session.clubName}. Sân thảm đẹp, ánh sáng chuẩn.'
                                      : 'Pass lại $i sân của CLB ${session.clubName}. Sân thảm đẹp, ánh sáng chuẩn.';
                                });
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                  AppSpacing.gapH16,
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.location_on_outlined, size: 16, color: colors.primary),
                            AppSpacing.gapW8,
                            Expanded(
                              child: Text(
                                session.courtLocation,
                                style: AppTypography.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        Row(
                          children: [
                            Icon(Icons.access_time_rounded, size: 16, color: colors.textSecondary),
                            AppSpacing.gapW8,
                            Text(
                              '${DateFormat('HH:mm').format(session.startTime)} - ${DateFormat('HH:mm, dd/MM/yyyy').format(session.endTime)} (Tổng $totalCourts sân)',
                              style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                            ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              totalCourts > 1
                                  ? 'Giá gốc thuê cho $passCourtCount sân:'
                                  : 'Giá gốc CLB thuê:',
                              style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                            ),
                            Text(
                              '${NumberFormat('#,###').format(calculateBasePrice(passCourtCount))} đ',
                              style: AppTypography.labelMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  AppSpacing.gapH16,
                  Text(
                    'Giá Pass Lại Cho Nhóm Khác (VNĐ)',
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  AppSpacing.gapH8,
                  TextFormField(
                    controller: passPriceCtl,
                    keyboardType: TextInputType.number,
                    style: AppTypography.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.payments_outlined, color: colors.primary),
                      suffixText: 'đ',
                      suffixStyle: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.bold),
                      filled: true,
                      fillColor: colors.inputFill,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.input,
                        borderSide: BorderSide(color: colors.inputBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  AppSpacing.gapH8,
                  Row(
                    children: [
                      _buildQuickPassChip(
                        label: '100% Giá gốc',
                        isSelected: discountPercent == 0,
                        onTap: () {
                          setModalState(() {
                            discountPercent = 0;
                            passPriceCtl.text = calculateBasePrice(passCourtCount).toString();
                          });
                        },
                      ),
                      AppSpacing.gapW8,
                      _buildQuickPassChip(
                        label: 'Giảm 15% (Pass nhanh)',
                        isSelected: discountPercent == 15,
                        onTap: () {
                          setModalState(() {
                            discountPercent = 15;
                            final discounted = (calculateBasePrice(passCourtCount) * 0.85).round();
                            passPriceCtl.text = discounted.toString();
                          });
                        },
                      ),
                      AppSpacing.gapW8,
                      _buildQuickPassChip(
                        label: 'Giảm 30% (Cứu vốn)',
                        isSelected: discountPercent == 30,
                        onTap: () {
                          setModalState(() {
                            discountPercent = 30;
                            final discounted = (calculateBasePrice(passCourtCount) * 0.70).round();
                            passPriceCtl.text = discounted.toString();
                          });
                        },
                      ),
                    ],
                  ),
                  AppSpacing.gapH16,
                  Text(
                    'Số điện thoại / Zalo nhận liên hệ',
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  AppSpacing.gapH8,
                  TextFormField(
                    controller: contactPhoneCtl,
                    keyboardType: TextInputType.phone,
                    style: AppTypography.bodyMedium.copyWith(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Nhập số điện thoại trưởng sân...',
                      prefixIcon: Icon(Icons.phone_outlined, color: colors.textSecondary),
                      filled: true,
                      fillColor: colors.inputFill,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.input,
                        borderSide: BorderSide(color: colors.inputBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  AppSpacing.gapH16,
                  Text(
                    'Ghi chú cho bên nhận pass',
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  AppSpacing.gapH8,
                  TextFormField(
                    controller: noteCtl,
                    maxLines: 2,
                    style: AppTypography.bodySmall.copyWith(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Tình trạng sân, loại thảm, ánh sáng...',
                      filled: true,
                      fillColor: colors.inputFill,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.input,
                        borderSide: BorderSide(color: colors.inputBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  ),
                  AppSpacing.gapH16,
                  Builder(
                    builder: (context) {
                      final isFullPass = (passCourtCount == totalCourts);
                      final remainingCourts = totalCourts - passCourtCount;
                      final remainingMaxPlayers = playersPerCourt * remainingCourts;
                      final isOverCapacity = !isFullPass && (session.confirmedCount > remainingMaxPlayers);

                      final needsNewMinimum = !isFullPass &&
                          (session.minimumPlayers ?? 0) > remainingMaxPlayers;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (needsNewMinimum)
                            Text(context.l10n.session_shortage_pass_minimum),
                          if (isOverCapacity)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colors.error.withValues(alpha: 0.12),
                                borderRadius: AppRadius.card,
                                border: Border.all(color: colors.error.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.error_outline_rounded, size: 18, color: colors.error),
                                  AppSpacing.gapW8,
                                  Expanded(
                                    child: Text(
                                      'Không thể pass $passCourtCount sân: Hiện có ${session.confirmedCount} thành viên đã đăng ký, vượt quá sức chứa $remainingMaxPlayers người của $remainingCourts sân còn lại. Vui lòng giảm bớt danh sách trước khi pass bớt sân.',
                                      style: AppTypography.labelSmall.copyWith(color: colors.error, fontSize: 11.5, height: 1.4),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (isFullPass)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colors.warning.withValues(alpha: 0.12),
                                borderRadius: AppRadius.card,
                                border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 18, color: colors.warning),
                                  AppSpacing.gapW8,
                                  Expanded(
                                    child: Text(
                                      'Lưu ý quan trọng: Khi xác nhận Pass toàn bộ sân, ca chơi hiện tại của CLB sẽ tự động bị HỦY và thông tin pass sân sẽ được đăng công khai lên Radar Giao Lưu để người khác nhận sân.',
                                      style: AppTypography.labelSmall.copyWith(color: colors.warning, fontSize: 11.5, height: 1.4),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: 0.10),
                                borderRadius: AppRadius.card,
                                border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
                                  AppSpacing.gapW8,
                                  Expanded(
                                    child: Text(
                                      'Giữ lịch CLB: Buổi chơi vẫn tiếp tục với $remainingCourts sân ($remainingMaxPlayers slot cho ${session.confirmedCount} người đã đăng ký). Bài đăng pass $passCourtCount sân riêng (${NumberFormat('#,###').format(int.tryParse(passPriceCtl.text.replaceAll(',', '')) ?? calculateBasePrice(passCourtCount))} đ) sẽ xuất hiện trên Radar Giao Lưu.',
                                      style: AppTypography.labelSmall.copyWith(color: colors.primary, fontSize: 11.5, height: 1.4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          AppSpacing.gapH16,
                          ElevatedButton(
                            onPressed: isOverCapacity || needsNewMinimum
                                ? null
                                : () async {
                                    final basePrice = calculateBasePrice(passCourtCount);
                                    final price = int.tryParse(passPriceCtl.text.replaceAll(',', '')) ?? basePrice;
                                    final phone = contactPhoneCtl.text.trim();
                                    final note = noteCtl.text.trim();
                                    final navigator = Navigator.of(context);
                                    final scaffoldMessenger = ScaffoldMessenger.of(context);
                                    Navigator.of(ctx).pop();

                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (dCtx) => AlertDialog(
                                        backgroundColor: colors.cardBackground,
                                        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
                                        title: Row(
                                          children: [
                                            Icon(
                                              isFullPass ? Icons.warning_amber_rounded : Icons.swap_horiz_rounded,
                                              color: isFullPass ? colors.warning : colors.primary,
                                            ),
                                            AppSpacing.gapW8,
                                            Text(
                                              isFullPass ? 'Xác Nhận Pass Sân' : 'Xác Nhận Pass $passCourtCount Sân',
                                              style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
                                            ),
                                          ],
                                        ),
                                        content: Text(
                                          isFullPass
                                              ? 'Ca chơi này của CLB sẽ bị hủy và thông tin pass sân (${NumberFormat('#,###').format(price)} đ) sẽ được đăng công khai lên Radar Giao Lưu. Bạn có chắc chắn muốn thực hiện?'
                                              : 'Bạn sẽ pass $passCourtCount sân (${NumberFormat('#,###').format(price)} đ) lên Radar Giao Lưu. Buổi chơi của CLB vẫn được GIỮ LẠI với $remainingCourts sân cho $remainingMaxPlayers thành viên. Bạn có chắc chắn muốn thực hiện?',
                                          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(dCtx).pop(false),
                                            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: isFullPass ? colors.accent : colors.primary,
                                              foregroundColor: AppColors.white,
                                              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                            ),
                                            onPressed: () => Navigator.of(dCtx).pop(true),
                                            child: Text(isFullPass ? 'Xác nhận & Hủy ca chơi' : 'Xác nhận Pass Sân'),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirm != true || !mounted) return;

                                    final createCourtPassUseCase = ref.read(createCourtPassUseCaseProvider);
                                    final params = CreateCourtPassParams(
                                      clubId: session.groupId,
                                      courtLocation: session.cleanCourtLocation,
                                      address: session.address,
                                      startTime: session.startTime,
                                      endTime: session.endTime,
                                      courtCount: passCourtCount,
                                      passPrice: price > 0 ? price.toDouble() : basePrice.toDouble(),
                                      contactPhone: phone.isNotEmpty ? phone : null,
                                      note: note.isNotEmpty
                                          ? note
                                          : (isFullPass
                                              ? 'Pass lại từ ca chơi của CLB ${session.clubName}'
                                              : 'Pass lại $passCourtCount sân từ ca chơi của CLB ${session.clubName}'),
                                      lat: session.lat,
                                      lng: session.lng,
                                      minSkillLevel: 'NB',
                                    );

                                    try {
                                      final newSessionId = await createCourtPassUseCase.execute(params);
                                      if (newSessionId.isNotEmpty) {
                                        final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
                                        if (isFullPass) {
                                          await vm.deleteSession();
                                          ref.invalidate(exploreRecruitmentsViewModelProvider);

                                          if (mounted) {
                                            scaffoldMessenger.showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Đã đăng tin Pass Sân (${NumberFormat('#,###').format(price)} đ) lên Radar Giao Lưu và hủy ca chơi CLB thành công!',
                                                ),
                                                backgroundColor: colors.success,
                                                behavior: SnackBarBehavior.floating,
                                              ),
                                            );
                                            if (navigator.canPop()) {
                                              navigator.pop();
                                            }
                                          }
                                        } else {
                                          final updated = await vm.updateSession(
                                            title: session.title,
                                            startTime: session.startTime,
                                            endTime: session.endTime,
                                            courtLocation: session.courtLocation,
                                            courtCount: remainingCourts,
                                            maxPlayers: remainingMaxPlayers,
                                            deadlineBooking: session.deadlineBooking,
                                          );
                                          ref.invalidate(exploreRecruitmentsViewModelProvider);

                                          if (mounted) {
                                            if (updated) {
                                              scaffoldMessenger.showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Đã pass $passCourtCount sân (${NumberFormat('#,###').format(price)} đ) lên Radar và cập nhật buổi chơi CLB còn $remainingCourts sân!',
                                                  ),
                                                  backgroundColor: colors.success,
                                                  behavior: SnackBarBehavior.floating,
                                                ),
                                              );
                                              await vm.loadDetail();
                                            } else {
                                              scaffoldMessenger.showSnackBar(
                                                SnackBar(
                                                  content: const Text(
                                                    'Đã đăng tin pass sân lên Radar nhưng không thể cập nhật buổi chơi CLB. Vui lòng kiểm tra lại.',
                                                  ),
                                                  backgroundColor: colors.warning,
                                                  behavior: SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                          }
                                        }
                                      }
                                    } catch (_) {
                                      if (mounted) {
                                        scaffoldMessenger.showSnackBar(
                                          SnackBar(
                                            content: const Text('Đăng tin pass sân thất bại. Vui lòng kiểm tra lại kết nối và thử lại.'),
                                            backgroundColor: colors.error,
                                            behavior: SnackBarBehavior.floating,
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isFullPass ? colors.accent : colors.primary,
                              foregroundColor: AppColors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                              textStyle: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.bold),
                              elevation: 0,
                            ),
                            child: Text(
                              isFullPass
                                  ? 'Xác Nhận Pass Sân & Hủy Ca Chơi'
                                  : 'Xác Nhận Pass $passCourtCount Sân & Giữ Lịch CLB',
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionDetailViewModelProvider(widget.sessionId));
    final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
    final colors = context.colors;

    if (state.isLoading) {
      return Scaffold(
        backgroundColor: colors.background,
        body: Center(child: CircularProgressIndicator(color: colors.primary)),
      );
    }

    if (state.detail == null) {
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          title: Text(context.l10n.session_detail),
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, color: colors.error, size: 48),
              AppSpacing.gapH12,
              Text(
                state.errorMessage ?? context.l10n.error_not_found,
                style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
              ),
              AppSpacing.gapH16,
              ElevatedButton(
                onPressed: vm.loadDetail,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: AppColors.white,
                  shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                ),
                child: Text(context.l10n.com_retry),
              ),
            ],
          ),
        ),
      );
    }

    final detail = state.detail!;
    final session = detail.session;

    final attendanceAsync = ref.watch(sessionAttendanceProvider(session.id));
    final attendance = attendanceAsync.asData?.value;
    final existingUserIds = detail.confirmedPlayers.map((p) => p.userId).toSet();
    final walkIns = (attendance?.players ?? [])
        .where((p) => (p.isWalkIn || p.userId.startsWith('walkin')) && !existingUserIds.contains(p.userId))
        .map((p) => SessionBooking(
              bookingId: p.bookingId,
              sessionId: session.id,
              userId: p.userId,
              fullName: p.fullName,
              avatarUrl: p.avatarUrl,
              phoneNumber: null,
              skillLevel: 'L${p.skillLevel}',
              status: BookingStatus.confirmed,
              queueOrder: 0,
              bookedAt: p.bookedAt,
              checkinAt: p.checkinAt,
              gender: p.gender == 'FEMALE' ? 2 : 1,
            ))
        .toList();

    final allConfirmedPlayers = [...detail.confirmedPlayers, ...walkIns];
    final confirmedCount = allConfirmedPlayers.length;
    final waitingCount = detail.waitingQueue.length;

    final activeContext = ref.watch(activeClubContextProvider);
    final isSameClub = activeContext?.clubId == session.groupId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final isTreasurer = isSameClub && activeContext?.role == ClubRole.treasurer;
    final isDeputy = isSameClub && activeContext?.role == ClubRole.deputy;

    final now = DateTime.now();
    final isCompleted = session.status == SessionStatus.completed || session.status == SessionStatus.notHeld;
    final isEnded = isCompleted ||
        session.status == SessionStatus.calculated ||
        session.endTime.isBefore(now);

    final canManageSession = !isCompleted && (isHost || (isSameClub && ref.hasClubPermission('OPERATIONS.SESSION.UPDATE')));
    final canDeleteSession = !isCompleted && !isEnded && (isHost || (isSameClub && ref.hasClubPermission('OPERATIONS.SESSION.DELETE')));
    final canRecruit = !isCompleted && !isEnded && (isHost || (isSameClub && (ref.hasClubPermission('OPERATIONS.RECRUIT.MANAGE') || ref.hasClubPermission('OPERATIONS.SESSION.UPDATE'))));
    final canOperateAttendance = !isCompleted && (isHost || isDeputy || isTreasurer || (isSameClub && ref.hasClubPermission('OPERATIONS.BOOKING.MANAGE')));
    final canOperateRotation = !isCompleted && (isHost || isDeputy || (isSameClub && ref.hasClubPermission('OPERATIONS.MATCH.MANAGE')));
    final canOperateSettlement = isHost || isTreasurer || (isSameClub && ref.hasClubPermission('FINANCE.FEE.MANAGE'));
    final canOperateSession = !isCompleted && (canOperateAttendance || canOperateRotation || canManageSession);
    final hasAnySessionManagePerm = canManageSession || canDeleteSession || canRecruit;

    final clubState = ref.watch(clubContextViewModelProvider);
    final myClubs = clubState.myClubs;
    if (widget.fromShortageNotice && !isSameClub && !clubState.isLoading &&
        !clubState.isSwitching && !_noticeClubSwitchScheduled &&
        myClubs.any((club) => club.clubId == session.groupId && club.role == ClubRole.host)) {
      _noticeClubSwitchScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final switched = await ref.read(clubContextViewModelProvider.notifier).switchClub(session.groupId);
        if (!switched && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.l10n.ledger_switch_failed),
          ));
        }
      });
    }
    final isMember = isSameClub || myClubs.any((c) => c.clubId == session.groupId);

    final canPassCourt = isHost && session.status == SessionStatus.open && !isEnded;
    final canViewSettlement = isEnded ||
        session.status == SessionStatus.playing ||
        session.status == SessionStatus.locked ||
        session.status == SessionStatus.calculated ||
        session.status == SessionStatus.completed;

    final isMyClubSession = isSameClub || myClubs.any((c) => c.clubId == session.groupId);
    final canDeleteCourtPass = !isCompleted && (canDeleteSession ||
        isHost ||
        myClubs.any((c) => c.clubId == session.groupId && (c.role == ClubRole.host || c.role == ClubRole.deputy)));

    if (session.status == SessionStatus.notHeld) {
      final showContact = isHost ||
          myClubs.any((club) => club.clubId == session.groupId && club.role == ClubRole.host);
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          title: Text(
            session.title,
            style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
          ),
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          elevation: 0.5,
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: AppSpacing.screen,
              children: [
                Container(
                  padding: AppSpacing.card,
                  decoration: BoxDecoration(
                    color: colors.cardBackground,
                    borderRadius: AppRadius.card,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: colors.error.withValues(alpha: 0.12),
                          borderRadius: AppRadius.tag,
                          border: Border.all(color: colors.error.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.event_busy_rounded, size: 15, color: colors.error),
                            AppSpacing.gapW4,
                            Text(
                              context.l10n.session_shortage_not_held,
                              style: AppTypography.labelMedium.bold.colored(colors.error),
                            ),
                          ],
                        ),
                      ),
                      AppSpacing.gapH12,
                      Text(
                        session.clubName,
                        style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                      ),
                      AppSpacing.gapH8,
                      Row(
                        children: [
                          Icon(Icons.schedule_rounded, size: 16, color: colors.textMuted),
                          AppSpacing.gapW8,
                          Expanded(
                            child: Text(
                              '${DateFormat('HH:mm, dd/MM/yyyy').format(session.startTime)} – ${DateFormat('HH:mm').format(session.endTime)}',
                              style: AppTypography.bodySmall.colored(colors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                      AppSpacing.gapH8,
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 16, color: colors.textMuted),
                          AppSpacing.gapW8,
                          Expanded(
                            child: Text(
                              session.courtLocation,
                              style: AppTypography.bodySmall.colored(colors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (showContact) ...[
                  AppSpacing.gapH12,
                  Container(
                    padding: AppSpacing.allMd,
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.08),
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.warning.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: colors.warning),
                        AppSpacing.gapW8,
                        Expanded(
                          child: Text(
                            context.l10n.session_shortage_contact,
                            style: AppTypography.bodySmall.colored(colors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (session.isCourtPass) {
      return _buildCourtPassDetailScaffold(
        context,
        detail,
        session,
        vm,
        colors,
        isMyCourtPass: isMyClubSession,
        canDeletePass: canDeleteCourtPass,
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              session.title,
              style: AppTypography.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              session.clubName,
              style: AppTypography.labelSmall.copyWith(color: colors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: vm.loadDetail,
            tooltip: context.l10n.com_refresh,
          ),
          if (canViewSettlement)
            IconButton(
              icon: const Icon(Icons.receipt_long_rounded),
              tooltip: 'Bảng quyết toán chi phí & QR',
              onPressed: () => _openSettlement(session),
            ),
          if (hasAnySessionManagePerm && session.status != SessionStatus.completed)
            IconButton(
              icon: const Icon(Icons.tune_rounded),
              tooltip: 'Tác vụ quản lý',
              onPressed: () => _showHostActionSheet(
                context,
                session,
                canManageSession: canManageSession,
                canRecruit: canRecruit,
                canDeleteSession: canDeleteSession,
                canPassCourt: canPassCourt,
              ),
            ),
        ],
      ),
      bottomNavigationBar: _buildBottomActionBar(context, session, state.isSubmitting),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final feeRuleAsync = ref.watch(clubFeeRuleProvider(session.groupId));
                    final feeRule = feeRuleAsync.asData?.value;
                    final isFeeDynamic = feeRule?.isDynamic ?? true;
                    return _buildSessionHeaderCard(
                      session,
                      detail.activeRecruitment,
                      canManageSession,
                      canRecruit,
                      canDeleteSession,
                      isHost,
                      canOperateSession: canOperateSession,
                      canOperateAttendance: canOperateAttendance,
                      canOperateRotation: canOperateRotation,
                      canOperateSettlement: canOperateSettlement,
                      isMember: isMember,
                      isFeeDynamic: isFeeDynamic,
                      feeRule: feeRule,
                    );
                  },
                ),
              ),
              if (session.earlyBookingEnabled)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.08),
                        borderRadius: AppRadius.card,
                        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.bookmark_added_outlined, color: colors.primary, size: 20),
                              AppSpacing.gapW8,
                              Expanded(
                                child: Text(
                                  context.l10n.early_booking_title,
                                  style: AppTypography.titleMedium.bold.colored(colors.primary),
                                ),
                              ),
                            ],
                          ),
                          AppSpacing.gapH4,
                          Text(
                            context.l10n.early_booking_description,
                            style: AppTypography.bodySmall.colored(colors.textSecondary),
                          ),
                          if (session.publicBookingOpenAt != null) ...[
                            AppSpacing.gapH12,
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.access_time_rounded, size: 14, color: colors.primary),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '${context.l10n.early_booking_opens} ${DateFormat('HH:mm dd/MM/yyyy').format(session.publicBookingOpenAt!)}',
                                      style: AppTypography.bodySmall.bold.colored(colors.primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SessionTabBarDelegate(
                  TabBar(
                    controller: _tabController,
                    labelColor: colors.primary,
                    unselectedLabelColor: colors.textMuted,
                    indicatorColor: colors.primary,
                    indicatorWeight: 3,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sports_tennis_rounded, size: 16),
                            AppSpacing.gapW4,
                            Flexible(
                              child: Text(
                                'Chính thức ($confirmedCount/${session.maxPlayers})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.hourglass_top_rounded, size: 16),
                            AppSpacing.gapW4,
                            Flexible(
                              child: Text(
                                'Hàng đợi ($waitingCount)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: colors.cardBackground,
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabController,
              children: [
                _buildPlayersList(allConfirmedPlayers, isWaiting: false),
                _buildPlayersList(detail.waitingQueue, isWaiting: true),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteSession(BuildContext context, SessionDetailViewModel vm) async {
    final detail = ref.read(sessionDetailViewModelProvider(widget.sessionId)).detail;
    final session = detail?.session;
    if (session?.status == SessionStatus.completed || session?.status == SessionStatus.notHeld) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Buổi chơi đã kết thúc, không thể hủy.')),
      );
      return;
    }
    final colors = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Text(
          'Hủy Buổi Chơi',
          style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
        ),
        content: Text(
          context.l10n.session_shortage_cancel_copy,
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.l10n.com_delete),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await vm.deleteSession();
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _confirmDeleteCourtPass(BuildContext context, SessionDetailViewModel vm) async {
    final colors = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: colors.error),
            AppSpacing.gapW8,
            Text(
              'Hủy Tin Pass Sân',
              style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
            ),
          ],
        ),
        content: Text(
          'Hành động này sẽ gỡ bài đăng pass sân khỏi Radar Giao Lưu và hủy lịch sân này.',
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hủy tin ngay'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await vm.deleteSession();
      ref.invalidate(exploreRecruitmentsViewModelProvider);
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  Widget _buildTransferStepItem(String step, String text) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: colors.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, color: colors.textSecondary, height: 1.3),
          ),
        ),
      ],
    );
  }

  void _showContactCourtPassModal(
    BuildContext context,
    String courtName,
    String phone,
    double price,
    String timeStr,
    String dateStr, {
    String? address,
  }) {
    final colors = context.colors;
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.cardBackground,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.bottomSheet),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.flash_on_rounded, color: colors.primary, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Nhận Chuyển Nhượng Giờ Sân',
                    style: AppTypography.titleMedium.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: AppRadius.card,
                  border: Border.all(color: colors.cardBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Sân đấu:', style: TextStyle(color: colors.textMuted, fontSize: 13)),
                        Flexible(
                          child: Text(
                            courtName,
                            style: TextStyle(fontWeight: FontWeight.bold, color: colors.textPrimary, fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (address != null && address.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Địa chỉ:', style: TextStyle(color: colors.textMuted, fontSize: 13)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              address.trim(),
                              style: TextStyle(fontWeight: FontWeight.w600, color: colors.textPrimary, fontSize: 12),
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Thời gian:', style: TextStyle(color: colors.textMuted, fontSize: 13)),
                        Text('$dateStr • $timeStr', style: TextStyle(fontWeight: FontWeight.bold, color: colors.textPrimary, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Giá pass lại:', style: TextStyle(color: colors.textMuted, fontSize: 13)),
                        Text('${NumberFormat('#,###').format(price)} đ', style: TextStyle(fontWeight: FontWeight.bold, color: colors.primary, fontSize: 14)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (phone.isNotEmpty) ...[
                Text(
                  'Số điện thoại người pass:',
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  phone,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: phone));
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Đã sao chép SĐT: $phone. Hãy liên hệ ngay để chốt sân!'),
                        backgroundColor: colors.primary,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Sao Chép SĐT & Liên Hệ Ngay', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                  ),
                ),
              ] else ...[
                ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                  ),
                  child: const Text('Đã hiểu'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCourtPassDetailScaffold(
    BuildContext context,
    SessionDetail detail,
    Session session,
    SessionDetailViewModel vm,
    AppThemeColors colors, {
    required bool isMyCourtPass,
    required bool canDeletePass,
  }) {
    final now = DateTime.now();
    final isEnded = session.endTime.isBefore(now);
    final weekdayStr = _getWeekdayName(session.startTime);
    final dateStr = '$weekdayStr, ${DateFormat('dd/MM/yyyy').format(session.startTime)}';
    final timeStr = '${DateFormat('HH:mm').format(session.startTime)} - ${DateFormat('HH:mm').format(session.endTime)}';
    final durationMinutes = session.endTime.difference(session.startTime).inMinutes;
    final durationStr = durationMinutes % 60 == 0
        ? '${durationMinutes ~/ 60} tiếng'
        : '${(durationMinutes / 60).toStringAsFixed(1)} tiếng';

    final courtName = session.cleanCourtLocation;
    final phone = session.contactPhone ?? '';

    String displayAddress = '';
    String displayNote = '';
    if (session.address != null && session.address!.trim().isNotEmpty) {
      final raw = session.address!.trim();
      if (raw.contains('[Ghi chú]:')) {
        final parts = raw.split('[Ghi chú]:');
        displayAddress = parts[0].trim();
        if (parts.length > 1) {
          displayNote = parts[1].trim();
        }
      } else {
        displayAddress = raw;
      }
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chi Tiết Pass Sân',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              courtName,
              style: TextStyle(fontSize: 11, color: colors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: vm.loadDetail,
            tooltip: context.l10n.com_refresh,
          ),
          if (canDeletePass)
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: colors.error),
              tooltip: 'Hủy bài đăng pass sân',
              onPressed: () => _confirmDeleteCourtPass(context, vm),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          border: Border(top: BorderSide(color: colors.cardBorder)),
          boxShadow: AppShadows.sm,
        ),
        child: SafeArea(
          child: isMyCourtPass
              ? Row(
                  children: [
                    if (canDeletePass)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _confirmDeleteCourtPass(context, vm),
                          icon: Icon(Icons.delete_outline_rounded, size: 18, color: colors.error),
                          label: Text(
                            'Hủy tin pass sân',
                            style: TextStyle(fontWeight: FontWeight.bold, color: colors.error),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: AppRadius.button,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Center(
                            child: Text(
                              'Tin pass sân do CLB của bạn đăng',
                              style: TextStyle(fontWeight: FontWeight.bold, color: colors.textSecondary),
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    if (phone.isNotEmpty) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: phone));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Đã sao chép số điện thoại liên hệ: $phone'),
                              backgroundColor: colors.primary,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Sao chép SĐT'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.textPrimary,
                          side: BorderSide(color: colors.cardBorder),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _showContactCourtPassModal(
                          context,
                          courtName,
                          phone,
                          session.courtRentalCost,
                          timeStr,
                          dateStr,
                          address: displayAddress,
                        ),
                        icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                        label: const Text('Nhận Pass Sân Ngay', style: TextStyle(fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: AppColors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Hero Card: Pass Sân info & status
                Container(
                  padding: const EdgeInsets.all(16),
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
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isMyCourtPass
                                  ? colors.primary.withValues(alpha: 0.12)
                                  : colors.warning.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isMyCourtPass
                                    ? colors.primary.withValues(alpha: 0.4)
                                    : colors.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isMyCourtPass ? Icons.person_pin_rounded : Icons.swap_horiz_rounded,
                                  size: 14,
                                  color: isMyCourtPass ? colors.primary : colors.warning,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isMyCourtPass ? 'SÂN BẠN PASS' : 'PASS SÂN CẦU LÔNG',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isMyCourtPass ? colors.primary : colors.warning,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: isEnded
                                  ? colors.surfaceSubtle
                                  : (isMyCourtPass
                                      ? colors.primary.withValues(alpha: 0.12)
                                      : colors.success.withValues(alpha: 0.12)),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isEnded
                                    ? colors.cardBorder
                                    : (isMyCourtPass
                                        ? colors.primary.withValues(alpha: 0.35)
                                        : colors.success.withValues(alpha: 0.35)),
                              ),
                            ),
                            child: Text(
                              isEnded
                                  ? 'Đã hết hạn'
                                  : (isMyCourtPass ? 'Đang phát sóng trên Radar' : 'Đang tìm người nhận'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isEnded
                                    ? colors.textMuted
                                    : (isMyCourtPass ? colors.primary : colors.success),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        courtName,
                        style: AppTypography.titleLarge.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.person_pin_circle_outlined, size: 14, color: colors.textMuted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Đăng bởi: ${session.clubName}',
                              style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (displayAddress.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.location_on_rounded, size: 14, color: colors.primary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                displayAddress,
                                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. Address Card (Venue & Detailed Address with Copy & Map Coordinates)
                Container(
                  padding: const EdgeInsets.all(14),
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
                              Icon(Icons.location_on_rounded, size: 18, color: colors.primary),
                              const SizedBox(width: 6),
                              Text(
                                'Địa Chỉ Sân Thi Đấu',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          if (displayAddress.isNotEmpty)
                            InkWell(
                              onTap: () {
                                final textToCopy = displayAddress.isNotEmpty ? '$courtName, $displayAddress' : courtName;
                                Clipboard.setData(ClipboardData(text: textToCopy));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Đã sao chép địa chỉ: $textToCopy'),
                                    backgroundColor: colors.primary,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.copy_rounded, size: 13, color: colors.primary),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Sao chép',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: colors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        courtName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                      if (displayAddress.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          displayAddress,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        Text(
                          'Chưa cập nhật địa chỉ đường cụ thể. Vui lòng liên hệ người pass để biết vị trí chính xác.',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (session.lat != null && session.lng != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.my_location_rounded, size: 13, color: colors.primary),
                              const SizedBox(width: 4),
                              Text(
                                'Tọa độ GPS: ${session.lat!.toStringAsFixed(5)}, ${session.lng!.toStringAsFixed(5)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Schedule Card (Date, Time, Duration)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: AppRadius.card,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.calendar_month_rounded, color: colors.primary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dateStr,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$timeStr ($durationStr)',
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Specs & Price Card (Number of courts & Pass price)
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.cardBackground,
                          borderRadius: AppRadius.card,
                          border: Border.all(color: colors.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.sports_tennis_rounded, size: 16, color: colors.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Quy mô sân',
                                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${session.courtCount} sân tiêu chuẩn',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.cardBackground,
                          borderRadius: AppRadius.card,
                          border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.payments_outlined, size: 16, color: colors.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Giá pass lại',
                                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${NumberFormat('#,###').format(session.courtRentalCost)} đ',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Contact Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.06),
                    borderRadius: AppRadius.card,
                    border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.phone_in_talk_rounded, color: colors.primary, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Thông Tin Liên Hệ Nhận Sân',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (phone.isNotEmpty) ...[
                        Row(
                          children: [
                            Text(
                              'Số điện thoại / Zalo:',
                              style: TextStyle(fontSize: 13, color: colors.textSecondary),
                            ),
                            const SizedBox(width: 8),
                            SelectableText(
                              phone,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: phone));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Đã sao chép SĐT: $phone'),
                                    backgroundColor: colors.primary,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 14),
                              label: const Text('Sao chép SĐT', style: TextStyle(fontSize: 12)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: AppColors.white,
                                elevation: 0,
                                shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text(
                          'Chủ sân chưa cung cấp SĐT công khai. Vui lòng liên hệ trực tiếp qua câu lạc bộ ${session.clubName}.',
                          style: TextStyle(fontSize: 13, color: colors.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 5. Notes / Description (if any)
                if (displayNote.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.notes_rounded, size: 16, color: colors.textSecondary),
                            const SizedBox(width: 6),
                            Text(
                              'Ghi chú từ người pass',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: colors.textPrimary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          displayNote,
                          style: TextStyle(fontSize: 13, color: colors.textSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 6. Safe Transfer Steps Guide
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.cardBackground,
                    borderRadius: AppRadius.card,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isMyCourtPass ? Icons.info_outline_rounded : Icons.verified_user_outlined,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isMyCourtPass ? 'Hướng dẫn cho người đăng pass sân' : 'Quy trình nhận pass sân an toàn',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: colors.textPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (isMyCourtPass) ...[
                        _buildTransferStepItem('1', 'Đảm bảo số điện thoại liên hệ luôn sẵn sàng khi có người nhận pass liên lạc.'),
                        const SizedBox(height: 6),
                        _buildTransferStepItem('2', 'Thỏa thuận chi phí pass và xác nhận cọc/tiền thuê sân trước khi chuyển nhượng.'),
                        const SizedBox(height: 6),
                        _buildTransferStepItem('3', 'Bấm nút "Hủy tin pass sân" ở dưới nếu đã tìm được người nhận hoặc muốn hủy bài đăng.'),
                      ] else ...[
                        _buildTransferStepItem('1', 'Liên hệ số điện thoại người đăng ở trên để chốt tình trạng sân.'),
                        const SizedBox(height: 6),
                        _buildTransferStepItem('2', 'Thỏa thuận chi phí pass và chuyển khoản cọc/tiền thuê sân.'),
                        const SizedBox(height: 6),
                        _buildTransferStepItem('3', 'Đến sân thi đấu đúng giờ và cung cấp tên/mã đặt sân tại lễ tân.'),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSettlement(Session session) async {
    await context.push('/session/${session.id}/settlement');
    if (mounted) {
      ref.invalidate(sessionSettlementProvider(session.id));
      ref.invalidate(mySessionFeeProvider(session.id));
      ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).loadDetail();
    }
  }

  Future<void> _confirmCompleteSession(BuildContext context, Session session) async {
    final colors = context.colors;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.check_circle_outline_rounded, color: colors.primary),
            AppSpacing.gapW8,
            Text(
              'Kết Thúc Buổi Chơi',
              style: AppTypography.titleMedium.copyWith(color: colors.textPrimary, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn kết thúc buổi chơi này? Buổi chơi sẽ được chuyển sang trạng thái hoàn thành và lưu lịch sử hoạt động.',
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.com_cancel, style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: AppColors.white,
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            ),
            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
            label: const Text('Xác nhận kết thúc'),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    final ok = await vm.updateStatus('COMPLETED', confirmRemainingNoShows: true);
    if (!mounted || !context.mounted) return;
    if (ok) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: const Text('Buổi chơi đã kết thúc thành công và được lưu lịch sử.'),
          backgroundColor: colors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await navigateToClubScheduleAfterSessionCompleted(context, ref, session.groupId);
    } else {
      final err = ref.read(sessionDetailViewModelProvider(widget.sessionId)).errorMessage;
      final isApprovalRequired = err?.contains('Settlement.ApprovalRequired') == true ||
          err?.contains('quyết toán') == true ||
          err?.contains('chốt') == true;
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(
            isApprovalRequired
                ? 'Buổi chơi có người tham gia cần được chốt quyết toán chi phí trước khi kết thúc.'
                : (err ?? 'Không thể kết thúc buổi chơi. Vui lòng kiểm tra lại trận đấu hoặc quyết toán chi phí.'),
          ),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
          action: isApprovalRequired
              ? SnackBarAction(
                  label: 'Quyết toán',
                  textColor: AppColors.white,
                  onPressed: () => _openSettlement(session),
                )
              : null,
        ),
      );
    }
  }

  Future<void> _saveShortageReminder(Session session) async {
    final colors = context.colors;
    final l10n = context.l10n;
    final now = DateTime.now();
    final finalCheck = session.startTime.subtract(const Duration(minutes: 30));
    final choices = [15, 30, 60];
    final choice = await showDialog<int>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: AppSpacing.allLg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.warning.withValues(alpha: 0.14),
                        borderRadius: AppRadius.borderMd,
                      ),
                      child: Icon(
                        Icons.notifications_active_outlined,
                        color: colors.warning,
                        size: 22,
                      ),
                    ),
                    AppSpacing.gapW12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.session_shortage_wait,
                            style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                          ),
                          Text(
                            l10n.session_shortage_wait_subtitle,
                            style: AppTypography.bodySmall.colored(colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 20, color: colors.textMuted),
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                ),
                AppSpacing.gapH12,
                Divider(height: 1, color: colors.cardBorder),
                AppSpacing.gapH16,
                for (final minutes in choices)
                  Builder(
                    builder: (context) {
                      final scheduledAt = now.add(Duration(minutes: minutes));
                      final enabled = scheduledAt.isBefore(finalCheck);
                      final formattedTime = DateFormat('HH:mm').format(scheduledAt.toLocal());
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: enabled ? () => Navigator.pop(dialogContext, minutes) : null,
                          borderRadius: AppRadius.card,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: enabled
                                  ? colors.surfaceSubtle
                                  : colors.surfaceSubtle.withValues(alpha: 0.45),
                              borderRadius: AppRadius.card,
                              border: Border.all(
                                color: enabled
                                    ? colors.cardBorder
                                    : colors.cardBorder.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: enabled
                                        ? colors.primary.withValues(alpha: 0.12)
                                        : colors.borderSubtle,
                                    borderRadius: AppRadius.borderSm,
                                  ),
                                  child: Icon(
                                    Icons.timer_outlined,
                                    size: 18,
                                    color: enabled ? colors.primary : colors.textMuted,
                                  ),
                                ),
                                AppSpacing.gapW12,
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.session_shortage_reminder(minutes),
                                        style: AppTypography.bodyMedium.semiBold.colored(
                                          enabled ? colors.textPrimary : colors.textMuted,
                                        ),
                                      ),
                                      AppSpacing.gapH4,
                                      Text(
                                        enabled
                                            ? l10n.session_shortage_scheduled(formattedTime)
                                            : l10n.session_shortage_final_only,
                                        style: AppTypography.labelSmall.colored(colors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (enabled)
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: colors.textMuted,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                InkWell(
                  onTap: () => Navigator.pop(dialogContext, 0),
                  borderRadius: AppRadius.card,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.08),
                      borderRadius: AppRadius.card,
                      border: Border.all(color: colors.warning.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colors.warning.withValues(alpha: 0.15),
                            borderRadius: AppRadius.borderSm,
                          ),
                          child: Icon(
                            Icons.notifications_paused_outlined,
                            size: 18,
                            color: colors.warning,
                          ),
                        ),
                        AppSpacing.gapW12,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.session_shortage_final_only,
                                style: AppTypography.bodyMedium.semiBold.colored(colors.textPrimary),
                              ),
                              AppSpacing.gapH4,
                              Text(
                                DateFormat('HH:mm, dd/MM').format(finalCheck.toLocal()),
                                style: AppTypography.labelSmall.colored(colors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.warning,
                        ),
                      ],
                    ),
                  ),
                ),
                AppSpacing.gapH12,
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(
                      l10n.com_cancel,
                      style: AppTypography.labelLarge.colored(colors.textMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).setShortageReminder(choice == 0 ? null : choice);
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ref.read(provider).errorMessage ?? context.l10n.com_retry),
    ));
  }

  Future<void> _editShortageSettings(Session session) async {
    final colors = context.colors;
    final l10n = context.l10n;
    final form = GlobalKey<FormState>();
    final minAllowed = session.playersPerTeam * 2;
    var minimum = session.minimumPlayers ?? minAllowed.clamp(2, session.maxPlayers);
    var minutes = session.shortageCheckMinutes ?? 120;
    final modeLabel = session.playersPerTeam == 1
        ? l10n.session_match_singles
        : l10n.session_match_doubles;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: AppSpacing.allLg,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.borderMd,
                        ),
                        child: Icon(
                          Icons.notifications_active_outlined,
                          color: colors.primary,
                          size: 22,
                        ),
                      ),
                      AppSpacing.gapW12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.session_shortage_settings,
                              style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                            ),
                            Text(
                              l10n.session_shortage_dialog_subtitle,
                              style: AppTypography.bodySmall.colored(colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, size: 20, color: colors.textMuted),
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                    ],
                  ),
                  AppSpacing.gapH12,
                  Divider(height: 1, color: colors.cardBorder),
                  AppSpacing.gapH16,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: AppRadius.borderSm,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.sports_tennis_rounded, size: 16, color: colors.primary),
                        AppSpacing.gapW8,
                        Expanded(
                          child: Text(
                            '$modeLabel • ${session.maxPlayers} slot (${session.courtCount} sân)',
                            style: AppTypography.labelMedium.semiBold.colored(colors.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapH12,
                  SessionShortageSettings(
                    capacity: session.maxPlayers,
                    minimumPlayers: minimum,
                    minimumAllowed: minAllowed,
                    checkMinutes: minutes,
                    asCard: false,
                    onMinimumChanged: (value) => minimum = value,
                    onCheckChanged: (value) => minutes = value,
                  ),
                  AppSpacing.gapH20,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: Text(
                          l10n.com_cancel,
                          style: AppTypography.labelLarge.colored(colors.textMuted),
                        ),
                      ),
                      AppSpacing.gapW8,
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: AppColors.white,
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(l10n.com_confirm),
                        onPressed: () {
                          if (form.currentState!.validate()) {
                            Navigator.pop(dialogContext, true);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).updateSession(
      title: session.title,
      startTime: session.startTime,
      endTime: session.endTime,
      courtLocation: session.courtLocation,
      courtCount: session.courtCount,
      maxPlayers: session.maxPlayers,
      deadlineBooking: session.deadlineBooking,
      minimumPlayers: minimum,
      shortageCheckMinutes: minutes,
    );
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ref.read(provider).errorMessage ?? context.l10n.com_retry),
    ));
  }

  Future<void> _editEarlyBookingSettings(Session session) async {
    final form = GlobalKey<FormState>();
    var enabled = session.earlyBookingEnabled;
    var minutes = (session.earlyBookingMinutes ?? 60).clamp(1, 525600);
    final initialMinutes = minutes;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(ctx.l10n.early_booking_edit),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(
          key: form,
          child: SessionEarlyBookingSettings(
            enabled: enabled,
            initialMinutes: initialMinutes,
            deadline: session.deadlineBooking,
            startedAt: session.earlyBookingStartedAt,
            onEnabled: (value) => update(() => enabled = value),
            onMinutes: (value) { if (value != null) minutes = value; },
          ),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.com_cancel)),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, true);
          }, child: Text(ctx.l10n.com_confirm)),
        ],
      )),
    );
    if (saved != true || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).updateSession(
      title: session.title, startTime: session.startTime, endTime: session.endTime,
      courtLocation: session.courtLocation, courtCount: session.courtCount,
      maxPlayers: session.maxPlayers, deadlineBooking: session.deadlineBooking,
      minimumPlayers: session.minimumPlayers, shortageCheckMinutes: session.shortageCheckMinutes,
      earlyBookingEnabled: enabled, earlyBookingMinutes: enabled ? minutes : null,
    );
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ref.read(provider).errorMessage ?? context.l10n.com_retry),
    ));
  }

  Future<void> _editAdvanceSettings(Session session) async {
    final form = GlobalKey<FormState>();
    var enabled = session.advanceEnabled;
    var amount = session.advanceAmount;
    final dynamicFee = ref.read(clubFeeRuleProvider(session.groupId)).asData?.value.isDynamic ?? true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(ctx.l10n.advance_title),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(
          key: form,
          child: SessionAdvanceSettings(
            enabled: enabled,
            dynamicFee: dynamicFee,
            initialAmount: amount,
            onEnabled: (value) => update(() => enabled = value),
            onAmount: (value) => amount = value,
          ),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.com_cancel)),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, true);
          }, child: Text(ctx.l10n.com_confirm)),
        ],
      )),
    );
    if (saved != true || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).updateSession(
      title: session.title, startTime: session.startTime, endTime: session.endTime,
      courtLocation: session.courtLocation, courtCount: session.courtCount,
      maxPlayers: session.maxPlayers, deadlineBooking: session.deadlineBooking,
      advanceEnabled: enabled, advanceAmount: amount,
    );
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ref.read(provider).errorMessage ?? context.l10n.com_retry),
    ));
  }

  Future<void> _editSessionSchedule(Session session) async {
    final colors = context.colors;
    final l10n = context.l10n;
    var startTime = session.startTime;
    var endTime = session.endTime;
    var deadlineBooking = session.deadlineBooking;
    String? validationError;

    Future<DateTime?> pickDateTime(BuildContext ctx, DateTime initial) async {
      final date = await showDatePicker(
        context: ctx,
        initialDate: initial,
        firstDate: DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );
      if (date == null || !ctx.mounted) return null;
      final time = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay.fromDateTime(initial),
      );
      if (time == null) return null;
      return DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Dialog(
          backgroundColor: colors.cardBackground,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: AppSpacing.allLg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.session_edit_schedule,
                    style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                  ),
                  AppSpacing.gapH4,
                  Text(
                    l10n.session_edit_schedule_description,
                    style: AppTypography.bodySmall.colored(colors.textMuted),
                  ),
                  AppSpacing.gapH16,
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.play_circle_outline_rounded, color: colors.primary),
                    title: Text(l10n.session_edit_start),
                    subtitle: Text(DateFormat('HH:mm, dd/MM/yyyy').format(startTime.toLocal())),
                    onTap: () async {
                      final picked = await pickDateTime(dialogCtx, startTime.toLocal());
                      if (picked != null) {
                        setDialogState(() {
                          startTime = picked;
                          validationError = null;
                        });
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.stop_circle_outlined, color: colors.primary),
                    title: Text(l10n.session_edit_end),
                    subtitle: Text(DateFormat('HH:mm, dd/MM/yyyy').format(endTime.toLocal())),
                    onTap: () async {
                      final picked = await pickDateTime(dialogCtx, endTime.toLocal());
                      if (picked != null) {
                        setDialogState(() {
                          endTime = picked;
                          validationError = null;
                        });
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.timer_outlined, color: colors.warning),
                    title: Text(l10n.session_edit_deadline),
                    subtitle: Text(DateFormat('HH:mm, dd/MM/yyyy').format(deadlineBooking.toLocal())),
                    onTap: () async {
                      final picked = await pickDateTime(dialogCtx, deadlineBooking.toLocal());
                      if (picked != null) {
                        setDialogState(() {
                          deadlineBooking = picked;
                          validationError = null;
                        });
                      }
                    },
                  ),
                  if (session.status == SessionStatus.locked) ...[
                    AppSpacing.gapH8,
                    Text(
                      l10n.session_edit_schedule_locked,
                      style: AppTypography.bodySmall.colored(colors.warning),
                    ),
                  ],
                  AppSpacing.gapH8,
                  Text(
                    l10n.session_edit_notify_players,
                    style: AppTypography.bodySmall.colored(colors.textMuted),
                  ),
                  if (validationError != null) ...[
                    AppSpacing.gapH8,
                    Text(
                      validationError!,
                      style: AppTypography.bodySmall.colored(colors.error),
                    ),
                  ],
                  AppSpacing.gapH16,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text(l10n.com_cancel),
                      ),
                      AppSpacing.gapW8,
                      FilledButton(
                        onPressed: () {
                          final now = DateTime.now();
                          if (!deadlineBooking.isAfter(now) ||
                              !deadlineBooking.isBefore(startTime) ||
                              !startTime.isAfter(now) ||
                              !startTime.isBefore(endTime)) {
                            setDialogState(() => validationError = l10n.session_edit_invalid_schedule);
                            return;
                          }
                          Navigator.pop(dialogCtx, true);
                        },
                        child: Text(l10n.com_confirm),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).updateSession(
      title: session.title,
      startTime: startTime,
      endTime: endTime,
      courtLocation: session.courtLocation,
      courtCount: session.courtCount,
      maxPlayers: session.maxPlayers,
      deadlineBooking: deadlineBooking,
      minimumPlayers: session.minimumPlayers,
      shortageCheckMinutes: session.shortageCheckMinutes,
      advanceEnabled: session.advanceEnabled,
      advanceAmount: session.advanceAmount,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        ok
            ? l10n.session_edit_schedule_saved
            : (ref.read(provider).errorMessage ?? l10n.com_retry),
      ),
    ));
  }

  Future<void> _expandSessionCapacity(Session session) async {
    final colors = context.colors;
    final l10n = context.l10n;
    final perCourt = session.targetPlayerPerCourt > 0
        ? session.targetPlayerPerCourt
        : (session.courtCount > 0 ? (session.maxPlayers / session.courtCount).round() : 6);
    var courtCount = session.courtCount > 0 ? session.courtCount : 1;
    final minAllowedPlayers = session.confirmedCount > session.maxPlayers
        ? session.confirmedCount
        : session.maxPlayers;
    var maxPlayers = minAllowedPlayers > 0 ? minAllowedPlayers : perCourt;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final hasChanged =
              courtCount > session.courtCount || maxPlayers > session.maxPlayers;
          final showPromoteHint = session.waitingCount > 0 &&
              maxPlayers > session.maxPlayers &&
              session.status == SessionStatus.open;

          return Dialog(
            backgroundColor: colors.cardBackground,
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: AppSpacing.allLg,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.12),
                            borderRadius: AppRadius.borderMd,
                          ),
                          child: Icon(
                            Icons.open_in_full_rounded,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                        AppSpacing.gapW12,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.session_expand_capacity,
                                style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                              ),
                              AppSpacing.gapH4,
                              Text(
                                l10n.session_expand_current_info(
                                  session.courtCount,
                                  session.maxPlayers,
                                  session.confirmedCount,
                                  session.waitingCount,
                                ),
                                style: AppTypography.bodySmall.colored(colors.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapH16,
                    _buildExpandStepperRow(
                      colors: colors,
                      label: l10n.session_expand_court_count,
                      value: courtCount,
                      minValue: session.courtCount > 0 ? session.courtCount : 1,
                      maxValue: 20,
                      onChanged: (nextCourts) => setDialogState(() {
                        final delta = nextCourts - courtCount;
                        courtCount = nextCourts;
                        final nextMax = maxPlayers + delta * perCourt;
                        maxPlayers = nextMax < minAllowedPlayers ? minAllowedPlayers : nextMax;
                      }),
                    ),
                    AppSpacing.gapH12,
                    _buildExpandStepperRow(
                      colors: colors,
                      label: l10n.session_expand_max_players,
                      value: maxPlayers,
                      minValue: minAllowedPlayers,
                      maxValue: 200,
                      onChanged: (nextMax) => setDialogState(() => maxPlayers = nextMax),
                    ),
                    if (showPromoteHint) ...[
                      AppSpacing.gapH12,
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.08),
                          borderRadius: AppRadius.borderMd,
                          border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, size: 16, color: colors.primary),
                            AppSpacing.gapW8,
                            Expanded(
                              child: Text(
                                l10n.session_expand_auto_promote_hint,
                                style: AppTypography.bodySmall.colored(colors.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    AppSpacing.gapH16,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx, false),
                          child: Text(l10n.com_cancel),
                        ),
                        AppSpacing.gapW8,
                        FilledButton(
                          onPressed: hasChanged ? () => Navigator.pop(dialogCtx, true) : null,
                          child: Text(l10n.com_confirm),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (saved != true || !mounted) return;
    final provider = sessionDetailViewModelProvider(widget.sessionId);
    final ok = await ref.read(provider.notifier).updateSession(
      title: session.title,
      startTime: session.startTime,
      endTime: session.endTime,
      courtLocation: session.courtLocation,
      courtCount: courtCount,
      maxPlayers: maxPlayers,
      deadlineBooking: session.deadlineBooking,
      minimumPlayers: session.minimumPlayers,
      shortageCheckMinutes: session.shortageCheckMinutes,
      advanceEnabled: session.advanceEnabled,
      advanceAmount: session.advanceAmount,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        ok
            ? l10n.session_expand_saved
            : (ref.read(provider).errorMessage ?? l10n.com_retry),
      ),
    ));
  }

  Widget _buildExpandStepperRow({
    required AppThemeColors colors,
    required String label,
    required int value,
    required int minValue,
    required int maxValue,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: AppRadius.borderMd,
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
            ),
          ),
          IconButton(
            onPressed: value > minValue ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            color: colors.primary,
            visualDensity: VisualDensity.compact,
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
            ),
          ),
          IconButton(
            onPressed: value < maxValue ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
            color: colors.primary,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  void _showHostActionSheet(
    BuildContext context,
    Session session, {
    GuestRecruitment? activeRecruitment,
    required bool canManageSession,
    required bool canRecruit,
    required bool canDeleteSession,
    required bool canPassCourt,
  }) {
    final colors = context.colors;
    final vm = ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier);
    final now = DateTime.now();
    final isEnded = session.status == SessionStatus.completed ||
        session.status == SessionStatus.calculated ||
        session.endTime.isBefore(now);
    final activeContext = ref.watch(activeClubContextProvider);
    final isSameClub = activeContext?.clubId == session.groupId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final canEditSchedule =
        isHost || (isSameClub && ref.hasClubPermission('OPERATIONS.SESSION.UPDATE'));

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.cardBackground,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.bottomSheet),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              AppSpacing.gapH12,
              Row(
                children: [
                  Icon(Icons.admin_panel_settings_rounded, color: colors.primary, size: 22),
                  AppSpacing.gapW8,
                  Expanded(child: Text(
                    'Tác Vụ Điều Hành Buổi Chơi',
                    style: AppTypography.titleMedium.copyWith(color: colors.textPrimary),
                  )),
                ],
              ),
              AppSpacing.gapH16,
              if (canManageSession && session.earlyBookingEnabled && session.publicBookingOpenAt != null &&
                  now.isBefore(session.publicBookingOpenAt!) && session.status == SessionStatus.open)
                _buildActionTile(
                  icon: Icons.schedule_rounded,
                  color: colors.primary,
                  label: context.l10n.early_booking_edit,
                  subtitle: context.l10n.early_booking_title,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _editEarlyBookingSettings(session);
                  },
                ),
              if (canManageSession && now.isBefore(session.startTime))
                _buildActionTile(
                  icon: Icons.account_balance_wallet_outlined,
                  color: colors.primary,
                  label: context.l10n.advance_title,
                  subtitle: context.l10n.advance_enable,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _editAdvanceSettings(session);
                  },
                ),
              if (canEditSchedule && !isEnded && session.status != SessionStatus.playing)
                _buildActionTile(
                  icon: Icons.edit_calendar_rounded,
                  color: colors.primary,
                  label: context.l10n.session_edit_schedule,
                  subtitle: context.l10n.session_edit_schedule_description,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _editSessionSchedule(session);
                  },
                ),
              if (canEditSchedule && !isEnded && session.status != SessionStatus.playing)
                _buildActionTile(
                  icon: Icons.open_in_full_rounded,
                  color: colors.primary,
                  label: context.l10n.session_expand_capacity,
                  subtitle: context.l10n.session_expand_capacity_subtitle,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _expandSessionCapacity(session);
                  },
                ),
              if (canManageSession && !isEnded && session.status != SessionStatus.playing)
                _buildActionTile(
                  icon: Icons.notifications_active_outlined,
                  color: colors.primary,
                  label: context.l10n.session_shortage_settings,
                  subtitle: context.l10n.session_shortage_dialog_subtitle,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _editShortageSettings(session);
                  },
                ),
              if (canManageSession && session.minimumPlayers != null &&
                  session.confirmedCount < session.minimumPlayers! && !session.shortageReminderSent &&
                  (session.status == SessionStatus.open || session.status == SessionStatus.locked) &&
                  now.isBefore(session.startTime.subtract(const Duration(minutes: 30))))
                _buildActionTile(
                  icon: Icons.schedule_rounded,
                  color: colors.warning,
                  label: context.l10n.session_shortage_wait,
                  subtitle: context.l10n.session_shortage_wait_subtitle,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _saveShortageReminder(session);
                  },
                ),
              if (canRecruit && session.status == SessionStatus.open && !isEnded) ...[
                _buildActionTile(
                  icon: Icons.radar_rounded,
                  color: colors.primary,
                  label: activeRecruitment != null
                      ? (activeRecruitment.slotsRemaining > 0
                          ? 'Đang mở tuyển giao lưu'
                          : 'Đã đủ tay vợt giao lưu')
                      : 'Mở Tuyển Giao Lưu (Radar)',
                  subtitle: activeRecruitment != null
                      ? (activeRecruitment.slotsRemaining > 0
                          ? 'Bài tuyển đang hoạt động. Bấm để điều chỉnh'
                          : 'Đã đủ số người cần tuyển. Bấm để xem hoặc đóng tin')
                      : 'Tìm kiếm tay vợt giao lưu lân cận bù slot thiếu',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _showRecruitmentModal(context, session, activeRecruitment: activeRecruitment);
                  },
                ),
              ],
              if (canPassCourt) ...[
                _buildActionTile(
                  icon: Icons.swap_horiz_rounded,
                  color: colors.accent,
                  label: 'Chuyển Nhượng / Pass Sân (Radar)',
                  subtitle: session.courtCount > 1
                      ? 'Pass 1 phần hoặc toàn bộ giờ sân cho nhóm khác trên Radar'
                      : 'Sang nhượng toàn bộ giờ sân cho nhóm khác và hủy lịch ca chơi của CLB',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _showPassCourtModal(context, session, isHost: true);
                  },
                ),
              ],
              if (canManageSession) ...[
                if (session.status == SessionStatus.open)
                  _buildActionTile(
                    icon: Icons.lock_outline_rounded,
                    color: colors.warning,
                    label: 'Chốt Danh Sách Thi Đấu',
                    subtitle: 'Khóa đăng ký để chuẩn bị ra sân thi đấu',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _lockSession();
                    },
                  )
                else if (session.status == SessionStatus.locked)
                  _buildActionTile(
                    icon: Icons.lock_open_rounded,
                    color: colors.primary,
                    label: 'Mở lại đăng ký',
                    subtitle: 'Cho phép thành viên tiếp tục đăng ký',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      vm.updateStatus('OPEN');
                    },
                  ),
                if (session.status != SessionStatus.playing && session.status != SessionStatus.completed)
                  _buildActionTile(
                    icon: Icons.play_circle_outline_rounded,
                    color: colors.success,
                    label: 'Bắt Đầu Buổi Thi Đấu',
                    subtitle: 'Chuyển sang trạng thái đang đánh trên sân',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _confirmStartSessionEarly(context);
                    },
                  ),
                if (session.status != SessionStatus.completed)
                  _buildActionTile(
                    icon: Icons.check_circle_outline_rounded,
                    color: colors.textMuted,
                    label: 'Kết thúc buổi chơi',
                    subtitle: 'Hoàn tất và lưu lịch sử buổi chơi',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _confirmCompleteSession(context, session);
                    },
                  ),
                if (isEnded ||
                    session.status == SessionStatus.playing ||
                    session.status == SessionStatus.locked ||
                    session.status == SessionStatus.calculated ||
                    session.status == SessionStatus.completed)
                  _buildActionTile(
                    icon: Icons.receipt_long_rounded,
                    color: colors.primary,
                    label: 'Tổng Kết & Phân Bổ Chi Phí',
                    subtitle: 'Tính tiền thực tế sân, cầu bóc mới, ưu đãi Nữ',
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _openSettlement(session);
                    },
                  ),
              ],
              if (ref.watch(activeClubContextProvider)?.clubId == session.groupId &&
                  ref.hasClubPermission(reputationAuditPermission))
                _buildActionTile(
                  icon: Icons.fact_check_outlined,
                  color: colors.primary,
                  label: context.l10n.reputation_audit,
                  subtitle: context.l10n.reputation_title,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    context.push('/club/${session.groupId}/session/${session.id}/reputation-audit');
                  },
                ),
              if (canDeleteSession) ...[
                const Divider(),
                _buildActionTile(
                  icon: Icons.delete_outline_rounded,
                  color: colors.error,
                  label: 'Hủy buổi chơi này',
                  subtitle: 'Hủy vĩnh viễn và thông báo cho người tham gia',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _confirmDeleteSession(context, vm);
                  },
                ),
              ],
            ],
          )),
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.card,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: AppRadius.card,
            border: Border.all(color: colors.cardBorder),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: AppRadius.borderSm,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              AppSpacing.gapW12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.labelSmall.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.textMuted, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyMatchSection(
    Session session,
    AppThemeColors colors,
    bool canOperateSession,
  ) {
    if (session.status != SessionStatus.playing &&
        session.status != SessionStatus.locked) {
      return const SizedBox.shrink();
    }

    final userProfile = ref.watch(currentUserProfileProvider);
    final currentUserId = userProfile?.id ?? ref.watch(authTokenProvider)?.userId;
    final asyncRotation = ref.watch(sessionRotationNotifierProvider(session.id));

    return asyncRotation.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Container(
          padding: AppSpacing.allBase,
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: AppRadius.card,
            border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
            boxShadow: AppShadows.sm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: colors.primary),
              ),
              AppSpacing.gapW12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bảng Sân Đấu & Xoay Tua',
                      style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                    ),
                    Text(
                      'Đang đồng bộ lượt đấu...',
                      style: AppTypography.labelSmall.colored(colors.textMuted),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapW8,
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: AppColors.white,
                  shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                ),
                onPressed: () => context.push('/session/${session.id}/rotation'),
                child: const Text('Xem Sân'),
              ),
            ],
          ),
        ),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Container(
          padding: AppSpacing.allBase,
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: AppRadius.card,
            border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
            boxShadow: AppShadows.sm,
          ),
          child: Row(
            children: [
              Icon(Icons.sports_tennis_rounded, color: colors.primary, size: 24),
              AppSpacing.gapW12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bảng Sân Đấu & Xoay Tua',
                      style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                    ),
                    Text(
                      'Xem trực tiếp các trận đấu đang diễn ra trên sân',
                      style: AppTypography.labelSmall.colored(colors.textMuted),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapW8,
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: AppColors.white,
                  shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                ),
                onPressed: () => context.push('/session/${session.id}/rotation'),
                child: const Text('Xem Sân'),
              ),
            ],
          ),
        ),
      ),
      data: (snapshot) {
        final myIdClean = currentUserId != null && currentUserId.isNotEmpty
            ? currentUserId.replaceAll('-', '').toLowerCase()
            : null;
        final myNameClean = userProfile?.userName.trim().toLowerCase();

        bool isPlayerMe(RotationPlayer p) {
          if (myIdClean != null && p.userId.isNotEmpty) {
            if (p.userId.replaceAll('-', '').toLowerCase() == myIdClean) return true;
          }
          if (myNameClean != null && myNameClean.isNotEmpty && p.fullName.isNotEmpty) {
            if (p.fullName.trim().toLowerCase() == myNameClean) return true;
          }
          return false;
        }

        CourtMatch? myCourt;
        List<RotationPlayer> teammates = [];
        List<RotationPlayer> opponents = [];

        for (final c in snapshot.courts) {
          final inA = c.teamA.where(isPlayerMe).toList();
          if (inA.isNotEmpty) {
            myCourt = c;
            teammates = c.teamA.where((p) => !isPlayerMe(p)).toList();
            opponents = c.teamB;
            break;
          }
          final inB = c.teamB.where(isPlayerMe).toList();
          if (inB.isNotEmpty) {
            myCourt = c;
            teammates = c.teamB.where((p) => !isPlayerMe(p)).toList();
            opponents = c.teamA;
            break;
          }
        }

        RotationPlayer? myQueuePlayer;
        int myQueueIndex = -1;
        if (myCourt == null) {
          for (var i = 0; i < snapshot.queuePlayers.length; i++) {
            if (isPlayerMe(snapshot.queuePlayers[i])) {
              myQueuePlayer = snapshot.queuePlayers[i];
              myQueueIndex = i + 1;
              break;
            }
          }
        }

        // Case 1: Player is on court
        if (myCourt != null) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Container(
              padding: AppSpacing.allBase,
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.success.withValues(alpha: 0.6), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: colors.success.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.sports_tennis_rounded, color: colors.success, size: 20),
                          AppSpacing.gapW8,
                          Text(
                            'LƯỢT ĐẤU CỦA BẠN',
                            style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.success.withValues(alpha: 0.15),
                          borderRadius: AppRadius.tag,
                        ),
                        child: Text(
                          myCourt.isPlaying ? 'ĐANG THI ĐẤU' : 'SẮP VÀO SÂN',
                          style: AppTypography.labelSmall.bold.colored(colors.success),
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapH12,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: AppRadius.borderSm,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: colors.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'SÂN SỐ ${myCourt.courtNumber}',
                                style: AppTypography.labelSmall.bold.colored(AppColors.white),
                              ),
                            ),
                            AppSpacing.gapW12,
                            Expanded(
                              child: Text(
                                myCourt.isPlaying
                                    ? 'Trận đấu đang diễn ra trên sân'
                                    : 'Đội hình đề xuất đã sẵn sàng',
                                style: AppTypography.bodySmall.colored(colors.textMuted),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapH8,
                        const Divider(height: 1),
                        AppSpacing.gapH8,
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Đồng đội của bạn',
                                    style: AppTypography.labelSmall.colored(colors.textMuted),
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    teammates.isNotEmpty
                                        ? teammates.map((p) => p.fullName).join(', ')
                                        : 'Đánh đơn (1vs1)',
                                    style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.cardBorder.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'VS',
                                style: AppTypography.labelSmall.bold.colored(colors.textSecondary),
                              ),
                            ),
                            AppSpacing.gapW8,
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Đối thủ',
                                    style: AppTypography.labelSmall.colored(colors.textMuted),
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    opponents.isNotEmpty
                                        ? opponents.map((p) => p.fullName).join(', ')
                                        : 'Chờ đối thủ',
                                    style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapH12,
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.success,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                      ),
                      icon: const Icon(Icons.sports_tennis_rounded, size: 18),
                      label: const Text('Xem Bảng Sân Đấu Chi Tiết'),
                      onPressed: () => context.push('/session/${session.id}/rotation'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Case 2: Player is in queue
        if (myQueuePlayer != null) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Container(
              padding: AppSpacing.allBase,
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.primary.withValues(alpha: 0.4), width: 1.5),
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
                          Icon(Icons.airline_seat_recline_normal_rounded, color: colors.primary, size: 20),
                          AppSpacing.gapW8,
                          Text(
                            'HÀNG GHẾ DỰ BỊ',
                            style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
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
                          'Thứ tự lượt #$myQueueIndex',
                          style: AppTypography.labelSmall.bold.colored(colors.primary),
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapH8,
                  Text(
                    myQueuePlayer.isResting
                        ? 'Bạn đang trong thời gian nghỉ ngơi hồi sức (5 phút). Hãy sẵn sàng cho lượt tiếp theo!'
                        : (myQueuePlayer.isPaused
                            ? 'Bạn đang ở trạng thái tạm nghỉ đấu.'
                            : 'Bạn đang sẵn sàng vào sân! Hệ thống sẽ tự động xếp bạn vào sân ngay khi có lượt trống.'),
                    style: AppTypography.bodySmall.colored(colors.textMuted),
                  ),
                  AppSpacing.gapH12,
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        side: BorderSide(color: colors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                      ),
                      icon: const Icon(Icons.sports_tennis_rounded, size: 18),
                      label: const Text('Xem Bảng Sân Đấu'),
                      onPressed: () => context.push('/session/${session.id}/rotation'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Case 3: Player/Host/Participant overview card (always visible when active)
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Container(
            padding: AppSpacing.allBase,
            decoration: BoxDecoration(
              color: colors.cardBackground,
              borderRadius: AppRadius.card,
              border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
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
                        Icon(Icons.sports_tennis_rounded, color: colors.primary, size: 20),
                        AppSpacing.gapW8,
                        Text(
                          'Lịch Thi Đấu & Xoay Tua Sân',
                          style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.success.withValues(alpha: 0.12),
                        borderRadius: AppRadius.tag,
                      ),
                      child: Text('Trực Tiếp', style: AppTypography.labelSmall.bold.colored(colors.success)),
                    ),
                  ],
                ),
                AppSpacing.gapH8,
                Text(
                  'Xem trực tiếp diễn biến các trận đấu, đội hình trên sân và thứ tự hàng ghế dự bị.',
                  style: AppTypography.bodySmall.colored(colors.textMuted),
                ),
                AppSpacing.gapH12,
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                    ),
                    icon: const Icon(Icons.sports_tennis_rounded, size: 18),
                    label: const Text('Xem Bảng Sân Đấu'),
                    onPressed: () => context.push('/session/${session.id}/rotation'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSessionHeaderCard(
    Session session,
    GuestRecruitment? activeRecruitment,
    bool canManageSession,
    bool canRecruit,
    bool canDeleteSession,
    bool isHost, {
    required bool canOperateSession,
    required bool canOperateAttendance,
    required bool canOperateRotation,
    required bool canOperateSettlement,
    required bool isMember,
    bool isFeeDynamic = true,
    ClubFeeRule? feeRule,
  }) {
    final colors = context.colors;
    final now = DateTime.now();
    final isEnded = session.status == SessionStatus.completed ||
        session.status == SessionStatus.calculated ||
        session.endTime.isBefore(now);
    final isPlaying = !isEnded && (session.status == SessionStatus.playing ||
        (session.startTime.isBefore(now) && session.endTime.isAfter(now)));
    final isExpired = session.endTime.isBefore(now) || (session.status != SessionStatus.open && session.status != SessionStatus.locked);
    final canPassCourt = isHost && session.status == SessionStatus.open && !isEnded;
    final canViewSettlement = isEnded ||
        session.status == SessionStatus.playing ||
        session.status == SessionStatus.locked ||
        session.status == SessionStatus.calculated ||
        session.status == SessionStatus.completed;
    final showCheckInAction = canOperateAttendance &&
        session.status != SessionStatus.completed &&
        (session.status == SessionStatus.playing ||
            session.status == SessionStatus.locked ||
            (now.isAfter(session.startTime) && now.isBefore(session.endTime)));
    final showRotationAction = canOperateRotation &&
        (session.status == SessionStatus.playing || session.status == SessionStatus.locked);
    final showSettlementAction = canOperateSettlement &&
        (isEnded ||
            session.status == SessionStatus.playing ||
            session.status == SessionStatus.locked ||
            session.status == SessionStatus.calculated ||
            session.status == SessionStatus.completed);

    final dateFormat = DateFormat('HH:mm, dd/MM/yyyy');
    final timeStr = '${DateFormat('HH:mm').format(session.startTime)} - ${dateFormat.format(session.endTime)}';
    final weekdayStr = _getWeekdayName(session.startTime);
    final dateStr = '$weekdayStr, ${DateFormat('dd/MM/yyyy').format(session.startTime)}';
    final progress = session.maxPlayers > 0 ? (session.confirmedCount / session.maxPlayers).clamp(0.0, 1.0) : 0.0;
    final isFull = session.isFull;

    final feePerPlayer = session.maxPlayers > 0
        ? (session.courtRentalCost / session.maxPlayers).round()
        : 0;

    return Container(
      width: double.infinity,
      color: colors.cardBackground,
      padding: AppSpacing.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Club Tag + Status Badge (Responsive Wrap to prevent overflow)
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.1),
                    borderRadius: AppRadius.tag,
                    border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_outlined, size: 14, color: colors.primary),
                      AppSpacing.gapW4,
                      Flexible(
                        child: Text(
                          session.clubName,
                          style: AppTypography.labelSmall.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (activeRecruitment != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.1),
                          borderRadius: AppRadius.tag,
                          border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.radar_rounded, size: 12, color: colors.primary),
                            AppSpacing.gapW4,
                            Text(
                              'Tuyển khách giao lưu',
                              style: AppTypography.labelSmall.bold.colored(colors.primary),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: AppRadius.tag,
                          border: Border.all(color: colors.cardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shield_outlined, size: 12, color: colors.textMuted),
                            AppSpacing.gapW4,
                            Text(
                              'Nội bộ CLB',
                              style: AppTypography.labelSmall.bold.colored(colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    _buildStatusBadge(session.status, isEnded, isPlaying),
                  ],
                ),
              ],
            ),
          ),
          AppSpacing.gapH12,

          // Date & Time Banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: AppRadius.borderMd,
              border: Border.all(color: colors.cardBorder),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: AppRadius.borderSm,
                  ),
                  child: Icon(Icons.calendar_month_rounded, color: colors.primary, size: 20),
                ),
                AppSpacing.gapW12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dateStr,
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                      AppSpacing.gapH4,
                      Text(
                        timeStr,
                        style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapH8,

          // Court location with Copy action
          InkWell(
            onTap: () {
              final copyTarget = (session.address != null &&
                      session.address!.isNotEmpty &&
                      session.address != session.courtLocation)
                  ? ' - '
                  : session.courtLocation;
              Clipboard.setData(ClipboardData(text: copyTarget));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Đã sao chép địa chỉ sân đấu vào bộ nhớ tạm'),
                  backgroundColor: colors.primary,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            borderRadius: AppRadius.borderSm,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.location_on_rounded, size: 16, color: colors.primary),
                  ),
                  AppSpacing.gapW8,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.courtLocation,
                          style: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (session.address != null &&
                            session.address!.isNotEmpty &&
                            session.address != session.courtLocation) ...[
                          AppSpacing.gapH4,
                          Text(
                            session.address!,
                            style: AppTypography.labelSmall.copyWith(
                              color: colors.textMuted,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.copy_rounded, size: 14, color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          AppSpacing.gapH8,

          // Quy mô sân, Tiền sân gốc & Chi phí phát sinh
          Builder(
            builder: (context) {
              final defaultSettings = ref.watch(clubScheduleDefaultsProvider(session.groupId));
              final effectiveCourtCount = session.courtCount > 1
                  ? session.courtCount
                  : (defaultSettings.courtCount > 0 ? defaultSettings.courtCount : session.courtCount);
              final effectiveTarget = session.targetPlayerPerCourt > 0 ? session.targetPlayerPerCourt : 6;

              final settlementAsync = isFeeDynamic ? ref.watch(sessionSettlementProvider(session.id)) : null;
              final settlement = settlementAsync?.asData?.value;
              final effectiveCourtCost = session.courtRentalCost > 0
                  ? session.courtRentalCost
                  : (settlement != null && settlement.courtFee > 0
                      ? settlement.courtFee.toDouble()
                      : (defaultSettings.courtRentalCost > 0 ? defaultSettings.courtRentalCost : 0.0));
              final shuttleCost = (settlement != null && settlement.shuttlecockUsed > 0)
                  ? settlement.shuttlecockUsed * settlement.shuttlecockPrice
                  : 0;
              final extraFee = settlement?.extraFee ?? 0;
              final hasExtraCosts = shuttleCost > 0 || extraFee > 0;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: AppRadius.borderSm,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Quy mô sân đấu', style: AppTypography.labelSmall.copyWith(color: colors.textMuted)),
                              AppSpacing.gapH4,
                              Text(
                                '$effectiveCourtCount sân ($effectiveTarget ng/sân)',
                                style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isFeeDynamic) ...[
                        AppSpacing.gapW8,
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: colors.surfaceSubtle,
                              borderRadius: AppRadius.borderSm,
                              border: Border.all(color: colors.cardBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Tiền thuê sân', style: AppTypography.labelSmall.copyWith(color: colors.textMuted)),
                                AppSpacing.gapH4,
                                Text(
                                  effectiveCourtCost > 0 ? '${NumberFormat('#,###').format(effectiveCourtCost)} đ' : '0 đ (Chờ chốt)',
                                  style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.primary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (isFeeDynamic && hasExtraCosts) ...[
                    AppSpacing.gapH8,
                    Row(
                      children: [
                        if (shuttleCost > 0)
                          Expanded(
                            child: Container(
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
                                    children: [
                                      const Icon(Icons.sports_tennis_rounded, size: 12, color: AppColors.info),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          'Tiền cầu (${settlement!.shuttlecockUsed} quả)',
                                          style: AppTypography.labelSmall.copyWith(color: colors.textMuted),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(shuttleCost)} đ',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (shuttleCost > 0 && extraFee > 0) AppSpacing.gapW8,
                        if (extraFee > 0)
                          Expanded(
                            child: Container(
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
                                    children: [
                                      Icon(Icons.local_drink_rounded, size: 12, color: colors.warning),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          'Phụ phí phát sinh',
                                          style: AppTypography.labelSmall.copyWith(color: colors.textMuted),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(extraFee)} đ',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          AppSpacing.gapH12,

          // Lượt đấu của bạn & Bảng sân đấu (Hiển thị khi buổi chơi đang diễn ra)
          _buildMyMatchSection(session, colors, canOperateSession),

          if (canOperateSession && (showCheckInAction || showRotationAction || showSettlementAction)) ...[
            Container(
              padding: AppSpacing.allBase,
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                boxShadow: AppShadows.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Row(
                        children: [
                          Icon(Icons.sports_tennis_rounded, color: colors.primary, size: 20),
                          AppSpacing.gapW8,
                          Expanded(child: Text(
                            'Trung Tâm Điều Phối Trận Đấu',
                            style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                          )),
                        ],
                      )),
                      AppSpacing.gapW8,
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.tag,
                        ),
                        child: Text('Bàn Điều Phối', style: AppTypography.labelSmall.bold.colored(colors.primary)),
                      ),
                    ],
                  ),
                  AppSpacing.gapH12,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (showCheckInAction)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: AppColors.white,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                          icon: const Icon(Icons.how_to_reg_rounded, size: 16),
                          label: const Text('Check-in Ra Sân'),
                          onPressed: () => context.push('/session/${session.id}/attendance'),
                        ),
                      if (showRotationAction)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.success,
                            foregroundColor: AppColors.white,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                          icon: const Icon(Icons.sports_tennis_rounded, size: 16),
                          label: const Text('Xoay Tua Sân Đấu'),
                          onPressed: () => context.push('/session/${session.id}/rotation'),
                        ),
                      if (showSettlementAction)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: AppColors.white,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                          icon: const Icon(Icons.receipt_long_rounded, size: 16),
                          label: const Text('Tổng Kết Chi Phí'),
                          onPressed: () => _openSettlement(session),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            AppSpacing.gapH12,
          ],

          if (session.status == SessionStatus.completed &&
              ref.watch(reputationInvitationsProvider((page: 1, sessionId: session.id)))
                  .asData?.value.items.isNotEmpty == true)
            Card(
              child: ListTile(
                leading: const Icon(Icons.rate_review_outlined),
                title: Text(context.l10n.reputation_review),
                onTap: () => context.push(AppConfig.reviewsRoute(sessionId: session.id)),
              ),
            ),
          // Cơ chế phân bổ chi phí
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: AppRadius.borderMd,
              border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 16, color: colors.primary),
                    AppSpacing.gapW8,
                    Expanded(child: Text(
                      !isMember ? 'Chi phí tham gia giao lưu' : 'Phân bổ chi phí',
                      style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                    )),
                    AppSpacing.gapW8,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: AppRadius.tag,
                      ),
                      child: Text(
                        !isMember
                            ? 'Khách giao lưu'
                            : (isFeeDynamic ? 'Chia thực tế' : 'Định mức cố định'),
                        style: AppTypography.labelSmall.bold.colored(colors.primary),
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapH8,
                Text(
                  !isMember
                      ? (isFeeDynamic
                          ? 'Chi phí dự kiến cho khách vãng lai giao lưu buổi này (chia sẻ sân cầu và ưu đãi Nữ).'
                          : 'Biểu phí giao lưu cố định dành cho khách vãng lai tham gia buổi sinh hoạt.')
                      : (isFeeDynamic
                          ? 'Chi phí thực tế được chia theo đầu người. Quỹ tháng bù phần được miễn của hội viên đủ điều kiện. Người chơi nữ được giảm trên phần phải đóng.'
                          : 'Áp dụng biểu giá cố định: Hội viên tháng (trọn gói), Hội viên ngày và Khách vãng lai tính theo mức cố định của CLB.'),
                  style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                ),
                AppSpacing.gapH8,
                if (!isMember)
                  // Khách vãng lai: chỉ xem duy nhất biểu giá áp dụng cho khách giao lưu (Nam & Nữ)
                  Builder(
                    builder: (context) {
                      final guestMaleFee = activeRecruitment != null
                          ? activeRecruitment.maleCost.toInt()
                          : (isFeeDynamic ? (feePerPlayer > 0 ? (feePerPlayer * 1.25).round() : 50000) : (feeRule?.guestFee.toInt() ?? 60000));
                      final femaleDiscount = isFeeDynamic
                          ? (feeRule?.femaleDiscountDaily.toInt() ?? 10000)
                          : (feeRule?.femaleDiscountGuest.toInt() ?? 10000);
                      final guestFemaleFee = activeRecruitment != null
                          ? activeRecruitment.femaleCost.toInt()
                          : (guestMaleFee - femaleDiscount).clamp(0, guestMaleFee);

                      return Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.male_rounded, size: 14, color: AppColors.info),
                                      AppSpacing.gapW4,
                                      Text(
                                        'Khách Nam',
                                        style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(guestMaleFee)} đ/buổi',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: AppColors.info),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          AppSpacing.gapW8,
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.female_rounded, size: 14, color: AppColors.pink),
                                      AppSpacing.gapW4,
                                      Text(
                                        'Khách Nữ (Ưu đãi)',
                                        style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: AppColors.pink),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(guestFemaleFee)} đ/buổi',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: AppColors.pink),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                else if (isFeeDynamic)
                  Builder(
                    builder: (context) {
                      final detail = ref.watch(sessionDetailViewModelProvider(widget.sessionId)).detail;
                      final baseConfirmed = detail?.confirmedPlayers ?? [];
                      final attendance = ref.watch(sessionAttendanceProvider(session.id)).asData?.value;
                      final existingIds = baseConfirmed.map((p) => p.userId).toSet();
                      final walkIns = (attendance?.players ?? [])
                          .where((p) => (p.isWalkIn || p.userId.startsWith('walkin')) && !existingIds.contains(p.userId))
                          .map((p) => SessionBooking(
                                bookingId: p.bookingId,
                                sessionId: session.id,
                                userId: p.userId,
                                fullName: p.fullName,
                                avatarUrl: p.avatarUrl,
                                phoneNumber: null,
                                skillLevel: 'L${p.skillLevel}',
                                status: BookingStatus.confirmed,
                                queueOrder: 0,
                                bookedAt: p.bookedAt,
                                checkinAt: p.checkinAt,
                                gender: p.gender == 'FEMALE' ? 2 : 1,
                              ))
                          .toList();
                      final confirmedPlayers = [...baseConfirmed, ...walkIns];
                      final confirmedCount = confirmedPlayers.isNotEmpty
                          ? confirmedPlayers.length
                          : (session.confirmedCount > 0 ? session.confirmedCount : (session.maxPlayers > 0 ? session.maxPlayers : 1));
                      final disc = feeRule?.femaleDiscountDaily.toInt() ?? 10000;

                      final defaultSettings = ref.watch(clubScheduleDefaultsProvider(session.groupId));
                      final club = ref.watch(clubDetailViewModelProvider(session.groupId)).club;
                      final settlementAsync = ref.watch(sessionSettlementProvider(session.id));
                      final settlement = settlementAsync.asData?.value;
                      final effectiveCourt = session.courtRentalCost > 0
                          ? session.courtRentalCost
                          : (settlement != null && settlement.courtFee > 0
                              ? settlement.courtFee.toDouble()
                              : (club != null && club.courtRentalCost > 0
                                  ? club.courtRentalCost
                                  : (defaultSettings.courtRentalCost > 0 ? defaultSettings.courtRentalCost : 0.0)));
                      final totalCost = (settlement != null && settlement.totalCost > 0)
                          ? settlement.totalCost
                          : effectiveCourt.round();

                      final myFeeItem = ref.watch(mySessionFeeProvider(session.id)).asData?.value;
                      final isUserExempt = myFeeItem != null && (myFeeItem.paymentStatus.toUpperCase() == 'EXEMPT' || myFeeItem.amount == 0);
                      
                      int? settledDailyFee;
                      int? settledFemaleFee;
                      bool isAllExempt = false;
                      if (settlement != null && settlement.isSettled) {
                        if (settlement.memberFees.isNotEmpty &&
                            settlement.memberFees.every((m) => m.isExempt || m.finalFee == 0)) {
                          isAllExempt = true;
                        } else {
                          for (final m in settlement.memberFees) {
                            if (!m.isExempt && m.finalFee > 0) {
                              if (m.gender == 'FEMALE' && settledFemaleFee == null) {
                                settledFemaleFee = m.finalFee;
                              } else if (m.gender != 'FEMALE' && settledDailyFee == null) {
                                settledDailyFee = m.finalFee;
                              }
                            }
                          }
                        }
                      }

                      final calculatedFeePerPlayer = (confirmedCount > 0 && totalCost > 0)
                          ? (totalCost / confirmedCount).round()
                          : (feePerPlayer > 0 ? feePerPlayer : 0);

                      final String feeTitle;
                      final String displayFeeText;
                      final String femaleFeeText;

                      if (settlement != null && settlement.isSettled) {
                        if (isAllExempt || (settlement.totalReceivable == 0 && settlement.memberFees.isNotEmpty)) {
                          feeTitle = 'Quỹ CLB / Hội viên';
                          displayFeeText = 'Được miễn phí';
                          femaleFeeText = 'Được miễn phí';
                        } else {
                          feeTitle = 'Chia thực tế (Chốt)';
                          final effectiveFee = settledDailyFee ?? calculatedFeePerPlayer;
                          displayFeeText = '${NumberFormat('#,###').format(effectiveFee)} đ/người';
                          femaleFeeText = settledFemaleFee != null
                              ? '${NumberFormat('#,###').format(settledFemaleFee)} đ/người'
                              : '-${NumberFormat('#,###').format(disc)} đ';
                        }
                      } else {
                        feeTitle = 'Chia đều tay vợt';
                        if (isUserExempt) {
                          displayFeeText = 'Miễn phí (Hội viên tháng)';
                        } else {
                          displayFeeText = totalCost > 0
                              ? '~${NumberFormat('#,###').format(calculatedFeePerPlayer)} đ/người'
                              : '0 đ (Chờ chốt)';
                        }
                        femaleFeeText = totalCost > 0
                            ? '-${NumberFormat('#,###').format(disc)} đ/người'
                            : '-0 đ/người';
                      }

                      return Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.groups_rounded, size: 12, color: colors.primary),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          feeTitle,
                                          style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    displayFeeText,
                                    style: AppTypography.labelSmall.copyWith(
                                      color: (displayFeeText.contains('Miễn phí') || displayFeeText.contains('miễn phí')) ? colors.success : colors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          AppSpacing.gapW8,
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.female_rounded, size: 12, color: AppColors.pink),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          'Ưu đãi Nữ',
                                          style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: AppColors.pink),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    femaleFeeText,
                                    style: AppTypography.labelSmall.copyWith(
                                      color: (femaleFeeText.contains('Miễn phí') || femaleFeeText.contains('miễn phí')) ? colors.success : AppColors.pink,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: colors.cardBackground,
                            borderRadius: AppRadius.borderSm,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.verified_user_outlined, size: 12, color: colors.success),
                                  AppSpacing.gapW4,
                                  Expanded(
                                    child: Text(
                                      'HV Tháng',
                                      style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapH4,
                              Text(
                                '0 đ (Trọn gói)',
                                style: AppTypography.labelSmall.copyWith(color: colors.success, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      AppSpacing.gapW8,
                      Builder(
                        builder: (context) {
                          final dailyFee = feeRule?.dailyMemberFee.toInt() ?? 40000;
                          final dailyDisc = feeRule?.femaleDiscountDaily.toInt() ?? 10000;
                          final dailyFemale = (dailyFee - dailyDisc).clamp(0, dailyFee);

                          return Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.sports_tennis_rounded, size: 12, color: colors.primary),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          'HV Ngày',
                                          style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(dailyFee)} đ',
                                    style: AppTypography.labelSmall.copyWith(color: colors.primary, fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (dailyDisc > 0) ...[
                                    const SizedBox(height: 1),
                                    Text(
                                      'Nữ: ${NumberFormat('#,###').format(dailyFemale)} đ',
                                      style: AppTypography.labelSmall.copyWith(color: AppColors.pink, fontWeight: FontWeight.bold, fontSize: 10),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      AppSpacing.gapW8,
                      Builder(
                        builder: (context) {
                          final guestFee = activeRecruitment != null
                              ? activeRecruitment.maleCost.toInt()
                              : (feeRule?.guestFee.toInt() ?? 60000);
                          final guestFemaleFee = activeRecruitment != null
                              ? activeRecruitment.femaleCost.toInt()
                              : ((feeRule?.guestFee ?? 60000) - (feeRule?.femaleDiscountGuest ?? 10000)).clamp(0, 999999).toInt();

                          return Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors.cardBackground,
                                borderRadius: AppRadius.borderSm,
                                border: Border.all(color: colors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.people_outline_rounded, size: 12, color: colors.warning),
                                      AppSpacing.gapW4,
                                      Expanded(
                                        child: Text(
                                          'Khách Giao Lưu',
                                          style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    '${NumberFormat('#,###').format(guestFee)} đ',
                                    style: AppTypography.labelSmall.copyWith(color: colors.warning, fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'Nữ: ${NumberFormat('#,###').format(guestFemaleFee)} đ',
                                    style: AppTypography.labelSmall.copyWith(color: AppColors.pink, fontWeight: FontWeight.bold, fontSize: 10),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                if (canViewSettlement) ...[
                  AppSpacing.gapH12,
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: AppColors.white,
                        shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: const Text(
                        'Xem Bảng Quyết Toán & Quét Mã QR',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () => _openSettlement(session),
                    ),
                  ),
                ],
              ],
            ),
          ),
          AppSpacing.gapH12,

          // Booking Deadline Warning
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: session.isExpired ? colors.error.withValues(alpha: 0.08) : colors.surfaceSubtle,
              borderRadius: AppRadius.borderSm,
              border: Border.all(
                color: session.isExpired ? colors.error.withValues(alpha: 0.25) : colors.cardBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  session.isExpired ? Icons.timer_off_outlined : Icons.timer_outlined,
                  size: 15,
                  color: session.isExpired ? colors.error : colors.textMuted,
                ),
                AppSpacing.gapW8,
                Expanded(
                  child: Text(
                    session.isExpired
                        ? 'Đã hết hạn giữ chỗ: ${DateFormat('HH:mm, dd/MM').format(session.deadlineBooking)}'
                        : 'Hạn chốt giữ chỗ: ${DateFormat('HH:mm, dd/MM').format(session.deadlineBooking)}',
                    style: AppTypography.labelSmall.copyWith(
                      color: session.isExpired ? colors.error : colors.textMuted,
                      fontWeight: session.isExpired ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapH12,

          // Sĩ số Progress Bar
          Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: AppRadius.borderXs,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: colors.borderSubtle,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isEnded
                            ? colors.textMuted.withValues(alpha: 0.3)
                            : (isFull ? colors.warning : colors.primary),
                      ),
                    ),
                  ),
                ),
                AppSpacing.gapW12,
                Text(
                  '${session.confirmedCount}/${session.maxPlayers} slot',
                  style: AppTypography.labelMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isEnded ? colors.textMuted : (isFull ? colors.warning : colors.primary),
                  ),
                ),
                if (!isEnded && session.waitingCount > 0) ...[
                  AppSpacing.gapW8,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.15),
                      borderRadius: AppRadius.borderXs,
                    ),
                    child: Text(
                      '${session.waitingCount} chờ',
                      style: AppTypography.labelSmall.semiBold.colored(colors.warning),
                    ),
                  ),
                ],
              ],
          ),

          // Host Quick Action Strip (Bảng thao tác nhanh cho Host/Quản trị viên)
          if ((canManageSession || canRecruit) && !isEnded && session.status != SessionStatus.completed) ...[
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.05),
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: AppRadius.borderXs,
                        ),
                        child: Icon(Icons.admin_panel_settings_rounded, size: 15, color: colors.primary),
                      ),
                      AppSpacing.gapW8,
                      Expanded(
                        child: Text(
                          'Thao tác quản trị',
                          style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
                        ),
                      ),
                      InkWell(
                        onTap: () => _showHostActionSheet(
                          context,
                          session,
                          activeRecruitment: activeRecruitment,
                          canManageSession: canManageSession,
                          canRecruit: canRecruit,
                          canDeleteSession: canDeleteSession,
                          canPassCourt: canPassCourt,
                        ),
                        borderRadius: AppRadius.tag,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.1),
                            borderRadius: AppRadius.tag,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Tất cả tác vụ',
                                style: AppTypography.labelSmall.bold.colored(colors.primary),
                              ),
                              AppSpacing.gapW4,
                              Icon(Icons.chevron_right_rounded, size: 14, color: colors.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapH12,
                  LayoutBuilder(builder: (context, constraints) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (canRecruit && session.status == SessionStatus.open && !isEnded)
                        _buildQuickActionPill(
                          icon: Icons.radar_rounded,
                          label: activeRecruitment != null
                              ? (activeRecruitment.slotsRemaining > 0 ? 'Đang tuyển khách' : 'Đã đủ khách')
                              : 'Tuyển khách',
                          color: colors.primary,
                          onTap: () => _showRecruitmentModal(context, session, activeRecruitment: activeRecruitment),
                        ),
                      if (canManageSession) ...[
                        if (session.status == SessionStatus.open) ...[
                          _buildQuickActionPill(
                            icon: Icons.play_circle_outline_rounded,
                            label: 'Bắt đầu luôn',
                            color: colors.success,
                            onTap: () => _confirmStartSessionEarly(context),
                          ),
                          _buildQuickActionPill(
                            icon: Icons.lock_outline_rounded,
                            label: 'Chốt danh sách',
                            color: colors.warning,
                            onTap: _lockSession,
                          ),
                        ],
                        if (session.status == SessionStatus.locked) ...[
                          _buildQuickActionPill(
                            icon: Icons.lock_open_rounded,
                            label: 'Mở lại',
                            color: colors.primary,
                            onTap: () => ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).updateStatus('OPEN'),
                          ),
                          _buildQuickActionPill(
                            icon: Icons.play_circle_outline_rounded,
                            label: 'Vào thi đấu',
                            color: colors.success,
                            onTap: () => _confirmStartSessionEarly(context),
                          ),
                        ],
                        if (session.status == SessionStatus.playing || session.status == SessionStatus.calculated)
                          _buildQuickActionPill(
                            icon: Icons.check_circle_outline_rounded,
                            label: 'Kết thúc buổi',
                            color: colors.textPrimary,
                            onTap: () => _confirmCompleteSession(context, session),
                          ),
                        if (isEnded ||
                            session.status == SessionStatus.playing ||
                            session.status == SessionStatus.locked ||
                            session.status == SessionStatus.calculated ||
                            session.status == SessionStatus.completed)
                          _buildQuickActionPill(
                            icon: Icons.calculate_rounded,
                            label: 'Quyết toán',
                            color: colors.primary,
                            onTap: () => _openSettlement(session),
                          ),
                      ],
                    ].map((button) => SizedBox(width: (constraints.maxWidth - 16) / 3, child: button)).toList(),
                  )),
                ],
              ),
            ),
          ],

          if (session.advanceEnabled && session.isBookedByCurrentUser)
            SessionAdvanceCard(sessionId: session.id),
          if (isHost &&
              session.minimumPlayers != null &&
              session.confirmedCount < session.minimumPlayers! &&
              now.isBefore(session.startTime) &&
              (session.status == SessionStatus.open || session.status == SessionStatus.locked)) ...[
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.warning.withValues(alpha: 0.08),
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.warning.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.warning.withValues(alpha: 0.16),
                          borderRadius: AppRadius.borderSm,
                        ),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: colors.warning,
                        ),
                      ),
                      AppSpacing.gapW8,
                      Expanded(
                        child: Text(
                          context.l10n.session_shortage_warning_title,
                          style: AppTypography.titleSmall.bold.colored(colors.warning),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.warning.withValues(alpha: 0.15),
                          borderRadius: AppRadius.tag,
                        ),
                        child: Text(
                          '${session.confirmedCount}/${session.minimumPlayers!}',
                          style: AppTypography.labelSmall.bold.colored(colors.warning),
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapH8,
                  if (session.confirmedCount == 0) ...[
                    Text(
                      context.l10n.session_shortage_empty,
                      style: AppTypography.labelMedium.semiBold.colored(colors.error),
                    ),
                    AppSpacing.gapH4,
                  ],
                  Text(
                    context.l10n.session_shortage_count(
                      session.confirmedCount,
                      session.minimumPlayers!,
                      session.minimumPlayers! - session.confirmedCount,
                    ),
                    style: AppTypography.bodySmall.semiBold.colored(colors.textPrimary),
                  ),
                  AppSpacing.gapH4,
                  Text(
                    context.l10n.session_shortage_notice_subtitle,
                    style: AppTypography.labelSmall.colored(colors.textSecondary),
                  ),
                  if (session.shortageReminderAt case final reminder?) ...[
                    AppSpacing.gapH8,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.08),
                        borderRadius: AppRadius.borderSm,
                        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schedule_rounded, size: 14, color: colors.primary),
                          AppSpacing.gapW8,
                          Flexible(
                            child: Text(
                              context.l10n.session_shortage_scheduled(
                                DateFormat('HH:mm').format(reminder.toLocal()),
                              ),
                              style: AppTypography.labelSmall.semiBold.colored(colors.primary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  AppSpacing.gapH12,
                  Text(
                    context.l10n.session_shortage_solutions_header,
                    style: AppTypography.labelSmall.bold.colored(colors.textSecondary),
                  ),
                  AppSpacing.gapH8,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (activeRecruitment != null || (canRecruit && session.status == SessionStatus.open))
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: AppColors.white,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            visualDensity: VisualDensity.compact,
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.radar_rounded, size: 15),
                          label: Text(
                            activeRecruitment == null
                                ? context.l10n.session_shortage_recruit
                                : context.l10n.session_shortage_view_recruit,
                          ),
                          onPressed: () => _showRecruitmentModal(context, session, activeRecruitment: activeRecruitment),
                        ),
                      if (session.status == SessionStatus.open)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.accent,
                            side: BorderSide(color: colors.accent.withValues(alpha: 0.5)),
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                          label: Text(context.l10n.session_shortage_pass),
                          onPressed: () => _showPassCourtModal(context, session, isHost: isHost),
                        ),
                      if (!session.shortageReminderSent &&
                          now.isBefore(session.startTime.subtract(const Duration(minutes: 30))))
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.warning,
                            side: BorderSide(color: colors.warning.withValues(alpha: 0.5)),
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.schedule_rounded, size: 15),
                          label: Text(context.l10n.session_shortage_wait),
                          onPressed: () => _saveShortageReminder(session),
                        ),
                      if (canDeleteSession)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: colors.error,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.cancel_outlined, size: 15),
                          label: Text(context.l10n.session_shortage_cancel_session),
                          onPressed: () => _confirmDeleteSession(
                            context,
                            ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          if (session.minimumPlayers == null && session.status == SessionStatus.open && session.confirmedCount < 4 && !isEnded && !isPlaying && !isExpired && canRecruit && activeRecruitment == null) ...[
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.warning.withValues(alpha: 0.1),
                borderRadius: AppRadius.card,
                border: Border.all(color: colors.warning.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: colors.warning),
                      AppSpacing.gapW8,
                      Expanded(child: Text(
                        'Ca Đấu Thiếu Người (${session.confirmedCount}/${session.maxPlayers} slot)',
                        style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.bold, color: colors.warning),
                      )),
                    ],
                  ),
                  AppSpacing.gapH4,
                  Text(
                    isHost
                        ? 'Chưa đủ 4 tay vợt ra sân. Hãy Mở Tuyển Vãng Lai để ghép cặp, hoặc Pass Sân lại cho nhóm khác để tránh lãng phí tiền sân cố định.'
                        : 'Chưa đủ 4 tay vợt ra sân. Hãy liên hệ Host hoặc mở tuyển vãng lai để ghép thêm người chơi.',
                    style: AppTypography.bodySmall.copyWith(color: colors.textSecondary, fontSize: 11.5),
                  ),
                  AppSpacing.gapH8,
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showRecruitmentModal(context, session, activeRecruitment: activeRecruitment),
                          icon: const Icon(Icons.group_add_rounded, size: 14),
                          label: const Text('Tuyển vãng lai', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.primary,
                            side: BorderSide(color: colors.primary.withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      if (canPassCourt) ...[
                        AppSpacing.gapW8,
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _showPassCourtModal(context, session, isHost: isHost),
                            icon: const Icon(Icons.swap_horiz_rounded, size: 14),
                            label: const Text('Pass sân lại', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.accent,
                              foregroundColor: AppColors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              visualDensity: VisualDensity.compact,
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (activeRecruitment != null) ...[
            AppSpacing.gapH12,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.roleViolet.withValues(alpha: 0.08),
                borderRadius: AppRadius.card,
                border: Border.all(color: AppColors.roleViolet.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.roleViolet.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.radar_rounded, size: 20, color: AppColors.roleViolet),
                  ),
                  AppSpacing.gapW8,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              activeRecruitment.slotsRemaining > 0
                                  ? 'ĐANG TUYỂN VÃNG LAI'
                                  : 'ĐÃ ĐỦ SLOT VÃNG LAI',
                              style: AppTypography.labelSmall.bold.colored(AppColors.roleViolet),
                            ),
                            AppSpacing.gapW8,
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: activeRecruitment.slotsRemaining > 0
                                    ? AppColors.roleViolet
                                    : colors.textMuted,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                activeRecruitment.slotsRemaining > 0
                                    ? 'Còn ${activeRecruitment.slotsRemaining} chỗ'
                                    : 'Đã nhận đủ',
                                style: AppTypography.labelSmall.bold.colored(AppColors.white),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapH4,
                        if (isFeeDynamic) ...[
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.pie_chart_rounded, size: 14, color: colors.primary),
                                  AppSpacing.gapW4,
                                  Text(
                                    feePerPlayer > 0
                                        ? 'Chia đều thực tế (~${NumberFormat('#,###').format(feePerPlayer)} đ/người)'
                                        : 'Chia đều thực tế (Chờ chốt)',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                  ),
                                ],
                              ),
                              Builder(
                                builder: (context) {
                                  final femDisc = feeRule?.femaleDiscountDaily.toInt() ?? 10000;
                                  if (femDisc <= 0) return const SizedBox.shrink();
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.female_rounded, size: 14, color: AppColors.pink),
                                      AppSpacing.gapW4,
                                      Text(
                                        'Nữ: -${NumberFormat('#,###').format(femDisc)} đ',
                                        style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: AppColors.pink),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              Text(
                                '• Yêu cầu: ${activeRecruitment.minSkillLevel.displayName}',
                                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                              ),
                            ],
                          ),
                        ] else ...[
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.male_rounded, size: 14, color: colors.primary),
                                  Text(
                                    'Nam: ${NumberFormat('#,###').format(activeRecruitment.maleCost)} đ',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.female_rounded, size: 14, color: colors.secondary),
                                  Text(
                                    'Nữ: ${NumberFormat('#,###').format(activeRecruitment.femaleCost)} đ',
                                    style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textPrimary),
                                  ),
                                ],
                              ),
                              Text(
                                '• Yêu cầu: ${activeRecruitment.minSkillLevel.displayName}',
                                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (canRecruit)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                        side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                      ),
                      onPressed: () async {
                        final ok = await ref.read(sessionDetailViewModelProvider(widget.sessionId).notifier).deleteRecruitment();
                        if (ok && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã đóng tin tuyển vãng lai')),
                          );
                        }
                      },
                      child: const Text('Đóng tuyển'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickActionPill({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.button,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: AppRadius.button,
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: color),
              AppSpacing.gapW4,
              Flexible(child: Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMedium.semiBold.colored(color),
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlayersList(List<SessionBooking> players, {required bool isWaiting}) {
    final colors = context.colors;
    final currentUserId = ref.watch(currentUserProfileProvider)?.id ?? ref.watch(authTokenProvider)?.userId;
    final detail = ref.watch(sessionDetailViewModelProvider(widget.sessionId)).detail;
    final session = detail?.session;
    final activeContext = ref.watch(activeClubContextProvider);
    final isSameClub = session != null && activeContext?.clubId == session.groupId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final isTreasurer = isSameClub && activeContext?.role == ClubRole.treasurer;
    final isDeputy = isSameClub && activeContext?.role == ClubRole.deputy;
    final canOperateAttendance = isHost ||
        isDeputy ||
        isTreasurer ||
        (isSameClub &&
            (ref.hasClubPermission('OPERATIONS.BOOKING.MANAGE') ||
                ref.hasClubPermission('OPERATIONS.SESSION.UPDATE')));
    final canApproveBooking = isHost || (isSameClub && ref.hasClubPermission('OPERATIONS.BOOKING.MANAGE'));
    final shouldHidePlayers = (detail?.activeRecruitment?.hidePlayerList ?? false) && !isSameClub && !canOperateAttendance;

    if (shouldHidePlayers) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.visibility_off_rounded, size: 36, color: colors.textMuted),
                    ),
                    AppSpacing.gapH12,
                    Text(
                      'Danh sách người chơi được ẩn',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    AppSpacing.gapH4,
                    Text(
                      'Chủ câu lạc bộ đã bật chế độ bảo mật danh tính thành viên cho buổi chơi này.',
                      style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final isOpen = session?.status == SessionStatus.open;
    final now = DateTime.now();
    final isEnded = session?.status == SessionStatus.completed ||
        session?.status == SessionStatus.calculated ||
        (session != null && session.endTime.isBefore(now));
    final isPlaying = !isEnded && (session?.status == SessionStatus.playing ||
        (session != null && session.startTime.isBefore(now) && session.endTime.isAfter(now)));
    final isExpired = session?.isExpired == true ||
        (session != null && session.deadlineBooking.isBefore(now));
    final canCancel = isOpen && !isEnded && !isPlaying && !isExpired;
    final isSubmitting = ref.watch(sessionDetailViewModelProvider(widget.sessionId)).isSubmitting;

    if (players.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isWaiting ? Icons.hourglass_disabled_rounded : Icons.person_off_outlined,
                      size: 38,
                      color: colors.textMuted,
                    ),
                    AppSpacing.gapH8,
                    Text(
                      isWaiting ? 'Hàng đợi đang trống' : 'Chưa có người chơi chính thức',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    AppSpacing.gapH4,
                    Text(
                      isWaiting
                          ? 'Khi slot chính thức đã đủ, các đăng ký tiếp theo sẽ tự động vào đây.'
                          : 'Hãy là người đầu tiên xác nhận tham gia buổi chơi này!',
                      style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: AppSpacing.screen,
      itemCount: players.length,
      separatorBuilder: (_, _) => AppSpacing.gapH8,
      itemBuilder: (ctx, index) {
        final player = players[index];
        final isMe = currentUserId != null && player.userId.toLowerCase() == currentUserId.toLowerCase();

        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: isMe ? colors.primary.withValues(alpha: 0.05) : colors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.card,
            side: BorderSide(
              color: isMe ? colors.primary.withValues(alpha: 0.5) : colors.cardBorder,
              width: isMe ? 1.5 : 1,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: isWaiting
                ? Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '#${player.queueOrder}',
                      style: AppTypography.labelSmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.warning,
                      ),
                    ),
                  )
                : CircleAvatar(
                    radius: 18,
                    backgroundColor: colors.primaryContainer,
                    backgroundImage: (player.avatarUrl != null && player.avatarUrl!.isNotEmpty)
                        ? NetworkImage(player.avatarUrl!)
                        : null,
                    child: (player.avatarUrl == null || player.avatarUrl!.isEmpty)
                        ? Text(
                            player.fullName.isNotEmpty ? player.fullName[0].toUpperCase() : '?',
                            style: AppTypography.labelSmall.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colors.primary,
                            ),
                          )
                        : null,
                  ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    player.fullName,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                AppSpacing.gapW8,
                PlayerGenderHelper.buildGenderBadge(
                  isFemale: PlayerGenderHelper.isFemale(
                    explicitGender: player.gender,
                  ),
                ),
                if (player.recruitmentId != null) ...[
                  AppSpacing.gapW8,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.12),
                      borderRadius: AppRadius.tag,
                    ),
                    child: Text(
                      'Khách',
                      style: AppTypography.labelSmall.semiBold.colored(colors.primary),
                    ),
                  ),
                ],
                if (isMe) ...[
                  AppSpacing.gapW8,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: AppRadius.tag,
                    ),
                    child: Text(
                      'Bạn',
                      style: AppTypography.labelSmall.bold.colored(AppColors.white),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isWaiting && player.ineligibilityReason != null && canApproveBooking)
                  Text(player.ineligibilityReason!, style: AppTypography.bodySmall.copyWith(color: colors.error)),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Đặt: ${DateFormat('HH:mm, dd/MM').format(player.bookedAt)}',
                      style: AppTypography.bodySmall.copyWith(color: colors.textMuted),
                    ),
                    if (player.checkinAt != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: colors.success.withValues(alpha: 0.15),
                          borderRadius: AppRadius.borderXs,
                        ),
                        child: Text(
                          'Đã Ra Sân',
                          style: AppTypography.labelSmall.semiBold.colored(colors.success),
                        ),
                      ),
                  ],
                ),
                if (isWaiting &&
                    ((canApproveBooking && !isEnded && (isOpen || session.status == SessionStatus.locked)) ||
                        (isMe && canCancel))) ...[
                  AppSpacing.gapH8,
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (canApproveBooking && isOpen && !isEnded && player.isNextEligible == true)
                        FilledButton.icon(
                          onPressed: isSubmitting ? null : () => _handleConfirmBooking(player),
                          icon: const Icon(Icons.check_circle_outline_rounded, size: 14),
                          label: const Text('Duyệt'),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.success,
                            foregroundColor: AppColors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                        ),
                      if (canApproveBooking &&
                          !isEnded &&
                          (isOpen || session.status == SessionStatus.locked))
                        OutlinedButton.icon(
                          onPressed: isSubmitting ? null : () => _handleRejectBooking(player),
                          icon: Icon(Icons.close_rounded, size: 14, color: colors.error),
                          label: Text(
                            'Từ chối',
                            style: AppTypography.labelSmall.bold.colored(colors.error),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                        ),
                      if (isMe && canCancel)
                        OutlinedButton.icon(
                          onPressed: isSubmitting ? null : _handleCancelBooking,
                          icon: Icon(Icons.cancel_outlined, size: 14, color: colors.error),
                          label: Text(
                            'Hủy chờ',
                            style: AppTypography.labelSmall.bold.colored(colors.error),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isWaiting && isMe && canCancel) ...[
                  OutlinedButton.icon(
                    onPressed: isSubmitting ? null : _handleCancelBooking,
                    icon: Icon(Icons.cancel_outlined, size: 14, color: colors.error),
                    label: Text(
                      'Hủy giữ chỗ',
                      style: AppTypography.labelSmall.bold.colored(colors.error),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.error,
                      side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                    ),
                  ),
                  AppSpacing.gapW8,
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: AppRadius.tag,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Text(
                    player.skillLevel,
                    style: AppTypography.labelSmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomActionBar(BuildContext context, Session session, bool isSubmitting) {
    final colors = context.colors;
    final now = DateTime.now();
    final isEnded = session.status == SessionStatus.completed ||
        session.status == SessionStatus.calculated ||
        session.endTime.isBefore(now);

    final detail = ref.watch(sessionDetailViewModelProvider(widget.sessionId)).detail;
    final currentUserId = ref.watch(currentUserProfileProvider)?.id ?? ref.watch(authTokenProvider)?.userId;

    final isUserInConfirmed = currentUserId != null && detail != null &&
        detail.confirmedPlayers.any((p) => p.userId.toLowerCase() == currentUserId.toLowerCase());
    final isUserInWaiting = currentUserId != null && detail != null &&
        detail.waitingQueue.any((p) => p.userId.toLowerCase() == currentUserId.toLowerCase());

    final isBooked = session.isBookedByCurrentUser || isUserInConfirmed || isUserInWaiting;
    final isPlaying = !isEnded && (session.status == SessionStatus.playing ||
        (session.startTime.isBefore(now) && session.endTime.isAfter(now)));
    final isExpired = session.isExpired || session.deadlineBooking.isBefore(now);

    final isConfirmed = session.currentUserBookingStatus == BookingStatus.confirmed ||
        session.currentUserBookingStatus == BookingStatus.checkedIn ||
        isUserInConfirmed;
    final waitingOrder = session.currentUserQueueOrder > 0
        ? session.currentUserQueueOrder
        : (detail?.waitingQueue.where((p) => p.userId.toLowerCase() == currentUserId?.toLowerCase()).firstOrNull?.queueOrder ?? 1);
    final isOpen = session.status == SessionStatus.open;
    final canCancel = isOpen && !isEnded && !isPlaying && !isExpired;
    final canJoin = isOpen && !isEnded && !isPlaying && !isExpired;

    // 1. Buổi chơi đã kết thúc
    if (isEnded) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.cardBackground,
          border: Border(top: BorderSide(color: colors.divider)),
        ),
        child: SafeArea(
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Padding(
                padding: AppSpacing.screen,
                child: isBooked
                    ? Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.history_rounded, size: 18),
                              label: const Text('Đã kết thúc'),
                              onPressed: null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.textMuted,
                                side: BorderSide(color: colors.cardBorder),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                              ),
                            ),
                          ),
                          AppSpacing.gapW12,
                          Expanded(
                            flex: 2,
                            child: Builder(
                              builder: (context) {
                                final myFeeAsync = ref.watch(mySessionFeeProvider(session.id));
                                final myFeeItem = myFeeAsync.asData?.value;

                                if (myFeeItem == null && myFeeAsync.isLoading) {
                                  return OutlinedButton.icon(
                                    onPressed: null,
                                    icon: const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                    label: const Text('\u0110ang t\u1ea3i kho\u1ea3n thu'),
                                  );
                                }
                                if (myFeeItem == null && myFeeAsync.hasError) {
                                  return OutlinedButton.icon(
                                    onPressed: () => ref.invalidate(mySessionFeeProvider(session.id)),
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: const Text('T\u1ea3i l\u1ea1i kho\u1ea3n thu'),
                                  );
                                }
                                if (myFeeItem == null || myFeeItem.feeId.isEmpty) {
                                  return ElevatedButton.icon(
                                    onPressed: () => _openSettlement(session),
                                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                                    label: const Text('Xem Quyết Toán'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: colors.primary,
                                      foregroundColor: AppColors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                    ),
                                  );
                                }

                                final paymentStatus = myFeeItem.paymentStatus.toUpperCase();
                                final amount = myFeeItem.amount;
                                if (amount == null) {
                                  return OutlinedButton.icon(
                                    onPressed: null,
                                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                                    label: Text(context.l10n.sessionFeeAmountUnavailable),
                                  );
                                }
                                final String feeLabel;
                                if (amount > 0) {
                                  if (paymentStatus == 'PAID') {
                                    feeLabel = 'Đã thanh toán';
                                  } else {
                                    feeLabel = 'Thanh toán: ${NumberFormat('#,###').format(amount)} đ';
                                  }
                                } else {
                                  if (paymentStatus == 'PAID') {
                                    feeLabel = 'Đã thanh toán';
                                  } else {
                                    feeLabel = 'Được miễn phí';
                                  }
                                }
                                return ElevatedButton.icon(
                                  icon: Icon(
                                    paymentStatus == 'UNPAID'
                                        ? Icons.payments_outlined
                                        : paymentStatus == 'PAID'
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.receipt_long_outlined,
                                    size: 18,
                                  ),
                                  label: Text(feeLabel),
                                  onPressed: () async {
                                    await context.push(AppConfig.myFeeDetailPath(myFeeItem.feeId));
                                    if (mounted) {
                                      ref.invalidate(mySessionFeeProvider(session.id));
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: colors.primary,
                                    foregroundColor: AppColors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      )
                    : Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: AppRadius.button,
                          border: Border.all(color: colors.cardBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history_rounded, size: 18, color: colors.textMuted),
                            AppSpacing.gapW8,
                            Text(
                              'Buổi chơi này đã kết thúc',
                              style: AppTypography.bodyMedium.bold.colored(colors.textMuted),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.cardBackground,
        border: Border(top: BorderSide(color: colors.divider)),
        boxShadow: context.isDark ? AppShadows.none : AppShadows.bottomBar,
      ),
      child: SafeArea(
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Padding(
              padding: AppSpacing.screen,
              child: isBooked
                  ? (canCancel
                      ? SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isSubmitting ? null : _handleCancelBooking,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.error,
                              foregroundColor: AppColors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                              elevation: 0,
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.cancel_outlined, size: 18, color: AppColors.white),
                                      AppSpacing.gapW8,
                                      Text(
                                        isConfirmed ? 'Hủy Giữ Chỗ' : 'Hủy Hàng Đợi (#$waitingOrder)',
                                        style: AppTypography.titleSmall.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        )
                      : Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: AppRadius.button,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isPlaying ? Icons.sports_tennis_rounded : Icons.lock_clock_rounded,
                                size: 18,
                                color: isPlaying ? colors.primary : colors.textMuted,
                              ),
                              AppSpacing.gapW8,
                              Text(
                                isPlaying
                                    ? 'Buổi chơi đang diễn ra • Không thể hủy slot'
                                    : 'Đã hết hạn đổi vé • Vui lòng liên hệ Host',
                                style: AppTypography.titleSmall.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ))
                  : SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: (!canJoin || isSubmitting) ? null : _handleVote,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (!canJoin)
                              ? colors.surfaceSubtle
                              : (session.isFull ? colors.warning : colors.primary),
                          foregroundColor: (!canJoin) ? colors.textMuted : AppColors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                          elevation: 0,
                        ),
                        child: isSubmitting
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    !canJoin
                                        ? Icons.lock_outline_rounded
                                        : (session.isFull ? Icons.queue_rounded : Icons.sports_tennis_rounded),
                                    size: 18,
                                    color: (!canJoin) ? colors.textMuted : AppColors.white,
                                  ),
                                  AppSpacing.gapW8,
                                  Flexible(
                                    child: Text(
                                      !isOpen
                                          ? 'Buổi chơi đã đóng đăng ký'
                                          : (isPlaying
                                              ? 'Buổi chơi đang diễn ra'
                                              : (isExpired
                                                  ? 'Đã hết hạn đăng ký'
                                                  : (session.isFull
                                                      ? 'Vào Hàng Đợi Chờ (Slot #${session.waitingCount + 1})'
                                                      : 'Đăng Ký Tham Gia'))),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.titleSmall.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: (!canJoin) ? colors.textMuted : AppColors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(SessionStatus status, bool isEnded, bool isPlaying) {
    final colors = context.colors;

    if (isEnded) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: AppRadius.tag,
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 12, color: colors.textMuted),
            AppSpacing.gapW4,
            Text(
              'ĐÃ KẾT THÚC',
              style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.textMuted),
            ),
          ],
        ),
      );
    }

    if (isPlaying) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.success.withValues(alpha: 0.15),
          borderRadius: AppRadius.tag,
          border: Border.all(color: colors.success.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.success,
              ),
            ),
            AppSpacing.gapW4,
            Text(
              'ĐANG THI ĐẤU',
              style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: colors.success),
            ),
          ],
        ),
      );
    }

    Color bg;
    Color fg;
    switch (status) {
      case SessionStatus.open:
        bg = colors.primary.withValues(alpha: 0.15);
        fg = colors.primary;
        break;
      case SessionStatus.locked:
        bg = colors.warning.withValues(alpha: 0.15);
        fg = colors.warning;
        break;
      default:
        bg = colors.surfaceSubtle;
        fg = colors.textMuted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.tag),
      child: Text(
        status.displayName,
        style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}

class _SessionTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color backgroundColor;

  const _SessionTabBarDelegate(this.tabBar, {required this.backgroundColor});

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: backgroundColor,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_SessionTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar || backgroundColor != oldDelegate.backgroundColor;
  }
}
