// What assets.vue and the favorite currencies widget share: updatePrices and
// its button's colour: warning, then success for a moment, or error.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/assets/assets_notifier.dart';
import '../../theme/poolato_colors.dart';

mixin PriceRefresh<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool isUpdatingPrices = false;
  bool isPriceUpdateComplete = false;
  String _colorName = 'warning';

  Color priceRefreshColor(PoolatoColors p) => p[_colorName];

  void _set(VoidCallback change) {
    if (mounted) setState(change);
  }

  Future<void> updatePrices() async {
    if (isUpdatingPrices) return;
    _set(() {
      isUpdatingPrices = true;
      isPriceUpdateComplete = false;
      _colorName = 'warning';
    });
    try {
      await ref.read(assetsProvider.notifier).getLatestAssetsValueFromServer();
      _set(() {
        isPriceUpdateComplete = true;
        _colorName = 'success';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1700));
      _set(() => _colorName = 'warning');
    } catch (error) {
      debugPrint('$error');
      _set(() => _colorName = 'error');
      Future<void>.delayed(const Duration(milliseconds: 700), () => _set(() => _colorName = 'warning'));
    } finally {
      _set(() => isUpdatingPrices = false);
    }
  }
}
