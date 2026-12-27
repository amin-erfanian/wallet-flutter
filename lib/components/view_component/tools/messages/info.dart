// Port of components/view-component/tools/messages/info.vue: the header's
// info button and its sheet, what to do when a bank SMS is read wrong.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../router/config/route_names.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_header_button.dart';
import '../../../common/base/base_icon.dart';

class MessagesInfo extends StatelessWidget {
  const MessagesInfo({super.key});

  Future<void> _open(BuildContext context) async {
    final wantsSupport = await showPoolatoSheet<bool>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => const _InfoSheet(),
    );
    if (wantsSupport == true && context.mounted) await context.pushNamed(RouteNames.support);
  }

  @override
  Widget build(BuildContext context) => BaseHeaderButton(
        key: const ValueKey('messages-info'),
        icon: 'info',
        label: 'راهنمای پیامک بانکی',
        onPressed: () => _open(context),
      );
}

class _InfoSheet extends StatelessWidget {
  const _InfoSheet();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(6)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(4),
        children: [
          Row(
            spacing: space(3),
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p['primary-container']),
                child: BaseIcon('sms', size: 22, color: p['on-primary-container']),
              ),
              Expanded(
                child: Text('اشکال در خواندن پیامک بانکی',
                    style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
              ),
            ],
          ),
          // the message on its own card, like the other sheets' boxes
          Container(
            padding: EdgeInsets.all(space(3.5)),
            decoration:
                BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(Radii.r3x)),
            child: Text(
              'لطفا در صورتی که خواندن پیامک بانکی شما با مشکل مواجه شده، برای حل مشکل در سریع ترین زمان ممکن، به پشتیبانی پولاتو پیام بدین.',
              style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
            ),
          ),
          Column(
            spacing: space(2),
            children: [
              BaseButton(
                key: const ValueKey('messages-info-support'),
                isBlock: true,
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('تماس با پشتیبانی'),
              ),
              BaseButton(
                key: const ValueKey('messages-info-close'),
                isBlock: true,
                variant: ButtonVariant.tonal,
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('متوجه شدم'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
