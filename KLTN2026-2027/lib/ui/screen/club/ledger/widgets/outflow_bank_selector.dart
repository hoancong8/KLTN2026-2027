import 'package:flutter/material.dart';

import '../../../../../app/consts/vietqr_bank_directory.dart';
import '../../../../../app/provider/localization_provider.dart';

class OutflowBankSelector extends StatelessWidget {
  const OutflowBankSelector({super.key, required this.value, required this.onChanged});

  final VietQrBankOption? value;
  final ValueChanged<VietQrBankOption?>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<VietQrBankOption>(
    initialValue: value,
    isExpanded: true,
    menuMaxHeight: 420,
    decoration: InputDecoration(
      labelText: context.l10n.outflow_bank,
      prefixIcon: const Icon(Icons.account_balance_rounded),
    ),
    items: vietQrBankDirectory
        .where((bank) => bank.transferSupported)
        .map((bank) => DropdownMenuItem<VietQrBankOption>(
          value: bank,
          child: Text(
            bank.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ))
        .toList(),
    onChanged: onChanged,
    validator: (bank) => bank == null || !bank.transferSupported ? context.l10n.payment_bank_select : null,
  );
}
