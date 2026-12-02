import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n_gen/app_localizations.dart';
import '../../../app/provider.dart';
import '../../../app/provider/reputation_provider.dart';
import '../../../app/theme/theme.dart';
import '../../../app/utils/exception_ext.dart';
import '../../../domain/exceptions/app_exception.dart';
import '../../../domain/repositories/monthly_upgrade_repository.dart';
import '../../../widget/app_status_badge.dart';

enum MonthlyUpgradeView { member, settings, queue, review, direct }

class MonthlyUpgradeScreen extends ConsumerStatefulWidget {
  const MonthlyUpgradeScreen({
    super.key,
    required this.clubId,
    required this.view,
    this.userId,
    this.requestId,
  }) : _embedded = false;

  const MonthlyUpgradeScreen.memberTab({super.key, required this.clubId})
    : view = MonthlyUpgradeView.member,
      userId = null,
      requestId = null,
      _embedded = true;

  final String clubId;
  final MonthlyUpgradeView view;
  final String? userId;
  final String? requestId;
  final bool _embedded;

  static Future<void> open(
    BuildContext context,
    String clubId,
    MonthlyUpgradeView view, {
    String? userId,
    String? requestId,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MonthlyUpgradeScreen(
        clubId: clubId,
        view: view,
        userId: userId,
        requestId: requestId,
      ),
    ),
  );

  @override
  ConsumerState<MonthlyUpgradeScreen> createState() =>
      _MonthlyUpgradeScreenState();
}

class _MonthlyUpgradeScreenState extends ConsumerState<MonthlyUpgradeScreen> {
  final _form = GlobalKey<FormState>();
  final _reputation = TextEditingController();
  final _sessions = TextEditingController();
  late Future<MonthlyUpgradeConditions> _conditions;
  late Future<MonthlyUpgradePage> _queue;
  int _page = 1;
  bool _saving = false;

  MonthlyUpgradeRepository get _repository =>
      ref.read(monthlyUpgradeRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reputation.dispose();
    _sessions.dispose();
    super.dispose();
  }

  void _load() {
    if (widget.view == MonthlyUpgradeView.queue) {
      _queue = _repository.pending(widget.clubId, _page);
      return;
    }
    _conditions = _repository
        .conditions(
          widget.clubId,
          userId: widget.userId,
          requestId: widget.requestId,
        )
        .then((data) {
          if (mounted && widget.view == MonthlyUpgradeView.settings) {
            _reputation.text = data.thresholds.reputation?.toString() ?? '';
            _sessions.text = data.thresholds.sessions?.toString() ?? '';
          }
          return data;
        });
  }

  Future<void> _change(
    Future<void> Function() act, {
    bool close = false,
  }) async {
    setState(() => _saving = true);
    try {
      await act();
      if (!mounted) return;
      ref.read(monthlyMembershipRevisionProvider(widget.clubId).notifier).state++;
      if (close) {
        Navigator.of(context).pop();
        return;
      }
      if (widget.view == MonthlyUpgradeView.settings) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.membership_saved),
          ),
        );
      }
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.getDisplayMessage(AppLocalizations.of(context)!)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _load();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(monthlyMembershipRevisionProvider(widget.clubId), (_, _) {
      if (!_saving) setState(_load);
    });
    final content = _buildContent();
    if (widget._embedded) return content;

    final l = AppLocalizations.of(context)!;
    final title = switch (widget.view) {
      MonthlyUpgradeView.settings => l.membership_settings,
      MonthlyUpgradeView.queue ||
      MonthlyUpgradeView.review => l.membership_queue,
      _ => l.membership_title,
    };
    return Scaffold(appBar: AppBar(title: Text(title)), body: content);
  }

  Widget _buildContent() => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: widget.view == MonthlyUpgradeView.queue
          ? FutureBuilder<MonthlyUpgradePage>(
              future: _queue,
              builder: (context, snapshot) {
                final data = snapshot.data;
                return data == null ? _progress(snapshot) : _pending(data);
              },
            )
          : FutureBuilder<MonthlyUpgradeConditions>(
              future: _conditions,
              builder: (context, snapshot) {
                final data = snapshot.data;
                if (data == null) return _progress(snapshot);
                return widget.view == MonthlyUpgradeView.settings
                    ? _settings()
                    : _details(data, loading: snapshot.connectionState != ConnectionState.done);
              },
            ),
    ),
  );

  Widget _progress(AsyncSnapshot<Object?> snapshot) {
    if (!snapshot.hasError) {
      return const Center(child: CircularProgressIndicator());
    }
    final l = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.membership_unavailable, textAlign: TextAlign.center),
          TextButton(
            onPressed: () => setState(_load),
            child: Text(l.membership_retry),
          ),
        ],
      ),
    );
  }

  Widget _pending(MonthlyUpgradePage page) {
    final l = AppLocalizations.of(context)!;
    final colors = context.colors;
    return ListView(
      padding: AppSpacing.screen,
      children: [
        Container(
          padding: AppSpacing.card,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: AppRadius.card,
          ),
          child: Row(
            children: [
              Container(
                padding: AppSpacing.allMd,
                decoration: BoxDecoration(
                  color: colors.cardBackground.withValues(alpha: 0.72),
                  borderRadius: AppRadius.borderMd,
                ),
                child: Icon(Icons.card_membership_outlined, color: colors.primary, size: 20),
              ),
              AppSpacing.gapW12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.membership_queue, style: AppTypography.titleMedium.bold.colored(colors.onPrimaryContainer)),
                    AppSpacing.gapH4,
                    Text(l.membership_empty, style: AppTypography.bodySmall.colored(colors.onPrimaryContainer)),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapH16,
        if (page.items.isEmpty)
          Container(
            padding: AppSpacing.card,
            decoration: BoxDecoration(
              color: colors.cardBackground,
              borderRadius: AppRadius.card,
              border: Border.all(color: colors.cardBorder),
              boxShadow: context.isDark ? AppShadows.none : AppShadows.sm,
            ),
            child: Column(
              children: [
                Icon(Icons.inbox_outlined, size: 40, color: colors.textMuted),
                AppSpacing.gapH12,
                Text(l.membership_empty, textAlign: TextAlign.center, style: AppTypography.titleSmall.colored(colors.textPrimary)),
              ],
            ),
          ),
        for (final item in page.items)
          Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ListTile(
              contentPadding: AppSpacing.horizontalBase,
              leading: CircleAvatar(
                backgroundColor: colors.primaryContainer,
                child: Text(item.name.isNotEmpty ? item.name[0].toUpperCase() : '?', style: AppTypography.titleSmall.bold.colored(colors.onPrimaryContainer)),
              ),
              title: Text(item.name, style: AppTypography.titleSmall.colored(colors.textPrimary)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  [
                    item.isDowngradeRequest ? l.membership_request_downgrade : l.membership_request_upgrade,
                    if (!item.isDowngradeRequest) item.canUpgrade ? l.membership_met : l.membership_unmet,
                    if (item.requestedAt case final at?) MaterialLocalizations.of(context).formatShortDate(at.toLocal()),
                  ].join(' · '),
                  style: AppTypography.bodySmall.colored(colors.textSecondary),
                ),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: colors.textMuted),
              onTap: item.requestId == null ? null : () async {
                await MonthlyUpgradeScreen.open(context, widget.clubId, MonthlyUpgradeView.review, requestId: item.requestId);
                if (mounted) setState(_load);
              },
            ),
          ),
        AppSpacing.gapH8,
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: l.membership_previous,
              onPressed: _page <= 1
                  ? null
                  : () => setState(() {
                      _page--;
                      _load();
                    }),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Padding(
              padding: AppSpacing.horizontalSm,
              child: Text(
                '$_page',
                style: AppTypography.bodyLarge.colored(colors.textSecondary),
              ),
            ),
            IconButton(
              tooltip: l.membership_more,
              onPressed: !page.hasNext
                  ? null
                  : () => setState(() {
                      _page++;
                      _load();
                    }),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ],
    );
  }

  Widget _settings() {
    final l = AppLocalizations.of(context)!;
    String? validate(String? value, {required bool reputation}) {
      final raw = value?.trim() ?? '';
      if (raw.isEmpty) return null;
      final number = int.tryParse(raw);
      if (number == null ||
          (reputation
              ? number < 0 || number > 100
              : number <= 0 || number > 2147483647)) {
        return l.membership_invalid_thresholds;
      }
      return null;
    }

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _reputation,
            keyboardType: TextInputType.number,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: l.membership_minimum_reputation,
              helperText: l.membership_blank,
            ),
            validator: (value) => validate(value, reputation: true),
          ),
          TextFormField(
            controller: _sessions,
            keyboardType: TextInputType.number,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: l.membership_minimum_sessions,
              helperText: l.membership_blank,
            ),
            validator: (value) => validate(value, reputation: false),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving
                ? null
                : () {
                    if (_form.currentState!.validate()) {
                      _change(
                        () => _repository.saveThresholds(
                          widget.clubId,
                          MonthlyThresholds(
                            int.tryParse(_reputation.text.trim()),
                            int.tryParse(_sessions.text.trim()),
                          ),
                        ),
                      );
                    }
                  },
            child: Text(l.membership_save),
          ),
        ],
      ),
    );
  }

  Widget _details(MonthlyUpgradeConditions data, {required bool loading}) {
    final l = AppLocalizations.of(context)!;
    final colors = context.colors;
    final actorId =
        ref.watch(authTokenProvider)?.userId ??
        ref.watch(currentUserProfileProvider)?.id;
    final memberView = widget.view == MonthlyUpgradeView.member;
    final pending = data.status == 'Pending';
    final direct = data.canManagePlan &&
        (memberView || widget.view == MonthlyUpgradeView.direct);
    final review =
        widget.view == MonthlyUpgradeView.review &&
        data.canManagePlan &&
        actorId != data.userId &&
        pending &&
        data.requestId != null;
    final submit = memberView && !direct && !pending;
    final awaitingReview = memberView && pending && !direct;
    final withdraw = data.canWithdrawUpgrade && data.requestId != null;
    final hasFooter = direct || review || awaitingReview;
    final bottomInset = hasFooter ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final downgrade = review ? data.isDowngradeRequest : data.isMonthlyMember;
    final canChange = downgrade
        ? (submit
              ? !data.blockers.contains('AccountUnavailable')
              : data.canDowngrade)
        : data.canUpgrade;
    final disabled = _saving || loading;
    final action = switch ((review, downgrade)) {
      (true, _) => l.membership_approve,
      (_, true) => l.membership_request_downgrade,
      _ => l.membership_upgrade,
    };

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: AppSpacing.screen.add(EdgeInsets.only(bottom: bottomInset)),
            children: [
              _summary(data, showStatus: !awaitingReview),
              AppSpacing.gapH12,
              for (final block in data.blockers)
                if (switch (block) {
                      'MemberNotEligible' when !data.isMonthlyMember =>
                        l.membership_member_block,
                      'AccountUnavailable' => l.membership_account_block,
                      'UnpaidMonthlyContribution' => l.membership_unpaid,
                      _ => null,
                    }
                    case final reason?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.info_outline_rounded,
                      color: colors.error,
                    ),
                    title: Text(
                      reason,
                      style: AppTypography.bodySmall.colored(colors.error),
                    ),
                  ),
              _section(l.membership_upgrade_criteria, [
                _criterion(
                  icon: Icons.star_outline_rounded,
                  label: l.membership_reputation,
                  value: data.reputation?.toString() ?? l.membership_uncomputed,
                  target: data.thresholds.reputation,
                  met: data.reputationMet,
                ),
                _criterion(
                  icon: Icons.event_available_rounded,
                  label: l.membership_sessions,
                  value: data.attendance.toString(),
                  target: data.thresholds.sessions,
                  met: data.attendanceMet,
                ),
              ]),
              AppSpacing.gapH12,
              ..._monthlyPlan(data),
              if (withdraw && !awaitingReview) ...[
                AppSpacing.gapH16,
                OutlinedButton(
                  onPressed: disabled ? null : () => _withdraw(data.requestId!),
                  child: Text(l.membership_withdraw),
                ),
              ],
              if (submit) ...[
                AppSpacing.gapH16,
                if (downgrade) ...[
                  Text(
                    l.membership_downgrade_no_refund,
                    style: AppTypography.bodySmall.colored(colors.textSecondary),
                  ),
                  AppSpacing.gapH8,
                ],
                FilledButton(
                  onPressed: disabled || !canChange
                      ? null
                      : () => _change(
                          () => _repository.submit(
                            widget.clubId,
                            downgrade: downgrade,
                          ),
                        ),
                  child: Text(
                    downgrade ? l.membership_submit_downgrade : l.membership_submit,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasFooter)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.cardBackground,
              border: Border(top: BorderSide(color: colors.cardBorder)),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(
                horizontal: AppSpacing.base,
                vertical: AppSpacing.sm,
              ),
              child: awaitingReview
                  ? Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      children: [
                        AppStatusBadge.warning(label: l.membership_pending),
                        if (withdraw)
                          OutlinedButton(
                            onPressed: disabled ? null : () => _withdraw(data.requestId!),
                            child: Text(l.membership_withdraw),
                          ),
                      ],
                    )
                  : Row(
                      children: [
                        if (review) ...[
                          OutlinedButton(
                            onPressed: disabled ? null : () => _reject(data),
                            child: Text(l.membership_reject),
                          ),
                          AppSpacing.gapW8,
                        ],
                        Expanded(
                          child: FilledButton(
                            onPressed: disabled || !canChange
                                ? null
                                : () async {
                                    if (downgrade && !await _confirmDowngrade()) {
                                      return;
                                    }
                                    if (!mounted) return;
                                    await _change(
                                      () => _repository.review(
                                        widget.clubId,
                                        data.userId,
                                        approve: true,
                                        requestId:
                                            pending && data.isDowngradeRequest == downgrade
                                            ? data.requestId
                                            : null,
                                        downgrade: downgrade,
                                      ),
                                      close: !memberView,
                                    );
                                  },
                            child: Text(action, textAlign: TextAlign.center),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
      ],
    );
  }

  Widget _summary(MonthlyUpgradeConditions data, {required bool showStatus}) {
    final l = AppLocalizations.of(context)!;
    final colors = context.colors;
    final status = switch (data.status) {
      'Pending' => AppStatusBadge.warning(label: l.membership_pending),
      'Approved' => AppStatusBadge.success(
        label: data.isDowngradeRequest
            ? l.membership_downgraded
            : l.membership_approved,
      ),
      'Rejected' => AppStatusBadge.error(label: l.membership_rejected),
      'Withdrawn' => AppStatusBadge.warning(label: l.membership_withdrawn),
      _ => null,
    };
    return Card(
      margin: EdgeInsets.zero,
      color: colors.primaryContainer,
      child: Padding(
        padding: AppSpacing.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              data.name,
              style: AppTypography.bodySmall.colored(colors.onPrimaryContainer),
            ),
            AppSpacing.gapH4,
            Text(
              data.isMonthlyMember
                  ? l.membership_title
                  : l.membership_plan_daily,
              style: AppTypography.titleLarge.bold.colored(
                colors.onPrimaryContainer,
              ),
            ),
            if (showStatus && status != null) ...[AppSpacing.gapH8, status],
            if (data.reason case final reason?) ...[
              AppSpacing.gapH8,
              Text(
                l.membership_reason,
                style: AppTypography.labelMedium.bold.colored(
                  colors.onPrimaryContainer,
                ),
              ),
              Text(
                reason,
                style: AppTypography.bodySmall.colored(
                  colors.onPrimaryContainer,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: AppSpacing.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.titleSmall.bold),
          AppSpacing.gapH8,
          ...children,
        ],
      ),
    ),
  );

  Widget _criterion({
    required IconData icon,
    required String label,
    required String value,
    required int? target,
    required bool? met,
  }) {
    final l = AppLocalizations.of(context)!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: context.colors.primary),
      title: Text(label),
      subtitle: Text(target == null ? value : '$value / $target'),
      trailing: switch (met) {
        true => AppStatusBadge.success(label: l.membership_met),
        false => AppStatusBadge.error(label: l.membership_unmet),
        null => AppStatusBadge.neutral(label: l.membership_off),
      },
    );
  }

  List<Widget> _monthlyPlan(MonthlyUpgradeConditions data) {
    final l = AppLocalizations.of(context)!;
    final colors = context.colors;
    String? formatFee(num? amount) => amount == null
        ? null
        : NumberFormat.currency(
            locale: l.localeName,
            symbol: '₫',
            decimalDigits: amount % 1 == 0 ? 0 : 2,
          ).format(amount);

    return [
      _section(l.membership_fee_section, [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.payments_outlined, color: colors.primary),
          title: Text(
            formatFee(data.monthlyFee) ?? l.membership_fee_unavailable,
          ),
          subtitle: Text(l.membership_monthly_fee),
        ),
        if (data.isMonthlyMember)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.receipt_long_outlined, color: colors.primary),
            title: Text(
              formatFee(data.currentMonthAmountDue) ??
                  l.membership_no_current_charge,
            ),
            subtitle: Text(l.membership_current_amount_due),
          ),
      ]),
      AppSpacing.gapH12,
      _section(l.membership_benefits, [
        if (data.monthlyBenefitsActive)
          AppStatusBadge.success(label: l.membership_benefits_active)
        else
          Text(
            l.membership_benefits_inactive,
            style: AppTypography.bodySmall.colored(colors.textSecondary),
          ),
        for (final (icon, description) in [
          (Icons.event_available_outlined, l.membership_benefits_booking),
          (Icons.sports_tennis_outlined, l.membership_benefits_fees),
          (
            Icons.account_balance_wallet_outlined,
            l.membership_benefits_deposit,
          ),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(icon, color: colors.primary),
            title: Text(description),
          ),
      ]),
    ];
  }

  Future<bool> _confirmDowngrade() async {
    final l = AppLocalizations.of(context)!;
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.membership_request_downgrade),
        content: Text(l.membership_confirm_downgrade),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l.membership_cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l.membership_request_downgrade)),
        ],
      ),
    ) ?? false;
  }

  Future<void> _withdraw(String requestId) async {
    final l = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.membership_withdraw),
        content: Text(l.membership_confirm_withdraw),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.membership_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.membership_withdraw),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) {
      await _change(() => _repository.withdraw(widget.clubId, requestId));
    }
  }

  Future<void> _reject(MonthlyUpgradeConditions data) async {
    final l = AppLocalizations.of(context)!;
    var reason = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.membership_reason),
        content: TextField(
          onChanged: (value) => reason = value,
          maxLength: 1000,
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.membership_cancel),
          ),
          FilledButton(
            onPressed: () {
              if (reason.trim().isNotEmpty) {
                Navigator.of(context).pop(reason.trim());
              }
            },
            child: Text(l.membership_reject),
          ),
        ],
      ),
    );
    if (mounted && result != null) {
      await _change(
        () => _repository.review(
          widget.clubId,
          data.userId,
          approve: false,
          requestId: data.requestId,
          reason: result,
          downgrade: data.isDowngradeRequest,
        ),
        close: true,
      );
    }
  }
}
