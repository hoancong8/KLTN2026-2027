// lib/ui/screen/club/widgets/create_session_dialog.dart

import 'package:flutter/material.dart';
import '../../../../app/provider/localization_provider.dart';
import 'session_shortage_settings.dart';
import 'session_advance_settings.dart';
import 'session_early_booking_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import '../../../../app/provider.dart';
import '../../../../domain/entities/club/club_detail.dart';
import '../../../../domain/usecases/session/session_usecases.dart';
import '../../club_detail/club_detail_vm/club_detail_state.dart';
import '../../club_detail/club_detail_vm/club_detail_vm.dart';
import '../session_vm/club_sessions_vm.dart';

class CreateSessionDialog extends ConsumerStatefulWidget {
  final String clubId;
  final String clubName;

  const CreateSessionDialog({
    super.key,
    required this.clubId,
    required this.clubName,
  });

  static Future<String?> show(BuildContext context, {required String clubId, required String clubName}) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateSessionDialog(clubId: clubId, clubName: clubName),
    );
  }

  @override
  ConsumerState<CreateSessionDialog> createState() => _CreateSessionDialogState();
}

class _CreateSessionDialogState extends ConsumerState<CreateSessionDialog> {
  AppThemeColors get colors => context.colors;
  bool _advanceEnabled = false;
  bool _earlyBookingEnabled = false;
  int? _earlyBookingMinutes = 60;
  int? _advanceAmount;
  int _minimumPlayers = 4;
  int _playersPerTeam = 2;
  int _shortageCheckMinutes = 120;
  final _formKey = GlobalKey<FormState>();
  final _titleCtl = TextEditingController();
  final _courtLocationCtl = TextEditingController();
  final _rentalCostCtl = TextEditingController(text: '300.000');

  DateTime _startTime = DateTime.now().add(const Duration(days: 1, hours: 2)).copyWith(minute: 0, second: 0);
  DateTime _endTime = DateTime.now().add(const Duration(days: 1, hours: 4)).copyWith(minute: 0, second: 0);
  late DateTime _deadlineBooking;
  int _courtCount = 2;
  int _targetPlayerPerCourt = 6;
  bool _isSubmitting = false;
  String? _address;
  double? _latitude;
  double? _longitude;
  bool _hasAppliedClubDefaults = false;
  bool _locationEditedByUser = false;
  bool _courtCountEditedByUser = false;
  bool _rentalCostEditedByUser = false;

  int get _maxPlayers => _courtCount * _targetPlayerPerCourt;

  String _formatCost(double cost) {
    return NumberFormat('#,###', 'vi_VN').format(cost.toInt()).replaceAll(',', '.');
  }

  void _applyClubDefaults(ClubDetail club, {bool notify = true}) {
    void apply() {
      _hasAppliedClubDefaults = true;
      if (!_locationEditedByUser) {
        final venueName = club.fixedVenueName?.trim() ?? '';
        final fixedAddress = club.fixedAddress?.trim() ?? '';
        final displayLocation = venueName.isNotEmpty ? venueName : fixedAddress;
        if (_courtLocationCtl.text.trim().isEmpty && displayLocation.isNotEmpty) {
          _courtLocationCtl.text = displayLocation;
        }
        if ((_address == null || _address!.isEmpty) && fixedAddress.isNotEmpty) {
          _address = fixedAddress;
        }
        if (_latitude == null && _longitude == null && club.lat != null && club.lng != null) {
          _latitude = club.lat;
          _longitude = club.lng;
        }
      }
      if (!_courtCountEditedByUser && club.courtCount > 0) {
        _courtCount = club.courtCount.clamp(1, 10);
      }
      if (!_rentalCostEditedByUser && club.courtRentalCost > 0) {
        _rentalCostCtl.text = _formatCost(club.courtRentalCost);
      }
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  @override
  void initState() {
    super.initState();
    final defaults = ref.read(clubScheduleDefaultsProvider(widget.clubId));
    _courtCount = (defaults.courtCount > 0 ? defaults.courtCount : 2).clamp(1, 10);
    final effectiveCost = defaults.courtRentalCost > 0 ? defaults.courtRentalCost : 300000.0;

    _titleCtl.text = 'Buổi sinh hoạt ${widget.clubName}';
    _courtLocationCtl.text = '';
    _rentalCostCtl.text = _formatCost(effectiveCost);
    _deadlineBooking = _startTime.subtract(const Duration(hours: 2));

    final initialClub = ref.read(clubDetailViewModelProvider(widget.clubId)).club;
    if (initialClub != null) {
      _applyClubDefaults(initialClub, notify: false);
    }
  }

  @override
  void dispose() {
    _titleCtl.dispose();
    _courtLocationCtl.dispose();
    _rentalCostCtl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final initialDate = isStart ? _startTime : _endTime;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (time == null || !mounted) return;

    setState(() {
      final newDt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      if (isStart) {
        _startTime = newDt;
        if (_endTime.isBefore(_startTime)) {
          _endTime = _startTime.add(const Duration(hours: 2));
        }
        _deadlineBooking = _startTime.subtract(const Duration(hours: 2));
      } else {
        _endTime = newDt;
      }
    });
  }

  Future<void> _pickDeadline() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _deadlineBooking.isBefore(DateTime.now()) ? DateTime.now() : _deadlineBooking,
      firstDate: DateTime.now(),
      lastDate: _startTime,
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadlineBooking),
    );
    if (time == null || !mounted) return;

    final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isAfter(_startTime)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Hạn chốt phải trước giờ bắt đầu buổi chơi!'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _deadlineBooking = picked);
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_endTime.isBefore(_startTime) || _endTime.isAtSameMomentAs(_startTime)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Giờ kết thúc phải sau giờ bắt đầu!'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_deadlineBooking.isAfter(_startTime)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Hạn chốt giữ chỗ phải trước giờ bắt đầu!'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final vm = ref.read(clubSessionsViewModelProvider(widget.clubId).notifier);
    final costStr = _rentalCostCtl.text.replaceAll('.', '').replaceAll(',', '').replaceAll(' ', '');
    final cost = double.tryParse(costStr) ?? 0.0;

    final courtLocation = _courtLocationCtl.text.trim();
    final sessionId = await vm.createSession(
      CreateSessionParams(
        clubId: widget.clubId,
        title: _titleCtl.text.trim(),
        startTime: _startTime,
        endTime: _endTime,
        courtLocation: courtLocation,
        address: (_address != null && _address!.isNotEmpty) ? _address : courtLocation,
        lat: _latitude,
        lng: _longitude,
        courtCount: _courtCount,
        playersPerTeam: _playersPerTeam,
        targetPlayerPerCourt: _targetPlayerPerCourt,
        maxPlayers: _maxPlayers,
        minimumPlayers: _minimumPlayers,
        shortageCheckMinutes: _shortageCheckMinutes,
        advanceEnabled: _advanceEnabled,
        advanceAmount: _advanceAmount,
        earlyBookingEnabled: _earlyBookingEnabled,
        earlyBookingMinutes: _earlyBookingEnabled ? _earlyBookingMinutes : null,
        deadlineBooking: _deadlineBooking,
        courtRentalCost: cost,
      ),
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (sessionId != null) {
        Navigator.of(context).pop(sessionId);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Tạo buổi chơi thành công!'),
            backgroundColor: colors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final clubDetailState = ref.watch(clubDetailViewModelProvider(widget.clubId));
    ref.listen<ClubDetailState>(clubDetailViewModelProvider(widget.clubId), (_, next) {
      final club = next.club;
      if (!_hasAppliedClubDefaults && club != null) {
        _applyClubDefaults(club);
      }
    });
    if (!_hasAppliedClubDefaults && clubDetailState.club != null) {
      final loadedClub = clubDetailState.club!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_hasAppliedClubDefaults) {
          _applyClubDefaults(loadedClub);
        }
      });
    }

    return Dialog(
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: AppSpacing.allLg,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: AppRadius.borderSm,
                      ),
                      child: Icon(Icons.sports_tennis_rounded, color: colors.primary, size: 24),
                    ),
                    AppSpacing.gapW12,
                    Expanded(
                      child: Text(
                        'Khởi Tạo Buổi Chơi',
                        style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.textMuted),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Tên buổi chơi
                _buildLabel('Tên buổi chơi *'),
                TextFormField(
                  controller: _titleCtl,
                  decoration: _inputDecoration(hint: 'VD: Buổi chơi giao lưu thứ 4'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên buổi chơi' : null,
                ),
                AppSpacing.gapH12,

                // Địa điểm sân
                _buildLabel('Địa điểm sân cầu lông *'),
                TextFormField(
                  controller: _courtLocationCtl,
                  onChanged: (_) => _locationEditedByUser = true,
                  decoration: _inputDecoration(
                    hint: 'VD: Sân Cầu Lông Cầu Giấy, Hà Nội',
                    prefixIcon: Icons.location_on_outlined,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập địa điểm' : null,
                ),
                AppSpacing.gapH12,

                // Giờ bắt đầu & Kết thúc
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Bắt đầu'),
                          InkWell(
                            onTap: () => _pickDateTime(isStart: true),
                            borderRadius: AppRadius.button,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                border: Border.all(color: colors.inputBorder),
                                borderRadius: AppRadius.button,
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.access_time_rounded, size: 18, color: colors.textMuted),
                                  AppSpacing.gapW8,
                                  Expanded(
                                    child: Text(
                                      DateFormat('HH:mm - dd/MM').format(_startTime),
                                      style: AppTypography.bodySmall.bold.colored(colors.textPrimary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapW12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Kết thúc'),
                          InkWell(
                            onTap: () => _pickDateTime(isStart: false),
                            borderRadius: AppRadius.button,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                border: Border.all(color: colors.inputBorder),
                                borderRadius: AppRadius.button,
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.access_time_filled_rounded, size: 18, color: colors.textMuted),
                                  AppSpacing.gapW8,
                                  Expanded(
                                    child: Text(
                                      DateFormat('HH:mm - dd/MM').format(_endTime),
                                      style: AppTypography.bodySmall.bold.colored(colors.textPrimary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapH12,

                // Hạn chốt giữ chỗ
                _buildLabel('Hạn chốt giữ chỗ (Tự động khóa đăng ký)'),
                InkWell(
                  onTap: _pickDeadline,
                  borderRadius: AppRadius.button,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.inputBorder),
                      borderRadius: AppRadius.button,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 18, color: colors.warning),
                        AppSpacing.gapW8,
                        Expanded(
                          child: Text(
                            DateFormat('HH:mm - dd/MM/yyyy').format(_deadlineBooking),
                            style: AppTypography.bodySmall.bold.colored(colors.textPrimary),
                          ),
                        ),
                        Text(
                          'Thay đổi',
                          style: AppTypography.labelSmall.bold.colored(colors.primary),
                        ),
                      ],
                    ),
                  ),
                ),
                AppSpacing.gapH12,

                // Số lượng sân & Số người / sân
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Số lượng sân'),
                          DropdownButtonFormField<int>(
                            key: ValueKey('dialog_court_count_$_courtCount'),
                            initialValue: _courtCount.clamp(1, 10),
                            decoration: _inputDecoration(),
                            items: List.generate(10, (i) => i + 1).map((c) {
                              return DropdownMenuItem(value: c, child: Text('$c sân'));
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _courtCountEditedByUser = true;
                                  _courtCount = val;
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapW12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Số người / sân'),
                          DropdownButtonFormField<int>(
                            initialValue: _targetPlayerPerCourt,
                            decoration: _inputDecoration(),
                            items: [4, 5, 6, 7, 8].map((p) {
                              return DropdownMenuItem(value: p, child: Text('$p người'));
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _targetPlayerPerCourt = val);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapH8,

                // Max Players Auto-Calculation Callout
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: AppRadius.borderSm,
                    border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: colors.primary),
                      AppSpacing.gapW8,
                      Expanded(
                        child: Text(
                          'Số người tối đa: $_maxPlayers người chính thức',
                          style: AppTypography.bodySmall.bold.colored(colors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapH12,

                SessionEarlyBookingSettings(
                  enabled: _earlyBookingEnabled,
                  initialMinutes: 60,
                  deadline: _deadlineBooking,
                  onEnabled: (value) => setState(() => _earlyBookingEnabled = value),
                  onMinutes: (value) => _earlyBookingMinutes = value,
                ),
                AppSpacing.gapH12,
                SessionAdvanceSettings(
                  enabled: _advanceEnabled,
                  dynamicFee: ref.watch(clubFeeRuleProvider(widget.clubId)).asData?.value.isDynamic ?? true,
                  initialAmount: _advanceAmount,
                  onEnabled: (value) => setState(() => _advanceEnabled = value),
                  onAmount: (value) => _advanceAmount = value,
                ),
                DropdownButtonFormField<int>(
                  initialValue: _playersPerTeam,
                  decoration: _inputDecoration().copyWith(labelText: context.l10n.session_match_mode),
                  items: [
                    DropdownMenuItem(value: 1, child: Text(context.l10n.session_match_singles)),
                    DropdownMenuItem(value: 2, child: Text(context.l10n.session_match_doubles)),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      if (_minimumPlayers == _playersPerTeam * 2 || _minimumPlayers < value * 2) {
                        _minimumPlayers = value * 2;
                      }
                      _playersPerTeam = value;
                    });
                  },
                ),
                AppSpacing.gapH12,
                SessionShortageSettings(
              key: ValueKey(_playersPerTeam),
              capacity: _maxPlayers,
              minimumPlayers: _minimumPlayers,
              minimumAllowed: _playersPerTeam * 2,
              checkMinutes: _shortageCheckMinutes,
              onMinimumChanged: (value) => _minimumPlayers = value,
              onCheckChanged: (value) => _shortageCheckMinutes = value,
            ),
            // Court Rental Cost (An neu CLB dung phi co dinh)
                Builder(
                  builder: (context) {
                    final feeRuleAsync = ref.watch(clubFeeRuleProvider(widget.clubId));
                    final isDynamic = feeRuleAsync.asData?.value.isDynamic ?? true;
                    if (!isDynamic) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLabel('Tổng chi phí thuê sân (VNĐ)'),
                        TextFormField(
                          controller: _rentalCostCtl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _rentalCostEditedByUser = true,
                          decoration: _inputDecoration(
                            hint: '300.000',
                            suffixText: 'VNĐ',
                            prefixIcon: Icons.payments_outlined,
                          ),
                        ),
                        AppSpacing.gapH4,
                        Text(
                          'CLB chia thực tế: tiền thuê sân sẽ được cộng với tiền cầu và phụ phí để chia đều cuối buổi.',
                          style: AppTypography.bodySmall.colored(colors.textMuted),
                        ),
                      ],
                    );
                  },
                ),
                AppSpacing.gapH24,

                // Submit Button
                ElevatedButton(
                  onPressed: _isSubmitting ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
                        )
                      : const Text('Tạo buổi chơi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: AppTypography.labelSmall.bold.colored(colors.textPrimary)),
    );
  }

  InputDecoration _inputDecoration({String? hint, String? suffixText, IconData? prefixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTypography.bodySmall.colored(colors.textMuted),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: colors.textMuted) : null,
      suffixText: suffixText,
      suffixStyle: AppTypography.bodySmall.bold.colored(colors.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(borderRadius: AppRadius.button, borderSide: BorderSide(color: colors.inputBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: AppRadius.button, borderSide: BorderSide(color: colors.inputBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: AppRadius.button, borderSide: BorderSide(color: colors.primary, width: 1.5)),
    );
  }
}
