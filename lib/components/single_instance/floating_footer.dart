// Port of components/single-instance/floating-footer.vue (with its
// sliding-selection-indicator.vue and useSlidingSelection.composable.js):
// the add button and the navigation pill, floating over the page, which fades
// out behind them. A tap slides the indicator to an item; it can also be
// dragged, and opens the item it's released over.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../layout/page_layout.dart';
import '../../router/config/route_names.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';
import '../common/glass_container.dart';
import '../common/scroll_fade.dart';

typedef _Item = ({String id, String label});

/// [id] is the page's route name and its icon's in assets/icons/footer,
/// filled and as `.outline`.
const List<_Item> _items = [
  (id: RouteNames.dashboard, label: 'داشبورد'),
  (id: RouteNames.transactions, label: 'تراکنش‌ها'),
  (id: RouteNames.due, label: 'رویدادها'),
  (id: RouteNames.tools, label: 'ابزار'),
];

class FloatingFooter extends StatelessWidget {
  const FloatingFooter({super.key, required this.routeName});

  /// The current page's route name; another page's keeps the last item.
  final String? routeName;

  static const double _actionSize = 56;

  /// How far above the footer the page starts to fade.
  static final double _fadeAbove = space(6);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = footerBottom(MediaQuery.paddingOf(context).bottom);
    return Stack(
      children: [
        // the page can be touched between and beside the two parts
        Positioned.fill(child: IgnorePointer(child: ScrollFade(color: p.surface, toTop: true))),
        Padding(
          padding: EdgeInsets.fromLTRB(space(4), _fadeAbove, space(4), bottom),
          child: SizedBox(
            height: kFooterHeight,
            child: Row(
              spacing: space(3),
              children: [
                Semantics(
                  button: true,
                  label: 'تراکنش جدید',
                  child: GestureDetector(
                    key: const ValueKey('footer-add'),
                    onTap: () => context.pushNamed(RouteNames.addTransaction),
                    child: GlassContainer(
                      width: _actionSize,
                      height: _actionSize,
                      color: p.primary,
                      shadow: [
                        BoxShadow(color: p.primary.withValues(alpha: 0.35), offset: const Offset(0, 4), blurRadius: 12),
                      ],
                      child: const Center(
                        child: BaseIcon('add', path: '/footer', size: 26, color: Color(0xFFFAFAFA)),
                      ),
                    ),
                  ),
                ),
                Expanded(child: _FooterNav(routeName: routeName)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FooterNav extends StatefulWidget {
  const _FooterNav({required this.routeName});

  final String? routeName;

  @override
  State<_FooterNav> createState() => _FooterNavState();
}

class _FooterNavState extends State<_FooterNav> {
  static const double _indicatorSize = 48;

  // a finger moves a little during a tap too
  static const double _dragThreshold = 3;

  // how far off an item's center the indicator still counts as over it
  static const double _coverDistance = 12;
  static const Duration _settleDuration = Duration(milliseconds: 150);
  static const Duration _slideDuration = Duration(milliseconds: 450);
  static const Curve _slideCurve = Cubic(0.22, 1, 0.36, 1);

  int _selected = 0;

  int? _pointer;
  double _pointerStart = 0;

  /// The indicator's center while it's held.
  double? _heldCenter;
  bool _isDragging = false;
  bool _isPressed = false;
  Timer? _settleTimer;

  @override
  void initState() {
    super.initState();
    _selectCurrentRoute();
  }

  @override
  void didUpdateWidget(_FooterNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeName != widget.routeName) _selectCurrentRoute();
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }

  void _selectCurrentRoute() {
    final index = _items.indexWhere((item) => item.id == widget.routeName);
    if (index >= 0) _selected = index;
  }

  // Building the page keeps the app busy, so the pill's slide is started
  // first: two frames, one to start it and one to see it drawn
  Future<void> _open(int index) async {
    setState(() => _selected = index);
    final id = _items[index].id;
    if (widget.routeName == id) return;
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    // another item was picked meanwhile
    if (!mounted || _selected != index) return;
    context.goNamed(id);
  }

  void _startDragging(PointerDownEvent event, List<double> centers) {
    if (_pointer != null) return;
    _settleTimer?.cancel();
    _pointer = event.pointer;
    _pointerStart = event.localPosition.dx;
    setState(() {
      _isPressed = true;
      _isDragging = false;
    });
    _moveTo(event.localPosition.dx, centers);
  }

  void _moveTo(double x, List<double> centers) =>
      setState(() => _heldCenter = x.clamp(centers.reduce(math.min), centers.reduce(math.max)));

  void _onPointerMove(PointerMoveEvent event, List<double> centers) {
    if (event.pointer != _pointer) return;
    if ((event.localPosition.dx - _pointerStart).abs() > _dragThreshold) _isDragging = true;
    _moveTo(event.localPosition.dx, centers);
  }

  void _release() {
    setState(() {
      _pointer = null;
      _isDragging = false;
      _heldCenter = null;
    });
    _settleTimer = Timer(_settleDuration, () => setState(() => _isPressed = false));
  }

  void _stopDragging(PointerUpEvent event, List<double> centers) {
    if (event.pointer != _pointer) return;
    final held = _heldCenter!;
    var closest = 0;
    for (var i = 1; i < centers.length; i++) {
      if ((centers[i] - held).abs() < (centers[closest] - held).abs()) closest = i;
    }
    _release();
    _open(closest);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassContainer(
      active: _isPressed,
      height: kFooterHeight,
      shadow: const [BoxShadow(color: Color(0x14000000), offset: Offset(0, 4), blurRadius: 20)],
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final itemWidth = (width - 2 * space(2)) / _items.length;
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final centers = [
          for (var i = 0; i < _items.length; i++)
            space(2) + itemWidth * ((isRtl ? _items.length - 1 - i : i) + 0.5),
        ];
        final center = _heldCenter ?? centers[_selected];

        Widget row(Widget Function(int index) icon) => Padding(
              padding: EdgeInsets.symmetric(horizontal: space(2)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (var i = 0; i < _items.length; i++) Expanded(child: icon(i))],
              ),
            );

        final top = (constraints.maxHeight - _indicatorSize) / 2;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _startDragging(e, centers),
          onPointerMove: (e) => _onPointerMove(e, centers),
          onPointerUp: (e) => _stopDragging(e, centers),
          // the system took the touch over: back to the current item
          onPointerCancel: (e) {
            if (e.pointer == _pointer) _release();
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: center),
            // close behind the finger, without jumping to it
            duration: _isDragging ? const Duration(milliseconds: 120) : _slideDuration,
            curve: _isDragging ? Curves.easeOut : _slideCurve,
            builder: (context, x, _) {
              final pill = Rect.fromLTWH(x - _indicatorSize / 2, top, _indicatorSize, _indicatorSize);
              return Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  Positioned.fromRect(
                    rect: pill,
                    child: AnimatedContainer(
                      duration: _slideDuration,
                      curve: _slideCurve,
                      transformAlignment: Alignment.center,
                      transform: _isPressed ? Matrix4.diagonal3Values(1.5, 1.45, 1) : Matrix4.identity(),
                      decoration: BoxDecoration(
                        // lighter while it's moved
                        color: _isPressed ? p.primary.withValues(alpha: 0.16) : p['primary-container'],
                        borderRadius: BorderRadius.circular(_indicatorSize / 2),
                      ),
                    ),
                  ),
                  row((i) => Semantics(
                        key: ValueKey('footer-${_items[i].id}'),
                        button: true,
                        selected: i == _selected,
                        label: _items[i].label,
                        onTap: () => _open(i),
                        // the filled icon is over it, and it would show
                        // through its gaps
                        child: AnimatedOpacity(
                          opacity: (centers[i] - center).abs() <= _coverDistance ? 0 : 1,
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOut,
                          child: Center(
                            child: BaseIcon('${_items[i].id}.outline',
                                path: '/footer', size: 24, color: p.onSurfaceVariantLow),
                          ),
                        ),
                      )),
                  // the same icons, filled, seen through a window that moves
                  // with the indicator
                  IgnorePointer(
                    child: ExcludeSemantics(
                      child: ClipRRect(
                        clipper: _PillClipper(pill),
                        child: row((i) => Center(
                              child: BaseIcon(_items[i].id, path: '/footer', size: 24, color: p.primary),
                            )),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      }),
    );
  }
}

class _PillClipper extends CustomClipper<RRect> {
  const _PillClipper(this.pill);

  final Rect pill;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2));

  @override
  bool shouldReclip(_PillClipper oldClipper) => oldClipper.pill != pill;
}
