// Port of components/general/pull-to-refresh.vue: a pull that starts in the
// top 100px of the screen moves the page down and, past 100px, syncs. The
// strip behind the page tells when the last sync was.
//
// Different on purpose: the strip's text colour contrasts with the page's top
// colour (in Vue it is only dark on exactly #fafafa, so it can't be read on
// the light theme's #f7f7f7), and a pull can't start during a refresh.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/typography.dart';
import '../../utilities/get_time_difference_utilities.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../common/base/base_icon.dart';
import 'confirmation_modal.dart';
import 'loading_circle_tick.dart';

/// Shown when a logged-out user asks for a sync (also by the sync page).
Future<void> showSyncLoginHint(BuildContext context) async {
  final wantsLogin = await showConfirmationModal(
    context,
    title: '⚠️برای همگام سازی اطلاعات باید به حساب کاربری خودتون وارد شده باشین.',
    hint:
        'همگام سازی اطلاعات نه تنها جلوی از دست رفتن اطلاعاتتون رو بنا به هر دلیلی میگیره، بلکه میتونین اونها رو روی چند دستگاه به صورت همزمان داشته باشین و ازشون استفاده کنین.',
    confirmText: 'ورود به حساب',
    cancelText: 'بیخیالش..',
  );
  if (wantsLogin && context.mounted) context.push('/login');
}

class PullToRefresh extends ConsumerStatefulWidget {
  const PullToRefresh({
    super.key,
    required this.enabled,
    required this.color,
    required this.onRefresh,
    required this.child,
  });

  final bool enabled;

  /// Behind the strip: the page's top colour.
  final Color color;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  ConsumerState<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends ConsumerState<PullToRefresh> {
  static const double _pullThreshold = 100;

  int? _pointer;
  double _startY = 0;
  double _pullDistance = 0;
  bool _isRefreshing = false;
  // the way back after a refresh is animated, letting go isn't
  bool _isAnimated = false;
  String _syncPhrase = '';

  void _handleDown(PointerDownEvent event) {
    if (!widget.enabled || _isRefreshing || _pointer != null || event.position.dy >= 100) return;
    _pointer = event.pointer;
    _startY = event.position.dy;
  }

  void _handleMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final distance = event.position.dy - _startY;
    if (distance <= 0) return;
    setState(() {
      _isAnimated = false;
      _pullDistance = distance;
      if (distance > 20) _syncPhrase = getTimeDifference(localStorage.getItem('lastSyncDate'), DateTime.now());
    });
  }

  void _handleCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _reset();
  }

  void _reset() {
    if (_pullDistance != 0) setState(() => _pullDistance = 0);
  }

  Future<void> _handleUp(PointerUpEvent event) async {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_pullDistance <= _pullThreshold) {
      _reset();
      return;
    }
    if (!ref.read(userProvider).isLoggedIn) {
      _reset();
      await showSyncLoginHint(context);
      return;
    }
    // held here, so a second pull can't start while this one is checked
    setState(() => _isRefreshing = _isAnimated = true);
    try {
      if (await isPremiumUser()) {
        await widget.onRefresh();
      } else {
        eventBus.publish(AppEvents.premiumPurchase, 'sync');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
          _pullDistance = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final offset = math.min(_pullDistance, _pullThreshold);
    return Listener(
      onPointerDown: _handleDown,
      onPointerMove: _handleMove,
      onPointerUp: _handleUp,
      onPointerCancel: _handleCancel,
      child: ClipRect(
        child: AnimatedContainer(
          duration: _isAnimated ? const Duration(milliseconds: 500) : Duration.zero,
          curve: Curves.ease,
          transform: Matrix4.translationValues(0, offset, 0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: -_pullThreshold,
                left: 0,
                right: 0,
                height: _pullThreshold,
                // out of the screen until pulled
                child: ExcludeSemantics(excluding: offset == 0, child: _alert()),
              ),
              Positioned.fill(child: widget.child),
            ],
          ),
        ),
      ),
    );
  }

  Widget _alert() {
    final color = widget.color.computeLuminance() > 0.5 ? const Color(0xFF333333) : const Color(0xFFFAFAFA);
    final isPastThreshold = _pullDistance >= _pullThreshold;
    final message = _isRefreshing
        ? 'در حال همگام سازی...'
        : isPastThreshold
            ? 'رها کنید تا همگام سازی انجام شود'
            : 'برای همگام سازی پایین بکشید';
    final style = PoolatoTypography.bodyMedium.copyWith(color: color);
    return Container(
      color: widget.color,
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: space(1),
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(message, style: style),
                Text('آخرین بروز رسانی: $_syncPhrase', style: style),
              ],
            ),
          ),
          SizedBox(
            width: 50,
            height: 50,
            child: Center(
              child: _isRefreshing
                  ? LoadingCircleTick(color: color)
                  : AnimatedRotation(
                      turns: isPastThreshold ? -0.5 : 0,
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.ease,
                      child: BaseIcon('arrow-down', size: 28, color: color),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
