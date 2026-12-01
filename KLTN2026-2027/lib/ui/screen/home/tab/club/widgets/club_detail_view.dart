// lib/ui/screen/home/tab/club/widgets/club_detail_view.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../../../app/provider.dart';
import '../../../../../../app/provider/localization_provider.dart';
import '../../../../../../app/provider/reputation_provider.dart';
import '../../../../../../app/theme/theme.dart';
import '../../../../../../domain/entities/club/my_club.dart';
import '../../../../../../domain/enums/club_member_status.dart';
import '../../../../../../domain/enums/club_role.dart';
import '../../../../club/club_management_vm/club_members_vm.dart';
import '../../../../club/club_vm/club_context_vm.dart';
import '../../../../club/ledger/widgets/ledger_ui.dart';
import '../../../../club/monthly_upgrade_screen.dart';
import 'club_join_requests_tab.dart';
import 'club_ledger_tab.dart';
import 'club_member_section.dart';
import 'club_overview_tab.dart';
import 'club_qr_dialog.dart';
import 'club_sessions_tab.dart';

class ClubDetailView extends ConsumerStatefulWidget {
  final MyClub club;
  final bool isActiveContext;

  const ClubDetailView({
    super.key,
    required this.club,
    required this.isActiveContext,
  });

  @override
  ConsumerState<ClubDetailView> createState() => _ClubDetailViewState();
}

class _ClubDetailViewState extends ConsumerState<ClubDetailView> {
  bool _attemptedSwitch = false;
  bool _switchFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(clubMembersViewModelProvider.notifier)
          .loadForClub(widget.club.clubId);
    });
  }

  @override
  void didUpdateWidget(covariant ClubDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.club.clubId != widget.club.clubId) {
      _attemptedSwitch = false;
      _switchFailed = false;
      ref
          .read(clubMembersViewModelProvider.notifier)
          .loadForClub(widget.club.clubId);
    }
  }

  Future<void> _autoSwitchContext() async {
    if (ref.read(activeClubContextProvider)?.clubId == widget.club.clubId) {
      return;
    }
    if (ref.read(clubContextViewModelProvider).isSwitching) {
      setState(() => _attemptedSwitch = false);
      return;
    }
    final ok = await ref
        .read(clubContextViewModelProvider.notifier)
        .switchClub(widget.club.clubId);
    if (!mounted) return;
    if (!ok) {
      setState(() => _switchFailed = true);
    }
  }

  void _copyClubCode(BuildContext context) {
    if (widget.club.clubCode.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: widget.club.clubCode));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã sao chép mã nhóm: ${widget.club.clubCode}'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final membersState = ref.watch(clubMembersViewModelProvider);
    final membersVm = ref.read(clubMembersViewModelProvider.notifier);
    final contextVm = ref.read(clubContextViewModelProvider.notifier);
    final activeContext = ref.watch(activeClubContextProvider);
    final clubState = ref.watch(clubContextViewModelProvider);

    if (activeContext?.clubId != widget.club.clubId) {
      final isVisible = ModalRoute.of(context)?.isCurrent ?? true;
      if (isVisible &&
          !_switchFailed &&
          !_attemptedSwitch &&
          !clubState.isLoading &&
          !clubState.isSwitching) {
        _attemptedSwitch = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (ModalRoute.of(context)?.isCurrent ?? true) {
            _autoSwitchContext();
          } else {
            _attemptedSwitch = false;
          }
        });
      }
      if (_switchFailed && isVisible) {
        return LedgerNotice(
          message: context.l10n.ledger_switch_failed,
          actionLabel: context.l10n.com_retry,
          action: () {
            setState(() {
              _attemptedSwitch = false;
              _switchFailed = false;
            });
          },
        );
      }
      return const Center(child: CircularProgressIndicator());
    } else {
      _attemptedSwitch = false;
      _switchFailed = false;
    }

    // Dynamic RBAC with strict Context Isolation
    final isSameClub = activeContext?.clubId == widget.club.clubId;
    final isHost = isSameClub && activeContext?.role == ClubRole.host;
    final canManageJoinRequests =
        isHost ||
        (isSameClub && ref.hasClubPermission('MEMBER.JOIN_REQUEST.MANAGE'));
    final canManageClub =
        isHost ||
        (isSameClub &&
            (ref.hasClubPermission('MEMBER.INFO.UPDATE') ||
                ref.hasClubPermission('OPERATIONS.SCHEDULE.MANAGE') ||
                ref.hasClubPermission('MEMBER.ROLE.MANAGE')));

    final canSeeMonthlyMembership =
        widget.club.status == ClubMemberStatus.active;
    const ledgerTabIndex = 2;
    final joinRequestsTabIndex = canSeeMonthlyMembership ? 4 : 3;
    final expectedLength =
        joinRequestsTabIndex + (canManageJoinRequests ? 2 : 1);

    return DefaultTabController(
      key: ValueKey('club_${widget.club.clubId}_$expectedLength'),
      length: expectedLength,
      child: Column(
        children: [
          // 1. Club Header Banner (Avatar, Name, Role, Switch Context, Copy Code, QR)
          _buildClubHeader(context, contextVm, isHost, canManageClub),

          // 2. Navigation Tabs
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.cardBackground,
              border: Border(bottom: BorderSide(color: colors.cardBorder)),
            ),
            child: TabBar(
              onTap: (index) {
                if ((index == ledgerTabIndex ||
                        canManageJoinRequests &&
                            index == joinRequestsTabIndex) &&
                    ref.read(activeClubContextProvider)?.clubId !=
                        widget.club.clubId) {
                  ref
                      .read(clubContextViewModelProvider.notifier)
                      .switchClub(widget.club.clubId);
                }
              },
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: colors.primary,
              unselectedLabelColor: colors.textMuted,
              indicatorColor: colors.primary,
              indicatorWeight: 3,
              labelStyle: AppTypography.titleSmall.bold,
              unselectedLabelStyle: AppTypography.titleSmall,
              tabs: [
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sports_tennis_rounded,
                        size: AppSpacing.iconSm,
                      ),
                      AppSpacing.gapW8,
                      Text('Lịch Sinh Hoạt'),
                    ],
                  ),
                ),
                Tab(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final pendingAsync = ref.watch(
                        monthlyPendingCountProvider(widget.club.clubId),
                      );
                      final pendingCount = pendingAsync.asData?.value ?? 0;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_alt_rounded,
                                size: AppSpacing.iconSm,
                              ),
                              AppSpacing.gapW8,
                              Text('Thành Viên'),
                            ],
                          ),
                          if (pendingCount > 0)
                            Positioned(
                              top: 1,
                              right: -5,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: colors.error,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.cardBackground,
                                    width: 1.2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        size: AppSpacing.iconSm,
                      ),
                      AppSpacing.gapW8,
                      Text('Sổ Quỹ'),
                    ],
                  ),
                ),
                if (canSeeMonthlyMembership)
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.card_membership_outlined,
                          size: AppSpacing.iconSm,
                        ),
                        AppSpacing.gapW8,
                        Text(context.l10n.membership_title),
                      ],
                    ),
                  ),
                if (canManageJoinRequests)
                  const Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.how_to_reg_rounded, size: AppSpacing.iconSm),
                        AppSpacing.gapW8,
                        Text('Đơn Gia Nhập'),
                      ],
                    ),
                  ),
                const Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline_rounded, size: AppSpacing.iconSm),
                      AppSpacing.gapW8,
                      Text('Giới Thiệu Nhóm'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3. Tab Views
          Expanded(
            child: TabBarView(
              children: [
                // Tab 1: Sessions (FR13)
                ClubSessionsTab(
                  clubId: widget.club.clubId,
                  clubName: widget.club.clubName,
                  isHost: isHost,
                ),

                // Member List (Discord Roles)
                membersState.isLoading
                    ? Center(
                        child: CircularProgressIndicator(color: colors.primary),
                      )
                    : ClubMemberSection(
                        members: membersState.members,
                        isHost: isHost,
                        vm: membersVm,
                      ),

                // Tab Sổ Quỹ (FR22, UC19)
                ClubLedgerTab(clubId: widget.club.clubId),

                if (canSeeMonthlyMembership)
                  MonthlyUpgradeScreen.memberTab(clubId: widget.club.clubId),

                // Tab 3: Join Requests (Chỉ hiện khi có quyền duyệt)
                if (canManageJoinRequests)
                  ClubJoinRequestsTab(clubId: widget.club.clubId),

                // Tab 4: Overview & Schedules (FR07, FR13)
                ClubOverviewTab(
                  clubId: widget.club.clubId,
                  clubCode: widget.club.clubCode,
                  userRole: widget.club.role,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClubHeader(
    BuildContext context,
    ClubContextViewModel contextVm,
    bool isHost,
    bool canManageClub,
  ) {
    final colors = context.colors;
    final roleColor = _getRoleColor(widget.club.role);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.isDark
            ? colors.surface
            : colors.primaryContainer.withValues(alpha: 0.35),
        border: Border(bottom: BorderSide(color: colors.cardBorder)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.base,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.2),
              borderRadius: AppRadius.borderMd,
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.3),
                width: 1.5,
              ),
              image:
                  widget.club.avatarUrl != null &&
                      widget.club.avatarUrl!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(widget.club.avatarUrl!),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child:
                widget.club.avatarUrl == null || widget.club.avatarUrl!.isEmpty
                ? Center(
                    child: Icon(
                      Icons.sports_tennis_rounded,
                      color: colors.primary,
                      size: 22,
                    ),
                  )
                : null,
          ),
          AppSpacing.gapW12,

          // Name + Badges + Code Chip
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.club.clubName,
                  style: AppTypography.titleMedium.bold.colored(
                    colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                AppSpacing.gapH4,
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Role Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: 0.2),
                        borderRadius: AppRadius.tag,
                        border: Border.all(
                          color: roleColor.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        (widget.club.roleName != null &&
                                widget.club.roleName!.isNotEmpty)
                            ? widget.club.roleName!
                            : widget.club.role.displayName,
                        style: AppTypography.labelSmall.bold.colored(roleColor),
                      ),
                    ),

                    // Active Context Pill
                    if (widget.isActiveContext)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.15),
                          borderRadius: AppRadius.tag,
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: colors.primary,
                              size: 12,
                            ),
                            AppSpacing.gapW4,
                            Text(
                              'Đang kích hoạt',
                              style: AppTypography.labelSmall.bold.colored(
                                colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Compact Club Code Chip
                    if (widget.club.clubCode.isNotEmpty)
                      InkWell(
                        onTap: () => _copyClubCode(context),
                        borderRadius: AppRadius.tag,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: AppRadius.tag,
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.copy_rounded,
                                size: 11,
                                color: colors.textSecondary,
                              ),
                              AppSpacing.gapW4,
                              Text(
                                widget.club.clubCode,
                                style: AppTypography.labelSmall.colored(
                                  colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Actions: QR Code + Settings
          if (widget.club.clubCode.isNotEmpty)
            IconButton(
              icon: Icon(
                Icons.qr_code_rounded,
                color: colors.primary,
                size: 20,
              ),
              tooltip: 'Mã QR nhóm',
              onPressed: () => ClubQrDialog.show(
                context: context,
                clubId: widget.club.clubId,
                clubName: widget.club.clubName,
                clubCode: widget.club.clubCode,
                avatarUrl: widget.club.avatarUrl,
              ),
            ),
          if (canManageClub)
            IconButton(
              style: IconButton.styleFrom(
                backgroundColor: colors.cardBackground,
                side: BorderSide(color: colors.cardBorder),
              ),
              icon: Icon(
                Icons.settings_outlined,
                color: colors.textPrimary,
                size: 20,
              ),
              tooltip: 'Cài đặt câu lạc bộ',
              onPressed: () =>
                  context.push('/club/${widget.club.clubId}/settings'),
            ),
        ],
      ),
    );
  }

  Color _getRoleColor(ClubRole role) {
    switch (role) {
      case ClubRole.host:
        return AppColors.roleHost;
      case ClubRole.deputy:
        return AppColors.roleDeputy;
      case ClubRole.treasurer:
        return AppColors.roleTreasurer;
      case ClubRole.member:
        return AppColors.roleMember;
      case ClubRole.guest:
        return AppColors.roleGuest;
    }
  }
}
