// Port of components/view-component/tools/resources/resource-delete-button.vue.
// A round 56px button; asks for confirmation, deletes the wallet with the
// loading tick, then calls [onDeleted].
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/resource/resource_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/confirmation_modal.dart';
import '../../../general/loading_circle_tick.dart';

class ResourceDeleteButton extends ConsumerStatefulWidget {
  const ResourceDeleteButton({super.key, required this.resource, required this.onDeleted});

  final Map<String, dynamic> resource;
  final VoidCallback onDeleted;

  @override
  ConsumerState<ResourceDeleteButton> createState() => _ResourceDeleteButtonState();
}

class _ResourceDeleteButtonState extends ConsumerState<ResourceDeleteButton> {
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  Future<void> _confirmDeletion() async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف کیف پول اطمینان دارین؟',
      hint: ' در صورت تایید کیف پول برای همیشه حذف خواهد شد.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (confirmed && mounted) await _deleteResource();
  }

  Future<void> _deleteResource() async {
    setState(() => _isLoading = true);
    try {
      await ref.read(resourceProvider.notifier).deleteResource(widget.resource);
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
      label: 'حذف کیف پول',
      child: GestureDetector(
        key: const ValueKey('resource-delete'),
        onTap: _isLoading ? null : _confirmDeletion,
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.palette['muted-button-background'],
          ),
          child: _isLoading
              ? LoadingCircleTick(isLoadingComplete: _isLoadingComplete)
              : const BaseIcon('trash-bin', size: 24, color: Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}
