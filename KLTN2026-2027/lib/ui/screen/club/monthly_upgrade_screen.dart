import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n_gen/app_localizations.dart';
import '../../../app/provider.dart';
import '../../../app/utils/exception_ext.dart';
import '../../../domain/exceptions/app_exception.dart';
import '../../../domain/repositories/monthly_upgrade_repository.dart';

enum MonthlyUpgradeView { member, settings, queue, review, direct }

class MonthlyUpgradeScreen extends ConsumerStatefulWidget {
  const MonthlyUpgradeScreen({
    super.key,
    required this.clubId,
    required this.view,
    this.userId,
    this.requestId,
  });

  final String clubId;
  final MonthlyUpgradeView view;
  final String? userId;
  final String? requestId;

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
    final l = AppLocalizations.of(context)!;
    final title = switch (widget.view) {
      MonthlyUpgradeView.settings => l.membership_settings,
      MonthlyUpgradeView.queue ||
      MonthlyUpgradeView.review => l.membership_queue,
      _ => l.membership_title,
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Align(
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
                        : _details(data);
                  },
                ),
        ),
      ),
    );
  }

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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (page.items.isEmpty) Text(l.membership_empty),
        for (final item in page.items)
          ListTile(
            title: Text(item.name),
            subtitle: Text(
              [
                l.membership_pending,
                item.canUpgrade ? l.membership_met : l.membership_unmet,
                if (item.requestedAt case final at?)
                  MaterialLocalizations.of(
                    context,
                  ).formatShortDate(at.toLocal()),
              ].join(' · '),
            ),
            onTap: item.requestId == null
                ? null
                : () async {
                    await MonthlyUpgradeScreen.open(
                      context,
                      widget.clubId,
                      MonthlyUpgradeView.review,
                      requestId: item.requestId,
                    );
                    if (mounted) setState(_load);
                  },
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _page <= 1
                  ? null
                  : () => setState(() {
                      _page--;
                      _load();
                    }),
              child: Text(l.membership_previous),
            ),
            TextButton(
              onPressed: !page.hasNext
                  ? null
                  : () => setState(() {
                      _page++;
                      _load();
                    }),
              child: Text(l.membership_more),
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

  Widget _details(MonthlyUpgradeConditions data) {
    final l = AppLocalizations.of(context)!;
    String met(bool? value) => value == null
        ? l.membership_off
        : value
        ? l.membership_met
        : l.membership_unmet;
    final status = switch (data.status) {
      'Pending' => l.membership_pending,
      'Approved' => l.membership_approved,
      'Rejected' => l.membership_rejected,
      _ => null,
    };
    final isOwn = ref.watch(currentUserProfileProvider)?.id == data.userId;
    final direct = widget.view == MonthlyUpgradeView.direct;
    final review =
        widget.view == MonthlyUpgradeView.review &&
        !isOwn &&
        data.status == 'Pending' &&
        data.requestId != null;
    final showSubmit =
        widget.view == MonthlyUpgradeView.member && data.status != 'Pending';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(data.name, style: Theme.of(context).textTheme.titleLarge),
        if (status != null)
          ListTile(
            title: Text(status),
            subtitle: data.reason == null ? null : Text(data.reason!),
          ),
        ListTile(
          title: Text(l.membership_reputation),
          subtitle: Text(
            '${data.reputation ?? l.membership_uncomputed} / ${data.thresholds.reputation ?? l.membership_off}',
          ),
          trailing: Text(met(data.reputationMet)),
        ),
        ListTile(
          title: Text(l.membership_sessions),
          subtitle: Text(
            '${data.attendance} / ${data.thresholds.sessions ?? l.membership_off}',
          ),
          trailing: Text(met(data.attendanceMet)),
        ),
        for (final block in data.blockers)
          if (switch (block) {
                'MemberNotEligible' => l.membership_member_block,
                'AccountUnavailable' => l.membership_account_block,
                'UnpaidMonthlyContribution' => l.membership_unpaid,
                _ => null,
              }
              case final reason?)
            Text(reason),
        if (direct || review || showSubmit)
          FilledButton(
            onPressed: _saving || !data.canUpgrade
                ? null
                : () {
                    if (showSubmit) {
                      _change(() => _repository.submit(widget.clubId));
                    } else {
                      _change(
                        () => _repository.review(
                          widget.clubId,
                          data.userId,
                          approve: true,
                          requestId: review ? data.requestId : null,
                        ),
                        close: true,
                      );
                    }
                  },
            child: Text(
              direct
                  ? l.membership_upgrade
                  : review
                  ? l.membership_approve
                  : l.membership_submit,
            ),
          ),
        if (review)
          OutlinedButton(
            onPressed: _saving ? null : () => _reject(data),
            child: Text(l.membership_reject),
          ),
      ],
    );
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
        ),
        close: true,
      );
    }
  }
}
