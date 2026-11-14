// Port of components/general/profile-avatar.vue: 100px circle, male/female
// illustration (shirt = palette primary by default), optional crown for Plus.
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/poolato_colors.dart';
import '../common/base/base_icon.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, this.gender = 'male', this.isPremium = false, this.shirtColor});
  final String gender;
  final bool isPremium;

  /// Defaults to --palette-primary (the CSS rule overrode the prop).
  final Color? shirtColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isMale = gender != 'female';
    return SizedBox(
      width: 100,
      height: 100,
      child: ClipOval(
        child: ColoredBox(
          color: p.background,
          child: Stack(
            alignment: Alignment.center,
            children: [
              OverflowBox(
                maxWidth: 104,
                maxHeight: 104,
                child: SvgPicture.asset(
                  'assets/images/avatar/${isMale ? 'male' : 'female'}.svg',
                  width: 104,
                  height: 104,
                  theme: SvgTheme(currentColor: shirtColor ?? p.primary),
                ),
              ),
              if (isPremium)
                Positioned(
                  left: isMale ? 26 : 28,
                  top: isMale ? 12 : 10,
                  child: Transform.rotate(
                    angle: -24 * 3.141592653589793 / 180,
                    child: const BaseIcon('crown', size: 24, color: Color(0xFFEFBF04)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
