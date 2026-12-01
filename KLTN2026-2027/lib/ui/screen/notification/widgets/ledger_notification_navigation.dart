import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/consts/app_config.dart';
import '../../../../app/provider.dart';
import '../../../../app/provider/localization_provider.dart';
import '../../../../domain/entities/app_notification.dart';
import '../../club/club_vm/club_context_vm.dart';
import '../../club/session_vm/club_sessions_vm.dart';
import '../../club/session_vm/session_detail_vm.dart';
import '../notification_vm/notification_vm.dart';

Future<void> openNotificationTarget(
  BuildContext context,
  WidgetRef ref,
  NotificationViewModel vm,
  AppNotification item,
) async {
  if (!item.isRead) {
    vm.markAsRead(item.id);
  }
  final referenceType = item.referenceType?.toUpperCase();
  final type = item.type.toUpperCase();
  final referenceId = item.referenceId;
  if (referenceId == null || referenceId.isEmpty) return;

  if (referenceType == 'MONTHLYMEMBERSHIPUPGRADE') {
    if (item.groupId?.isNotEmpty == true) {
      await context.push(AppConfig.monthlyUpgradeNoticePath(item.groupId!, referenceId));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.membership_unavailable)),
      );
    }
  } else if (type == 'REPUTATION' && referenceType == 'SESSIONREPUTATION') {
    await context.push(AppConfig.reviewsRoute(sessionId: referenceId));
  } else if (referenceType == 'GROUPLEDGER' &&
      item.groupId != null &&
      item.groupId!.isNotEmpty) {
    await openLedgerFromNotification(context, ref, item.groupId!);
  } else if (referenceType == 'SESSIONSETTLEMENT') {
    ref.read(sessionOperationsRepositoryProvider).invalidateSettlementCache(referenceId);
    ref.invalidate(sessionSettlementProvider(referenceId));
    ref.invalidate(sessionDetailViewModelProvider(referenceId));
    await context.push(AppConfig.sessionSettlementScreenPath(referenceId));
  } else if (referenceType == 'SESSIONADVANCE') {
    await context.push(AppConfig.advanceNotificationPath(referenceId));
  } else if (referenceType == 'SESSIONFEE') {
    await context.push(AppConfig.myFeeDetailPath(referenceId));
  } else if (type == 'SESSION' ||
      type == 'GUEST_RECRUIT' ||
      referenceType == 'SESSION' ||
      referenceType == 'SESSIONSHORTAGE') {
    ref.invalidate(sessionDetailViewModelProvider(referenceId));
    ref.invalidate(sessionAttendanceProvider(referenceId));
    final activeClubId = ref.read(activeClubContextProvider)?.clubId ?? '';
    if (activeClubId.isNotEmpty) {
      ref.invalidate(clubSessionsViewModelProvider(activeClubId));
    }
    await context.push(
      AppConfig.sessionDetailRoutePath(
        referenceId,
        fromShortageNotice: referenceType == 'SESSIONSHORTAGE',
      ),
    );
  }
}

Future<void> openLedgerFromNotification(
  BuildContext context,
  WidgetRef ref,
  String clubId,
) async {
  final previousClubId = ref.read(activeClubContextProvider)?.clubId;
  await context.push(AppConfig.clubLedgerScreenPath(clubId));
  if (!context.mounted || previousClubId == null ||
      previousClubId == clubId ||
      ref.read(activeClubContextProvider)?.clubId != clubId) {
    return;
  }
  final restored = await ref
      .read(clubContextViewModelProvider.notifier)
      .switchClub(previousClubId);
  if (!restored && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.ledger_switch_failed)),
    );
  }
}
