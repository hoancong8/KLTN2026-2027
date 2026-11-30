import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/provider/localization_provider.dart';

class SessionEarlyBookingSettings extends StatefulWidget {
  final bool enabled;
  final int initialMinutes;
  final DateTime deadline;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<int?> onMinutes;

  const SessionEarlyBookingSettings({super.key, required this.enabled, required this.initialMinutes,
    required this.deadline, required this.onEnabled, required this.onMinutes});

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
    final minutes = _minutes;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.early_booking_title),
        subtitle: Text(l10n.early_booking_description),
        value: widget.enabled,
        onChanged: (value) {
          widget.onEnabled(value);
          if (value) widget.onMinutes(_minutes);
        },
      ),
      if (widget.enabled) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextFormField(
            controller: _controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.early_booking_duration),
            onChanged: (_) => _changed(),
            validator: (_) {
              final value = _minutes;
              if (value == null) return l10n.early_booking_invalid;
              if (!DateTime.now().add(Duration(minutes: value)).isBefore(widget.deadline)) {
                return l10n.early_booking_deadline;
              }
              return null;
            },
          )),
          const SizedBox(width: 12),
          DropdownButton<int>(
            value: _multiplier,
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
        ]),
        if (minutes != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${l10n.early_booking_estimated} ${DateFormat('HH:mm dd/MM/yyyy').format(DateTime.now().add(Duration(minutes: minutes)))}'),
          ),
      ],
    ]);
  }
}
