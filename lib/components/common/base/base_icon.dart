// Port of components/common/base/base-icon.vue.
// <BaseIcon iconName="wallet" path="/banks" /> -> BaseIcon('wallet', path: '/banks').
// SVGs were extracted 1:1 from components/common/icons/**.icon.vue into assets/icons.
// `currentColor` resolves to [color] (CSS `color`), defaulting to the IconTheme color.
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

class BaseIcon extends StatelessWidget {
  const BaseIcon(
    this.iconName, {
    super.key,
    this.path = '',
    this.size,
    this.width,
    this.height,
    this.color,
  });

  final String iconName;
  final String path;
  final double? size;
  final double? width;
  final double? height;
  final Color? color;

  static String assetFor(String iconName, [String path = '']) =>
      'assets/icons$path/$iconName.svg';

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedColor = color ?? iconTheme.color ?? const Color(0xFF737579);
    final w = width ?? size ?? iconTheme.size ?? 24;
    final h = height ?? size ?? iconTheme.size ?? 24;
    return SvgPicture.asset(
      assetFor(iconName, path),
      width: w,
      height: h,
      theme: SvgTheme(currentColor: resolvedColor),
      placeholderBuilder: (_) => SizedBox(width: w, height: h),
    );
  }
}
