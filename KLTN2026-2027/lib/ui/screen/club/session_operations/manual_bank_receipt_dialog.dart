import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/provider/localization_provider.dart';
import '../../../../app/utils/exception_ext.dart';
import '../../../../domain/entities/session/session_settlement.dart';
import '../../../../domain/exceptions/app_exception.dart';

Future<void> showManualBankReceipt(
  BuildContext context,
  MemberSettlementFee fee,
  int amount,
  Future<void> Function(String, int) confirm,
) => showDialog<void>(
  context: context,
  builder: (_) =>
      _ManualBankReceiptDialog(fee: fee, amount: amount, confirm: confirm),
);

class _ManualBankReceiptDialog extends StatefulWidget {
  const _ManualBankReceiptDialog({
    required this.fee,
    required this.amount,
    required this.confirm,
  });
  final MemberSettlementFee fee;
  final int amount;
  final Future<void> Function(String, int) confirm;

  @override
  State<_ManualBankReceiptDialog> createState() =>
      _ManualBankReceiptDialogState();
}

class _ManualBankReceiptDialogState extends State<_ManualBankReceiptDialog> {
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.confirm(widget.fee.userId, widget.amount);
      if (mounted) Navigator.pop(context);
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _error = error.getDisplayMessage(context.l10n));
      }
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.error_system_retry);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final amount = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    ).format(widget.amount);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(l10n.settlement_confirm_bank),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.fee.fullName),
                Text(l10n.settlement_bank_confirm_amount(amount)),
                const SizedBox(height: 12),
                Text(l10n.settlement_bank_instructions),
                if (_error case final error?) Text(error),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(l10n.com_cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.com_confirm),
          ),
        ],
      ),
    );
  }
}
