// Port of views/add-resource/add-resource-view.vue: the add-wallet flow.
// Type selection, then that type's form; closing a form (back arrow, back
// button) returns to type selection, which keeps what was typed (one
// ResourceForm per type for the whole flow). Every new flow starts fresh.
// With [initialType] that type's form opens directly, and closing it closes
// the flow.
// Completes with true when a wallet was added.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/view_component/tools/resources/resource_type_bottom_sheet.dart';
import '../../composables/use_resource_form.dart';
import 'add_bank_resource.dart';
import 'add_credit_resource.dart';
import 'add_non_bank_resource.dart';
import 'credit_form.dart';
import 'resource_form_parts.dart';

Future<bool> showAddResourceFlow(BuildContext context, WidgetRef ref, {String? initialType}) async {
  final forms = <String, ResourceForm>{
    'bank': ResourceForm.of(ref, 'bank', icon: 'credit-card'),
    'cash': ResourceForm.of(ref, 'cash', icon: 'wallet'),
  };
  final creditForm = CreditWalletForm.of(ref);
  try {
    var selectedType = initialType ?? 'bank';
    while (true) {
      if (!context.mounted) return false;
      final type = initialType ?? await showResourceTypeBottomSheet(context, type: selectedType);
      if (type == null) return false;
      selectedType = type;

      if (!context.mounted) return false;
      final result = await switch (type) {
        'bank' => showAddBankResource(context, form: forms['bank']),
        'credit' => showAddCreditResource(context, form: creditForm),
        _ => showAddNonBankResource(context, form: forms['cash']),
      };
      if (result == ResourceFormResult.added) return true;
      if (initialType != null) return false;
    }
  } finally {
    creditForm.dispose();
    for (final form in forms.values) {
      form.dispose();
    }
  }
}
