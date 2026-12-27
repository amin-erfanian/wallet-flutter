// Port of views/tools/tx-messages/tx-messages-view.vue: which bank wallets
// read SMS, and from which numbers. The unused draft code of the Vue file
// isn't ported.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/view_component/tools/messages/info.dart';
import '../../../router/config/route_names.dart';
import '../../../services/sms_reader_service.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/js_values.dart';
import '../../add_resource/add_resource_view.dart';
import '../../add_resource/resource_form_parts.dart' show ResourceFormResult;
import '../resources/resources.dart' show openEditResource;

class TxMessagesView extends ConsumerStatefulWidget {
  const TxMessagesView({super.key});

  @override
  ConsumerState<TxMessagesView> createState() => _TxMessagesViewState();
}

class _TxMessagesViewState extends ConsumerState<TxMessagesView> {
  @override
  void initState() {
    super.initState();
    if (ref.read(resourceProvider).allResources.isEmpty) {
      final store = ref.read(resourceProvider.notifier);
      Future.microtask(store.getAllResources);
    }
  }

  Future<void> _openEditResource(Rec resource) async {
    final store = ref.read(resourceProvider.notifier);
    final result = await openEditResource(context, resource);
    // Refresh resources after update
    if (result == ResourceFormResult.updated) await store.getAllResources();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bankResources = [
      for (final resource in ref.watch(resourceProvider.select((s) => s.allResources)))
        if (resource['type'] == 'bank' && !jsTruthy(resource['isDeleted'])) resource,
    ];
    final widgets = ref.watch(userProvider).data['widgets'];
    final isTxMessagesWidgetActive = widgets is List && widgets.any((w) => w is Map && w['key'] == 'tx-messages');

    final text = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10);
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'تنظیم پیامک‌های بانکی', returnPath: '/', appendCorner: MessagesInfo()),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.all(space(4)),
                  children: bankResources.isEmpty
                      ? [_empty(p)]
                      : [
                          Padding(
                            padding: EdgeInsets.all(space(4)),
                            child: Column(
                              children: [
                                Text(
                                  'برای تنظیم خواندن پیامک بانکی، باید خواندن پیامک کیف پول را فعال کرده و برای آن سرشماره انتخاب کنید.',
                                  textAlign: TextAlign.center,
                                  style: text,
                                ),
                                if (!smsReaderService.isNative)
                                  Text('این قابلیت تنها در نسخه اندروید پشتیبانی می‌شود.',
                                      textAlign: TextAlign.center, style: text),
                              ],
                            ),
                          ),
                          if (!isTxMessagesWidgetActive)
                            Container(
                              margin: EdgeInsets.only(top: space(3)),
                              padding: EdgeInsets.all(space(4)),
                              decoration: _card(p),
                              child: Column(
                                spacing: space(2),
                                children: [
                                  Text(
                                    'برای مشاهده پیامک‌های شناسایی شده، ویجت پیامک‌های جدید را به داشبورد اضافه کنید.',
                                    textAlign: TextAlign.center,
                                    style: text,
                                  ),
                                  BaseButton(
                                    key: const ValueKey('messages-add-widget'),
                                    isBlock: true,
                                    size: ButtonSize.medium,
                                    onPressed: () => context.pushNamed(RouteNames.dashboardSettings),
                                    child: const Text('اضافه کردن ویجت پیامک‌ها'),
                                  ),
                                ],
                              ),
                            ),
                          for (final resource in bankResources)
                            Padding(padding: EdgeInsets.only(top: space(3)), child: _resource(p, resource)),
                        ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _card(PoolatoColors p) => BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(2)),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      );

  Widget _empty(PoolatoColors p) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 200),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: space(10),
          children: [
            Text(
              'برای تنظیم خواندن پیامک، باید حداقل یک کیف پول بانکی اضافه کرده و برای آن سرشماره انتخاب کنید.',
              textAlign: TextAlign.center,
              style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain30),
            ),
            BaseButton(
              key: const ValueKey('messages-add-wallet'),
              isBlock: true,
              onPressed: () => showAddResourceFlow(context, ref),
              child: const Text('افزودن کیف پول بانکی'),
            ),
          ],
        ),
      );

  Widget _resource(PoolatoColors p, Rec resource) {
    final numbers = [for (final n in resource['smsPhoneNumbers'] as List? ?? const []) '$n'];
    final isEnabled = jsTruthy(resource['smsReadingEnabled']);
    final small = PoolatoTypography.bodySmall;
    final disabledText = !isEnabled
        ? 'خواندن پیامک فعال نشده'
        : numbers.isEmpty
            ? 'سرشماره بانکی اضافه نشده'
            : null;
    return GestureDetector(
      key: ValueKey('messages-wallet-${resource['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openEditResource(resource),
      child: Container(
        padding: EdgeInsets.all(space(4)),
        decoration: _card(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: space(3),
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.icon(resource['color'] as String?),
                    borderRadius: BorderRadius.circular(space(4)),
                  ),
                  child: BaseIcon('${resource['icon'] ?? ''}', size: 28, color: const Color(0xFFFFFFFF)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: space(1),
                    children: [
                      Text('${resource['name'] ?? ''}',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10)),
                      if (disabledText != null)
                        Opacity(
                          opacity: 0.6,
                          child: Text(disabledText, style: small.copyWith(color: p.textOnMain30)),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(child: BaseIcon('edit', size: 20, color: p.textOnMain10)),
                ),
              ],
            ),
            if (isEnabled && numbers.isNotEmpty)
              Container(
                margin: EdgeInsets.only(top: space(4)),
                padding: EdgeInsets.only(top: space(4)),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border10))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: space(2),
                  children: [
                    Text('سرشماره ها', style: small.copyWith(color: p.textOnMain10)),
                    for (final phone in numbers)
                      Container(
                        padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                        decoration:
                            BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(space(2))),
                        child: Text(
                          phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          style: small.copyWith(fontFamily: 'monospace', fontSize: 13, color: p.textOnMain10),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
