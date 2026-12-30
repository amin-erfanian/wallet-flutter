// Port of components/view-component/transactions/transaction-detailed.component.vue:
// one transaction in a list, as dotted rows: category (+ parent) ⋯ wallet,
// or from ⋯ to for a transfer; the amount; the commission; the balance
// after it (user setting); the note.
// Rial and toman amounts are shown in the main currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';
import '../../../stores/category/category_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/palette_tokens.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../common/base/base_icon.dart';
import '../tools/credit/credit_provider_logo.dart';

const List<String> _rialToman = ['تومان', 'ریال'];
const Map<String, String> _amountTypeExpression = {'expense': 'برداشت', 'income': 'دریافت', 'transfer': 'مبلغ'};

class TransactionDetailed extends ConsumerWidget {
  const TransactionDetailed({
    super.key,
    required this.type,
    required this.category,
    required this.resource,
    required this.currency,
    this.amount = 0,
    this.description = '',
    this.destination,
    this.remainingResourceBalance,
    this.remainingDestinationBalance,
    this.hasCommission = false,
    this.commissionAmount = '',
    this.onTap,
  });

  final String type;
  final Map<String, dynamic> category;
  final Map<String, dynamic> resource;
  final String currency;
  final Object? amount;
  final String description;
  final Map<String, dynamic>? destination;
  final num? remainingResourceBalance;
  final num? remainingDestinationBalance;
  final bool hasCommission;
  final Object? commissionAmount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final showRemaining = ref.watch(userProvider).data['showTransactionRemainingBalance'];
    final isRialToman = _rialToman.contains(currency);

    num normalize(Object? value) {
      final n = jsNumber(removeCommas(value));
      return isRialToman ? main.convertToMainCurrency(n, currency) : n;
    }

    String normalizedRemaining(num? balance) =>
        !jsTruthy(balance) || !jsTruthy(showRemaining) ? '' : formatNumberWithCommas(jsNum(normalize(balance)));

    final normalizedCurrency = isRialToman ? '${main.mainCurrency?['name'] ?? ''}' : currency;

    // sub categories take their parent's colour, and show its name
    Map<String, dynamic>? parent;
    if (category['parentId'] != null) {
      for (final c in ref.watch(categoryProvider).sortedCategories) {
        if (c['id'] == category['parentId']) parent = c;
      }
    }
    final categoryColor = parent != null ? parent['color'] : category['color'];

    final base = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20);

    Widget iconCircle(Object? icon, Object? color) => Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: iconColors['$color'] ?? p.primary),
          child: BaseIcon('$icon', size: 16, color: p.textOnMinor10),
        );

    Widget dots() => Expanded(
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: space(2)),
            child: CustomPaint(size: const Size(double.infinity, 2), painter: _DotsPainter(p.border10)),
          ),
        );

    Widget party(String text, Map<String, dynamic>? item) => Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
              SizedBox(width: space(1)),
              if (isCreditWallet(item))
                CreditProviderLogo.of(item!, size: 24)
              else
                iconCircle(item?['icon'], item?['color']),
            ],
          ),
        );

    Widget categoryPart({bool withParent = false}) => Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              iconCircle(category['icon'], categoryColor),
              SizedBox(width: space(1)),
              Flexible(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${category['name']}'),
                    if (withParent && parent != null)
                      TextSpan(text: ' (${parent['name']})', style: TextStyle(fontSize: 12, color: p.textOnMain30)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );

    final valueColor = switch (type) {
      'income' => p.success,
      'expense' => p.error,
      _ => p.textOnMain20,
    };

    final rows = <Widget>[
      if (type == 'transfer') ...[
        Row(children: [categoryPart()]),
        Row(children: [party('از ${resource['name']}', resource), dots(), party('به ${destination?['name']}', destination)]),
      ] else
        Row(children: [categoryPart(withParent: true), dots(), party('${resource['name']}', resource)]),
      Row(
        children: [
          Text(_amountTypeExpression[type] ?? ''),
          dots(),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${formatNumberWithCommas(jsNum(normalize(amount)))} ', style: TextStyle(color: valueColor)),
            TextSpan(text: normalizedCurrency),
          ])),
        ],
      ),
      if (hasCommission && jsTruthy(commissionAmount))
        Row(
          children: [
            const Text('مبلغ کارمزد'),
            dots(),
            Text.rich(TextSpan(children: [
              TextSpan(
                text: '${formatNumberWithCommas(jsNum(normalize(commissionAmount)))} ',
                style: TextStyle(color: p.warning),
              ),
              TextSpan(text: normalizedCurrency),
            ])),
          ],
        ),
      if (type == 'transfer') ...[
        if (jsTruthy(remainingResourceBalance) && jsTruthy(showRemaining))
          _remaining('مانده ${resource['name']} بعد از تراکنش', normalizedRemaining(remainingResourceBalance),
              normalizedCurrency, dots()),
        if (jsTruthy(remainingDestinationBalance) && jsTruthy(showRemaining))
          _remaining('مانده ${destination?['name']} بعد از تراکنش', normalizedRemaining(remainingDestinationBalance),
              normalizedCurrency, dots()),
      ] else if (jsTruthy(remainingResourceBalance) && jsTruthy(showRemaining))
        // Vue quirk kept: "مبدا" only when there's a note
        _remaining('مانده ${description.isNotEmpty ? 'مبدا' : ''} بعد از تراکنش',
            normalizedRemaining(remainingResourceBalance), normalizedCurrency, dots()),
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: DefaultTextStyle(
          style: base,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...rows,
              if (description.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: space(1)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BaseIcon('note.outline', size: 16, color: p.textOnMain40),
                      SizedBox(width: space(1)),
                      Expanded(
                        child: Text(
                          description,
                          textAlign: TextAlign.justify,
                          style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain40),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _remaining(String label, String value, String currency, Widget dots) => Row(
        children: [
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          dots,
          Text('$value $currency'),
        ],
      );
}

/// `border-bottom: 2px dotted`.
class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double x = 0; x < size.width; x += 4) {
      canvas.drawCircle(Offset(x + 1, size.height / 2), 1, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => oldDelegate.color != color;
}
