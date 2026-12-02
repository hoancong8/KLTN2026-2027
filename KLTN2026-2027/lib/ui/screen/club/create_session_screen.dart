// lib/ui/screen/club/create_session_screen.dart

import 'package:flutter/material.dart';
import '../../../app/provider/localization_provider.dart';
import 'widgets/session_shortage_settings.dart';
import 'widgets/session_advance_settings.dart';
import 'widgets/session_early_booking_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import '../../../widget/responsive_layout.dart';
import '../../../app/provider.dart';
import '../../../domain/entities/club/club_detail.dart';
import '../../../domain/usecases/session/session_usecases.dart';
import '../club_detail/club_detail_vm/club_detail_state.dart';
import '../club_detail/club_detail_vm/club_detail_vm.dart';
import 'session_vm/club_sessions_vm.dart';
import 'widgets/map_location_picker_sheet.dart';

class CreateSessionScreen extends ConsumerStatefulWidget {
  final String clubId;
  final String clubName;

  const CreateSessionScreen({
    super.key,
    required this.clubId,
    required this.clubName,
  });

  @override
  ConsumerState<CreateSessionScreen> createState() => _CreateSessionScreenState();
}

class _CreateSessionScreenState extends ConsumerState<CreateSessionScreen> {
  AppThemeColors get colors => context.colors;
  bool _advanceEnabled = false;
  bool _earlyBookingEnabled = false;
  int? _earlyBookingMinutes = 60;
  int? _advanceAmount;
  int _minimumPlayers = 4;
  int _playersPerTeam = 2;
  int _shortageCheckMinutes = 120;
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleCtl;
  late final TextEditingController _courtNameCtl;
  late final TextEditingController _addressCtl;
  late final TextEditingController _rentalCostCtl;

  double? _latitude;
  double? _longitude;

  DateTime _startTime = DateTime.now().add(const Duration(days: 1, hours: 2)).copyWith(minute: 0, second: 0);
  DateTime _endTime = DateTime.now().add(const Duration(days: 1, hours: 4)).copyWith(minute: 0, second: 0);
  late DateTime _deadlineBooking;
  int _courtCount = 2;
  int _targetPlayerPerCourt = 6;
  bool _isSubmitting = false;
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
        final address = club.fixedAddress?.trim() ?? '';
        if (_courtNameCtl.text.trim().isEmpty && venueName.isNotEmpty) {
          _courtNameCtl.text = venueName;
        }
        if (_addressCtl.text.trim().isEmpty && address.isNotEmpty) {
          _addressCtl.text = address;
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

    _titleCtl = TextEditingController(text: 'Buổi sinh hoạt ${widget.clubName}');
    _courtNameCtl = TextEditingController();
    _addressCtl = TextEditingController();
    _rentalCostCtl = TextEditingController(text: _formatCost(effectiveCost));
    _deadlineBooking = _startTime.subtract(const Duration(hours: 2));

    final initialClub = ref.read(clubDetailViewModelProvider(widget.clubId)).club;
    if (initialClub != null) {
      _applyClubDefaults(initialClub, notify: false);
    }
  }

  @override
  void dispose() {
    _titleCtl.dispose();
    _courtNameCtl.dispose();
    _addressCtl.dispose();
    _rentalCostCtl.dispose();
    super.dispose();
  }

  Future<void> _openMapPicker() async {
    final result = await MapLocationPickerSheet.show(
      context,
      initialVenueName: _courtNameCtl.text.trim(),
      initialAddress: _addressCtl.text.trim(),
      initialLat: _latitude,
      initialLng: _longitude,
    );

    if (result != null && mounted) {
      setState(() {
        _locationEditedByUser = true;
        _courtNameCtl.text = result.venueName;
        _addressCtl.text = result.address;
        _latitude = result.latitude;
        _longitude = result.longitude;
      });
    }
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
          content: const Text('Hạn chốt giữ chỗ phải trước giờ bắt đầu buổi chơi!'),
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

    final venueName = _courtNameCtl.text.trim();
    final address = _addressCtl.text.trim();

    final sessionId = await vm.createSession(
      CreateSessionParams(
        clubId: widget.clubId,
        title: _titleCtl.text.trim(),
        startTime: _startTime,
        endTime: _endTime,
        courtLocation: venueName.isNotEmpty ? venueName : address,
        address: address.isNotEmpty ? address : venueName,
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
        Navigator.of(context).pop(true);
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

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Khởi Tạo Buổi Chơi',
              style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
            ),
            Text(
              widget.clubName,
              style: AppTypography.labelSmall.colored(colors.textMuted),
            ),
          ],
        ),
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        elevation: 0.5,
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          border: Border(top: BorderSide(color: colors.cardBorder)),
          boxShadow: AppShadows.md,
        ),
        child: SafeArea(
          child: ElevatedButton(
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
                : Text(
                    'Tạo buổi chơi ngay',
                    style: AppTypography.bodyMedium.bold.colored(AppColors.white),
                  ),
          ),
        ),
      ),
      body: ResponsiveLayout(
        mobile: _buildBody(maxWidth: double.infinity),
        tablet: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _buildBody(maxWidth: 640),
          ),
        ),
      ),
    );
  }

  Widget _buildBody({required double maxWidth}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Tên buổi chơi Card
            _buildSectionCard(
              title: 'Thông tin buổi chơi',
              icon: Icons.sports_tennis_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel('Tên buổi chơi *'),
                  TextFormField(
                    controller: _titleCtl,
                    style: AppTypography.bodyMedium.colored(colors.textPrimary),
                    decoration: _inputDecoration(hint: 'VD: Buổi chơi giao lưu thứ 4'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên buổi chơi' : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 2. Địa điểm sân & Bản đồ
            _buildSectionCard(
              title: 'Địa điểm sân cầu lông',
              icon: Icons.location_on_rounded,
              action: TextButton.icon(
                onPressed: _openMapPicker,
                icon: const Icon(Icons.map_rounded, size: 16),
                label: const Text('Chọn trên bản đồ'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Location Preview Box (Tap to pick)
                  InkWell(
                    onTap: _openMapPicker,
                    borderRadius: AppRadius.card,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: AppRadius.card,
                        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.12),
                              borderRadius: AppRadius.borderSm,
                            ),
                            child: Icon(Icons.location_on_rounded, color: colors.primary, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _courtNameCtl.text.isNotEmpty ? _courtNameCtl.text : 'Chưa đặt tên sân',
                                  style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _addressCtl.text.isNotEmpty ? _addressCtl.text : 'Chưa có địa chỉ',
                                  style: AppTypography.bodySmall.colored(colors.textSecondary),
                                ),
                                if (_latitude != null && _longitude != null) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: colors.cardBackground,
                                      borderRadius: AppRadius.borderXs,
                                      border: Border.all(color: colors.cardBorder),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.gps_fixed_rounded, size: 12, color: colors.textMuted),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)} (OpenStreetMap)',
                                          style: AppTypography.labelSmall.colored(colors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right_rounded, color: colors.textMuted),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Tên sân editable
                  _buildFieldLabel('Tên sân hiển thị *'),
                  TextFormField(
                    controller: _courtNameCtl,
                    style: AppTypography.bodySmall.colored(colors.textPrimary),
                    decoration: _inputDecoration(hint: 'VD: Sân Cầu Lông Cầu Giấy'),
                    onChanged: (_) => setState(() => _locationEditedByUser = true),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên sân' : null,
                  ),

                  const SizedBox(height: 10),

                  // Địa chỉ editable
                  _buildFieldLabel('Địa chỉ chi tiết *'),
                  TextFormField(
                    controller: _addressCtl,
                    maxLines: 2,
                    style: AppTypography.bodySmall.colored(colors.textPrimary),
                    decoration: _inputDecoration(hint: 'Địa chỉ cụ thể của sân...'),
                    onChanged: (_) => setState(() => _locationEditedByUser = true),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập địa chỉ' : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 3. Thời gian & Hạn chốt
            _buildSectionCard(
              title: 'Thời gian tổ chức & Hạn chốt',
              icon: Icons.access_time_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('Giờ bắt đầu *'),
                            InkWell(
                              onTap: () => _pickDateTime(isStart: true),
                              borderRadius: AppRadius.button,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                decoration: BoxDecoration(
                                  border: Border.all(color: colors.inputBorder),
                                  borderRadius: AppRadius.button,
                                  color: colors.surfaceSubtle,
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.calendar_today_rounded, size: 16, color: colors.primary),
                                    const SizedBox(width: 8),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('Giờ kết thúc *'),
                            InkWell(
                              onTap: () => _pickDateTime(isStart: false),
                              borderRadius: AppRadius.button,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                decoration: BoxDecoration(
                                  border: Border.all(color: colors.inputBorder),
                                  borderRadius: AppRadius.button,
                                  color: colors.surfaceSubtle,
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.access_time_filled_rounded, size: 16, color: colors.primary),
                                    const SizedBox(width: 8),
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

                  const SizedBox(height: 12),

                  _buildFieldLabel('Hạn chốt giữ chỗ (Khóa đăng ký tự động)'),
                  InkWell(
                    onTap: _pickDeadline,
                    borderRadius: AppRadius.button,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.inputBorder),
                        borderRadius: AppRadius.button,
                        color: colors.surfaceSubtle,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.timer_outlined, size: 18, color: colors.warning),
                          const SizedBox(width: 8),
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
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 4. Quy mô sân & Sức chứa
            _buildSectionCard(
              title: 'Quy mô sân & Sức chứa',
              icon: Icons.groups_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('Số lượng sân'),
                            DropdownButtonFormField<int>(
                              key: ValueKey('court_count_$_courtCount'),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('Số người / sân'),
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
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.08),
                      borderRadius: AppRadius.borderSm,
                      border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Sức chứa tối đa: $_maxPlayers người chính thức',
                          style: AppTypography.bodySmall.bold.colored(colors.primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            SessionEarlyBookingSettings(
              enabled: _earlyBookingEnabled,
              initialMinutes: 60,
              deadline: _deadlineBooking,
              onEnabled: (value) => setState(() => _earlyBookingEnabled = value),
              onMinutes: (value) => _earlyBookingMinutes = value,
            ),
            const SizedBox(height: 16),
            SessionAdvanceSettings(
              enabled: _advanceEnabled,
              dynamicFee: ref.watch(clubFeeRuleProvider(widget.clubId)).asData?.value.isDynamic ?? true,
              initialAmount: _advanceAmount,
              onEnabled: (value) => setState(() => _advanceEnabled = value),
              onAmount: (value) => _advanceAmount = value,
            ),

            const SizedBox(height: 16),

            SessionShortageSettings(
              key: ValueKey(_playersPerTeam),
              capacity: _maxPlayers,
              minimumPlayers: _minimumPlayers,
              minimumAllowed: _playersPerTeam * 2,
              checkMinutes: _shortageCheckMinutes,
              onMinimumChanged: (value) => _minimumPlayers = value,
              onCheckChanged: (value) => _shortageCheckMinutes = value,
            ),

            const SizedBox(height: 16),
            // 5. Chi phí thuê sân (nếu dynamic)
            Builder(
              builder: (context) {
                final feeRuleAsync = ref.watch(clubFeeRuleProvider(widget.clubId));
                final isDynamic = feeRuleAsync.asData?.value.isDynamic ?? true;
                if (!isDynamic) return const SizedBox.shrink();

                return _buildSectionCard(
                  title: 'Chi phí thuê sân',
                  icon: Icons.payments_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldLabel('Tổng chi phí thuê sân (VNĐ)'),
                      TextFormField(
                        controller: _rentalCostCtl,
                        keyboardType: TextInputType.number,
                        style: AppTypography.bodyMedium.bold.colored(colors.textPrimary),
                        onChanged: (_) => _rentalCostEditedByUser = true,
                        decoration: _inputDecoration(
                          hint: '300.000',
                          suffixText: 'VNĐ',
                          prefixIcon: Icons.attach_money_rounded,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'CLB chia thực tế: tiền thuê sân sẽ được cộng với tiền cầu và phụ phí để chia đều cuối buổi.',
                        style: AppTypography.bodySmall.colored(colors.textMuted),
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.cardBorder),
        boxShadow: AppShadows.sm,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.titleSmall.bold.colored(colors.textPrimary),
                ),
              ),
              ?action,
            ],
          ),
          const Divider(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: AppTypography.labelSmall.bold.colored(colors.textPrimary),
      ),
    );
  }

  InputDecoration _inputDecoration({
    String? hint,
    String? suffixText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTypography.bodySmall.colored(colors.textMuted),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: colors.textMuted) : null,
      suffixText: suffixText,
      suffixStyle: AppTypography.bodySmall.bold.colored(colors.textSecondary),
      filled: true,
      fillColor: colors.surfaceSubtle,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: AppRadius.button,
        borderSide: BorderSide(color: colors.inputBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.button,
        borderSide: BorderSide(color: colors.inputBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.button,
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    );
  }
}
