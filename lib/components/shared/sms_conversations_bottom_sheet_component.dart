// Port of components/shared/sms-conversations-bottom-sheet.component.vue:
// picks a bank's sender number from the phone's conversations.
import 'package:flutter/material.dart';

import '../../services/sms_reader_service.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/js_values.dart';
import '../../utilities/persian_digits.dart';
import '../../utilities/rec.dart';
import '../common/base/base_bottom_sheet.dart';

/// Completes with the picked conversation (`select:number`), or null.
Future<Rec?> showSmsConversations(BuildContext context, List<String> existingNumbers) => showPoolatoSheet<Rec>(
      context,
      size: const SheetSize.percent(95),
      title: 'انتخاب شماره پیامکی',
      builder: (_) => SmsConversationsList(existingNumbers: existingNumbers),
    );

class SmsConversationsList extends StatefulWidget {
  const SmsConversationsList({super.key, this.existingNumbers = const []});

  final List<String> existingNumbers;

  @override
  State<SmsConversationsList> createState() => _SmsConversationsListState();
}

class _SmsConversationsListState extends State<SmsConversationsList> {
  List<Rec> _conversations = const [];
  bool _isLoading = true;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadConversations();
  }

  Future<void> _loadConversations() async {
    try {
      _conversations = await smsReaderService.listConversations(100);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[SMS] Failed to load conversations'});
      _errorMessage = 'دسترسی به پیامک‌ها امکان‌پذیر نیست. لطفاً مجوزها را بررسی کنید.';
    }
    if (mounted) setState(() => _isLoading = false);
  }

  String _formatTimestamp(Object? timestamp) {
    if (timestamp is! num || timestamp == 0) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp.toInt());
    return '${toFaDate(date)} ${toFaTime(date)}';
  }

  bool _isAlreadySelected(Object? number) =>
      widget.existingNumbers.any((existing) => existing.trim() == '${number ?? ''}'.trim());

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_isLoading || _errorMessage.isNotEmpty || _conversations.isEmpty) {
      final text = _isLoading
          ? 'در حال دریافت پیامک‌ها...'
          : _errorMessage.isNotEmpty
              ? _errorMessage
              : 'پیامک معتبری یافت نشد.';
      return Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: double.infinity,
          margin: EdgeInsets.all(space(4)),
          padding: EdgeInsets.all(space(6)),
          decoration: BoxDecoration(
            color: p.containerBackground.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(space(3)),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: kFontFamily,
              color: !_isLoading && _errorMessage.isNotEmpty ? p.error : p.textOnMain20,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.all(space(4)),
      itemCount: _conversations.length,
      separatorBuilder: (_, _) => SizedBox(height: space(2)),
      itemBuilder: (context, index) => _item(p, _conversations[index]),
    );
  }

  Widget _item(PoolatoColors p, Rec conversation) {
    final isSelected = _isAlreadySelected(conversation['normalizedAddress']);
    return Opacity(
      opacity: isSelected ? 0.6 : 1,
      child: GestureDetector(
        key: ValueKey('sms-conversation-${conversation['normalizedAddress']}'),
        behavior: HitTestBehavior.opaque,
        onTap: isSelected ? null : () => Navigator.of(context).pop(conversation),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(3)),
            border: Border.all(color: p.border10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: space(1),
            children: [
              Row(
                textDirection: TextDirection.ltr,
                spacing: space(2),
                children: [
                  Expanded(
                    child: Text(
                      jsTruthy(conversation['displayAddress']) ? '${conversation['displayAddress']}' : '',
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PoolatoTypography.bodyLarge
                          .copyWith(color: p.textOnMain10, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    _formatTimestamp(conversation['timestamp']),
                    textDirection: TextDirection.ltr,
                    style: PoolatoTypography.caption.copyWith(color: p.textOnMain30),
                  ),
                ],
              ),
              Text('${conversation['lastMessage'] ?? ''}',
                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20)),
            ],
          ),
        ),
      ),
    );
  }
}
