// Port of components/general/initial-sync-overlay.vue (mounted in App.vue).
// After login (userStore.pendingInitialSync) a full-screen overlay runs the
// first sync with a progress bar, then reloads the stores. On failure:
// "تلاش دوباره" or "ادامه بدون دریافت اطلاعات". The back button does nothing
// while it is shown (useBackLayer(isVisible, () => {})).
//
// It lives in MaterialApp.router's builder, above the router, so it takes
// priority on the router's root back-button dispatcher instead of PopScope.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/user/user_notifier.dart';
import '../../sync_service/sync_service.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import 'progress.dart';

class InitialSyncOverlay extends ConsumerStatefulWidget {
  const InitialSyncOverlay({super.key, this.backButtonDispatcher});

  final BackButtonDispatcher? backButtonDispatcher;

  @override
  ConsumerState<InitialSyncOverlay> createState() => _InitialSyncOverlayState();
}

class _InitialSyncOverlayState extends ConsumerState<InitialSyncOverlay> {
  bool failed = false;

  /// Creeps toward the end of the running phase, so the bar keeps moving
  /// during a long step (downloading the transactions).
  double displayPercent = 0;
  Timer? _creepTimer;
  ChildBackButtonDispatcher? _backLayer;
  bool _visible = false;

  /// Kept in the tree until the 0.3s fade-out ends.
  bool _fadingOut = false;

  @override
  void dispose() {
    _creepTimer?.cancel();
    _releaseBack();
    super.dispose();
  }

  void _creep() {
    final done = syncProgress.done, next = syncProgress.next;
    final ceiling = done + (next - done) * 0.9;
    setState(() {
      if (displayPercent < done) {
        displayPercent = done;
      } else if (displayPercent < ceiling) {
        displayPercent += (ceiling - displayPercent) * 0.05;
      }
    });
  }

  void _holdBack() {
    final root = widget.backButtonDispatcher;
    if (root == null || _backLayer != null) return;
    _backLayer = root.createChildBackButtonDispatcher()
      ..addCallback(() => SynchronousFuture(true))
      ..takePriority();
  }

  void _releaseBack() {
    final layer = _backLayer;
    if (layer == null) return;
    widget.backButtonDispatcher?.forget(layer);
    _backLayer = null;
  }

  void _finish() {
    _creepTimer?.cancel();
    _creepTimer = null;
    ref.read(userProvider.notifier).setPendingInitialSync(false);
  }

  Future<void> _run() async {
    setState(() {
      failed = false;
      displayPercent = 0;
    });
    _creepTimer ??= Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) _creep();
    });

    final isSyncComplete = await initialSync();
    if (!mounted) return;
    if (!isSyncComplete) {
      // The bar is hidden while failed, so stop creeping (Vue keeps the
      // interval running, invisibly); a retry starts it again.
      _creepTimer?.cancel();
      _creepTimer = null;
      setState(() => failed = true);
      return;
    }

    syncProgress.set(step: 'در حال آماده‌سازی', next: 100);
    await reloadAppData().catchError((Object e) => debugPrint('$e'));
    syncProgress.set(done: 100);
    if (!mounted) return;
    setState(() => displayPercent = 100);

    // let the full bar show for a moment
    Timer(const Duration(milliseconds: 400), () {
      if (mounted) _finish();
    });
  }

  void _onVisibility(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _holdBack();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run();
      });
    } else {
      _fadingOut = true;
      _releaseBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    final isVisible = user.isLoggedIn && user.pendingInitialSync;
    _onVisibility(isVisible);

    return IgnorePointer(
      ignoring: !isVisible,
      child: AnimatedOpacity(
        opacity: isVisible ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.ease,
        onEnd: () {
          if (!_visible && _fadingOut && mounted) setState(() => _fadingOut = false);
        },
        child: isVisible || _fadingOut ? _content(context) : const SizedBox.shrink(),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final p = context.palette;
    final media = MediaQuery.of(context);
    final status = TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.onSurfaceVariant);

    return Material(
      color: p.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, media.padding.top + 24, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ListenableBuilder(
              listenable: syncProgress,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'در حال دریافت اطلاعات شما',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.bold, color: p.primary),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'تراکنش‌ها و اطلاعات حساب شما از سرور پولاتو دریافت شده و موجودی‌ها، بودجه‌ها و گزارش‌ها محاسبه می‌شوند. این کار فقط یک بار انجام می‌شود، لطفا تا پایان صبر کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 16, height: 1.8, color: p.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  if (!failed) ...[
                    ProgressBar(percentage: displayPercent),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: Text(syncProgress.step, style: status)),
                        const SizedBox(width: 8),
                        Text('${displayPercent.floor()}٪', style: status),
                      ],
                    ),
                  ] else ...[
                    Text(
                      'دریافت اطلاعات با خطا مواجه شد. اتصال اینترنت خود را بررسی کنید و دوباره تلاش کنید.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.error),
                    ),
                    const SizedBox(height: 16),
                    BaseButton(isBlock: true, onPressed: _run, child: const Text('تلاش دوباره')),
                    const SizedBox(height: 8),
                    BaseButton(
                      isBlock: true,
                      variant: ButtonVariant.text,
                      onPressed: _finish,
                      child: const Text('ادامه بدون دریافت اطلاعات'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
