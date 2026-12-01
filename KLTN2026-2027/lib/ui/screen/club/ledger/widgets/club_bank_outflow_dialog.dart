import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../../app/consts/vietqr_bank_directory.dart';
import '../../../../../app/provider/club_bank_outflow_provider.dart';
import '../../../../../app/theme/theme.dart';
import '../../../../../app/provider/ledger_provider.dart';
import '../../../../../app/provider/localization_provider.dart';
import '../../../../../domain/entities/ledger/club_bank_outflow.dart';
import '../../../../../domain/exceptions/app_exception.dart';
import '../../../../../domain/repositories/club_bank_outflow_repository.dart';
import '../../../../../domain/entities/session/session.dart';
import '../../../../../domain/utils/vietqr_helper.dart';
import 'ledger_forms.dart';
import 'ledger_ui.dart';

Future<void> showClubBankOutflows(
  BuildContext context,
  String club, {
  bool debits = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Outflows(club: club, debits: debits),
);

enum _MatchMode { pending, existing, newExpense }

class _Outflows extends ConsumerStatefulWidget {
  const _Outflows({required this.club, required this.debits});
  final bool debits;
  final String club;

  @override
  ConsumerState<_Outflows> createState() => _OutflowsState();
}

class _OutflowsState extends ConsumerState<_Outflows> {
  late final AppLifecycleListener _lifecycle;
  bool _debits = false;
  int _page = 1;
  late Future<List<Object>> _rows;

  String get _club => widget.club;
  ClubBankOutflowRepository get _repo =>
      ref.read(clubBankOutflowRepositoryProvider);

  Future<List<Object>> _load() =>
      _debits ? _repo.debits(_club, _page) : _repo.list(_club, _page);

  @override
  void initState() {
    super.initState();
    _debits = widget.debits;
    _rows = _load();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  void _refresh() => setState(() => _rows = _load());

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ExpenseForm(club: _club),
    );
    if (mounted && ok == true) {
      _page = 1;
      _refresh();
    }
  }

  Future<void> _inspect(ClubBankOutflow row) async {
    final l10n = context.l10n;
    final details = [
      row.bank,
      row.account,
      row.recipient,
      row.amount.decimal,
      row.code,
    ].join('\n');
    final bank = vietQrBankDirectory
        .where(
          (option) =>
              option.transferSupported &&
              (option.bin == row.bank ||
                  option.name.toLowerCase() == row.bank.toLowerCase()),
        )
        .firstOrNull;
    final amount = row.amount.minorUnits ~/ BigInt.from(100);
    final payload = bank == null || amount > BigInt.parse('9007199254740991')
        ? null
        : VietQrHelper.generatePayload(
            bankBin: bank.bin,
            accountNumber: row.account,
            amount: amount.toInt(),
            message: row.code,
          );
    final action = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(row.description),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (payload != null && row.status == 'PENDING')
                QrImageView(
                  data: payload,
                  size: 180,
                  backgroundColor: AppColors.white,
                ),
              SelectableText(details),
            ],
          ),
        ),
        actions: [
          if (row.status == 'PENDING')
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'report'),
              child: Text(l10n.outflow_report),
            ),
          if (row.status == 'PENDING')
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'cancel'),
              child: Text(l10n.outflow_cancel),
            ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: row.code));
              if (dialog.mounted) Navigator.pop(dialog);
            },
            child: Text(l10n.outflow_copy),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'report') {
      await _report(row);
      return;
    }
    try {
      await _repo.cancel(_club, row.id);
      if (mounted) _refresh();
    } on AppException catch (error) {
      if (mounted) showLedgerFeedback(context, ledgerError(context, error));
    }
  }

  Future<void> _report(ClubBankOutflow row) async {
    var reference = row.reportedReference ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(dialog.l10n.outflow_report),
        content: TextFormField(
          initialValue: reference,
          maxLength: 100,
          decoration: InputDecoration(labelText: dialog.l10n.outflow_reference),
          onChanged: (value) => reference = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(dialog.l10n.outflow_close),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, reference.trim()),
            child: Text(dialog.l10n.outflow_save),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result.isEmpty) return;
    try {
      await _repo.report(_club, row.id, result);
      if (mounted) _refresh();
    } on AppException catch (error) {
      if (mounted) showLedgerFeedback(context, ledgerError(context, error));
    }
  }

  Future<void> _review(ClubBankDebit debit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ExpenseForm(club: _club, debit: debit),
    );
    if (mounted && ok == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(ledgerUpdateProvider, (_, next) {
      if (next.asData?.value.clubId == _club) _refresh();
    });
    return AlertDialog(
      title: Text(l10n.outflow_title),
      content: SizedBox(
        width: 560,
        height: 440,
        child: Column(
          children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(l10n.outflow_expenses)),
                ButtonSegment(value: true, label: Text(l10n.outflow_debits)),
              ],
              selected: {_debits},
              onSelectionChanged: (values) {
                _debits = values.first;
                _page = 1;
                _refresh();
              },
            ),
            Expanded(
              child: FutureBuilder<List<Object>>(
                future: _rows,
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final error = snapshot.error;
                  if (error != null) {
                    return Center(
                      child: Text(
                        error is AppException
                            ? ledgerError(context, error)
                            : l10n.ledger_load_failed,
                      ),
                    );
                  }
                  final rows = snapshot.data ?? [];
                  if (rows.isEmpty && _page == 1) {
                    return Center(child: Text(l10n.outflow_empty));
                  }
                  return Column(
                    children: [
                      Expanded(
                        child: ListView(
                          children: rows
                              .map(
                                (row) => switch (row) {
                                  ClubBankOutflow expense => ListTile(
                                    title: Text(expense.description),
                                    subtitle: Text(
                                      '${expense.code} · ${_status(context, expense.status)}',
                                    ),
                                    trailing: Text(
                                      ledgerAmount(context, expense.amount),
                                    ),
                                    onTap: () => _inspect(expense),
                                  ),
                                  ClubBankDebit debit => ListTile(
                                    title: Text(
                                      debit.description.isEmpty
                                          ? l10n.outflow_debits
                                          : debit.description,
                                    ),
                                    subtitle: Text(
                                      [
                                        _status(context, debit.status),
                                        if (debit.reason != null)
                                          _reason(context, debit.reason!),
                                        if (debit.reference != null)
                                          debit.reference!,
                                      ].join(' · '),
                                    ),
                                    trailing: Text(
                                      ledgerAmount(context, debit.amount),
                                    ),
                                    onTap: debit.status == 'MANUAL_CHECK'
                                        ? () => _review(debit)
                                        : null,
                                  ),
                                  _ => const SizedBox.shrink(),
                                },
                              )
                              .toList(),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: l10n.outflow_previous,
                            icon: const Icon(Icons.chevron_left),
                            onPressed: _page > 1
                                ? () {
                                    _page--;
                                    _refresh();
                                  }
                                : null,
                          ),
                          Text('$_page'),
                          IconButton(
                            tooltip: l10n.outflow_next,
                            icon: const Icon(Icons.chevron_right),
                            onPressed: rows.length == 50
                                ? () {
                                    _page++;
                                    _refresh();
                                  }
                                : null,
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          tooltip: l10n.com_refresh,
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.outflow_close)),
        if (!_debits)
          FilledButton(onPressed: _create, child: Text(l10n.outflow_create)),
      ],
    );
  }
}

String _status(BuildContext context, String state) => switch (state) {
  'MATCHED' => context.l10n.outflow_matched,
  'CANCELLED' => context.l10n.outflow_cancelled,
  'MANUAL_CHECK' => context.l10n.outflow_review,
  _ => context.l10n.outflow_pending,
};

String _reason(BuildContext context, String reason) => switch (reason) {
  'OUTFLOW_MISSING_CODE' => context.l10n.outflow_missing_code,
  'OUTFLOW_MULTIPLE_CODES' => context.l10n.outflow_multiple_codes,
  'OUTFLOW_NO_MATCH' => context.l10n.outflow_no_match,
  'REFERENCE_COLLISION' => context.l10n.outflow_reference_collision,
  _ => context.l10n.outflow_review,
};

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm({required this.club, this.debit});
  final String club;
  final ClubBankDebit? debit;

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  final _key = GlobalKey<FormState>();
  final _requestId = const Uuid().v4();
  final _description = TextEditingController();
  final _amount = TextEditingController();
  final _bank = TextEditingController();
  final _account = TextEditingController();
  final _recipient = TextEditingController();
  final _reason = TextEditingController();
  Session? _session;
  ClubExpenseCategory _category = ClubExpenseCategory.courtRent;
  _MatchMode _mode = _MatchMode.pending;
  String? _target;
  bool _busy = false;
  Future<List<({String id, String label})>>? _candidates;
  int _candidatePage = 1;

  @override
  void initState() {
    super.initState();
    if (widget.debit != null) _candidates = _loadCandidates();
  }

  Future<List<({String id, String label})>> _loadCandidates() async {
    final repo = ref.read(clubBankOutflowRepositoryProvider);
    final amount = widget.debit!.amount.minorUnits;
    if (_mode == _MatchMode.pending) {
      return (await repo.list(widget.club, _candidatePage))
          .where(
            (row) => row.status == 'PENDING' && row.amount.minorUnits == amount,
          )
          .map((row) => (id: row.id, label: '${row.description} · ${row.code}'))
          .toList();
    }
    return (await repo.expenseEntries(widget.club, _candidatePage))
        .where((row) => row.amount.minorUnits == amount)
        .map(
          (row) =>
              (id: row.id, label: '${row.description} · ${row.amount.decimal}'),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final field in [
      _description,
      _amount,
      _bank,
      _account,
      _recipient,
      _reason,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final l10n = context.l10n;
    final debit = widget.debit;
    final target = _target;
    if (debit != null && _mode != _MatchMode.newExpense && target == null) {
      showLedgerFeedback(context, l10n.outflow_choose);
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(clubBankOutflowRepositoryProvider);
    try {
      if (debit == null) {
        await repo.create(widget.club, (
          requestId: _requestId,
          amount: _amount.text.trim(),
          sessionId: _session?.id,
          category: _category,
          description: _description.text.trim(),
          bank: _bank.text.trim(),
          account: _account.text.trim(),
          recipient: _recipient.text.trim(),
        ));
      } else {
        await repo.confirm(
          widget.club,
          debit.id,
          reason: _reason.text.trim(),
          outflowId: _mode == _MatchMode.pending ? target : null,
          ledgerId: _mode == _MatchMode.existing ? target : null,
          category: _mode == _MatchMode.newExpense ? _category : null,
          description: _mode == _MatchMode.newExpense
              ? _description.text.trim()
              : null,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on AppException catch (error) {
      if (mounted) showLedgerFeedback(context, ledgerError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final creating = widget.debit == null;
    Widget field(
      TextEditingController control,
      String label, {
      bool numeric = false,
      int? limit,
    }) => TextFormField(
      controller: control,
      readOnly: _busy,
      keyboardType: numeric ? TextInputType.number : null,
      inputFormatters: numeric
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      maxLength: limit,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty ||
            control == _amount &&
                (BigInt.tryParse(text) ?? BigInt.zero) <= BigInt.zero ||
            control == _account && text.length < 5) {
          return l10n.outflow_invalid;
        }
        return null;
      },
    );

    return AlertDialog(
      title: Text(creating ? l10n.outflow_create : l10n.outflow_review),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!creating) ...[
                  Text(ledgerAmount(context, widget.debit!.amount)),
                  if (widget.debit!.reference case final reference?)
                    SelectableText(reference),
                  if (widget.debit!.description.isNotEmpty)
                    SelectableText(widget.debit!.description),
                  DropdownButtonFormField<_MatchMode>(
                    initialValue: _mode,
                    items: [
                      DropdownMenuItem(
                        value: _MatchMode.pending,
                        child: Text(l10n.outflow_link_pending),
                      ),
                      DropdownMenuItem(
                        value: _MatchMode.existing,
                        child: Text(l10n.outflow_link_ledger),
                      ),
                      DropdownMenuItem(
                        value: _MatchMode.newExpense,
                        child: Text(l10n.outflow_record_new),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (mode) {
                            if (mode == null) return;
                            setState(() {
                              _mode = mode;
                              _target = null;
                              _candidatePage = 1;
                              _candidates = mode == _MatchMode.newExpense
                                  ? null
                                  : _loadCandidates();
                            });
                          },
                  ),
                  if (_candidates != null)
                    FutureBuilder<List<({String id, String label})>>(
                      future: _candidates,
                      builder: (_, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const LinearProgressIndicator();
                        }
                        if (snapshot.hasError) {
                          return Text(l10n.ledger_load_failed);
                        }
                        final rows = snapshot.data ?? [];
                        return Column(
                          children: [
                            DropdownButtonFormField<String>(
                              key: ValueKey((_mode, _candidatePage)),
                              initialValue: _target,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: l10n.outflow_choose,
                              ),
                              items: rows
                                  .map(
                                    (row) => DropdownMenuItem(
                                      value: row.id,
                                      child: Text(
                                        row.label,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(() => _target = value),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: l10n.outflow_previous,
                                  icon: const Icon(Icons.chevron_left),
                                  onPressed: !_busy && _candidatePage > 1
                                      ? () => _changeCandidatePage(-1)
                                      : null,
                                ),
                                Text('$_candidatePage'),
                                IconButton(
                                  tooltip: l10n.outflow_next,
                                  icon: const Icon(Icons.chevron_right),
                                  onPressed: !_busy
                                      ? () => _changeCandidatePage(1)
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  field(_reason, l10n.outflow_reason, limit: 2000),
                ],
                if (creating || _mode == _MatchMode.newExpense) ...[
                  DropdownButtonFormField<ClubExpenseCategory>(
                    initialValue: _category,
                    items: [
                      DropdownMenuItem(
                        value: ClubExpenseCategory.courtRent,
                        child: Text(l10n.outflow_court),
                      ),
                      DropdownMenuItem(
                        value: ClubExpenseCategory.shuttle,
                        child: Text(l10n.outflow_shuttle),
                      ),
                      DropdownMenuItem(
                        value: ClubExpenseCategory.other,
                        child: Text(l10n.outflow_other),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _category = value);
                            }
                          },
                  ),
                  field(_description, l10n.outflow_description, limit: 1000),
                ],
                if (creating) ...[
                  field(_amount, l10n.outflow_amount, numeric: true, limit: 16),
                  field(_bank, l10n.outflow_bank, limit: 80),
                  field(
                    _account,
                    l10n.outflow_account,
                    numeric: true,
                    limit: 34,
                  ),
                  field(_recipient, l10n.outflow_recipient, limit: 100),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final selected = await pickLedgerSession(
                              context,
                              ref,
                              widget.club,
                              _session?.id,
                            );
                            if (mounted && selected != null) {
                              setState(() => _session = selected);
                            }
                          },
                    child: Text(_session?.title ?? l10n.ledger_pick_session),
                  ),
                  if (_session != null)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _session = null),
                      child: Text(l10n.ledger_remove_session),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.outflow_close),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(l10n.outflow_save),
        ),
      ],
    );
  }

  void _changeCandidatePage(int step) => setState(() {
    _target = null;
    _candidatePage += step;
    _candidates = _loadCandidates();
  });
}
