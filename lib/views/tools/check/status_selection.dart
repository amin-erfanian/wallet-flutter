// Port of views/tools/check/status-selection.vue: picks several statuses for
// the checks filter. (The Vue file's single select isn't used anywhere.)
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../constants/check.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

Future<List<String>?> showStatusSelection(BuildContext context, {List<String> selectedStatuses = const []}) =>
    showPoolatoSheet<List<String>>(
      context,
      title: 'انتخاب وضعیت',
      builder: (_) => StatusSelection(selectedStatuses: selectedStatuses),
    );

class StatusSelection extends StatefulWidget {
  const StatusSelection({super.key, this.selectedStatuses = const []});

  final List<String> selectedStatuses;

  @override
  State<StatusSelection> createState() => _StatusSelectionState();
}

class _StatusSelectionState extends State<StatusSelection> {
  late final List<String> _selected = [...widget.selectedStatuses];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space(2)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                spacing: space(2),
                children: [for (final status in CHECK_STATUSES) _item(p, status)],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
            child: BaseButton(
              key: const ValueKey('statuses-confirm'),
              isBlock: true,
              disabled: _selected.isEmpty,
              onPressed: () => Navigator.of(context).pop(_selected),
              child: const Text('تایید'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(PoolatoColors p, String status) {
    final isSelected = _selected.contains(status);
    return Semantics(
      button: true,
      toggled: isSelected,
      child: GestureDetector(
        key: ValueKey('status-option-$status'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => isSelected ? _selected.remove(status) : _selected.add(status)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            border: Border.all(width: 2, color: isSelected ? p['secondary'] : Colors.transparent),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  CHECK_STATUS_MAPPER[status]!,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                ),
              ),
              if (isSelected)
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p['secondary']),
                  child: const BaseIcon('tick', size: 16, color: Color(0xFFFAFAFA)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
