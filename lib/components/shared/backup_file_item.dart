// Port of components/shared/backup-file-item.vue.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../libs/jalaali.dart' show toJalaali;
import '../../utilities/persian_digits.dart' show toFaTime;
import '../../utilities/persian_to_english_digits_utilities.dart';
import '../common/base/base_icon.dart';

/// "۱۴۰۵/۰۵/۲۹ - ۱۴:۳۰"
String formatBackupDate(int? modifiedAt) {
  if (modifiedAt == null || modifiedAt == 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(modifiedAt);
  final (:jy, :jm, :jd) = toJalaali(date);
  String pad(int value) => '$value'.padLeft(2, '0');
  return '${englishToPersianDigits('$jy/${pad(jm)}/${pad(jd)}')} - ${toFaTime(date)}';
}

String formatBackupSize(int size) {
  if (size >= 1024 * 1024) return '${(size / 1024 / 1024).toStringAsFixed(1)}MB';
  if (size >= 1024) return '${(size / 1024).round()}KB';
  return '${size}B';
}

class BackupFileItem extends StatelessWidget {
  const BackupFileItem({super.key, required this.name, required this.size, this.modifiedAt, this.append});

  final String name;
  final int size;
  final int? modifiedAt;
  final Widget? append;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final meta = PoolatoTypography.vLabelSmall.copyWith(color: p.textOnMain30);
    return Row(
      spacing: space(3),
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r2x)),
          child: BaseIcon('file', size: 22, color: p.textOnMain20),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: space(1),
            children: [
              Text(
                name,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.right,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.vBodySmall.copyWith(color: p.textOnMain10),
              ),
              Row(
                spacing: space(2),
                children: [
                  Text(formatBackupDate(modifiedAt), style: meta),
                  Container(width: 1, height: 12, color: p.border10),
                  Text(formatBackupSize(size), textDirection: TextDirection.ltr, style: meta),
                ],
              ),
            ],
          ),
        ),
        ?append,
      ],
    );
  }
}
