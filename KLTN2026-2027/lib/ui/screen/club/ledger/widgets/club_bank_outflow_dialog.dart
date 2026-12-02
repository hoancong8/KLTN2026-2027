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
import 'outflow_bank_selector.dart';

Future<void> showClubBankOutflows(
  BuildContext context,
  String club, {
  bool debits = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Outflows(club: club, debits: debits),
);

Future<void> showClubBankOutflowDetail(BuildContext context, String club, String id) =>
    showDialog<void>(context: context, builder: (_) => _Outflows(club: club, detailId: id));

enum _MatchMode { pending, existing, newExpense }

class _Outflows extends ConsumerStatefulWidget {
  const _Outflows({required this.club, this.debits = false, this.detailId});
  final bool debits;
  final String club;
  final String? detailId;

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

  Future<List<Object>> _load() async {
    final kind = _debits ? 'debits' : 'expenses';
    debugPrint('[ClubOutflow] load start club=$_club tab=$kind page=$_page');
    try {
      final List<Object> rows = _debits
          ? await _repo.debits(_club, _page)
          : await _repo.list(_club, _page);
      debugPrint(
        '[ClubOutflow] load success club=$_club tab=$kind count=${rows.length}',
      );
      for (final row in rows) {
        if (!_debits && row is! ClubBankOutflow ||
            _debits && row is! ClubBankDebit) {
          debugPrint(
            '[ClubOutflow] unexpected row type=${row.runtimeType} tab=$kind',
          );
        }
      }
      return rows;
    } catch (error, stackTrace) {
      debugPrint(
        '[ClubOutflow] load failed club=$_club tab=$kind error=$error\n$stackTrace',
      );
      rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    _debits = widget.debits;
    _rows = widget.detailId == null ? _load() : Future.value([]);
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    if (widget.detailId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final row = await _repo.get(_club, widget.detailId!);
          if (mounted) await _inspect(row);
        } on AppException catch (error) {
          if (mounted) showLedgerFeedback(context, ledgerError(context, error));
        } finally {
          if (mounted) Navigator.of(context).pop();
        }
      });
    }
  }

  void _refresh() => setState(() => _rows = _load());

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _inspect(ClubBankOutflow row) async {
    debugPrint(
      '[ClubOutflow] inspect tapped id=${row.id} status=${row.status} mounted=$mounted',
    );
    final l10n = context.l10n;
    String? payload;
    try {
      final bank = vietQrBankDirectory
          .where(
            (option) =>
                option.transferSupported &&
                (option.bin == row.bank.trim() ||
                    option.name.toLowerCase() == row.bank.trim().toLowerCase()),
          )
          .firstOrNull;
      final amount = row.amount.minorUnits ~/ BigInt.from(100);
      if (bank != null &&
          amount > BigInt.zero &&
          amount <= BigInt.parse('9007199254740991')) {
        payload = VietQrHelper.generatePayload(
          bankBin: bank.bin,
          accountNumber: row.account,
          amount: amount.toInt(),
          message: row.code,
        );
      }
      debugPrint(
        '[ClubOutflow] qr prepared id=${row.id} bankFound=${bank != null} hasPayload=${payload != null}',
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[ClubOutflow] qr failed id=${row.id} error=$error\n$stackTrace',
      );
    }
    debugPrint('[ClubOutflow] opening detail id=${row.id} mounted=$mounted');
    String? action;
    try {
      action = await showDialog<String>(
        context: context,
        builder: (dialog) {
          debugPrint('[ClubOutflow] detail built id=${row.id}');
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.receipt_long_outlined, color: context.colors.primary),
                AppSpacing.gapW8,
                Expanded(
                  child: Text(
                    row.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (payload != null && row.status == 'PENDING') ...[
                      Center(
                        child: Container(
                          padding: AppSpacing.allSm,
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: context.colors.border),
                          ),
                          child: QrImageView(
                            data: payload,
                            size: 180,
                            backgroundColor: AppColors.white,
                          ),
                        ),
                      ),
                      AppSpacing.gapH16,
                    ],
                    if (payload == null && row.status == 'PENDING') ...[
                      Container(
                        padding: AppSpacing.allSm,
                        decoration: BoxDecoration(
                          color: context.colors.warningContainer.withAlpha(50),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Không tạo được mã QR. Bạn vẫn có thể sao chép nội dung chuyển khoản bên dưới.',
                          style: AppTypography.bodySmall.colored(context.colors.warning),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      AppSpacing.gapH12,
                    ],
                    Card(
                      margin: EdgeInsets.zero,
                      elevation: 0,
                      color: context.colors.surfaceSubtle,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: context.colors.border),
                      ),
                      child: Padding(
                        padding: AppSpacing.allBase,
                        child: SelectableText(
                          '${l10n.outflow_bank}: ${row.bank}\n'
                          '${l10n.outflow_account}: ${row.account}\n'
                          '${l10n.outflow_recipient}: ${row.recipient}\n'
                          '${l10n.outflow_amount}: ${row.amount.decimal}\n'
                          'Nội dung chuyển khoản: ${row.code}',
                          style: AppTypography.bodyMedium,
                        ),
                      ),
                    ),
                    AppSpacing.gapH16,
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: row.code));
                        if (dialog.mounted) {
                          ScaffoldMessenger.of(dialog).showSnackBar(
                            const SnackBar(
                              content: Text('Đã sao chép nội dung chuyển khoản'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      label: Text(l10n.outflow_copy),
                    ),
                    if (row.status == 'PENDING') ...[
                      AppSpacing.gapH8,
                      OutlinedButton(
                        onPressed: () => Navigator.pop(dialog, 'cancel'),
                        child: Text(l10n.outflow_cancel),
                      ),
                    ],
                    AppSpacing.gapH8,
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: Text(l10n.outflow_close),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: const [],
          );
        },
      );
      debugPrint('[ClubOutflow] detail closed id=${row.id} action=$action');
    } catch (error, stackTrace) {
      debugPrint(
        '[ClubOutflow] detail failed id=${row.id} error=$error\n$stackTrace',
      );
      if (mounted) {
        showLedgerFeedback(
          context,
          'Không thể mở chi tiết phiếu chi. Vui lòng thử lại.',
        );
      }
      return;
    }
    if (!mounted || action == null) return;
    if (action != 'cancel') return;
    try {
      await _repo.cancel(_club, row.id);
      if (mounted) _refresh();
    } on AppException catch (error) {
      if (mounted) showLedgerFeedback(context, ledgerError(context, error));
    }
  }

  Future<void> _review(ClubBankDebit debit) async {
    debugPrint(
      '[ClubOutflow] debit review tapped id=${debit.id} status=${debit.status}',
    );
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
    if (widget.detailId != null) {
      return const Center(child: Text('Đang tải phiếu chi...'));
    }
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.account_balance_outlined, color: context.colors.primary),
          AppSpacing.gapW8,
          Expanded(child: Text(l10n.outflow_title)),
        ],
      ),
      content: SizedBox(
        width: 560,
        height: 480,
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
            AppSpacing.gapH12,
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
                                  ClubBankOutflow expense => Card(
                                    margin: AppSpacing.verticalXs,
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.account_balance_outlined,
                                      ),
                                      title: Text(expense.description),
                                      subtitle: Text(
                                        '${expense.code} · ${_status(context, expense.status)}',
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            ledgerAmount(
                                              context,
                                              expense.amount,
                                            ),
                                            style:
                                                AppTypography.bodyMedium.bold,
                                          ),
                                          const Icon(Icons.chevron_right),
                                        ],
                                      ),
                                      onTap: () => _inspect(expense),
                                    ),
                                  ),
                                  ClubBankDebit debit => Card(
                                    margin: AppSpacing.verticalXs,
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.receipt_long_outlined,
                                      ),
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
                                        style: AppTypography.bodyMedium.bold,
                                      ),
                                      onTap: debit.status == 'MANUAL_CHECK'
                                          ? () => _review(debit)
                                          : null,
                                    ),
                                  ),
                                  _ => const SizedBox.shrink(),
                                },
                              )
                              .toList(),
                        ),
                      ),
                      AppSpacing.gapH8,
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
                          Text('$_page', style: AppTypography.labelLarge),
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
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.outflow_close),
        ),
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
  VietQrBankOption? _bank;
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
          bank: _bank!.name,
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
                  AppSpacing.gapH12,
                  OutflowBankSelector(
                    value: _bank,
                    onChanged: _busy
                        ? null
                        : (bank) => setState(() => _bank = bank),
                  ),
                  AppSpacing.gapH12,
                  TextFormField(
                    controller: _account,
                    readOnly: _busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 34,
                    decoration: InputDecoration(
                      labelText: l10n.outflow_account,
                      prefixIcon: const Icon(Icons.credit_card_rounded),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty || text.length < 5) {
                        return l10n.outflow_invalid;
                      }
                      return null;
                    },
                  ),
                  AppSpacing.gapH12,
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
