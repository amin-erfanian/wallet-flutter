// What tx-messages-list-view.vue and the dashboard's tx-messages.vue both
// define: how a bank SMS draft is shown, and confirming or deleting it.
//
// Upstream bugs kept: the amount is in the main one of toman and rial while
// the label next to it is the wallet's own unit, so a rial wallet of a toman
// user shows a tenth of the amount as "ریال" (what is saved is right); and an
// SMS in toman isn't converted for a rial user (×10 is missing).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../stores/draft_transactions/draft_transactions_notifier.dart';
import '../stores/shared/shared_notifier.dart';
import '../utilities/data_convertor_utilities.dart';
import '../utilities/get_formatted_date.dart';
import '../utilities/js_values.dart';
import '../utilities/persian_digits.dart';
import '../views/add_transaction/add_transaction_view.dart';
import 'use_main_currency.dart';

Map? _amountMetadata(Rec draft) => (draft['metadata'] as Map?)?['amount'] as Map?;

String determineDraftType(Rec draft) {
  if (jsTruthy(draft['type'])) return '${draft['type']}';
  final polarity = _amountMetadata(draft)?['polarity'];
  if (polarity == '+') return 'income';
  if (polarity == '-') return 'expense';
  return 'expense';
}

/// TYPE_META
String draftTypeLabel(Rec draft) => switch (determineDraftType(draft)) {
      'expense' => 'هزینه',
      'income' => 'درآمد',
      _ => 'نامشخص',
    };

num _normalizeAmountForCurrency(num amount, Object? smsCurrency, Object? resourceCurrency) {
  if (amount.isNaN || !jsTruthy(smsCurrency) || !jsTruthy(resourceCurrency)) return amount;
  String normalize(Object? value) => '$value'.replaceAll(RegExp(r'\s'), '').toLowerCase();
  final normalizedSms = normalize(smsCurrency);
  final normalizedResource = normalize(resourceCurrency);
  final isSmsRial = ['ریال', 'rial'].contains(normalizedSms);
  final isResourceToman = normalizedResource == 'توماں' ||
      normalizedResource.contains('تومان') ||
      normalizedResource.contains('toman');
  return isSmsRial && isResourceToman ? amount ~/ 10 : amount;
}

/// The amount in the main one of toman and rial, which the add form takes.
num? normalizedDraftAmount(Rec draft, MainCurrency main, Rec? defaultResource) {
  final rawAmount = draft['amount'];
  if (rawAmount is! num) return null;
  final amountCurrency =
      jsTruthy(draft['amountCurrency']) ? draft['amountCurrency'] : _amountMetadata(draft)?['currency'];
  final own = (draft['resource'] as Map?)?['currency'];
  final resourceCurrency = jsTruthy(own) ? own : defaultResource?['currency'];
  return _normalizeAmountForCurrency(rawAmount, amountCurrency, main.shownUnitOf(resourceCurrency));
}

String formatDraftAmount(Rec draft, MainCurrency main, Rec? defaultResource) {
  final amount = normalizedDraftAmount(draft, main, defaultResource);
  if (amount != null) return formatNumberWithCommas(amount);
  if (jsTruthy(draft['amountLabel'])) return '${draft['amountLabel']}';
  final raw = _amountMetadata(draft)?['raw'];
  return jsTruthy(raw) ? '$raw' : '---';
}

String _resourceField(Rec draft, String key, String fallback) {
  final value = (draft['resource'] as Map?)?[key];
  return jsTruthy(value) ? '$value' : fallback;
}

String draftCurrency(Rec draft) => _resourceField(draft, 'currency', '');
String draftResourceName(Rec draft) => _resourceField(draft, 'name', 'کیف پول نامشخص');
String draftResourceIcon(Rec draft) => _resourceField(draft, 'icon', 'credit-card');

String formatDraftDateTime(Rec draft) {
  final time = jsTruthy(draft['time']) ? '${draft['time']}' : null;
  if (jsTruthy(draft['date'])) {
    final formattedDate = formatJalaaliFullDate('${draft['date']}', showYear: false);
    return time != null ? '$formattedDate $time' : formattedDate;
  }
  if (time != null) return time;
  if (jsTruthy(draft['createdAt'])) {
    final created = DateTime.tryParse('${draft['createdAt']}');
    return created != null ? toFaDate(created.toLocal()) : '${draft['createdAt']}';
  }
  return 'زمان نامشخص';
}

/// Opens the add form filled in from the draft; a saved transaction takes the
/// draft off the list.
Future<void> openDraft(BuildContext context, WidgetRef ref, Rec draft) async {
  final store = ref.read(draftTransactionsProvider.notifier);
  final type = determineDraftType(draft);
  final defaultResource = ref.read(defaultResourceProvider);
  final amount = normalizedDraftAmount(draft, ref.read(mainCurrencyProvider), defaultResource);
  final category = ref.read(type == 'income' ? defaultIncomeCategoryProvider : defaultExpenseCategoryProvider);
  final resource = await store.resolveDraftResource(draft) ?? defaultResource;
  if (!context.mounted) return;
  await showAddTransaction(
    context,
    prefill: {
      'type': type,
      'resource': resource,
      'category': category,
      'amount': amount != null ? jsNumberToString(amount) : '',
      'date': draft['date'] ?? '',
    },
    // a failure was reported and shown by the store
    onTransactionAdded: (_, _) => store.markDraftAsSubmitted(draft['id'] as String?).ignore(),
  );
}

/// A failure was reported and shown by the store.
void deleteDraft(WidgetRef ref, Rec draft) =>
    ref.read(draftTransactionsProvider.notifier).removeDraftTransaction(draft['id'] as String?).ignore();
