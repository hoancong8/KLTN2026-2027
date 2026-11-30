import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/provider/localization_provider.dart';
import '../../../../app/theme/theme.dart';

class SessionEarlyBookingSettings extends StatefulWidget {
  final bool enabled;
  final int initialMinutes;
  final DateTime deadline;
  final DateTime? startedAt;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<int?> onMinutes;

  const SessionEarlyBookingSettings({
    super.key,
    required this.enabled,
    required this.initialMinutes,
    required this.deadline,
    this.startedAt,
    required this.onEnabled,
    required this.onMinutes,
  });

  @override
  State<SessionEarlyBookingSettings> createState() => _SessionEarlyBookingSettingsState();
}

class _SessionEarlyBookingSettingsState extends State<SessionEarlyBookingSettings> {
  late final TextEditingController _controller;
  int _multiplier = 1;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialMinutes.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _minutes {
    final amount = int.tryParse(_controller.text);
    if (amount == null || amount <= 0 || amount > 525600 ~/ _multiplier) return null;
    return amount * _multiplier;
  }

  void _changed() {
    widget.onMinutes(_minutes);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final minutes = _minutes;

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
                Icons.bookmark_added_outlined,
                color: colors.primary,
                size: 20,
              ),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  l10n.early_booking_title,
                  style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                ),
              ),
              Switch.adaptive(
                value: widget.enabled,
                activeColor: colors.primary,
                onChanged: (value) {
                  widget.onEnabled(value);
                  if (value) widget.onMinutes(_minutes);
                },
              ),
            ],
          ),
          AppSpacing.gapH4,
          Text(
            l10n.early_booking_description,
            style: AppTypography.bodySmall.colored(colors.textSecondary),
          ),
          if (widget.enabled) ...[
            AppSpacing.gapH12,
            Text(l10n.early_booking_from_creation, style: AppTypography.bodySmall.colored(colors.textSecondary)),
            AppSpacing.gapH8,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    style: AppTypography.bodyMedium.colored(colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: l10n.early_booking_duration,
                    ),
                    onChanged: (_) => _changed(),
                    validator: (_) {
                      final value = _minutes;
                      if (value == null) return l10n.early_booking_invalid;
                      if (!(widget.startedAt ?? DateTime.now()).add(Duration(minutes: value)).isBefore(widget.deadline)) {
                        return l10n.early_booking_deadline;
                      }
                      return null;
                    },
                  ),
                ),
                AppSpacing.gapW12,
                DropdownButtonHideUnderline(
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: colors.inputFill,
                      borderRadius: AppRadius.button,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Center(
                      child: DropdownButton<int>(
                        value: _multiplier,
                        dropdownColor: colors.cardBackground,
                        style: AppTypography.bodyMedium.colored(colors.textPrimary),
                        items: [
                          DropdownMenuItem(value: 1, child: Text(l10n.early_booking_minutes)),
                          DropdownMenuItem(value: 60, child: Text(l10n.early_booking_hours)),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          _multiplier = value;
                          _changed();
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (minutes != null) ...[
              AppSpacing.gapH12,
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.access_time_rounded, size: 16, color: colors.primary),
                    AppSpacing.gapW8,
                    Expanded(
                      child: Text(
                        widget.startedAt != null && !widget.startedAt!.add(Duration(minutes: minutes)).isAfter(DateTime.now())
                            ? l10n.early_booking_opens_now
                            : '${l10n.early_booking_estimated} ${DateFormat('HH:mm dd/MM/yyyy').format((widget.startedAt ?? DateTime.now()).add(Duration(minutes: minutes)))}',
                        style: AppTypography.bodySmall.bold.colored(colors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
