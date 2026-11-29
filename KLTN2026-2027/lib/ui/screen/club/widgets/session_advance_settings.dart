import 'package:flutter/material.dart';
import '../../../../app/provider/localization_provider.dart';
import '../../../../app/theme/theme.dart';

class SessionAdvanceSettings extends StatelessWidget {
  const SessionAdvanceSettings({
    super.key,
    required this.enabled,
    required this.dynamicFee,
    required this.initialAmount,
    required this.onEnabled,
    required this.onAmount,
  });

  final bool enabled, dynamicFee;
  final int? initialAmount;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<int?> onAmount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.cardBorder),
        boxShadow: context.isDark ? AppShadows.none : AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.payments_outlined,
                color: colors.primary,
                size: 20,
              ),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  l10n.advance_enable,
                  style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                ),
              ),
              Switch.adaptive(
                value: enabled,
                activeColor: colors.primary,
                onChanged: onEnabled,
              ),
            ],
          ),
          AppSpacing.gapH4,
          Text(
            l10n.advance_optional,
            style: AppTypography.bodySmall.colored(colors.textSecondary),
          ),
          if (enabled && dynamicFee) ...[
            AppSpacing.gapH12,
            TextFormField(
              initialValue: initialAmount?.toString(),
              style: AppTypography.bodyMedium.colored(colors.textPrimary),
              decoration: InputDecoration(
                labelText: l10n.advance_amount,
              ),
              keyboardType: TextInputType.number,
              onChanged: (value) => onAmount(int.tryParse(value.trim())),
              validator: (value) {
                final amount = int.tryParse(value?.trim() ?? '');
                return amount == null || amount <= 0 || amount > 9999999999999
                    ? l10n.advance_valid_amount
                    : null;
              },
            ),
          ],
        ],
      ),
    );
  }
}
