// Port of components/general/premium-purchase-bottom-sheet.vue: the paywall.
// A named sheet route ('premium-purchase', full, title 'پولاتو پلاس'); App
// pushes it whenever a store publishes PREMIUM_PURCHASE with a message key.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../router/transitions.dart';
import '../../views/tools/premium/premium_content.dart';
import '../common/base/base_bottom_sheet.dart';

BottomSheetPage<void> premiumPurchaseSheetPage(GoRouterState state) => BottomSheetPage<void>(
      key: state.pageKey,
      name: state.name,
      size: const SheetSize.full(),
      title: 'پولاتو پلاس',
      child: Builder(
        builder: (context) => PremiumContent(
          messageTitle: state.uri.queryParameters['messageTitle'],
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
