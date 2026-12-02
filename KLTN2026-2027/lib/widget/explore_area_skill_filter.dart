import 'package:flutter/material.dart';

import '../app/provider/localization_provider.dart';
import '../app/theme/theme.dart';
import '../domain/enums/session_enums.dart';

const List<String> vietnamProvinces = [
  'Thành phố Hồ Chí Minh',
  'Hà Nội',
  'Đà Nẵng',
  'Hải Phòng',
  'Cần Thơ',
  'An Giang',
  'Bà Rịa - Vũng Tàu',
  'Bắc Giang',
  'Bắc Kạn',
  'Bạc Liêu',
  'Bắc Ninh',
  'Bến Tre',
  'Bình Định',
  'Bình Dương',
  'Bình Phước',
  'Bình Thuận',
  'Cà Mau',
  'Cao Bằng',
  'Đắk Lắk',
  'Đắk Nông',
  'Điện Biên',
  'Đồng Nai',
  'Đồng Tháp',
  'Gia Lai',
  'Hà Giang',
  'Hà Nam',
  'Hà Tĩnh',
  'Hải Dương',
  'Hậu Giang',
  'Hòa Bình',
  'Hưng Yên',
  'Khánh Hòa',
  'Kiên Giang',
  'Kon Tum',
  'Lai Châu',
  'Lâm Đồng',
  'Lạng Sơn',
  'Lào Cai',
  'Long An',
  'Nam Định',
  'Nghệ An',
  'Ninh Bình',
  'Ninh Thuận',
  'Phú Thọ',
  'Phú Yên',
  'Quảng Bình',
  'Quảng Nam',
  'Quảng Ngãi',
  'Quảng Ninh',
  'Quảng Trị',
  'Sóc Trăng',
  'Sơn La',
  'Tây Ninh',
  'Thái Bình',
  'Thái Nguyên',
  'Thanh Hóa',
  'Thừa Thiên Huế',
  'Tiền Giang',
  'Trà Vinh',
  'Tuyên Quang',
  'Vĩnh Long',
  'Vĩnh Phúc',
  'Yên Bái',
];

String normalizeVietnameseText(String input) {
  const accented =
      'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const plain =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final codeUnit in input.trim().toLowerCase().runes) {
    final ch = String.fromCharCode(codeUnit);
    final idx = accented.indexOf(ch);
    buffer.write(idx >= 0 ? plain[idx] : ch);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

List<String> buildAreaFilterOptions(Iterable<String?> addresses) {
  final seen = <String>{};
  final areas = <String>[];
  final numericOnly = RegExp(r'^\d+$');

  void addOption(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || numericOnly.hasMatch(trimmed)) return;
    final key = normalizeVietnameseText(trimmed);
    if (seen.add(key)) {
      areas.add(trimmed);
    }
  }

  for (final province in vietnamProvinces) {
    addOption(province);
  }

  for (final address in addresses) {
    if (address == null || address.trim().isEmpty) continue;
    final parts = address
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length < 2) continue;
    for (final segment in parts.sublist(1).reversed) {
      addOption(segment);
    }
  }
  return areas;
}

bool matchesAreaFilter(String? selectedArea, Iterable<String?> addressParts) {
  final rawArea = selectedArea?.trim() ?? '';
  if (rawArea.isEmpty) return true;

  final normalizedTarget = normalizeVietnameseText(rawArea);
  final combined = normalizeVietnameseText(
    addressParts.whereType<String>().join(' '),
  );
  if (combined.contains(normalizedTarget)) return true;

  if (normalizedTarget == 'thanh pho ho chi minh') {
    return combined.contains('ho chi minh') ||
        combined.contains('tp.hcm') ||
        combined.contains('tp hcm') ||
        combined.contains('tphcm') ||
        RegExp(r'\bhcm\b').hasMatch(combined);
  }
  if (normalizedTarget == 'thua thien hue') {
    return RegExp(r'\bhue\b').hasMatch(combined);
  }
  if (normalizedTarget == 'ba ria - vung tau') {
    return combined.contains('vung tau') || combined.contains('ba ria');
  }
  return false;
}

class ExploreAreaSkillFilterRow extends StatelessWidget {
  final String? selectedArea;
  final SkillLevel? selectedSkill;
  final VoidCallback onTapArea;
  final VoidCallback onTapSkill;

  const ExploreAreaSkillFilterRow({
    super.key,
    required this.selectedArea,
    required this.selectedSkill,
    required this.onTapArea,
    required this.onTapSkill,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: _FilterSelectorPill(
            icon: Icons.location_on_outlined,
            label: selectedArea ?? l10n.explore_all_areas,
            isSelected: selectedArea != null,
            onTap: onTapArea,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _FilterSelectorPill(
            icon: Icons.military_tech_outlined,
            label: selectedSkill?.displayName ?? l10n.explore_all_skills,
            isSelected: selectedSkill != null,
            onTap: onTapSkill,
          ),
        ),
      ],
    );
  }
}

class _FilterSelectorPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterSelectorPill({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? colors.primaryContainer : colors.inputFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? colors.primary : colors.cardBorder,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? colors.primary : colors.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? colors.primary : colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: isSelected ? colors.primary : colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

void showAreaPickerSheet(
  BuildContext context, {
  required List<String> availableAreas,
  required String? selectedArea,
  required ValueChanged<String?> onSelected,
}) {
  final l10n = context.l10n;
  final options = <(String?, String, String?)>[
    (null, l10n.explore_all_areas, null),
    ...availableAreas.map((area) => (area, area, null)),
  ];

  _showPickerSheet<String?>(
    context,
    title: l10n.explore_select_area,
    options: options,
    selectedValue: selectedArea,
    searchable: true,
    searchHint: l10n.explore_search_area_hint,
    allowCustomQuery: true,
    onSelected: onSelected,
  );
}

void showSkillPickerSheet(
  BuildContext context, {
  required SkillLevel? selectedSkill,
  required ValueChanged<SkillLevel?> onSelected,
}) {
  final l10n = context.l10n;
  final options = <(SkillLevel?, String, String?)>[
    (null, l10n.explore_all_skills, null),
    ...SkillLevel.values.map((s) => (s, s.displayName, s.description)),
  ];

  _showPickerSheet<SkillLevel?>(
    context,
    title: l10n.explore_select_skill,
    options: options,
    selectedValue: selectedSkill,
    searchable: false,
    onSelected: onSelected,
  );
}

void _showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T, String, String?)> options,
  required T selectedValue,
  required bool searchable,
  String? searchHint,
  bool allowCustomQuery = false,
  required ValueChanged<T> onSelected,
}) {
  final colors = context.colors;
  final l10n = context.l10n;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      var query = '';
      return StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          final normalizedQuery = normalizeVietnameseText(query);
          final filtered = normalizedQuery.isEmpty
              ? options
              : options.where((opt) {
                  if (opt.$1 == null) return true;
                  return normalizeVietnameseText(opt.$2).contains(normalizedQuery);
                }).toList();

          final showCustomRow = allowCustomQuery &&
              normalizedQuery.isNotEmpty &&
              !options.any((opt) =>
                  opt.$1 != null &&
                  normalizeVietnameseText(opt.$2) == normalizedQuery);

          final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.72,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: colors.cardBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                      if (searchable) ...[
                        const SizedBox(height: 10),
                        TextField(
                          autofocus: false,
                          decoration: InputDecoration(
                            hintText: searchHint,
                            hintStyle: TextStyle(fontSize: 13, color: colors.textMuted),
                            prefixIcon: Icon(Icons.search_rounded, color: colors.textMuted, size: 20),
                            filled: true,
                            fillColor: colors.inputFill,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: colors.cardBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: colors.cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: colors.primary, width: 1.5),
                            ),
                          ),
                          onChanged: (val) => setModalState(() => query = val),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: filtered.length + (showCustomRow ? 1 : 0),
                          separatorBuilder: (_, _) => Divider(height: 1, color: colors.divider),
                          itemBuilder: (itemCtx, index) {
                            if (index >= filtered.length) {
                              final customArea = query.trim();
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                leading: Icon(Icons.travel_explore_rounded, color: colors.primary, size: 20),
                                title: Text(
                                  l10n.explore_filter_custom_area(customArea),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primary,
                                  ),
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  onSelected(customArea as T);
                                },
                              );
                            }

                            final (value, label, subtitle) = filtered[index];
                            final isSelected = value == selectedValue;
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                              title: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  color: isSelected ? colors.primary : colors.textPrimary,
                                ),
                              ),
                              subtitle: subtitle != null
                                  ? Text(
                                      subtitle,
                                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                                    )
                                  : null,
                              trailing: isSelected
                                  ? Icon(Icons.check_circle_rounded, color: colors.primary, size: 20)
                                  : null,
                              onTap: () {
                                Navigator.of(ctx).pop();
                                onSelected(value);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
