// Port of utilities/loan-installments.utilities.js.
typedef _Rec = Map<String, dynamic>;

List<_Rec> _installmentsOf(Map<String, dynamic> loan) => [
      for (final d in (loan['installments'] as List? ?? const []))
        if (d is Map) Map<String, dynamic>.from(d),
    ];

Object? _numberKey(Object? n) => n is num ? n.toInt() : n;

/// A loan's installments list, kept in step with paidPayments: every paid
/// number has an entry ({ number }, plus paidAt / transactionId when known),
/// and an unpaid number keeps an entry only for other details (such as its
/// own amount), without paidAt or transactionId. paidPayments stays the list
/// older app versions read and write, so it decides what is paid.
/// Returns new maps, sorted by number, one per number.
List<_Rec> normalizeInstallments(Map<String, dynamic> loan) {
  final paid = <Object?>{for (final n in (loan['paidPayments'] as List? ?? const [])) _numberKey(n)};

  // one entry per number; a later duplicate wins (Map keeps the first
  // insertion's place, like the JS Map)
  final byNumber = <Object?, _Rec>{};
  for (final detail in _installmentsOf(loan)) {
    byNumber[_numberKey(detail['number'])] = {...detail};
  }
  for (final number in paid) {
    byNumber.putIfAbsent(number, () => {'number': number});
  }

  final installments = <_Rec>[];
  for (final entry in byNumber.entries) {
    if (paid.contains(entry.key)) {
      installments.add(entry.value);
      continue;
    }
    final rest = {...entry.value}
      ..remove('paidAt')
      ..remove('transactionId');
    if (rest.length > 1) installments.add(rest);
  }
  installments.sort((a, b) => ((a['number'] as num) - (b['number'] as num)).sign.toInt());
  return installments;
}

_Rec? _find(Map<String, dynamic> loan, int number) {
  for (final d in _installmentsOf(loan)) {
    if (_numberKey(d['number']) == number) return d;
  }
  return null;
}

/// The loan's installments with this number marked paid today.
List<_Rec> markInstallmentPaid(Map<String, dynamic> loan, int number, String paidAt, [String? transactionId]) =>
    normalizeInstallments({
      ...loan,
      'installments': [
        for (final d in _installmentsOf(loan))
          if (_numberKey(d['number']) != number) d,
        {
          ...?_find(loan, number),
          'number': number,
          'paidAt': paidAt,
          if (transactionId != null && transactionId.isNotEmpty) 'transactionId': transactionId,
        },
      ],
    });

/// The loan's installments with these details set on one number.
List<_Rec> setInstallmentDetails(Map<String, dynamic> loan, int number, Map<String, dynamic> details) =>
    normalizeInstallments({
      ...loan,
      'installments': [
        for (final d in _installmentsOf(loan))
          if (_numberKey(d['number']) != number) d,
        {...?_find(loan, number), ...details, 'number': number},
      ],
    });

/// One installment's details, or { number } when it has none.
_Rec getInstallmentDetails(Map<String, dynamic> loan, int number) => _find(loan, number) ?? {'number': number};
