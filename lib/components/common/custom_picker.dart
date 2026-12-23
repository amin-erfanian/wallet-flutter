// Port of components/common/custom-picker.vue: a snapping wheel column.
// - itemHeight = floor(height / 3); the selected row is centred.
// - A label strip (label-medium, surface-container, radius space(3)) sits
//   behind the centred row, its text at the start (right in RTL).
// - The item column is `width` px wide at the end (left in RTL).
// - Selected row: scale 1, opacity 1; others scale 0.7, opacity 0.4 (0.3s).
// - Like the Vue scroll-snap + 100 ms debounce, the value is emitted when
//   scrolling settles, not while dragging.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class PickerItem<T> {
  const PickerItem({required this.label, required this.value});

  final String label;
  final T value;

  @override
  bool operator ==(Object other) =>
      other is PickerItem<T> && other.value == value && other.label == label;

  @override
  int get hashCode => Object.hash(label, value);
}

class CustomPicker<T> extends StatefulWidget {
  const CustomPicker({
    super.key,
    required this.items,
    this.label = '',
    this.value,
    this.onChanged,
    this.height = 150,
    this.width = 180,
    this.fontSize = 14,
    this.itemBuilder,
  });

  final List<PickerItem<T>> items;
  final String label;
  final PickerItem<T>? value;
  final ValueChanged<PickerItem<T>>? onChanged;
  final double height;
  final double width;
  final double fontSize;

  /// The Vue `item-<index>` slot.
  final Widget Function(BuildContext context, PickerItem<T> item, int index)?
      itemBuilder;

  @override
  State<CustomPicker<T>> createState() => _CustomPickerState<T>();
}

class _CustomPickerState<T> extends State<CustomPicker<T>> {
  late int _selectedIndex;
  late final FixedExtentScrollController _controller;

  double get _itemHeight => (widget.height / 3).floorToDouble();

  int _indexOf(PickerItem<T>? v) =>
      v == null ? -1 : widget.items.indexWhere((i) => i.value == v.value);

  @override
  void initState() {
    super.initState();
    final initial = _indexOf(widget.value);
    _selectedIndex = initial == -1 ? 0 : initial;
    _controller = FixedExtentScrollController(initialItem: _selectedIndex);
  }

  @override
  void didUpdateWidget(CustomPicker<T> old) {
    super.didUpdateWidget(old);
    final index = _indexOf(widget.value);
    if (index != -1 && index != _selectedIndex) {
      setState(() => _selectedIndex = index);
      if (_controller.hasClients) {
        _controller.animateToItem(index,
            duration: const Duration(milliseconds: 300), curve: Curves.ease);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onScrollEnd(ScrollEndNotification n) {
    if (!_controller.hasClients || widget.items.isEmpty) return false;
    final index = _controller.selectedItem.clamp(0, widget.items.length - 1);
    if (index != _selectedIndex) {
      setState(() => _selectedIndex = index);
      widget.onChanged?.call(widget.items[index]);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final itemHeight = _itemHeight;

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // .picker__label
          Positioned(
            left: 0,
            right: 0,
            top: (widget.height - itemHeight) / 2,
            height: itemHeight,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: space(4)),
              alignment: AlignmentDirectional.centerStart,
              decoration: BoxDecoration(
                color: palette.surfaceContainer,
                borderRadius: BorderRadius.circular(space(3)),
              ),
              child: Text(
                widget.label,
                style: PoolatoTypography.labelMedium
                    .copyWith(color: palette.textOnMain20),
              ),
            ),
          ),
          // .picker__scroll
          Positioned.fill(
            child: NotificationListener<ScrollEndNotification>(
              onNotification: _onScrollEnd,
              child: ListWheelScrollView.useDelegate(
                controller: _controller,
                itemExtent: itemHeight,
                physics: const FixedExtentScrollPhysics(),
                // Flat column, not a 3D drum.
                diameterRatio: 1000,
                perspective: 0.000001,
                childDelegate: ListWheelChildBuilderDelegate(
                  childCount: widget.items.length,
                  builder: (context, index) {
                    final item = widget.items[index];
                    final active = index == _selectedIndex;
                    return Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Container(
                        width: widget.width,
                        padding: EdgeInsets.symmetric(horizontal: space(4)),
                        alignment: Alignment.center,
                        child: AnimatedOpacity(
                          opacity: active ? 1 : 0.4,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.ease,
                          child: AnimatedScale(
                            scale: active ? 1 : 0.7,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.ease,
                            child: widget.itemBuilder
                                    ?.call(context, item, index) ??
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                  style: TextStyle(
                                    fontFamily: kFontFamily,
                                    fontSize: widget.fontSize,
                                    color: palette.textOnMain10,
                                  ),
                                ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
