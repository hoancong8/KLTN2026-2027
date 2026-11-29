import 'package:flutter/material.dart';
import '../../../../app/provider/localization_provider.dart';
import '../../../../app/theme/theme.dart';

class SessionShortageSettings extends StatefulWidget {
  const SessionShortageSettings({
    super.key,
    required this.capacity,
    required this.minimumPlayers,
    required this.checkMinutes,
    required this.onMinimumChanged,
    required this.onCheckChanged,
    this.minimumAllowed = 4,
    this.asCard = true,
  });

  final int capacity;
  final int minimumPlayers;
  final int minimumAllowed;
  final int checkMinutes;
  final ValueChanged<int> onMinimumChanged;
  final ValueChanged<int> onCheckChanged;
  final bool asCard;

  @override
  State<SessionShortageSettings> createState() => _SessionShortageSettingsState();
}

class _SessionShortageSettingsState extends State<SessionShortageSettings> {
  late final TextEditingController _minController;
  late final TextEditingController _leadController;

  static const _minutePresets = [
    (30, '30p'),
    (60, '1h'),
    (120, '2h'),
    (180, '3h'),
    (1440, '1 ngày'),
  ];

  @override
  void initState() {
    super.initState();
    _minController = TextEditingController(
      text: widget.minimumPlayers > 0 ? widget.minimumPlayers.toString() : '',
    );
    _leadController = TextEditingController(
      text: widget.checkMinutes > 0 ? widget.checkMinutes.toString() : '',
    );
  }

  @override
  void didUpdateWidget(SessionShortageSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.minimumPlayers != oldWidget.minimumPlayers) {
      final current = int.tryParse(_minController.text);
      if (current != widget.minimumPlayers) {
        _minController.text = widget.minimumPlayers > 0 ? widget.minimumPlayers.toString() : '';
      }
    }
    if (widget.checkMinutes != oldWidget.checkMinutes) {
      final current = int.tryParse(_leadController.text);
      if (current != widget.checkMinutes) {
        _leadController.text = widget.checkMinutes > 0 ? widget.checkMinutes.toString() : '';
      }
    }
  }

  @override
  void dispose() {
    _minController.dispose();
    _leadController.dispose();
    super.dispose();
  }

  Widget _buildContent(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final currentMinutes = int.tryParse(_leadController.text) ?? widget.checkMinutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.35),
            borderRadius: AppRadius.borderSm,
            border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  l10n.session_shortage_helper_info,
                  style: AppTypography.bodySmall.colored(colors.textSecondary),
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapH16,
        TextFormField(
          controller: _minController,
          style: AppTypography.bodyMedium.colored(colors.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.session_shortage_minimum,
            hintText: '${widget.minimumAllowed}',
            prefixIcon: Icon(Icons.groups_outlined, color: colors.primary, size: 20),
            suffixText: 'người',
            helperText: 'Tối thiểu: ${widget.minimumAllowed} người • Sức chứa: ${widget.capacity} người',
            helperStyle: AppTypography.labelSmall.colored(colors.textMuted),
            filled: true,
            fillColor: colors.inputFill,
            border: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.inputBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.inputBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.primary, width: 1.5),
            ),
          ),
          keyboardType: TextInputType.number,
          onChanged: (text) => widget.onMinimumChanged(int.tryParse(text) ?? 0),
          validator: (text) {
            final count = int.tryParse(text ?? '');
            return count == null || count < widget.minimumAllowed || count > widget.capacity
                ? l10n.session_shortage_invalid_minimum
                : null;
          },
        ),
        AppSpacing.gapH16,
        TextFormField(
          controller: _leadController,
          style: AppTypography.bodyMedium.colored(colors.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.session_shortage_lead,
            hintText: '120',
            prefixIcon: Icon(Icons.schedule_rounded, color: colors.primary, size: 20),
            suffixText: 'phút',
            helperText: 'Thời gian hệ thống kiểm tra và phát thông báo trước giờ chơi',
            helperStyle: AppTypography.labelSmall.colored(colors.textMuted),
            filled: true,
            fillColor: colors.inputFill,
            border: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.inputBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.inputBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: AppRadius.borderSm,
              borderSide: BorderSide(color: colors.primary, width: 1.5),
            ),
          ),
          keyboardType: TextInputType.number,
          onChanged: (text) {
            final minutes = int.tryParse(text) ?? 0;
            widget.onCheckChanged(minutes);
            setState(() {});
          },
          validator: (text) {
            final minutes = int.tryParse(text ?? '');
            return minutes == null || minutes < 1 || minutes > 2147483647
                ? l10n.session_shortage_invalid_lead
                : null;
          },
        ),
        AppSpacing.gapH8,
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _minutePresets.map((preset) {
            final minutes = preset.$1;
            final label = preset.$2;
            final isSelected = currentMinutes == minutes;
            return ChoiceChip(
              label: Text(label),
              selected: isSelected,
              showCheckmark: false,
              labelStyle: AppTypography.labelSmall.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.white : colors.textSecondary,
              ),
              selectedColor: colors.primary,
              backgroundColor: colors.surfaceSubtle,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected ? colors.primary : colors.cardBorder,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) {
                _leadController.text = minutes.toString();
                widget.onCheckChanged(minutes);
                setState(() {});
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.asCard) {
      return _buildContent(context);
    }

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
                Icons.notifications_active_outlined,
                color: colors.primary,
                size: 20,
              ),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  l10n.session_shortage_settings,
                  style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                ),
              ),
            ],
          ),
          AppSpacing.gapH4,
          Text(
            l10n.session_shortage_dialog_subtitle,
            style: AppTypography.bodySmall.colored(colors.textMuted),
          ),
          AppSpacing.gapH12,
          _buildContent(context),
        ],
      ),
    );
  }
}
