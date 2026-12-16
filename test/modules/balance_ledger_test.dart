// Port of client/src/test/balance-ledger.test.js (1.24.7).
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/modules/balance_ledger/balance_ledger.dart';

int _nextId = 0;
Rec _tx([Map<String, dynamic> fields = const {}]) {
  final id = ++_nextId;
  return {
    'id': 'tx-$id',
    'type': 'expense',
    'amount': 0,
    'resource': 'wallet-a',
    'resourceType': 'wallet',
    'date': '1403/1/1',
    'createdAt': DateTime(2024, 1, 1, 0, 0, id).toUtc().toIso8601String(),
    ...fields,
  };
}

num _balanceOf(String walletId, num opening, List<Rec> transactions) =>
    opening + (sumBalanceEffects(transactions)[walletId] ?? 0);

BalanceEffect _effect(String kind, String id, String? currency, num delta) =>
    BalanceEffect(kind: kind, id: id, currency: currency, delta: delta);

void main() {
  group('getBalanceEffects', () {
    test('income and expense move their wallet, commission is always paid', () {
      expect(getBalanceEffects(_tx({'type': 'income', 'amount': 100})),
          [_effect('wallet', 'wallet-a', null, 100)]);
      expect(
        getBalanceEffects(_tx({'amount': '1,000', 'hasCommission': true, 'commissionAmount': '50'}))[0].delta,
        -1050,
      );
      expect(
        getBalanceEffects(
          _tx({'type': 'income', 'amount': 1000, 'hasCommission': true, 'commissionAmount': 50}),
        )[0].delta,
        950,
      );
    });

    test('a transfer moves both ends, the commission only from a wallet source', () {
      final walletToContact = _tx({
        'category': 'transfer',
        'amount': 200,
        'hasCommission': true,
        'commissionAmount': '10',
        'destination': 'contact-c',
        'destinationType': 'contact',
        'currency': 'تومان',
      });
      expect(getBalanceEffects(walletToContact), [
        _effect('wallet', 'wallet-a', 'تومان', -210),
        _effect('contact', 'contact-c', 'تومان', 200),
      ]);

      final contactToWallet = _tx({
        'category': {'id': 'transfer'},
        'amount': 200,
        'resource': {'id': 'contact-c'},
        'resourceType': 'contact',
        'hasCommission': true,
        'commissionAmount': '10',
        'destination': {'id': 'wallet-a'},
        'destinationType': 'wallet',
      });
      expect(getBalanceEffects(contactToWallet).map((e) => e.delta), [-200, 200]);
    });

    test('a deleted transaction changes nothing', () {
      expect(getBalanceEffects(_tx({'amount': 100, 'isDeleted': true})), isEmpty);
    });
  });

  group('getBalanceChange', () {
    test('editing reverts the stored version and applies the new one', () {
      final before = _tx({'amount': 100});
      final after = {...before, 'amount': 300, 'resource': 'wallet-b'};
      final sums = sumBalanceEffects(const []);
      for (final effect in getBalanceChange(before, after)) {
        sums[effect.id] = (sums[effect.id] ?? 0) + effect.delta;
      }
      expect(sums['wallet-a'], 100);
      expect(sums['wallet-b'], -300);
    });

    test('deleting reverts it', () {
      final before = _tx({'type': 'income', 'amount': 100});
      expect(getBalanceChange(before, {...before, 'isDeleted': true}),
          [_effect('wallet', 'wallet-a', null, -100)]);
    });
  });

  group('derived balances', () {
    test('migration keeps the balance the user sees', () {
      // stored balance drifted from the transactions (old delta bugs)
      final transactions = [_tx({'type': 'income', 'amount': 500}), _tx({'amount': 120})];
      const storedBalance = 9000;
      final opening = storedBalance - (sumBalanceEffects(transactions)['wallet-a'] ?? 0);
      expect(_balanceOf('wallet-a', opening, transactions), storedBalance);
    });

    test('two devices adding offline converge after sync', () {
      // 1000, phone adds -100, web adds -200: last-write-wins said 800
      final merged = [_tx({'amount': 100}), _tx({'amount': 200})];
      expect(_balanceOf('wallet-a', 1000, merged), 700);
    });
  });

  group('computeRunningBalances', () {
    test('a backdated insert updates every later running balance', () {
      final first = _tx({'type': 'income', 'amount': 1000, 'date': '1403/1/1'});
      final later = _tx({'amount': 100, 'date': '1403/1/10'});
      final latest = _tx({'amount': 50, 'date': '1403/2/1'});
      // inserted last, dated between the first two
      final backdated = _tx({'amount': 300, 'date': '1403/1/5'});
      final transactions = [first, later, latest, backdated];

      final current = _balanceOf('wallet-a', 0, transactions);
      expect(current, 550);

      final balances = computeRunningBalances(transactions, {'wallet-a': current});
      expect(balances[first['id']], 1000);
      expect(balances[backdated['id']], 700);
      expect(balances[later['id']], 600);
      expect(balances[latest['id']], 550);
    });

    test('same-day transactions follow their creation order, unpadded dates compare as numbers', () {
      final morning = _tx({'type': 'income', 'amount': 100, 'date': '1403/10/2'});
      final evening = _tx({'amount': 30, 'date': '1403/10/2'});
      final earlier = _tx({'type': 'income', 'amount': 5, 'date': '1403/9/30'});
      final balances = computeRunningBalances([evening, earlier, morning], {'wallet-a': 75});
      expect(balances[evening['id']], 75);
      expect(balances[morning['id']], 105);
      expect(balances[earlier['id']], 5);
    });

    test('a transfer shows its source wallet, and moves the destination back too', () {
      final toB = _tx({
        'category': 'transfer',
        'amount': 40,
        'destination': 'wallet-b',
        'destinationType': 'wallet',
        'date': '1403/1/2',
      });
      final onB = _tx({'resource': 'wallet-b', 'amount': 10, 'date': '1403/1/3'});
      final balances = computeRunningBalances([toB, onB], {'wallet-a': 60, 'wallet-b': 30});
      expect(balances[toB['id']], 60);
      expect(balances[onB['id']], 30);
    });
  });

  test('addToContactBalance normalizes currency keys', () {
    expect(addToContactBalance({'تومان': 100}, 'IRT', 50), {'IRT': 150});
  });

  group('contact balances', () {
    final contactIds = <Object?>{'ali', 'sara'};
    final walletCurrencyById = <Object?, String?>{'wallet-a': 'IRT'};
    Map<Object?, Map<String, num>> sumsOf(List<Rec> transactions) =>
        sumContactBalanceEffects(transactions, contactIds, walletCurrencyById);
    Rec transfer(Map<String, dynamic> fields) =>
        _tx({'type': 'transfer', 'category': 'transfer', ...fields});

    test('a transfer with a wallet moves the contact in the wallet currency', () {
      final sums = sumsOf([
        // we lend Ali 100: he owes us
        transfer({'amount': 100, 'destination': 'ali', 'destinationType': 'contact'}),
        // he pays 30 back
        transfer({
          'amount': 30,
          'resource': 'ali',
          'resourceType': 'contact',
          'destination': 'wallet-a',
          'destinationType': 'wallet',
        }),
      ]);
      expect(sums['ali'], {'IRT': 70});
    });

    test('money from one contact straight to another moves both', () {
      final contactToContact = transfer({
        'amount': 50,
        'currency': 'USD',
        'resource': 'ali',
        'resourceType': 'contact',
        'destination': 'sara',
        'destinationType': 'contact',
      });
      expect(getBalanceEffects(contactToContact), [
        _effect('contact', 'ali', 'USD', -50),
        _effect('contact', 'sara', 'USD', 50),
      ]);

      final sums = sumsOf([contactToContact]);
      expect(sums['ali'], {'USD': -50});
      expect(sums['sara'], {'USD': 50});
    });

    test('a contact stored with the wrong endpoint type still counts', () {
      final sums = sumsOf([
        transfer({'amount': 10, 'destination': 'ali', 'destinationType': 'wallet'}),
      ]);
      expect(sums['ali'], {'IRT': 10});
    });

    test('deleted transfers and wallet-only ones move no contact', () {
      final sums = sumsOf([
        transfer({'amount': 10, 'destination': 'ali', 'isDeleted': true}),
        transfer({'amount': 10, 'destination': 'wallet-b'}),
      ]);
      expect(sums, isEmpty);
    });

    test('migration keeps the balance shown today', () {
      final balance = {'IRT': 150, 'تومان': 0, 'USD': -5};
      final sum = {'IRT': 100};
      final opening = subtractContactBalances(balance, sum);
      expect(opening, {'IRT': 50, 'USD': -5});
      final derived = addContactBalances(opening, sum);
      expect(isSameContactBalance(derived, balance), isTrue);
    });

    test('normalizeContactBalance resolves keys, rounds and drops zeros', () {
      expect(normalizeContactBalance({'تومان': 0.1 + 0.2, 'IRT': -0.3, 'USD': 0}), isEmpty);
      expect(normalizeContactBalance({'تومان': 5}), {'IRT': 5});
    });
  });

  test('JS rounding: halves round up, like Math.round', () {
    expect(roundBalance(-0.0000025), -0.000002);
    expect(roundBalance(0.0000025), 0.000003);
  });

  test('wallet / opening balance predicates', () {
    expect(isWalletResource({'type': 'bank'}), isTrue);
    expect(isWalletResource({'type': 'contact'}), isFalse);
    expect(isWalletResource({'phone': '0912'}), isFalse);
    expect(isWalletResource({'sharedTransactionIds': []}), isFalse); // [] is truthy
    expect(hasOpeningBalance({'openingBalance': 0}), isTrue);
    expect(hasOpeningBalance({'openingBalance': '0'}), isFalse);
    expect(hasContactOpeningBalance({'openingBalance': {}}), isTrue);
    expect(hasContactOpeningBalance({'openingBalance': 5}), isFalse);
  });
}
