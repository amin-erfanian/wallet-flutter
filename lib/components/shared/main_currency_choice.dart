// Port of components/shared/main-currency-choice.vue: toman or rial as the
// main currency, picked here and handed back by the button ([onSubmit]).
import 'package:flutter/material.dart';

import '../../constants/currencies.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';

const _rialToman = ['تومان', 'ریال'];
final List<Map<String, dynamic>> _rialTomanCurrencies = [
  for (final c in currencies)
    if (_rialToman.contains(c['name'])) c,
];

class MainCurrencyChoice extends StatefulWidget {
  const MainCurrencyChoice({super.key, this.current = 'تومان', this.submitLabel = 'ثبت', required this.onSubmit});

  /// the main currency's name, the choice it starts with
  final String current;
  final String submitLabel;

  /// the chosen currency, when the button is pressed
  final ValueChanged<Map<String, dynamic>> onSubmit;

  @override
  State<MainCurrencyChoice> createState() => _MainCurrencyChoiceState();
}

class _MainCurrencyChoiceState extends State<MainCurrencyChoice> {
  late String _draft = widget.current;

  @override
  void didUpdateWidget(MainCurrencyChoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current != widget.current) _draft = widget.current;
  }

  void _submit() {
    for (final c in _rialTomanCurrencies) {
      if (c['name'] == _draft) return widget.onSubmit(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final note = PoolatoTypography.bodySmall.copyWith(height: 20 / 12, color: p['on-info-container']);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
          decoration: BoxDecoration(
            color: p['info-container'],
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                // in line with the first line of the text
                padding: const EdgeInsets.only(top: 1),
                child: BaseIcon('info-circle.outline', size: 18, color: p['on-info-container']),
              ),
              SizedBox(width: space(2)),
              Expanded(
                // two lines whichever currency it names, so the sheet doesn't jump
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Text.rich(
                    TextSpan(
                      style: note,
                      children: [
                        const TextSpan(text: 'همه‌ی تراکنش‌ها، کیف پول‌ها و محاسبات به '),
                        TextSpan(text: _draft, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(text: ' خواهد بود.'),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: space(4)),
        for (final currency in _rialTomanCurrencies) ...[
          if (currency != _rialTomanCurrencies.first) SizedBox(height: space(2)),
          _option(p, currency),
        ],
        SizedBox(height: space(4)),
        BaseButton(
          key: const ValueKey('main-currency-submit'),
          isBlock: true,
          onPressed: _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }

  // like the settle sheet's options
  Widget _option(PoolatoColors p, Map<String, dynamic> currency) {
    final checked = _draft == currency['name'];
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: checked,
      child: GestureDetector(
        key: ValueKey('main-currency-${currency['en']}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _draft = '${currency['name']}'),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          constraints: const BoxConstraints(minHeight: 56),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
          decoration: BoxDecoration(
            color: checked ? p['success-container'] : Colors.transparent,
            border: Border.all(color: checked ? p.success : p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: BaseIcon('${currency['icon']}', path: '/currencies', size: 32),
              ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${currency['name']}', style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface)),
                    Text('${currency['country']}', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              // always there, shown on the chosen one: no row changes size
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: checked ? 1 : 0,
                child: BaseIcon('tick', size: 20, color: p['on-success-container']),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
