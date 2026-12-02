// lib/ui/screen/club/settings/club_settings_screen.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kltn2026_2027/app/provider.dart';
import 'package:kltn2026_2027/app/consts/vietqr_bank_directory.dart';
import 'package:kltn2026_2027/app/provider/localization_provider.dart';
import 'package:kltn2026_2027/app/theme/theme.dart';
import 'package:kltn2026_2027/app/utils/exception_ext.dart';
import 'package:kltn2026_2027/domain/exceptions/app_exception.dart';
import '../../../../domain/repositories/monthly_upgrade_repository.dart';
import '../../../../domain/entities/club/club_detail.dart';
import '../../../../domain/entities/club/club_fee_rule.dart';
import '../../../../domain/enums/club_role.dart';
import '../../../../domain/enums/session_enums.dart';
import '../club_vm/club_context_vm.dart';
import '../role_management/club_role_management_screen.dart';
import '../widgets/map_location_picker_sheet.dart';
import '../../club_detail/club_detail_vm/club_detail_vm.dart';
import '../../home/tab/club/widgets/club_schedule_planner.dart';

class ClubSettingsScreen extends ConsumerStatefulWidget {
  final String clubId;

  const ClubSettingsScreen({super.key, required this.clubId});

  @override
  ConsumerState<ClubSettingsScreen> createState() => _ClubSettingsScreenState();
}

class _ClubSettingsScreenState extends ConsumerState<ClubSettingsScreen> {
  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/club/${Uri.encodeComponent(widget.clubId)}');
    }
  }

  AppThemeColors get colors => context.colors;

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _avatarUrlController;
  late final TextEditingController _descController;
  late final TextEditingController _venueController;
  late final TextEditingController _addressController;

  String _feeMode = 'DYNAMIC';
  int _roundRule = 1000;
  late final TextEditingController _monthlyFeeController;
  late final TextEditingController _monthlyFemaleFeeController;
  late final TextEditingController _dailyMemberFeeController;
  late final TextEditingController _dailyFemaleFeeController;
  late final TextEditingController _guestFeeController;
  late final TextEditingController _guestFemaleFeeController;
  late final TextEditingController _dynamicFemaleDiscountController;

  late final TextEditingController _bankAccountController;
  late final TextEditingController _bankHolderController;
  VietQrBankOption? _selectedBank;
  bool _isBankLoading = false;
  bool _isBankSaving = false;
  bool _bankMissing = false;
  String? _bankError;
  String? _bankLoadedForClub;

  double? _lat;
  double? _lng;
  bool _isGettingLocation = false;
  bool _isUploadingAvatar = false;

  SkillLevel? _minLevel;
  SkillLevel? _maxLevel;
  bool _isRecruiting = true;

  final List<ClubScheduleEntry> _schedules = [];
  bool _initialized = false;
  bool _isSaving = false;

  late final TextEditingController _courtCountController;
  late final TextEditingController _courtCostController;
  final TextEditingController _monthlyReputationController =
      TextEditingController();
  final TextEditingController _monthlySessionsController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _avatarUrlController = TextEditingController();
    _descController = TextEditingController();
    _venueController = TextEditingController();
    _addressController = TextEditingController();
    _courtCountController = TextEditingController(text: '1');
    _courtCostController = TextEditingController(text: '0');
    ref
        .read(monthlyUpgradeRepositoryProvider)
        .conditions(widget.clubId)
        .then((conditions) {
          if (mounted) {
            _monthlyReputationController.text =
                conditions.thresholds.reputation?.toString() ?? '';
            _monthlySessionsController.text =
                conditions.thresholds.sessions?.toString() ?? '';
          }
        })
        .catchError((_) {});
    _loadScheduleDefaults();

    _monthlyFeeController = TextEditingController(text: '500.000');
    _monthlyFemaleFeeController = TextEditingController(text: '450.000');
    _dailyMemberFeeController = TextEditingController(text: '50.000');
    _dailyFemaleFeeController = TextEditingController(text: '40.000');
    _guestFeeController = TextEditingController(text: '70.000');
    _guestFemaleFeeController = TextEditingController(text: '60.000');
    _dynamicFemaleDiscountController = TextEditingController(text: '10.000');

    for (final c in [
      _monthlyFeeController,
      _monthlyFemaleFeeController,
      _dailyMemberFeeController,
      _dailyFemaleFeeController,
      _guestFeeController,
      _guestFemaleFeeController,
      _dynamicFemaleDiscountController,
    ]) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }

    _bankAccountController = TextEditingController();
    _bankHolderController = TextEditingController();

    _avatarUrlController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _avatarUrlController.dispose();
    _descController.dispose();
    _venueController.dispose();
    _addressController.dispose();
    _monthlyFeeController.dispose();
    _monthlyFemaleFeeController.dispose();
    _dailyMemberFeeController.dispose();
    _dailyFemaleFeeController.dispose();
    _guestFeeController.dispose();
    _guestFemaleFeeController.dispose();
    _dynamicFemaleDiscountController.dispose();
    _bankAccountController.dispose();
    _bankHolderController.dispose();
    _courtCountController.dispose();
    _courtCostController.dispose();
    _monthlyReputationController.dispose();
    _monthlySessionsController.dispose();
    super.dispose();
  }

  Future<void> _loadScheduleDefaults() async {
    final defaults = await ref
        .read(clubScheduleDefaultsProvider(widget.clubId).notifier)
        .loadDefaults();
    if (mounted) {
      _courtCountController.text = '${defaults.courtCount}';
      _courtCostController.text = _formatCurrency(
        defaults.courtRentalCost.toInt(),
      );
      setState(() {});
    }
  }

  void _populateData(ClubDetail club, [ClubFeeRule? feeRule]) {
    if (_initialized) return;
    _initialized = true;

    _nameController.text = club.groupName;
    _avatarUrlController.text = club.avatarUrl ?? '';
    _descController.text = club.description ?? '';
    _venueController.text = club.fixedVenueName ?? '';
    _addressController.text = club.fixedAddress ?? '';
    _courtCountController.text = '${club.courtCount > 0 ? club.courtCount : 1}';
    _courtCostController.text = _formatCurrency(club.courtRentalCost.toInt());
    _lat = club.lat;
    _lng = club.lng;
    _minLevel = club.minSkillLevel ?? SkillLevel.nb;
    _maxLevel = club.maxSkillLevel ?? SkillLevel.k;
    _isRecruiting = club.isRecruiting;

    _schedules.clear();
    for (final s in club.schedules) {
      _schedules.add(
        ClubScheduleEntry(
          dayOfWeek: s.dayOfWeek,
          startTime: _parseTime(s.startTime),
          endTime: _parseTime(s.endTime),
        ),
      );
    }

    if (feeRule != null) {
      _feeMode = feeRule.feeMode;
      _roundRule = feeRule.roundRule;
      _monthlyFeeController.text = _formatCurrency(feeRule.monthlyFee.toInt());
      final monthlyFemale = (feeRule.monthlyFee - feeRule.femaleDiscountMonthly)
          .clamp(0.0, feeRule.monthlyFee)
          .toInt();
      _monthlyFemaleFeeController.text = _formatCurrency(monthlyFemale);

      _dailyMemberFeeController.text = _formatCurrency(
        feeRule.dailyMemberFee.toInt(),
      );
      final dailyFemale = (feeRule.dailyMemberFee - feeRule.femaleDiscountDaily)
          .clamp(0.0, feeRule.dailyMemberFee)
          .toInt();
      _dailyFemaleFeeController.text = _formatCurrency(dailyFemale);

      _guestFeeController.text = _formatCurrency(feeRule.guestFee.toInt());
      final guestFemale = (feeRule.guestFee - feeRule.femaleDiscountGuest)
          .clamp(0.0, feeRule.guestFee)
          .toInt();
      _guestFemaleFeeController.text = _formatCurrency(guestFemale);
      final dynDisc = feeRule.femaleDiscountDaily > 0
          ? feeRule.femaleDiscountDaily.toInt()
          : 10000;
      _dynamicFemaleDiscountController.text = _formatCurrency(dynDisc);
    }
  }

  TimeOfDay _parseTime(String time) {
    try {
      final parts = time.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    } catch (_) {
      return const TimeOfDay(hour: 18, minute: 0);
    }
  }

  String _formatTime(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (pickedFile == null) return;

      setState(() => _isUploadingAvatar = true);

      final bytes = await pickedFile.readAsBytes();
      final fileName = pickedFile.name.isNotEmpty
          ? pickedFile.name
          : 'club_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final uploadUseCase = ref.read(uploadImageUseCaseProvider);
      final uploadedUrl = await uploadUseCase.execute(
        bytes: bytes,
        fileName: fileName,
        folder: 'badminton_app/clubs',
      );

      if (!mounted) return;
      setState(() {
        _avatarUrlController.text = uploadedUrl;
        _isUploadingAvatar = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Tải ảnh đại diện lên thành công!'),
          backgroundColor: colors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi tải ảnh: $e'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showImageSourcePicker() {
    if (kIsWeb) {
      _pickAndUploadAvatar(ImageSource.gallery);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.cardBackground,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.bottomSheet),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: AppSpacing.allBase,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thay Đổi Ảnh Đại Diện CLB',
                style: AppTypography.titleMedium.bold.colored(
                  colors.textPrimary,
                ),
              ),
              AppSpacing.gapH4,
              Text(
                'Tải ảnh trực tiếp lên hệ thống lưu trữ Cloudinary',
                style: AppTypography.bodySmall.colored(colors.textMuted),
              ),
              AppSpacing.gapH16,
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: AppSpacing.allSm,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.camera_alt_rounded, color: colors.primary),
                ),
                title: Text(
                  'Chụp ảnh từ camera',
                  style: AppTypography.labelLarge.bold.colored(
                    colors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Sử dụng camera của thiết bị',
                  style: AppTypography.bodySmall.colored(colors.textMuted),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAndUploadAvatar(ImageSource.camera);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: AppSpacing.allSm,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.photo_library_rounded,
                    color: colors.primary,
                  ),
                ),
                title: Text(
                  'Chọn ảnh từ thư viện',
                  style: AppTypography.labelLarge.bold.colored(
                    colors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Tải ảnh có sẵn từ thiết bị',
                  style: AppTypography.bodySmall.colored(colors.textMuted),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAndUploadAvatar(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickLocationOnMap() async {
    final result = await MapLocationPickerSheet.show(
      context,
      initialVenueName: _venueController.text.trim(),
      initialAddress: _addressController.text.trim(),
      initialLat: _lat,
      initialLng: _lng,
    );
    if (result != null && mounted) {
      setState(() {
        if (result.venueName.trim().isNotEmpty) {
          _venueController.text = result.venueName.trim();
        }
        if (result.address.trim().isNotEmpty) {
          _addressController.text = result.address.trim();
        }
        _lat = result.latitude;
        _lng = result.longitude;
      });
    }
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isGettingLocation = true);
    try {
      final locationService = ref.read(locationServiceProvider);
      final loc = await locationService.getCurrentLocation();
      if (!mounted) return;
      setState(() {
        _lat = loc.latitude;
        _lng = loc.longitude;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã cập nhật tọa độ GPS: (${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)})',
          ),
          backgroundColor: colors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Không thể lấy tọa độ GPS. Vui lòng kiểm tra quyền vị trí.',
          ),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
    }
  }

  Future<void> _saveAllChanges(
    ClubDetailViewModel vm, {
    required bool canManageInfo,
    required bool canManageSchedule,
    required bool canManageFee,
  }) async {
    if (!_formKey.currentState!.validate()) return;
    if (!canManageInfo && !canManageSchedule && !canManageFee) return;

    setState(() => _isSaving = true);
    try {
      if (canManageInfo) {
        try {
          await ref
              .read(monthlyUpgradeRepositoryProvider)
              .saveThresholds(
                widget.clubId,
                MonthlyThresholds(
                  int.tryParse(_monthlyReputationController.text.trim()),
                  int.tryParse(_monthlySessionsController.text.trim()),
                ),
              );
        } catch (_) {}

        await vm.updateInfo(
          groupName: _nameController.text.trim(),
          description: _descController.text.trim().isNotEmpty
              ? _descController.text.trim()
              : null,
          avatarUrl: _avatarUrlController.text.trim().isNotEmpty
              ? _avatarUrlController.text.trim()
              : null,
          fixedVenueName: _venueController.text.trim().isNotEmpty
              ? _venueController.text.trim()
              : null,
          fixedAddress: _addressController.text.trim().isNotEmpty
              ? _addressController.text.trim()
              : null,
          lat: _lat,
          lng: _lng,
          minSkillLevel: _minLevel,
          maxSkillLevel: _maxLevel,
          isRecruiting: _isRecruiting,
        );
      }

      if (canManageSchedule) {
        final count = int.tryParse(_courtCountController.text.trim()) ?? 1;
        final cost =
            (int.tryParse(
                      _courtCostController.text
                          .replaceAll('.', '')
                          .replaceAll(',', '')
                          .trim(),
                    ) ??
                    0)
                .toDouble();
        await ref
            .read(clubScheduleDefaultsProvider(widget.clubId).notifier)
            .save(courtCount: count > 0 ? count : 1, courtRentalCost: cost);

        final uniqueSchedules = <int, ClubScheduleEntry>{};
        for (final s in _schedules) {
          uniqueSchedules[s.dayOfWeek] = s;
        }

        final scheduleInputs = uniqueSchedules.values
            .map(
              (e) => ClubScheduleInput(
                dayOfWeek: e.dayOfWeek,
                startTime: _formatTime(e.startTime),
                endTime: _formatTime(e.endTime),
              ),
            )
            .toList();
        await vm.updateSchedules(
          scheduleInputs,
          courtCount: count > 0 ? count : 1,
          courtRentalCost: cost,
        );
      }

      if (canManageFee) {
        final feeModeInt = _feeMode == 'DYNAMIC' ? 1 : 2;
        final monthlyFee =
            (int.tryParse(
                      _monthlyFeeController.text.replaceAll('.', '').trim(),
                    ) ??
                    0)
                .toDouble();
        final monthlyFemaleFee =
            (int.tryParse(
                      _monthlyFemaleFeeController.text
                          .replaceAll('.', '')
                          .trim(),
                    ) ??
                    0)
                .toDouble();
        final dailyMemberFee =
            (int.tryParse(
                      _dailyMemberFeeController.text.replaceAll('.', '').trim(),
                    ) ??
                    0)
                .toDouble();
        final dailyFemaleFee =
            (int.tryParse(
                      _dailyFemaleFeeController.text.replaceAll('.', '').trim(),
                    ) ??
                    0)
                .toDouble();
        final guestFee =
            (int.tryParse(
                      _guestFeeController.text.replaceAll('.', '').trim(),
                    ) ??
                    0)
                .toDouble();
        final guestFemaleFee =
            (int.tryParse(
                      _guestFemaleFeeController.text.replaceAll('.', '').trim(),
                    ) ??
                    0)
                .toDouble();

        final dynDisc =
            (int.tryParse(
                      _dynamicFemaleDiscountController.text
                          .replaceAll('.', '')
                          .trim(),
                    ) ??
                    10000)
                .toDouble();
        final femaleDiscountMonthly = (monthlyFee - monthlyFemaleFee).clamp(
          0.0,
          monthlyFee,
        );
        final femaleDiscountDaily = _feeMode == 'DYNAMIC'
            ? dynDisc
            : (dailyMemberFee - dailyFemaleFee).clamp(0.0, dailyMemberFee);
        final femaleDiscountGuest = _feeMode == 'DYNAMIC'
            ? dynDisc
            : (guestFee - guestFemaleFee).clamp(0.0, guestFee);

        await vm.updateFeeRule(
          feeMode: feeModeInt,
          monthlyFee: monthlyFee,
          dailyMemberFee: dailyMemberFee,
          guestFee: guestFee,
          femaleDiscountMonthly: femaleDiscountMonthly,
          femaleDiscountDaily: femaleDiscountDaily,
          femaleDiscountGuest: femaleDiscountGuest,
          roundRule: _roundRule,
        );
      }

      await ref.read(clubContextViewModelProvider.notifier).loadMyClubs();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Cập nhật cài đặt câu lạc bộ thành công!'),
          backgroundColor: colors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi cập nhật: $e'),
          backgroundColor: colors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _loadPaymentBank() async {
    if (_isBankLoading || _bankLoadedForClub == widget.clubId) return;
    _bankLoadedForClub = widget.clubId;
    setState(() {
      _isBankLoading = true;
      _bankError = null;
    });
    try {
      final account = await ref
          .read(getClubPaymentBankUseCaseProvider)
          .execute(widget.clubId);
      if (!mounted) return;
      setState(() {
        _bankMissing = account == null;
        _selectedBank = _findVietQrBank(account?.bankBin, account?.bankName);
        _bankAccountController.text = account?.accountNumber ?? '';
        _bankHolderController.text = account?.accountHolder ?? '';
        _isBankLoading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isBankLoading = false;
        _bankError = e.getDisplayMessage(context.l10n);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBankLoading = false;
        _bankError = e.toString();
      });
    }
  }

  VietQrBankOption? _findVietQrBank(String? bankBin, String? bankName) {
    final normalizedBin = bankBin?.trim();
    if (normalizedBin != null && normalizedBin.isNotEmpty) {
      for (final bank in vietQrBankDirectory) {
        if (bank.bin == normalizedBin) return bank;
      }
    }

    final normalizedName = bankName?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final bank in vietQrBankDirectory) {
      if (bank.name.toLowerCase() == normalizedName) return bank;
    }
    return null;
  }

  Widget _buildBankOptionTile(
    VietQrBankOption bank,
    AppThemeColors colors, {
    required bool selected,
  }) {
    final foreground = bank.transferSupported
        ? colors.textPrimary
        : colors.textDisabled;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: AppRadius.borderSm,
            ),
            child: Icon(
              Icons.account_balance_rounded,
              size: 18,
              color: bank.transferSupported
                  ? colors.primary
                  : colors.textDisabled,
            ),
          ),
          AppSpacing.gapW8,
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bank.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMedium.bold.colored(foreground),
                ),
              ],
            ),
          ),
          if (!bank.transferSupported)
            Tooltip(
              message: context.l10n.payment_bank_transfer_unsupported,
              child: Icon(
                Icons.block_rounded,
                size: 18,
                color: colors.textDisabled,
              ),
            )
          else if (selected)
            Icon(Icons.check_circle_rounded, size: 19, color: colors.primary),
        ],
      ),
    );
  }

  Future<void> _savePaymentBank() async {
    if (_isBankSaving) return;
    final l10n = context.l10n;
    final bank = _selectedBank;
    final accountNumber = _bankAccountController.text.trim();
    final accountHolder = _bankHolderController.text.trim();
    if (bank == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.payment_required)));
      return;
    }
    final validationMessage = !bank.transferSupported
        ? l10n.payment_bank_transfer_unsupported
        : !RegExp(r'^\d{1,19}$').hasMatch(accountNumber)
        ? l10n.payment_bank_invalid_account
        : accountHolder.isEmpty || accountHolder.length > 255
        ? l10n.payment_required
        : null;
    if (validationMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(validationMessage)));
      return;
    }
    setState(() => _isBankSaving = true);
    try {
      final account = await ref
          .read(updateClubPaymentBankUseCaseProvider)
          .execute(
            clubId: widget.clubId,
            bankBin: bank.bin,
            bankName: bank.name,
            accountNumber: accountNumber,
            accountHolder: accountHolder,
          );
      if (!mounted) return;
      setState(() {
        _bankMissing = false;
        _selectedBank = _findVietQrBank(account.bankBin, account.bankName);
        _bankAccountController.text = account.accountNumber;
        _bankHolderController.text = account.accountHolder;
        _bankError = null;
        _isBankSaving = false;
      });
      ref.invalidate(clubPaymentBankProvider(widget.clubId));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.payment_bank_saved)));
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _isBankSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.getDisplayMessage(context.l10n))),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBankSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _retryLoadPaymentBank() async {
    _bankLoadedForClub = null;
    await _loadPaymentBank();
  }

  void _showLockClubDialog(ClubDetailViewModel vm) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: colors.warning, size: 24),
            AppSpacing.gapW8,
            Text(
              'Tạm Dừng / Khóa Nhóm',
              style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
            ),
          ],
        ),
        content: Text(
          'Khi tạm dừng hoạt động, câu lạc bộ sẽ ẩn khỏi radar tìm kiếm và thành viên không thể đăng ký buổi chơi mới. Bạn có thể mở lại bất cứ lúc nào.',
          style: AppTypography.bodyMedium.colored(colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Hủy',
              style: AppTypography.labelLarge.colored(colors.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.warning,
              foregroundColor: AppColors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              setState(() => _isRecruiting = false);
              await _saveAllChanges(
                vm,
                canManageInfo: true,
                canManageSchedule: false,
                canManageFee: false,
              );
            },
            child: const Text('Xác nhận khóa'),
          ),
        ],
      ),
    );
  }

  void _showLeaveClubDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.cardBackground,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.dialog),
        title: Row(
          children: [
            Icon(Icons.exit_to_app_rounded, color: colors.error, size: 24),
            AppSpacing.gapW8,
            Text(
              'Rời Câu Lạc Bộ',
              style: AppTypography.titleMedium.bold.colored(colors.textPrimary),
            ),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn rời khỏi câu lạc bộ này? Mọi quyền hạn và lịch sử tham gia thi đấu của bạn tại nhóm sẽ bị hủy bỏ.',
          style: AppTypography.bodyMedium.colored(colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Hủy',
              style: AppTypography.labelLarge.colored(colors.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: AppColors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final success = await ref
                  .read(clubContextViewModelProvider.notifier)
                  .leaveClub(widget.clubId);
              if (mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Bạn đã rời khỏi câu lạc bộ.'),
                      backgroundColor: colors.primary,
                    ),
                  );
                  context.go('/home');
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text(
                        'Chủ nhóm (Host) không thể tự rời khi chưa chuyển giao quyền.',
                      ),
                      backgroundColor: colors.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Xác nhận rời'),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarPreview(bool canEdit) {
    final avatarUrl = _avatarUrlController.text.trim();
    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: (canEdit && !_isUploadingAvatar)
                ? _showImageSourcePicker
                : null,
            child: Stack(
              children: [
                Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary.withValues(alpha: 0.1),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35),
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: _isUploadingAvatar
                        ? Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colors.primary,
                              ),
                            ),
                          )
                        : (avatarUrl.isNotEmpty
                              ? Image.network(
                                  avatarUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.sports_tennis_rounded,
                                    size: 40,
                                    color: colors.primary,
                                  ),
                                )
                              : Icon(
                                  Icons.groups_rounded,
                                  size: 42,
                                  color: colors.primary,
                                )),
                  ),
                ),
                if (canEdit)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.cardBackground,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 14,
                        color: AppColors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          AppSpacing.gapH8,
          Text(
            canEdit
                ? (avatarUrl.isNotEmpty
                      ? 'Nhấn để thay đổi ảnh đại diện'
                      : 'Nhấn để tải ảnh đại diện CLB')
                : (avatarUrl.isNotEmpty
                      ? 'Ảnh đại diện câu lạc bộ'
                      : 'Chưa có ảnh đại diện'),
            style: AppTypography.labelSmall.colored(colors.textMuted),
          ),
          if (canEdit) ...[
            AppSpacing.gapH8,
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.primary.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.button,
                ),
              ),
              icon: _isUploadingAvatar
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 16),
              label: Text(
                _isUploadingAvatar ? 'Đang tải lên...' : 'Tải ảnh từ thiết bị',
                style: AppTypography.labelSmall.bold.colored(colors.primary),
              ),
              onPressed: _isUploadingAvatar ? null : _showImageSourcePicker,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSkillLevelSelector(bool enabled) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Yêu Cầu Trình Độ Thành Viên',
          style: AppTypography.labelMedium.bold.colored(colors.textPrimary),
        ),
        AppSpacing.gapH4,
        Text(
          'Khoảng trình độ phù hợp để thành viên mới tìm kiếm và nộp đơn',
          style: AppTypography.bodySmall.colored(colors.textMuted),
        ),
        AppSpacing.gapH8,
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<SkillLevel>(
                initialValue: _minLevel,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Tối thiểu',
                  labelStyle: AppTypography.labelSmall.colored(
                    colors.textMuted,
                  ),
                  filled: true,
                  fillColor: colors.inputFill,
                  prefixIcon: Icon(
                    Icons.trending_up_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.borderMd,
                    borderSide: BorderSide(color: colors.inputBorder),
                  ),
                ),
                items: SkillLevel.values.map((lvl) {
                  return DropdownMenuItem(
                    value: lvl,
                    child: Text(
                      '${lvl.code} - ${lvl.displayName}',
                      style: AppTypography.bodySmall.colored(
                        colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: enabled
                    ? (val) => setState(() => _minLevel = val)
                    : null,
              ),
            ),
            AppSpacing.gapW12,
            Expanded(
              child: DropdownButtonFormField<SkillLevel>(
                initialValue: _maxLevel,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Tối đa',
                  labelStyle: AppTypography.labelSmall.colored(
                    colors.textMuted,
                  ),
                  filled: true,
                  fillColor: colors.inputFill,
                  prefixIcon: Icon(
                    Icons.military_tech_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.borderMd,
                    borderSide: BorderSide(color: colors.inputBorder),
                  ),
                ),
                items: SkillLevel.values.map((lvl) {
                  return DropdownMenuItem(
                    value: lvl,
                    child: Text(
                      '${lvl.code} - ${lvl.displayName}',
                      style: AppTypography.bodySmall.colored(
                        colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: enabled
                    ? (val) => setState(() => _maxLevel = val)
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(clubDetailViewModelProvider(widget.clubId));
    final vm = ref.read(clubDetailViewModelProvider(widget.clubId).notifier);

    final club = state.club;
    if (club != null) {
      _populateData(club, state.feeRule);
    }

    final currentProfile = ref.watch(currentUserProfileProvider);
    final activeContext = ref.watch(activeClubContextProvider);
    final isSameClub = activeContext?.clubId == widget.clubId;
    final isHostOwner =
        club != null &&
        currentProfile != null &&
        club.host.userId == currentProfile.id;
    final isHost =
        isHostOwner ||
        (club?.currentUserStatus.isHost ?? false) ||
        (isSameClub && activeContext?.role == ClubRole.host);
    final canManageInfo =
        isHost || (isSameClub && ref.hasClubPermission('MEMBER.INFO.UPDATE'));
    final canManageSchedule =
        isHost ||
        (isSameClub && ref.hasClubPermission('OPERATIONS.SCHEDULE.MANAGE'));
    final canManageRoles =
        isHost || (isSameClub && ref.hasClubPermission('MEMBER.ROLE.MANAGE'));
    final canManageFee =
        isHost || (isSameClub && ref.hasClubPermission('FINANCE.BANK.MANAGE'));
    final canSave = canManageInfo || canManageSchedule || canManageFee;

    if (canManageFee &&
        _bankLoadedForClub != widget.clubId &&
        !_isBankLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadPaymentBank();
      });
    }

    if (club != null &&
        !isHost &&
        !canManageInfo &&
        !canManageSchedule &&
        !canManageRoles &&
        !canManageFee) {
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Quay lại',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _goBack,
          ),
          title: Text(
            'Cài Đặt Câu Lạc Bộ',
            style: AppTypography.titleLarge.bold.colored(colors.textPrimary),
          ),
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          elevation: 0.5,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_person_rounded, size: 54, color: colors.error),
                const SizedBox(height: 16),
                Text(
                  'Không Có Quyền Chỉnh Sửa',
                  style: AppTypography.titleMedium.bold.colored(
                    colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bạn đang tham gia với tư cách Thành viên. Chỉ Chủ nhóm (Host) hoặc người có quyền quản trị mới có thể chỉnh sửa thông tin câu lạc bộ.',
                  style: AppTypography.bodySmall.colored(colors.textMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _goBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Quay lại'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: AppColors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.button,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasRolePermission = isHost || canManageRoles;

    return DefaultTabController(
      length: hasRolePermission ? 5 : 4,
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Quay lại',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _goBack,
          ),
          title: Text(
            'Cài Đặt Câu Lạc Bộ',
            style: AppTypography.titleLarge.bold.colored(colors.textPrimary),
          ),
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          elevation: 0.5,
          actions: [
            if (club != null && canSave)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  tooltip: 'Lưu thay đổi',
                  icon: _isSaving
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.primary,
                          ),
                        )
                      : Icon(Icons.done_all_rounded, color: colors.primary),
                  onPressed: _isSaving
                      ? null
                      : () => _saveAllChanges(
                          vm,
                          canManageInfo: canManageInfo,
                          canManageSchedule: canManageSchedule,
                          canManageFee: canManageFee,
                        ),
                ),
              ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: colors.primary,
            labelColor: colors.primary,
            unselectedLabelColor: colors.textMuted,
            labelStyle: AppTypography.labelMedium.bold,
            unselectedLabelStyle: AppTypography.labelMedium,
            tabs: [
              const Tab(
                icon: Icon(Icons.info_outline_rounded, size: 18),
                text: 'Thông Tin',
              ),
              const Tab(
                icon: Icon(Icons.place_outlined, size: 18),
                text: 'Sân & Lịch',
              ),
              const Tab(
                icon: Icon(Icons.account_balance_wallet_outlined, size: 18),
                text: 'Biểu Phí & Ngân Hàng',
              ),
              const Tab(
                icon: Icon(Icons.card_membership_outlined, size: 18),
                text: 'Hội Viên Tháng',
              ),
              if (hasRolePermission)
                const Tab(
                  icon: Icon(Icons.shield_outlined, size: 18),
                  text: 'Phân Quyền',
                ),
            ],
          ),
        ),
        bottomNavigationBar: (club != null && canSave)
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(top: BorderSide(color: colors.cardBorder)),
                    boxShadow: [
                      BoxShadow(
                        color: colors.cardBorder.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Center(
                    heightFactor: 1.0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 768),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: AppColors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const RoundedRectangleBorder(
                              borderRadius: AppRadius.button,
                            ),
                            elevation: 0,
                          ),
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 20),
                          label: Text(
                            _isSaving
                                ? 'Đang lưu thay đổi...'
                                : 'Lưu Thay Đổi Cài Đặt',
                            style: AppTypography.bodyMedium.bold.colored(
                              AppColors.white,
                            ),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _saveAllChanges(
                                  vm,
                                  canManageInfo: canManageInfo,
                                  canManageSchedule: canManageSchedule,
                                  canManageFee: canManageFee,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : null,
        body: state.isLoading && club == null
            ? Center(child: CircularProgressIndicator(color: colors.primary))
            : Form(
                key: _formKey,
                child: TabBarView(
                  children: [
                    // Tab 1: Thông tin chung
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.base,
                        vertical: AppSpacing.md,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 768),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section 1: Thông tin chung
                              _buildSectionCard(
                                title: 'Thông Tin Chung',
                                icon: Icons.info_outline_rounded,
                                children: [
                                  _buildAvatarPreview(canManageInfo),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Tên Câu Lạc Bộ *',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _nameController,
                                    enabled: isHost,
                                    decoration: InputDecoration(
                                      hintText: 'Nhập tên câu lạc bộ',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.groups_rounded,
                                        color: colors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) {
                                        return 'Tên câu lạc bộ không được để trống';
                                      }
                                      return null;
                                    },
                                  ),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Đường dẫn ảnh đại diện (Avatar URL)',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _avatarUrlController,
                                    enabled: canManageInfo,
                                    decoration: InputDecoration(
                                      hintText: 'https://...',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.link_rounded,
                                        color: colors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Mô tả câu lạc bộ',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _descController,
                                    enabled: canManageInfo,
                                    maxLines: 3,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Giới thiệu về hoạt động và tiêu chí của câu lạc bộ',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  _buildSkillLevelSelector(canManageInfo),
                                  AppSpacing.gapH16,
                                  Material(
                                    color: colors.surfaceSubtle,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: AppRadius.borderMd,
                                      side: BorderSide(
                                        color: colors.cardBorder,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      child: SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        activeThumbColor: colors.primary,
                                        title: Text(
                                          'Mở tuyển thành viên mới',
                                          style: AppTypography.titleSmall.bold
                                              .colored(colors.textPrimary),
                                        ),
                                        subtitle: Text(
                                          'Cho phép người chơi khác tìm thấy và nộp đơn gia nhập CLB',
                                          style: AppTypography.bodySmall
                                              .colored(colors.textMuted),
                                        ),
                                        value: _isRecruiting,
                                        onChanged: canManageInfo
                                            ? (val) => setState(
                                                () => _isRecruiting = val,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapH16,
                              if (isHost) ...[
                                AppSpacing.gapH16,
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.warning,
                                      side: BorderSide(color: colors.warning),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: AppSpacing.md,
                                      ),
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppRadius.button,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.pause_circle_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Tạm dừng hoạt động CLB'),
                                    onPressed: () => _showLockClubDialog(vm),
                                  ),
                                ),
                              ],
                              if (!isHost) ...[
                                AppSpacing.gapH16,
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colors.error,
                                      side: BorderSide(color: colors.error),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: AppSpacing.md,
                                      ),
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppRadius.button,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.exit_to_app_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Rời câu lạc bộ'),
                                    onPressed: _showLeaveClubDialog,
                                  ),
                                ),
                              ],

                              AppSpacing.gapH32,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Tab 2: Sân & Lịch sinh hoạt
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.base,
                        vertical: AppSpacing.md,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 768),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section 2: Sân bãi & GPS
                              _buildSectionCard(
                                title: 'Sân Sinh Hoạt & Vị Trí',
                                icon: Icons.place_outlined,
                                children: [
                                  Text(
                                    'Tên Sân Cố Định',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _venueController,
                                    enabled: canManageInfo,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Ví dụ: Sân Cầu Lông Kỳ Hòa Q10',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.sports_tennis_rounded,
                                        color: colors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Địa Chỉ Cụ Thể',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _addressController,
                                    enabled: canManageInfo,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Ví dụ: 238 Ba Tháng Hai, P.12, Q.10',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.location_on_outlined,
                                        color: colors.primary,
                                      ),
                                      suffixIcon: canManageInfo
                                          ? IconButton(
                                              tooltip: context.l10n.club_pick_from_map,
                                              icon: Icon(
                                                Icons.map_outlined,
                                                color: colors.primary,
                                              ),
                                              onPressed: _pickLocationOnMap,
                                            )
                                          : null,
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceSubtle,
                                      borderRadius: AppRadius.borderMd,
                                      border: Border.all(
                                        color: colors.cardBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color:
                                                (_lat != null
                                                        ? colors.success
                                                        : colors.textMuted)
                                                    .withValues(alpha: 0.15),
                                            borderRadius: AppRadius.borderSm,
                                          ),
                                          child: Icon(
                                            _lat != null
                                                ? Icons.gps_fixed_rounded
                                                : Icons.gps_not_fixed_rounded,
                                            color: _lat != null
                                                ? colors.success
                                                : colors.textMuted,
                                            size: 20,
                                          ),
                                        ),
                                        AppSpacing.gapW12,
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Tọa độ vị trí GPS',
                                                style: AppTypography
                                                    .labelMedium
                                                    .bold
                                                    .colored(
                                                      colors.textPrimary,
                                                    ),
                                              ),
                                              AppSpacing.gapH4,
                                              Text(
                                                _lat != null
                                                    ? '${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}'
                                                    : 'Chưa có tọa độ',
                                                style: AppTypography
                                                    .bodySmall
                                                    .semiBold
                                                    .colored(
                                                      _lat != null
                                                          ? colors.primary
                                                          : colors.textMuted,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: colors.primary,
                                                minimumSize: const Size(0, 36),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: AppSpacing.sm,
                                                  vertical: AppSpacing.sm,
                                                ),
                                                side: BorderSide(
                                                  color: colors.primary.withValues(
                                                    alpha: 0.4,
                                                  ),
                                                ),
                                                shape: const RoundedRectangleBorder(
                                                  borderRadius: AppRadius.button,
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.map_rounded,
                                                size: 16,
                                              ),
                                              label: Text(context.l10n.club_map_label),
                                              onPressed: canManageInfo
                                                  ? _pickLocationOnMap
                                                  : null,
                                            ),
                                            AppSpacing.gapW8,
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: colors.primary,
                                                minimumSize: const Size(0, 36),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: AppSpacing.sm,
                                                  vertical: AppSpacing.sm,
                                                ),
                                                side: BorderSide(
                                                  color: colors.primary.withValues(
                                                    alpha: 0.4,
                                                  ),
                                                ),
                                                shape: const RoundedRectangleBorder(
                                                  borderRadius: AppRadius.button,
                                                ),
                                              ),
                                              icon: _isGettingLocation
                                                  ? SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: colors.primary,
                                                          ),
                                                    )
                                                  : const Icon(
                                                      Icons.my_location_rounded,
                                                      size: 16,
                                                    ),
                                              label: const Text('GPS'),
                                              onPressed:
                                                  (_isGettingLocation ||
                                                      !canManageInfo)
                                                  ? null
                                                  : _getCurrentLocation,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  Divider(color: colors.cardBorder),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Quy Mô Số Sân & Tiền Thuê Sân Cố Định',
                                    style: AppTypography.labelLarge.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH4,
                                  Text(
                                    'Thiết lập số sân và tiền thuê sân cho các buổi sinh hoạt định kỳ của câu lạc bộ.',
                                    style: AppTypography.bodySmall.colored(
                                      colors.textMuted,
                                    ),
                                  ),
                                  AppSpacing.gapH12,
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Số Sân Cố Định *',
                                              style: AppTypography
                                                  .labelMedium
                                                  .bold
                                                  .colored(colors.textPrimary),
                                            ),
                                            AppSpacing.gapH8,
                                            TextFormField(
                                              controller: _courtCountController,
                                              keyboardType:
                                                  TextInputType.number,
                                              enabled: canManageSchedule,
                                              decoration: InputDecoration(
                                                hintText: 'VD: 1 hoặc 2',
                                                filled: true,
                                                fillColor: colors.inputFill,
                                                prefixIcon: Icon(
                                                  Icons.stadium_rounded,
                                                  color: colors.primary,
                                                ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      AppRadius.borderMd,
                                                  borderSide: BorderSide(
                                                    color: colors.inputBorder,
                                                  ),
                                                ),
                                              ),
                                              validator: (v) {
                                                if (v == null ||
                                                    v.trim().isEmpty) {
                                                  return 'Không để trống';
                                                }
                                                final n = int.tryParse(
                                                  v.trim(),
                                                );
                                                if (n == null || n < 1) {
                                                  return 'Tối thiểu 1 sân';
                                                }
                                                return null;
                                              },
                                            ),
                                            AppSpacing.gapH4,
                                            Text(
                                              'Mỗi sân tương ứng 6 slot',
                                              style: AppTypography.labelSmall
                                                  .colored(colors.textMuted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      AppSpacing.gapW12,
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Tiền Thuê Sân / Buổi',
                                              style: AppTypography
                                                  .labelMedium
                                                  .bold
                                                  .colored(colors.textPrimary),
                                            ),
                                            AppSpacing.gapH8,
                                            TextFormField(
                                              controller: _courtCostController,
                                              keyboardType:
                                                  TextInputType.number,
                                              enabled: canManageSchedule,
                                              decoration: InputDecoration(
                                                hintText: 'VD: 300.000',
                                                filled: true,
                                                fillColor: colors.inputFill,
                                                prefixIcon: Icon(
                                                  Icons.payments_outlined,
                                                  color: colors.primary,
                                                ),
                                                suffixText: 'đ',
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      AppRadius.borderMd,
                                                  borderSide: BorderSide(
                                                    color: colors.inputBorder,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            AppSpacing.gapH4,
                                            Text(
                                              'Dùng để chia tiền thực tế',
                                              style: AppTypography.labelSmall
                                                  .colored(colors.textMuted),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              AppSpacing.gapH16,

                              AppSpacing.gapH16,
                              // Section 3: Lịch sinh hoạt định kỳ
                              _buildSectionCard(
                                title: 'Lịch Sinh Hoạt Cố Định Hàng Tuần',
                                icon: Icons.calendar_month_outlined,
                                children: [
                                  IgnorePointer(
                                    ignoring: !canManageSchedule,
                                    child: Opacity(
                                      opacity: canManageSchedule ? 1.0 : 0.75,
                                      child: ClubSchedulePlanner(
                                        initialSchedules: _schedules,
                                        onChanged: (list) {
                                          _schedules.clear();
                                          _schedules.addAll(list);
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapH16,

                              AppSpacing.gapH32,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Tab 3: Biểu phí & Ngân hàng
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.base,
                        vertical: AppSpacing.md,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 768),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section: Cấu hình biểu phí đa hệ số
                              _buildSectionCard(
                                title: 'Biểu Phí & Quy Tắc Phân Bổ Chi Phí',
                                icon: Icons.account_balance_wallet_outlined,
                                children: [
                                  Text(
                                    '1. Cách tính tiền & Làm tròn tiền lẻ',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ChoiceChip(
                                          label: const Center(
                                            child: Text('Chia Thực Tế'),
                                          ),
                                          selected: _feeMode == 'DYNAMIC',
                                          selectedColor: colors.primary,
                                          labelStyle: AppTypography.bodySmall
                                              .copyWith(
                                                color: _feeMode == 'DYNAMIC'
                                                    ? AppColors.white
                                                    : colors.textPrimary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                          backgroundColor: colors.surfaceSubtle,
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: AppRadius.button,
                                          ),
                                          onSelected: (_) => setState(
                                            () => _feeMode = 'DYNAMIC',
                                          ),
                                        ),
                                      ),
                                      AppSpacing.gapW8,
                                      Expanded(
                                        child: ChoiceChip(
                                          label: const Center(
                                            child: Text('Định Mức Cố Định'),
                                          ),
                                          selected: _feeMode == 'FIXED',
                                          selectedColor: colors.primary,
                                          labelStyle: AppTypography.bodySmall
                                              .copyWith(
                                                color: _feeMode == 'FIXED'
                                                    ? AppColors.white
                                                    : colors.textPrimary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                          backgroundColor: colors.surfaceSubtle,
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: AppRadius.button,
                                          ),
                                          onSelected: (_) => setState(
                                            () => _feeMode = 'FIXED',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH8,
                                  Text(
                                    _feeMode == 'DYNAMIC'
                                        ? 'Tổng tiền sân + (Số quả cầu bóc mới × Đơn giá) + Phụ phí chia cho người tham gia.'
                                        : 'Thu theo đơn giá buổi cố định đã thiết lập cho từng nhóm đối tượng.',
                                    style: AppTypography.labelSmall.colored(
                                      colors.textMuted,
                                    ),
                                  ),
                                  AppSpacing.gapH12,
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Làm tròn hóa đơn thanh toán:',
                                        style: AppTypography.labelSmall.bold
                                            .colored(colors.textSecondary),
                                      ),
                                      AppSpacing.gapH8,
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [1000, 2000, 5000].map((
                                          rule,
                                        ) {
                                          final isSelected = _roundRule == rule;
                                          return ChoiceChip(
                                            label: Text('${rule ~/ 1000}.000đ'),
                                            selected: isSelected,
                                            selectedColor: colors.primary,
                                            visualDensity:
                                                VisualDensity.compact,
                                            labelStyle: AppTypography.labelSmall
                                                .copyWith(
                                                  color: isSelected
                                                      ? AppColors.white
                                                      : colors.textPrimary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                            backgroundColor:
                                                colors.surfaceSubtle,
                                            onSelected: (_) => setState(
                                              () => _roundRule = rule,
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ),
                                  AppSpacing.gapH16,
                                  Divider(color: colors.cardBorder, height: 1),
                                  AppSpacing.gapH16,

                                  Text(
                                    _feeMode == 'DYNAMIC'
                                        ? '2. Ưu đãi giới tính khi chia tiền thực tế'
                                        : '2. Biểu phí theo 3 nhóm đối tượng & Ưu đãi giới tính',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH12,

                                  if (_feeMode == 'DYNAMIC') ...[
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceSubtle,
                                        borderRadius: AppRadius.borderMd,
                                        border: Border.all(
                                          color: colors.cardBorder,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.female_rounded,
                                                color: AppColors.pink,
                                                size: 20,
                                              ),
                                              AppSpacing.gapW8,
                                              Expanded(
                                                child: Text(
                                                  'Ưu đãi giảm giá cho Nữ',
                                                  style: AppTypography
                                                      .labelMedium
                                                      .bold
                                                      .colored(
                                                        colors.textPrimary,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          AppSpacing.gapH4,
                                          Text(
                                            'Khi quyết toán chia đều chi phí (sân + cầu + phụ phí), hệ thống sẽ trừ trực tiếp số tiền này vào phần đóng của người chơi Nữ.',
                                            style: AppTypography.labelSmall
                                                .colored(colors.textMuted),
                                          ),
                                          AppSpacing.gapH12,
                                          Text(
                                            'Mức giảm trừ cho Nữ mỗi buổi (VNĐ)',
                                            style: AppTypography.labelSmall.bold
                                                .colored(colors.textSecondary),
                                          ),
                                          AppSpacing.gapH4,
                                          TextFormField(
                                            controller:
                                                _dynamicFemaleDiscountController,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: const [
                                              CurrencyThousandsFormatter(),
                                            ],
                                            style: AppTypography.bodyMedium
                                                .colored(colors.textPrimary),
                                            decoration: InputDecoration(
                                              suffixText: 'đ/buổi',
                                              filled: true,
                                              fillColor: colors.inputFill,
                                              border: OutlineInputBorder(
                                                borderRadius: AppRadius.input,
                                                borderSide: BorderSide(
                                                  color: colors.inputBorder,
                                                ),
                                              ),
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else ...[
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceSubtle,
                                        borderRadius: AppRadius.borderMd,
                                        border: Border.all(
                                          color: colors.cardBorder,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .calendar_month_rounded,
                                                      size: 17,
                                                      color: colors.success,
                                                    ),
                                                    AppSpacing.gapW8,
                                                    Flexible(
                                                      child: Text(
                                                        'Hội viên Cố định (Gói Tháng)',
                                                        style: AppTypography
                                                            .labelMedium
                                                            .bold
                                                            .colored(
                                                              colors
                                                                  .textPrimary,
                                                            ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW8,
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.success
                                                      .withValues(alpha: 0.14),
                                                  borderRadius: AppRadius.tag,
                                                ),
                                                child: Text(
                                                  '0đ / buổi chơi',
                                                  style: AppTypography
                                                      .labelSmall
                                                      .bold
                                                      .colored(colors.success),
                                                ),
                                              ),
                                            ],
                                          ),
                                          AppSpacing.gapH4,
                                          Text(
                                            'Đóng quỹ đầu tháng, miễn phí tiền sân & cầu trong các buổi sinh hoạt định kỳ.',
                                            style: AppTypography.labelSmall
                                                .colored(colors.textMuted),
                                          ),
                                          AppSpacing.gapH12,
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Quỹ tháng chuẩn (Nam)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _monthlyFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/tháng',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW12,
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Quỹ tháng (Nữ)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _monthlyFemaleFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/tháng',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Builder(
                                            builder: (context) {
                                              final monthlyMale =
                                                  int.tryParse(
                                                    _monthlyFeeController.text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final monthlyFemale =
                                                  int.tryParse(
                                                    _monthlyFemaleFeeController
                                                        .text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final monthlyDisc =
                                                  (monthlyMale - monthlyFemale)
                                                      .clamp(0, 999999999);
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: colors.success
                                                        .withValues(alpha: 0.1),
                                                    borderRadius: AppRadius.tag,
                                                    border: Border.all(
                                                      color: colors.success
                                                          .withValues(
                                                            alpha: 0.25,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.female_rounded,
                                                        size: 15,
                                                        color: colors.success,
                                                      ),
                                                      AppSpacing.gapW4,
                                                      Text(
                                                        'Ưu đãi tự động giảm trừ cho Nữ: ',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .colored(
                                                              colors
                                                                  .textSecondary,
                                                            ),
                                                      ),
                                                      Text(
                                                        '- ${_formatCurrency(monthlyDisc)} đ/tháng',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .bold
                                                            .colored(
                                                              colors.success,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    AppSpacing.gapH12,

                                    // Nhóm 2: Hội viên theo buổi (DAILY)
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceSubtle,
                                        borderRadius: AppRadius.borderMd,
                                        border: Border.all(
                                          color: colors.cardBorder,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .sports_tennis_rounded,
                                                      size: 17,
                                                      color: colors.primary,
                                                    ),
                                                    AppSpacing.gapW8,
                                                    Flexible(
                                                      child: Text(
                                                        'Hội viên Đóng theo buổi',
                                                        style: AppTypography
                                                            .labelMedium
                                                            .bold
                                                            .colored(
                                                              colors
                                                                  .textPrimary,
                                                            ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW8,
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.primary
                                                      .withValues(alpha: 0.14),
                                                  borderRadius: AppRadius.tag,
                                                ),
                                                child: Text(
                                                  'Đi buổi nào tính buổi đó',
                                                  style: AppTypography
                                                      .labelSmall
                                                      .bold
                                                      .colored(colors.primary),
                                                ),
                                              ),
                                            ],
                                          ),
                                          AppSpacing.gapH12,
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Phí buổi chuẩn (Nam)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _dailyMemberFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/buổi',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW12,
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Phí buổi (Nữ)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _dailyFemaleFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/buổi',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Builder(
                                            builder: (context) {
                                              final dailyMale =
                                                  int.tryParse(
                                                    _dailyMemberFeeController
                                                        .text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final dailyFemale =
                                                  int.tryParse(
                                                    _dailyFemaleFeeController
                                                        .text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final dailyDisc =
                                                  (dailyMale - dailyFemale)
                                                      .clamp(0, 999999999);
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: colors.primary
                                                        .withValues(alpha: 0.1),
                                                    borderRadius: AppRadius.tag,
                                                    border: Border.all(
                                                      color: colors.primary
                                                          .withValues(
                                                            alpha: 0.25,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.female_rounded,
                                                        size: 15,
                                                        color: colors.primary,
                                                      ),
                                                      AppSpacing.gapW4,
                                                      Text(
                                                        'Ưu đãi tự động giảm trừ cho Nữ: ',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .colored(
                                                              colors
                                                                  .textSecondary,
                                                            ),
                                                      ),
                                                      Text(
                                                        '- ${_formatCurrency(dailyDisc)} đ/buổi',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .bold
                                                            .colored(
                                                              colors.primary,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    AppSpacing.gapH12,

                                    // Nhóm 3: Khách vãng lai (GUEST)
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceSubtle,
                                        borderRadius: AppRadius.borderMd,
                                        border: Border.all(
                                          color: colors.cardBorder,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .person_pin_circle_outlined,
                                                      size: 18,
                                                      color: colors.warning,
                                                    ),
                                                    AppSpacing.gapW8,
                                                    Flexible(
                                                      child: Text(
                                                        'Khách giao lưu',
                                                        style: AppTypography
                                                            .labelMedium
                                                            .bold
                                                            .colored(
                                                              colors
                                                                  .textPrimary,
                                                            ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW8,
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.warning
                                                      .withValues(alpha: 0.15),
                                                  borderRadius: AppRadius.tag,
                                                ),
                                                child: Text(
                                                  'Phí giao lưu',
                                                  style: AppTypography
                                                      .labelSmall
                                                      .bold
                                                      .colored(colors.warning),
                                                ),
                                              ),
                                            ],
                                          ),
                                          AppSpacing.gapH12,
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Phí vãng lai chuẩn (Nam)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _guestFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/buổi',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              AppSpacing.gapW12,
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Phí vãng lai (Nữ)',
                                                      style: AppTypography
                                                          .labelSmall
                                                          .bold
                                                          .colored(
                                                            colors
                                                                .textSecondary,
                                                          ),
                                                    ),
                                                    AppSpacing.gapH4,
                                                    TextFormField(
                                                      controller:
                                                          _guestFemaleFeeController,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: const [
                                                        CurrencyThousandsFormatter(),
                                                      ],
                                                      style: AppTypography
                                                          .bodyMedium
                                                          .colored(
                                                            colors.textPrimary,
                                                          ),
                                                      decoration: InputDecoration(
                                                        suffixText: 'đ/buổi',
                                                        filled: true,
                                                        fillColor:
                                                            colors.inputFill,
                                                        border: OutlineInputBorder(
                                                          borderRadius:
                                                              AppRadius.input,
                                                          borderSide: BorderSide(
                                                            color: colors
                                                                .inputBorder,
                                                          ),
                                                        ),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 8,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Builder(
                                            builder: (context) {
                                              final guestFee =
                                                  int.tryParse(
                                                    _guestFeeController.text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final guestFemale =
                                                  int.tryParse(
                                                    _guestFemaleFeeController
                                                        .text
                                                        .replaceAll('.', '')
                                                        .trim(),
                                                  ) ??
                                                  0;
                                              final guestDisc =
                                                  (guestFee - guestFemale)
                                                      .clamp(0, 999999999);
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: colors.warning
                                                        .withValues(alpha: 0.1),
                                                    borderRadius: AppRadius.tag,
                                                    border: Border.all(
                                                      color: colors.warning
                                                          .withValues(
                                                            alpha: 0.25,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.female_rounded,
                                                        size: 15,
                                                        color: colors.warning,
                                                      ),
                                                      AppSpacing.gapW4,
                                                      Text(
                                                        'Ưu đãi tự động giảm trừ cho Nữ: ',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .colored(
                                                              colors
                                                                  .textSecondary,
                                                            ),
                                                      ),
                                                      Text(
                                                        '- ${_formatCurrency(guestDisc)} đ/buổi',
                                                        style: AppTypography
                                                            .labelSmall
                                                            .bold
                                                            .colored(
                                                              colors.warning,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    AppSpacing.gapH16,
                                  ],
                                  AppSpacing.gapH16,

                                  // Khối 3: Bảng mô phỏng nhanh (Live Fee Preview)
                                  _buildLiveFeeSimulationPreview(),
                                ],
                              ),
                              AppSpacing.gapH16,

                              // Section: Tài khoản ngân hàng
                              if (canManageFee)
                                _buildSectionCard(
                                  title: context.l10n.payment_bank_settings,
                                  icon: Icons.qr_code_2_rounded,
                                  children: [
                                    Text(
                                      context.l10n.payment_bank_snapshot_note,
                                      style: AppTypography.bodySmall.colored(
                                        colors.textSecondary,
                                      ),
                                    ),
                                    AppSpacing.gapH8,
                                    if (_bankMissing)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: Text(
                                          context.l10n.payment_bank_unavailable,
                                          style: AppTypography.bodySmall
                                              .colored(colors.warning),
                                        ),
                                      ),
                                    if (_isBankLoading)
                                      const Center(
                                        child: Padding(
                                          padding: EdgeInsets.all(16),
                                          child: CircularProgressIndicator(),
                                        ),
                                      ),
                                    if (_bankError != null)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: Text(
                                          _bankError!,
                                          style: AppTypography.bodySmall
                                              .colored(colors.error),
                                        ),
                                      ),
                                    if (_bankError != null)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton(
                                          onPressed: _isBankLoading
                                              ? null
                                              : _retryLoadPaymentBank,
                                          child: Text(
                                            context.l10n.payment_retry,
                                          ),
                                        ),
                                      ),
                                    DropdownButtonFormField<VietQrBankOption>(
                                      value: _selectedBank,
                                      isExpanded: true,
                                      itemHeight: null,
                                      menuMaxHeight: 420,
                                      dropdownColor: colors.cardBackground,
                                      borderRadius: AppRadius.borderMd,
                                      elevation: 6,
                                      focusColor: colors.primaryContainer,
                                      decoration: InputDecoration(
                                        labelText:
                                            context.l10n.payment_bank_select,
                                        prefixIcon: const Icon(
                                          Icons.account_balance_rounded,
                                        ),
                                        filled: true,
                                        fillColor: colors.inputFill,
                                      ),
                                      items: vietQrBankDirectory
                                          .map(
                                            (bank) =>
                                                DropdownMenuItem<
                                                  VietQrBankOption
                                                >(
                                                  value: bank,
                                                  enabled:
                                                      bank.transferSupported,
                                                  child: _buildBankOptionTile(
                                                    bank,
                                                    colors,
                                                    selected:
                                                        bank == _selectedBank,
                                                  ),
                                                ),
                                          )
                                          .toList(),
                                      selectedItemBuilder: (context) =>
                                          vietQrBankDirectory
                                              .map(
                                                (bank) => Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: Text(
                                                    bank.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppTypography
                                                        .titleSmall
                                                        .bold
                                                        .colored(
                                                          bank.transferSupported
                                                              ? colors
                                                                    .textPrimary
                                                              : colors
                                                                    .textDisabled,
                                                        ),
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                      onChanged: _isBankSaving || _isBankLoading
                                          ? null
                                          : (bank) => setState(
                                              () => _selectedBank = bank,
                                            ),
                                    ),
                                    AppSpacing.gapH16,
                                    TextField(
                                      controller: _bankAccountController,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      maxLength: 19,
                                      decoration: InputDecoration(
                                        labelText:
                                            context.l10n.payment_account_number,
                                        counterText: '',
                                      ),
                                    ),
                                    AppSpacing.gapH16,
                                    TextField(
                                      controller: _bankHolderController,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      maxLength: 255,
                                      decoration: InputDecoration(
                                        labelText:
                                            context.l10n.payment_account_holder,
                                        counterText: '',
                                      ),
                                    ),
                                    AppSpacing.gapH16,
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed:
                                            _isBankSaving || _isBankLoading
                                            ? null
                                            : _savePaymentBank,
                                        icon: _isBankSaving
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(Icons.save_rounded),
                                        label: Text(
                                          context.l10n.payment_bank_save,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              AppSpacing.gapH16,
                              if (canManageFee)
                                _buildSectionCard(
                                  title:
                                      context.l10n.sepay_club_settings_section,
                                  icon: Icons.account_balance_rounded,
                                  children: [
                                    Text(
                                      context
                                          .l10n
                                          .sepay_club_settings_description,
                                      style: AppTypography.bodySmall.colored(
                                        colors.textSecondary,
                                      ),
                                    ),
                                    AppSpacing.gapH12,
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        icon: const Icon(
                                          Icons.hub_outlined,
                                          size: 18,
                                        ),
                                        label: Text(
                                          context.l10n.sepay_manage_connection,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: colors.primary,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: AppRadius.button,
                                          ),
                                        ),
                                        onPressed: () => context.push(
                                          '/club/${widget.clubId}/sepay',
                                        ),
                                      ),
                                    ),
                                    AppSpacing.gapH8,
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        icon: const Icon(
                                          Icons.receipt_long_outlined,
                                          size: 18,
                                        ),
                                        label: Text(
                                          context
                                              .l10n
                                              .sepay_view_reconciliations,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: colors.primary,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: AppRadius.button,
                                          ),
                                        ),
                                        onPressed: () => context.push(
                                          '/club/${widget.clubId}/reconciliations',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              AppSpacing.gapH16,

                              AppSpacing.gapH32,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Tab 4: Hội Viên Tháng (Điều kiện xét duyệt)
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.base,
                        vertical: AppSpacing.md,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 768),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionCard(
                                title: 'Điều Kiện Xét Duyệt Hội Viên Tháng',
                                icon: Icons.card_membership_outlined,
                                children: [
                                  Text(
                                    'Cấu hình điểm uy tín tối thiểu và số buổi tham gia tối thiểu yêu cầu để người chơi đạt điều kiện xét duyệt lên hội viên gói tháng.',
                                    style: AppTypography.bodySmall.colored(
                                      colors.textSecondary,
                                    ),
                                  ),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Điểm Uy Tín Tối Thiểu (0 - 100)',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _monthlyReputationController,
                                    enabled: canManageInfo,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Ví dụ: 90 (Bỏ trống nếu không áp dụng)',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.star_rate_rounded,
                                        color: colors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                    validator: (v) {
                                      final raw = v?.trim() ?? '';
                                      if (raw.isEmpty) return null;
                                      final num = int.tryParse(raw);
                                      if (num == null || num < 0 || num > 100) {
                                        return 'Điểm uy tín phải từ 0 đến 100';
                                      }
                                      return null;
                                    },
                                  ),
                                  AppSpacing.gapH16,
                                  Text(
                                    'Số Buổi Tham Gia Tối Thiểu (kể từ ngày tham gia)',
                                    style: AppTypography.labelMedium.bold
                                        .colored(colors.textPrimary),
                                  ),
                                  AppSpacing.gapH8,
                                  TextFormField(
                                    controller: _monthlySessionsController,
                                    enabled: canManageInfo,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Ví dụ: 5 (Bỏ trống nếu không áp dụng)',
                                      filled: true,
                                      fillColor: colors.inputFill,
                                      prefixIcon: Icon(
                                        Icons.event_available_rounded,
                                        color: colors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: AppRadius.borderMd,
                                        borderSide: BorderSide(
                                          color: colors.inputBorder,
                                        ),
                                      ),
                                    ),
                                    validator: (v) {
                                      final raw = v?.trim() ?? '';
                                      if (raw.isEmpty) return null;
                                      final num = int.tryParse(raw);
                                      if (num == null ||
                                          num <= 0 ||
                                          num > 2147483647) {
                                        return 'Số buổi phải lớn hơn 0';
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Tab 5: Phân quyền vai trò
                    ClubRoleManagementScreen(
                      clubId: widget.clubId,
                      embedded: true,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
    bool isDanger = false,
  }) {
    return Container(
      width: double.infinity,
      padding: AppSpacing.allBase,
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: AppRadius.card,
        border: Border.all(
          color: isDanger
              ? colors.error.withValues(alpha: 0.35)
              : colors.cardBorder,
        ),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: (isDanger ? colors.error : colors.primary).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: AppRadius.borderSm,
                ),
                child: Icon(
                  icon,
                  color: isDanger ? colors.error : colors.primary,
                  size: 18,
                ),
              ),
              AppSpacing.gapW8,
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.titleMedium.bold.colored(
                    isDanger ? colors.error : colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          Divider(color: colors.cardBorder, height: 24),
          ...children,
        ],
      ),
    );
  }

  String _formatCurrency(int amount) {
    final str = amount.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(str[i]);
    }
    return buffer.toString();
  }

  Widget _buildLiveFeeSimulationPreview() {
    if (_feeMode == 'DYNAMIC') {
      final dynDisc =
          int.tryParse(
            _dynamicFemaleDiscountController.text.replaceAll('.', '').trim(),
          ) ??
          10000;
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.06),
          borderRadius: AppRadius.borderMd,
          border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.calculate_outlined, size: 17, color: colors.primary),
                AppSpacing.gapW8,
                Flexible(
                  child: Text(
                    'Bảng Tóm Tắt Áp Dụng Khi Chốt Sổ Buổi Chơi',
                    style: AppTypography.labelMedium.bold.colored(
                      colors.primary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            AppSpacing.gapH8,
            _buildPreviewRow(
              label: 'Phương thức phân bổ',
              value: 'Chia đều thực tế (Sân + Cầu + Nước) cho toàn bộ tay vợt',
            ),
            AppSpacing.gapH4,
            _buildPreviewRow(
              label: 'Ưu đãi tay vợt Nữ',
              value:
                  'Trừ trực tiếp ${_formatCurrency(dynDisc)} đ/người vào phần chia',
            ),
            AppSpacing.gapH4,
            _buildPreviewRow(
              label: 'Quy tắc làm tròn VietQR',
              value: 'Làm tròn chẵn ${_roundRule ~/ 1000}.000đ',
            ),
          ],
        ),
      );
    }

    final monthlyMale =
        int.tryParse(_monthlyFeeController.text.replaceAll('.', '').trim()) ??
        500000;
    final monthlyFemale =
        int.tryParse(
          _monthlyFemaleFeeController.text.replaceAll('.', '').trim(),
        ) ??
        450000;

    final dailyMale =
        int.tryParse(
          _dailyMemberFeeController.text.replaceAll('.', '').trim(),
        ) ??
        50000;
    final dailyFemale =
        int.tryParse(
          _dailyFemaleFeeController.text.replaceAll('.', '').trim(),
        ) ??
        40000;

    final guestFee =
        int.tryParse(_guestFeeController.text.replaceAll('.', '').trim()) ??
        70000;
    final guestFemale =
        int.tryParse(
          _guestFemaleFeeController.text.replaceAll('.', '').trim(),
        ) ??
        60000;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: AppRadius.borderMd,
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_outlined, size: 17, color: colors.primary),
              AppSpacing.gapW8,
              Flexible(
                child: Text(
                  'Bảng Tóm Tắt Áp Dụng Khi Chốt Sổ Buổi Chơi',
                  style: AppTypography.labelMedium.bold.colored(colors.primary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          AppSpacing.gapH8,
          _buildPreviewRow(
            label: 'Hội viên Gói Tháng (Nam / Nữ)',
            value:
                '${_formatCurrency(monthlyMale)} đ / ${_formatCurrency(monthlyFemale)} đ (Ra sân: 0 đ/buổi)',
          ),
          AppSpacing.gapH4,
          _buildPreviewRow(
            label: 'Hội viên Theo buổi (Nam / Nữ)',
            value:
                '${_formatCurrency(dailyMale)} đ / ${_formatCurrency(dailyFemale)} đ mỗi buổi',
          ),
          AppSpacing.gapH4,
          _buildPreviewRow(
            label: 'Khách giao lưu (Nam / Nữ)',
            value:
                '${_formatCurrency(guestFee)} đ / ${_formatCurrency(guestFemale)} đ mỗi buổi',
          ),
          AppSpacing.gapH4,
          _buildPreviewRow(
            label: 'Quy tắc làm tròn VietQR',
            value: 'Làm tròn chẵn ${_roundRule ~/ 1000}.000đ',
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewRow({required String label, required String value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: AppTypography.labelSmall.colored(colors.textSecondary),
            ),
          ),
          AppSpacing.gapW8,
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.labelSmall.bold.colored(colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class CurrencyThousandsFormatter extends TextInputFormatter {
  const CurrencyThousandsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    final cleanDigits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final buffer = StringBuffer();
    for (int i = 0; i < cleanDigits.length; i++) {
      if (i > 0 && (cleanDigits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(cleanDigits[i]);
    }
    final formatted = buffer.toString();

    final digitsBeforeCursor = newValue.selection.baseOffset >= 0
        ? newValue.text
              .substring(
                0,
                newValue.selection.baseOffset.clamp(0, newValue.text.length),
              )
              .replaceAll(RegExp(r'\D'), '')
              .length
        : cleanDigits.length;

    int newCursorOffset = 0;
    int digitsSeen = 0;
    for (int i = 0; i < formatted.length; i++) {
      if (formatted[i] != '.') {
        digitsSeen++;
      }
      if (digitsSeen == digitsBeforeCursor) {
        newCursorOffset = i + 1;
        break;
      }
    }
    if (digitsSeen < digitsBeforeCursor) {
      newCursorOffset = formatted.length;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: newCursorOffset.clamp(0, formatted.length),
      ),
    );
  }
}
