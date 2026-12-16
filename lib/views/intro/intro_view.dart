// Port of views/intro/intro-view.vue.
// The 5 steps swap with the same fade (opacity, 0.3s ease, mode out-in).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../router/transitions.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'greetings.dart';
import 'main_currency.dart';
import 'reminder.dart';
import 'resource.dart';
import 'theme.dart';

typedef IntroStepBuilder = Widget Function(VoidCallback next, VoidCallback back);

class IntroView extends ConsumerStatefulWidget {
  const IntroView({super.key});

  @override
  ConsumerState<IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends ConsumerState<IntroView> {
  int currentStep = 0;

  late final List<({String name, IntroStepBuilder builder})> steps = [
    (name: 'خوش‌آمدید', builder: (next, back) => IntroGreetings(onNext: next)),
    (name: 'انتخاب زمینه', builder: (next, back) => IntroTheme(onNext: next, onBack: back)),
    (name: 'تنظیم یادآور', builder: (next, back) => IntroReminder(onNext: next, onBack: back)),
    (name: 'انتخاب واحد پولی', builder: (next, back) => IntroCurrency(onNext: next, onBack: back)),
    (name: 'ساخت کیف پول', builder: (next, back) => IntroResource(onNext: next, onBack: back)),
  ];

  void next() {
    if (currentStep < steps.length - 1) {
      setState(() => currentStep++);
    } else {
      finishIntro();
    }
  }

  void back() {
    if (currentStep > 0) setState(() => currentStep--);
  }

  void finishIntro() {
    ref.read(userProvider.notifier).setSeenIntro(true);
    context.go(Uri(path: '/signup', queryParameters: {'from': 'intro'}).toString());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final media = MediaQuery.of(context);
    final h = media.size.height;
    final headerPadding = h <= 600
        ? EdgeInsets.fromLTRB(space(4), space(6), space(4), space(4))
        : h <= 700
            ? EdgeInsets.fromLTRB(space(4), space(8), space(4), space(6))
            : EdgeInsets.fromLTRB(space(4), space(16), space(4), space(12));
    final logoWidth = h <= 600 ? 140.0 : (h <= 700 ? 160.0 : 200.0);
    final skipOffset = h <= 600 ? 10.0 : (h <= 700 ? 12.0 : 16.0);

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: p.primary,
            padding: EdgeInsets.only(top: media.padding.top),
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Stack(
                children: [
                  Padding(
                    padding: headerPadding,
                    child: Center(child: Image.asset('assets/images/logo/logo-text-dark.png', width: logoWidth)),
                  ),
                  Positioned(
                    top: skipOffset,
                    right: skipOffset,
                    child: GestureDetector(
                      onTap: finishIntro,
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(2)),
                        decoration: BoxDecoration(
                          color: const Color(0x33FAFAFA),
                          borderRadius: BorderRadius.circular(Radii.r2x),
                        ),
                        child: Row(
                          children: [
                            const BaseIcon('close', size: 12, color: Color(0xFFFAFAFA)),
                            SizedBox(width: space(1)),
                            Text('رد کردن', style: PoolatoTypography.bodySmall.copyWith(color: const Color(0xFFFAFAFA))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(8)),
                    child: Row(
                      children: [
                        for (var i = 0; i < steps.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            flex: i == currentStep ? 2 : 1,
                            child: GestureDetector(
                              onTap: () => setState(() => currentStep = i),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                curve: kCssEase,
                                height: space(2),
                                decoration: BoxDecoration(
                                  color: i == currentStep ? p.primary : const Color(0xFFCCCCCC),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      switchInCurve: kCssEase,
                      switchOutCurve: kCssEase,
                      // mode="out-in": the old step fades out before the new one fades in
                      layoutBuilder: (current, previous) => Stack(children: [...previous, ?current]),
                      transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
                      child: KeyedSubtree(
                        key: ValueKey(currentStep),
                        child: steps[currentStep].builder(next, back),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared layout of every step (padding 24, heading, actions at the bottom).
class IntroStepScaffold extends StatelessWidget {
  const IntroStepScaffold({
    super.key,
    required this.heading,
    required this.body,
    required this.actions,
    this.headingAlign = TextAlign.center,
  });
  final String heading;
  final TextAlign headingAlign;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DefaultTextStyle.merge(
      style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10),
      child: Padding(
        padding: EdgeInsets.all(space(6)),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: space(10)),
              child: Text(
                heading,
                textAlign: headingAlign,
                style: PoolatoTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700, color: p.textOnMain10),
              ),
            ),
            Expanded(child: SingleChildScrollView(child: body)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) SizedBox(width: space(3)),
                  Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: actions[i])),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
