// Port of views/tools/account/account-avatar.vue (1.25): a round avatar with
// the initials (first letters of the first and last names; one name: its
// first two letters), or the user icon when there is no name.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

String accountInitials(String? firstName, String? lastName) {
  final first = firstName?.trim() ?? '';
  final last = lastName?.trim() ?? '';
  // JS string indexing: one UTF-16 unit, like first[0]
  if (first.isNotEmpty && last.isNotEmpty) return '${first[0]}${last[0]}';
  final name = first.isNotEmpty ? first : last;
  return name.length > 2 ? name.substring(0, 2) : name;
}

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, this.firstName = '', this.lastName = '', this.size = 56});

  final String? firstName;
  final String? lastName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initials = accountInitials(firstName, lastName);
    final color = p['on-primary-container'];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: p['primary-container']),
        child: initials.isNotEmpty
            ? Text(
                initials,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: color,
                ),
              )
            : BaseIcon('user.outline', size: size * 0.45, color: color),
      ),
    );
  }
}
