// Port of views/tools/backup/sync/sync.vue: the sync switch, a sync by hand
// and when the app syncs on its own.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../components/common/base/base_button.dart';
import '../../../../components/common/base/base_return_header.dart';
import '../../../../components/common/base/base_toggle.dart';
import '../../../../components/general/pull_to_refresh.dart' show showSyncLoginHint;
import '../../../../modules/event_bus/event_bus.dart';
import '../../../../modules/storage_manager/local_storage.dart';
import '../../../../stores/user/user_notifier.dart';
import '../../../../sync_service/sync_service.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/get_time_difference_utilities.dart';
import '../../../../utilities/is_premium_user_utilities.dart';

class SyncView extends ConsumerStatefulWidget {
  const SyncView({super.key});

  @override
  ConsumerState<SyncView> createState() => _SyncViewState();
}

class _SyncViewState extends ConsumerState<SyncView> {
  bool _isSyncing = false;
  late String _lastSyncPhrase = _readLastSyncPhrase();
  late final Timer _phraseTimer;

  @override
  void initState() {
    super.initState();
    _phraseTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() => _lastSyncPhrase = _readLastSyncPhrase()),
    );
  }

  @override
  void dispose() {
    _phraseTimer.cancel();
    super.dispose();
  }

  String _readLastSyncPhrase() {
    final lastSyncDate = localStorage.getItem('lastSyncDate');
    if (lastSyncDate == null || lastSyncDate.isEmpty) return 'هرگز';
    return getTimeDifference(lastSyncDate, DateTime.now());
  }

  Future<void> _handleDataSync() async {
    if (!ref.read(userProvider).isLoggedIn) {
      await showSyncLoginHint(context);
      return;
    }
    if (_isSyncing) return;

    if (!await isPremiumUser()) {
      eventBus.publish(AppEvents.premiumPurchase, 'sync');
      return;
    }
    if (!mounted) return;

    setState(() => _isSyncing = true);
    try {
      await initialSync();
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _lastSyncPhrase = _readLastSyncPhrase();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider).data;
    final store = ref.read(userProvider.notifier);
    final isActive = user['syncActivation'] == true;
    final title = PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10);

    return Column(
      children: [
        const BaseReturnHeader(title: 'همگام سازی', returnPath: '/tools'),
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
            children: [
              _container([
                _item(
                  Text('فعال سازی', style: title),
                  BaseToggle(
                    key: const ValueKey('sync-activation-switch'),
                    checked: isActive,
                    onChanged: store.setSyncActivation,
                  ),
                ),
                _hint(
                  'همگام سازی اطلاعات به معنای انتقال و ذخیره سازی اطلاعات شما در سرورهای پولاتو بوده که به صورت کاملا رمز نگاری شده ذخیره می‌شوند.',
                ),
                _hint(
                  'این ذخیره سازی به شما کمک میکند بتوانید به طور همزمان بر روی چند دستگاه از برنامه استفاده کنید و اطلاعات رو در دستگاه‌های مختلف با یکدیگر همگام کنید.',
                ),
                _hint(
                  'همچنین این ذخیره سازی اطلاعات می‌تواند به عنوان پشتیبان گیری امن بر روی سرور‌های پولاتو در اختیار شما باشد تا پس از خروج از برنامه همچنان به اطلاعات خود دسترسی داشته باشید.',
                ),
              ]),
              SizedBox(height: space(5)),
              _container([
                _item(
                  const Text('آخرین بروزرسانی'),
                  Text(_lastSyncPhrase,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textOnMain30)),
                ),
                Padding(
                  padding: EdgeInsets.only(top: space(2)),
                  child: BaseButton(
                    key: const ValueKey('sync-now'),
                    isBlock: true,
                    prependIcon: 'sync',
                    isLoading: _isSyncing,
                    onPressed: _handleDataSync,
                    child: const Text('همگام سازی اطلاعات'),
                  ),
                ),
              ]),
              SizedBox(height: space(5)),
              _container([
                Text('تنظیمات همگام سازی', style: title),
                Column(
                  children: [
                    _item(
                      const Text('کشیدن به پایین برای همگام‌سازی'),
                      BaseToggle(
                        key: const ValueKey('pull-to-refresh-switch'),
                        checked: user['pullToRefreshEnabled'] == true,
                        disabled: !isActive,
                        onChanged: store.setPullToRefreshEnabled,
                      ),
                      hint: 'با فعال بودن این گزینه، با کشیدن صفحه به پایین می‌تونین داده‌هاتون رو همگام کنین.',
                      hasBorder: true,
                    ),
                    _item(
                      const Text('همگام‌سازی خودکار هنگام باز کردن برنامه'),
                      BaseToggle(
                        key: const ValueKey('auto-sync-switch'),
                        checked: user['autoSyncEnabled'] == true,
                        disabled: !isActive,
                        onChanged: store.setAutoSyncEnabled,
                      ),
                      hint:
                          'با فعال کردن همگام‌سازی خودکار، هر بار که برنامه رو باز می‌کنین، داده‌هاتون به‌صورت خودکار با سرور همگام میشه.',
                    ),
                  ],
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _container(List<Widget> children) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(4)),
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: space(2), children: children),
    );
  }

  /// A wrapping row: a long label moves what follows it to the next line.
  Widget _item(Widget label, Widget value, {String? hint, bool hasBorder = false}) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
      decoration: BoxDecoration(border: hasBorder ? Border(bottom: BorderSide(color: p.border10)) : null),
      child: DefaultTextStyle.merge(
        style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: space(2),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: space(6),
              runSpacing: space(2),
              children: [label, value],
            ),
            if (hint != null) _hint(hint),
          ],
        ),
      ),
    );
  }

  Widget _hint(String text) => Padding(
        padding: EdgeInsets.symmetric(horizontal: space(1)),
        child: Text(
          text,
          style: PoolatoTypography.bodySmall.copyWith(color: context.palette.textOnMain30, height: 1.6),
        ),
      );
}
