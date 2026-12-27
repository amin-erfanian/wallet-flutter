// Port of views/due/event.vue: a tile in the due page's header that opens a
// kind of event's own page.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class Event extends StatelessWidget {
  const Event({super.key, required this.title, required this.icon, required this.redirectUrl});

  final String title;
  final String icon;

  /// a route name
  final String redirectUrl;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.pushNamed(redirectUrl),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(1.5), horizontal: space(1)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
          child: Column(
            children: [
              SizedBox(width: 32, height: 32, child: Center(child: BaseIcon(icon, size: 18, color: p.textOnMain10))),
              SizedBox(height: space(0.5)),
              Text(
                title,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
