// Port of views/dashboard/widget-settings/quick-access-settings.vue (2.0):
// the quick-access widget's own settings page (route quick-access-settings,
// /widget-settings/quick-access). A preview of the widget (the picked tools in
// order, an empty cell per free place; tapping a picked one removes it), then
// every tool with a check. Up to four; each change saves. Keys of tiles that
// no longer exist (e.g. premium) are dropped, so they do not silently count
// towards the limit. A newly picked tool fades in, and a removed one fades
// out first (180ms).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/view_component/dashboard/widgets/quick_access.dart' show tileColor;
import '../../../constants/tools_tiles.dart';
import '../../../plugins/toast/toast.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class QuickAccessSettings extends ConsumerStatefulWidget {
  const QuickAccessSettings({super.key, this.onClose});

  /// The header's back; null goes back to the dashboard (return-path).
  final VoidCallback? onClose;

  @override
  ConsumerState<QuickAccessSettings> createState() => _QuickAccessSettingsState();
}

class _QuickAccessSettingsState extends ConsumerState<QuickAccessSettings> {
  static const Duration _fadeDuration = Duration(milliseconds: 180);
  static final Set<Object?> _tileKeys = {for (final tile in TOOLS_TILES) tile['key']};

  late List<String> _selection = [
    for (final key in ref.read(userProvider).data['quickAccessTools'] as List? ?? const [])
      if (_tileKeys.contains(key)) '$key',
  ];

  String? _enteringKey;
  String? _leavingKey;
  final List<Timer> _timers = [];

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  bool _isSelected(Object? key) => _selection.contains(key);

  Map<String, dynamic> _tileOf(String key) =>
      TOOLS_TILES.firstWhere((tile) => tile['key'] == key, orElse: () => const {});

  void _saveSelection() => ref.read(userProvider.notifier).setQuickAccessTools(_selection);

  void _removeTile(String key) {
    if (_leavingKey != null) return;
    setState(() => _leavingKey = key);
    _timers.add(Timer(_fadeDuration, () {
      if (!mounted) return;
      setState(() {
        _selection = [for (final picked in _selection) if (picked != key) picked];
        _leavingKey = null;
      });
      _saveSelection();
    }));
  }

  void _toggleTile(String key) {
    if (_selection.contains(key)) {
      _removeTile(key);
      return;
    }
    if (_selection.length >= MAX_QUICK_ACCESS_ITEMS) {
      toast.info('حداکثر ۴ میانبر می‌توانید انتخاب کنید.');
      return;
    }
    setState(() {
      _selection = [..._selection, key];
      _enteringKey = key;
    });
    _timers.add(Timer(_fadeDuration, () {
      if (mounted && _enteringKey == key) setState(() => _enteringKey = null);
    }));
    _saveSelection();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'تنظیمات دسترسی سریع',
            returnPath: widget.onClose == null ? '/' : '',
            onReturn: widget.onClose,
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(8)),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kMaxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _preview(p),
                        SizedBox(height: space(4)),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: space(1)),
                          child: Text(
                            'تا $MAX_QUICK_ACCESS_ITEMS ابزار را برای نمایش در ویجت انتخاب کنید.',
                            style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                          ),
                        ),
                        SizedBox(height: space(4)),
                        _list(p),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // like the summary cards on the loans and budget pages
  Widget _preview(PoolatoColors p) {
    final onContainer = p['on-primary-container'];
    final emptyCount = (MAX_QUICK_ACCESS_ITEMS - _selection.length).clamp(0, MAX_QUICK_ACCESS_ITEMS);
    final cells = <Widget>[
      for (final key in _selection) _toolSlot(p, key),
      for (var i = 0; i < emptyCount; i++)
        Container(
          key: ValueKey('quick-access-empty-$i'),
          constraints: const BoxConstraints(minHeight: 84),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(space(3)),
            border: Border.all(color: onContainer.withValues(alpha: 0.3)),
          ),
          alignment: Alignment.center,
          child: BaseIcon('add', size: 20, color: onContainer.withValues(alpha: 0.45)),
        ),
    ];
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('پیش‌نمایش ویجت', style: PoolatoTypography.bodySmall.copyWith(color: onContainer)),
              Container(
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: space(2)),
                decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(4)),
                child: Text('${_selection.length} از $MAX_QUICK_ACCESS_ITEMS',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.onSurface)),
              ),
            ],
          ),
          SizedBox(height: space(3.5)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) SizedBox(width: space(2)),
                Expanded(child: cells[i]),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolSlot(PoolatoColors p, String key) {
    final tile = _tileOf(key);
    final color = tileColor(tile['color']);
    final leaving = key == _leavingKey;
    final entering = key == _enteringKey;
    final slot = Semantics(
      button: true,
      label: 'حذف ${tile['title']} از دسترسی سریع',
      child: GestureDetector(
        key: ValueKey('quick-access-slot-$key'),
        behavior: HitTestBehavior.opaque,
        onTap: leaving ? null : () => _removeTile(key),
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(1)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(3)),
            border: Border.all(color: Colors.transparent),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.18)),
                child: BaseIcon('${tile['icon']}', size: 20, color: color),
              ),
              SizedBox(height: space(1.5)),
              Text(
                '${tile['title']}',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
    // a newly picked tool fades into its cell; a removed one fades out
    return TweenAnimationBuilder<double>(
      key: ValueKey('quick-access-cell-$key'),
      tween: Tween(begin: entering ? 0 : 1, end: leaving ? 0 : 1),
      duration: _fadeDuration,
      curve: Curves.ease,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
      ),
      child: slot,
    );
  }

  Widget _list(PoolatoColors p) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3.5)),
      decoration: BoxDecoration(color: p['surface-container-lowest'], borderRadius: BorderRadius.circular(Radii.r3x)),
      child: Column(
        children: [
          for (var i = 0; i < TOOLS_TILES.length; i++)
            Container(
              decoration: BoxDecoration(
                border: i == TOOLS_TILES.length - 1
                    ? null
                    : Border(bottom: BorderSide(color: p['surface-outline-variant'])),
              ),
              child: _toolRow(p, TOOLS_TILES[i]),
            ),
        ],
      ),
    );
  }

  // a row of the tools list: icon, name and description, and a check
  Widget _toolRow(PoolatoColors p, Map<String, dynamic> tile) {
    final key = '${tile['key']}';
    final selected = _isSelected(key);
    final color = tileColor(tile['color']);
    return Semantics(
      button: true,
      toggled: selected,
      child: GestureDetector(
        key: ValueKey('quick-access-setting-$key'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggleTile(key),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: EdgeInsets.symmetric(vertical: space(2.5)),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.16)),
                child: BaseIcon('${tile['icon']}', size: 22, color: color),
              ),
              SizedBox(width: space(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tile['title']}', style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurface)),
                    const SizedBox(height: 2),
                    Text('${tile['description'] ?? ''}',
                        style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                  ],
                ),
              ),
              SizedBox(width: space(3)),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.ease,
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? p.primary : null,
                  border: Border.all(color: selected ? p.primary : p['surface-outline-variant'], width: 2),
                ),
                // --palette-on-primary isn't defined upstream, so the tick inherits on-surface
                child: BaseIcon('tick', size: 14, color: selected ? p.onSurface : Colors.transparent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
