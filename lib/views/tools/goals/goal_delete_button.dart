// Port of views/tools/goals/goal-delete-button.vue: the round 56px delete
// button (same as the wallet sheets'). Deletes the goal, or one entry of its
// history when [entry] is given, after a confirmation; then [onDeleted].
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../stores/goal/goal_notifier.dart';
import '../../../theme/poolato_colors.dart';

class GoalDeleteButton extends ConsumerStatefulWidget {
  const GoalDeleteButton({super.key, this.goal, this.entry, required this.onDeleted});

  final Map<String, dynamic>? goal;
  final Map<String, dynamic>? entry;
  final VoidCallback onDeleted;

  @override
  ConsumerState<GoalDeleteButton> createState() => _GoalDeleteButtonState();
}

class _GoalDeleteButtonState extends ConsumerState<GoalDeleteButton> {
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  bool get _isEntry => widget.entry != null;

  Future<void> _confirmDeletion() async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: _isEntry ? 'آیا نسبت به حذف این تراکنش اطمینان دارین؟' : 'آیا نسبت به حذف هدف اطمینان دارین؟',
      hint: _isEntry
          ? 'در صورت تایید، این تراکنش از تاریخچه هدف حذف می‌شود.'
          : 'در صورت تایید، هدف و تاریخچه آن برای همیشه حذف خواهد شد.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (confirmed && mounted) await _deleteItem();
  }

  Future<void> _deleteItem() async {
    setState(() => _isLoading = true);
    try {
      final store = ref.read(goalProvider.notifier);
      if (_isEntry) {
        await store.deleteGoalEntry(widget.entry!);
      } else {
        await store.deleteGoal(widget.goal!);
      }
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      widget.onDeleted();
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _isEntry ? 'حذف تراکنش' : 'حذف هدف',
      child: GestureDetector(
        key: const ValueKey('goal-delete'),
        onTap: _isLoading ? null : _confirmDeletion,
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette['muted-button-background']),
          child: _isLoading
              ? LoadingCircleTick(isLoadingComplete: _isLoadingComplete)
              : const BaseIcon('trash-bin', size: 24, color: Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}
