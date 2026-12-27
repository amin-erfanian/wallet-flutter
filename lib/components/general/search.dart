// Port of components/general/search.vue: a round search icon that grows, away
// from its end of the row, into a field. Leaving it empty closes it.
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_icon.dart';

const double _size = 36;
const Color _light = Color(0xFFFAFAFA);

/// Fills the width it's given; closed, it's a circle at the end of it.
class Search extends StatefulWidget {
  const Search({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);
  late final FocusNode _focus = FocusNode()..addListener(_closeWhenEmpty);
  bool _isOpen = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _closeWhenEmpty() {
    if (!_focus.hasFocus && _isOpen && _controller.text.isEmpty) setState(() => _isOpen = false);
  }

  void _toggle() {
    setState(() => _isOpen = !_isOpen);
    if (!_isOpen) {
      _focus.unfocus();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOpen) _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = PoolatoTypography.bodySmall.copyWith(color: _light);
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: AlignmentDirectional.centerEnd,
        heightFactor: 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: const Cubic(0.4, 0, 0.2, 1),
          width: _isOpen ? constraints.maxWidth : _size,
          height: _size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            // like the header labels it sits next to
            color: p.containerBackground.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(_isOpen ? space(2) : _size),
          ),
          child: Stack(
            children: [
              // the text shows once the field has mostly opened
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_isOpen,
                  child: ExcludeSemantics(
                    excluding: !_isOpen,
                    child: AnimatedOpacity(
                      duration: Duration(milliseconds: _isOpen ? 350 : 150),
                      curve: _isOpen ? const Interval(0.43, 1, curve: Curves.ease) : Curves.ease,
                      opacity: _isOpen ? 1 : 0,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 16, end: _size),
                        child: Center(
                          child: TextField(
                            key: const ValueKey('search-input'),
                            controller: _controller,
                            focusNode: _focus,
                            canRequestFocus: _isOpen,
                            onChanged: widget.onChanged,
                            onTapOutside: (_) => _focus.unfocus(),
                            cursorColor: _light,
                            style: text,
                            decoration: InputDecoration.collapsed(
                              hintText: 'جستجو...',
                              hintStyle: text.copyWith(color: _light.withValues(alpha: 0.7)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Part of the field: otherwise tapping the icon to close it
              // blurs first and the tap opens it again
              PositionedDirectional(
                top: 0,
                bottom: 0,
                end: 0,
                width: _size,
                child: TextFieldTapRegion(
                  child: GestureDetector(
                    key: const ValueKey('search-toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    child: const Center(child: BaseIcon('search', size: 18, color: _light)),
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
