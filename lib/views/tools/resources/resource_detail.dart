// Port of views/tools/resources/resource-detail.vue (2.0): a wallet's own
// page (route resource-detail, /tools/resources/:id). The header with the
// wallet's icon and an edit button, a summary (the balance in the main one of
// toman and rial, ≈ in the main currency for other currencies, the number of
// transactions and the last one's date), then its transactions by day; a
// transaction opens for editing, as everywhere else.
// While it's open, adding a transaction starts with this wallet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/shared/titled_transaction_list.dart';
import '../../../composables/use_main_currency.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/get_formatted_date.dart';
import '../../../utilities/js_values.dart';
import '../../add_resource/resource_form_parts.dart';
import 'resources.dart' show openEditResource;

const List<String> _rialToman = ['ریال', 'تومان'];

/// Opens a wallet's page (`router.push({ name: 'resource-detail' })`).
void openResourceDetail(BuildContext context, Object? id) =>
    context.pushNamed(RouteNames.resourceDetail, pathParameters: {'id': '$id'});

class ResourceDetailView extends ConsumerStatefulWidget {
  const ResourceDetailView({super.key, required this.resourceId});

  final String resourceId;

  @override
  ConsumerState<ResourceDetailView> createState() => _ResourceDetailViewState();
}

class _ResourceDetailViewState extends ConsumerState<ResourceDetailView> {
  // read once: dispose() must not use ref
  // read once: dispose() must not use ref
  late final ResourceNotifier _resourceStore;

  @override
  void initState() {
    super.initState();
    _resourceStore = ref.read(resourceProvider.notifier);
    // while it's open, adding a transaction starts with this wallet
    Future.microtask(() {
      if (mounted) _resourceStore.selectResourceById(widget.resourceId);
    });
  }

  @override
  void didUpdateWidget(ResourceDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resourceId != widget.resourceId) {
      Future.microtask(() {
        if (mounted) _resourceStore.selectResourceById(widget.resourceId);
      });
    }
  }

  @override
  void dispose() {
    final store = _resourceStore;
    Future.microtask(() => store.selectResourceById(''));
    super.dispose();
  }

  // back to the wallets, also when the page was opened directly
  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.resources);
    }
  }

  Future<void> _openEdit(Map<String, dynamic> resource) async {
    final result = await openEditResource(context, resource);
    if (result == ResourceFormResult.deleted && mounted) _goBack();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final id = widget.resourceId;
    Map<String, dynamic>? resource;
    for (final r in ref.watch(sortedResourcesProvider)) {
      if ('${r['id']}' == id) resource = r;
    }
    final main = ref.watch(mainCurrencyProvider);

    // into it or out of it
    final transactions = [
      for (final t in ref.watch(transactionProvider.select((s) => s.transactionList)))
        if ('${(t['resource'] as Map?)?['id']}' == id || '${(t['destination'] as Map?)?['id']}' == id) t,
    ];

    final title = jsTruthy(resource?['name']) ? '${resource!['name']}' : 'کیف پول';

    return TitledTransactionList(
      key: ValueKey('resource-detail-$id'),
      title: title,
      filter: 'آخرین تراکنش‌ها',
      transactions: transactions,
      onClose: _goBack,
      backgroundColor: p.surface,
      contentPadding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(6)),
      header: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Padding(
            padding: EdgeInsets.only(bottom: space(2)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BaseReturnHeader(
                  title: title,
                  onReturn: _goBack,
                  titleStart: resource == null
                      ? null
                      : Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.icon('${resource['color']}'),
                          ),
                          child: BaseIcon('${resource['icon']}', size: 20, color: const Color(0xFFFAFAFA)),
                        ),
                  appendCorner: resource == null
                      ? null
                      : BaseHeaderButton(
                          key: const ValueKey('resource-page-edit'),
                          icon: 'edit',
                          label: 'ویرایش کیف پول',
                          onPressed: () => _openEdit(resource!),
                        ),
                ),
                if (resource != null)
                  _summary(p, resource, main, transactions)
                else
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(4)),
                    child: Text(
                      'این کیف پول پیدا نشد.',
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // like the loans summary: the balance, then a couple of facts
  Widget _summary(PoolatoColors p, Map<String, dynamic> resource, MainCurrency main, List<Map<String, dynamic>> transactions) {
    final onContainer = p['on-primary-container'];
    final caption = PoolatoTypography.bodySmall.copyWith(color: onContainer);
    final isMainCurrency = _rialToman.contains(resource['currency']);
    // a toman wallet shows rial when rial is the main currency, and back
    final shownBalance = main.toMainUnit(resource['currentBalance'], resource['currency']);
    final balanceNumber = jsNumber(resource['currentBalance']);
    final balanceInMain = main.convertToMainCurrency(balanceNumber.isNaN ? 0 : balanceNumber, resource['currency']);
    final balanceText = formatNumberWithCommas(shownBalance.amount);

    String lastTransactionText() {
      final dates = [for (final t in transactions) if (jsTruthy(t['date'])) '${t['date']}'];
      if (dates.isEmpty) return '-';
      final latest = dates.reduce((a, b) => jalaaliDateToComparable(b) > jalaaliDateToComparable(a) ? b : a);
      return formatJalaaliFullDate(latest, showDayName: false);
    }

    Widget tile(String label, String value, String key) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(2.5)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                Text(value, key: ValueKey(key), style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
              ],
            ),
          ),
        );

    return Container(
      margin: EdgeInsets.symmetric(horizontal: space(4)),
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('موجودی', style: caption),
          SizedBox(height: space(0.5)),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: balanceText.isEmpty ? '0' : balanceText),
              TextSpan(
                text: ' ${shownBalance.currency ?? ''}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ]),
            key: const ValueKey('resource-detail-balance'),
            style: TextStyle(fontFamily: kFontFamily, fontSize: 22, fontWeight: FontWeight.w700, height: 32 / 22, color: p.onSurface),
          ),
          if (!isMainCurrency) ...[
            SizedBox(height: space(0.5)),
            Text('≈ ${formatNumberWithCommas(jsRound(balanceInMain))} ${main.mainCurrency?['name'] ?? ''}', style: caption),
          ],
          SizedBox(height: space(0.5) + space(3)),
          Row(
            children: [
              tile('تعداد تراکنش', '${transactions.length}', 'resource-detail-count'),
              SizedBox(width: space(2)),
              tile('آخرین تراکنش', lastTransactionText(), 'resource-detail-last'),
            ],
          ),
        ],
      ),
    );
  }
}
