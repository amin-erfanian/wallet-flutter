// Port of components/view-component/tools/credit/credit-provider-logo.vue:
// a service's drawn logo, its first letters on its color pair.
import 'package:flutter/material.dart';

import '../../../../constants/credit_wallets.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../common/base/base_icon.dart';

class CreditProviderLogo extends StatelessWidget {
  const CreditProviderLogo({super.key, this.providerKey, this.name = '', this.size = 40});

  /// A credit wallet's.
  CreditProviderLogo.of(Map wallet, {super.key, this.size = 40})
      : providerKey = (wallet['credit'] as Map?)?['providerKey'],
        name = '${wallet['name'] ?? ''}';

  final Object? providerKey;

  /// A service the user named: its first letters are the logo.
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final provider = findCreditProvider(providerKey);
    final initials =
        provider.initials.isNotEmpty ? provider.initials : name.trim().characters.take(2).toString();
    final color = p.checkBadge('${provider.tone}-fg');
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.checkBadge('${provider.tone}-bg'),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: initials.isEmpty
            ? BaseIcon('credit-card', size: size * 0.55, color: color)
            : Text(
                initials,
                softWrap: false,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: color,
                ),
              ),
      ),
    );
  }
}
