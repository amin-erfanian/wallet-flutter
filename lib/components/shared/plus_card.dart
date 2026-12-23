// Port of components/shared/plus-card.vue (1.25): the Poolato Plus card at
// the top of the tools and account pages. Opens the premium page. The gold
// star pulses (plus-glow, 2.4s) and a shine sweeps over it (plus-shine, 3.2s);
// both stop when the system asks for reduced motion.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../router/config/route_names.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../common/base/base_icon.dart';

// premium brand gold, the same in every palette
const Color _plusGold = Color(0xFFF2B705);

class PlusCard extends StatefulWidget {
  const PlusCard({super.key});

  @override
  State<PlusCard> createState() => _PlusCardState();
}

class _PlusCardState extends State<PlusCard> with TickerProviderStateMixin {
  bool _isPremium = false;

  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _shine =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void initState() {
    super.initState();
    isPremiumUser().then((value) {
      if (mounted) setState(() => _isPremium = value);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _glow.stop();
      _shine.stop();
    } else {
      if (!_glow.isAnimating) _glow.repeat();
      if (!_shine.isAnimating) _shine.repeat();
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    _shine.dispose();
    super.dispose();
  }

  String get _caption {
    if (!_isPremium) return 'همه‌ی امکانات پولاتو، بدون محدودیت';
    final days = getPremiumRemainingDays();
    return days > 0 ? '$days روز مانده' : 'کمتر از یک روز مانده';
  }

  // @keyframes plus-glow: a ring grows 0 → 10px and fades out by 70%
  List<BoxShadow> _glowShadows(double t) {
    final k = (t / 0.7).clamp(0.0, 1.0);
    final ease = Curves.easeOut.transform(k);
    return [
      BoxShadow(color: _plusGold.withValues(alpha: 0.55 * (1 - ease)), spreadRadius: t <= 0.7 ? 10 * ease : 0),
      BoxShadow(color: _plusGold.withValues(alpha: 0.45), offset: const Offset(0, 4), blurRadius: 14),
    ];
  }

  Widget _star() {
    return AnimatedBuilder(
      animation: Listenable.merge([_glow, _shine]),
      builder: (context, child) {
        // @keyframes plus-shine: -140% → 260% over the first 60%, then waits
        final s = Curves.easeInOut.transform(_shine.value);
        final shineT = (s / 0.6).clamp(0.0, 1.0);
        final shineX = _shine.isAnimating ? -1.4 + 4.0 * shineT : 2.6;
        return Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _plusGold,
            borderRadius: BorderRadius.circular(14),
            boxShadow: _glow.isAnimating
                ? _glowShadows(Curves.easeOut.transform(_glow.value))
                : [BoxShadow(color: _plusGold.withValues(alpha: 0.45), offset: const Offset(0, 4), blurRadius: 14)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: 48 * 0.4 * shineX,
                  width: 48 * 0.4,
                  child: Transform(
                    transform: Matrix4.skewX(-0.349), // -20deg
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0x00FFFFFF), Color(0x8CFFFFFF), Color(0x00FFFFFF)]),
                      ),
                    ),
                  ),
                ),
                child!,
              ],
            ),
          ),
        );
      },
      child: const BaseIcon('star-fill', size: 24, color: Color(0xFFFFFFFF)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey('plus-card'),
        behavior: HitTestBehavior.opaque,
        onTap: () => context.pushNamed(RouteNames.premium),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            border: Border.all(color: _plusGold.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(space(5)),
          ),
          child: Row(
            children: [
              _star(),
              SizedBox(width: space(3.5)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isPremium ? 'پولاتو پلاس' : 'دریافت اکانت ویژه',
                      style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 15,
                        height: 22 / 15,
                        fontWeight: FontWeight.w700,
                        color: p.onSurface,
                      ),
                    ),
                    Text(
                      _caption,
                      style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 18 / 12, color: p.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(3.5)),
              if (_isPremium)
                BaseIcon('chevron-left', size: 18, color: p.onSurfaceVariant)
              else
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _plusGold, borderRadius: BorderRadius.circular(999)),
                  child: const Text(
                    'ارتقا',
                    style: TextStyle(
                      fontFamily: kFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF3D2E00),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
