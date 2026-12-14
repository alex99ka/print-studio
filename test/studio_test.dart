import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/studio/studio.dart';

void main() {
  test('money matches the server (server/test_studio.py)', () {
    expect(money(18000, 2, 18), (net: 36000, vat: 6480, total: 42480));
    expect(money(1, 1, 18).vat, 0); // 0.18 agora
    expect(money(3, 1, 18).vat, 1); // 0.54 agora rounds up
    expect(money(18000, 2, 0), (net: 36000, vat: 0, total: 36000)); // VAT off
    expect(money(0, 5, 18).total, 0);
    // A discount comes off before VAT, never below zero.
    expect(money(18000, 2, 18, 3600), (net: 32400, vat: 5832, total: 38232));
    expect(money(18000, 2, 0, 40000).total, 0);
    expect(discountOf(18000, 2, 10), 3600);
    expect(discountOf(333, 1, 5), 17); // 16.65 rounds up
    expect(quoteMoney({'unit': 18000, 'qty': 2, 'vatPercent': 18}).total, 42480); // a quote from before discounts
  });

  test('period report: months and quarters, newest first', () {
    final now = DateTime(2026, 11, 4);
    ({String requestId, DateTime at, int net, int vat, int discount, int? cost}) sale(DateTime at, int net, int? cost) =>
        (requestId: 'r', at: at, net: net, vat: 0, discount: 100, cost: cost);
    final sales = [sale(DateTime(2026, 11, 2), 10000, 4000), sale(DateTime(2026, 10, 31), 5000, null), sale(DateTime(2025, 1, 1), 999, 0)];
    final pays = [
      (requestId: 'r', at: DateTime(2026, 11, 3), amount: 2500, method: 'bit'),
      (requestId: 'r', at: DateTime(2026, 8, 1), amount: 700, method: 'cash'),
    ];
    final m = periodReport(quarterly: false, now: now, sales: sales, payments: pays);
    expect(m.map((p) => p.label).take(3), ['11/2026', '10/2026', '09/2026']);
    expect((m[0].net, m[0].discount, m[0].received, m[0].profit), (10000, 100, 2500, (profit: 6000, counted: 1)));
    expect((m[1].net, m[1].profit.counted), (5000, 0)); // cost not reported yet: no profit counted
    expect(m.fold(0, (a, p) => a + p.net), 15000, reason: 'January 2025 is older than the 6 months shown');
    final q = periodReport(quarterly: true, now: now, sales: sales, payments: pays);
    expect(q.map((p) => p.label).take(3), ['Q4/2026', 'Q3/2026', 'Q2/2026']);
    expect((q[0].net, q[0].received, q[1].received), (15000, 2500, 700));
  });

  test('offered versions match the server (studio.py offered())', () {
    expect(offeredVersions({}), isEmpty);
    expect(offeredVersions({'publishedVersionId': 'v2'}), ['v2']);
    expect(offeredVersions({'publishedVersionId': 'v2', 'offeredVersionIds': ['v1', 'v2']}), ['v1', 'v2']);
  });

  test('shekel formats agorot', () {
    expect(shekel(42480), '₪424.80');
    expect(shekel(5), '₪0.05');
    expect(shekel(123456789), '₪1,234,567.89');
    expect(shekel(-100), '-₪1.00');
  });

  test('parseShekel reads what people type, refuses the rest', () {
    expect(parseShekel('180'), 18000);
    expect(parseShekel('180.5'), 18050);
    expect(parseShekel('1,234.50'), 123450);
    expect(parseShekel('₪ 99'), 9900);
    expect(parseShekel(shekel(42480).replaceAll(RegExp('[₪,]'), '')), 42480); // the quote dialog's round trip
    for (final bad in ['', 'abc', '1.234', '-5', '1e3']) {
      expect(parseShekel(bad), isNull, reason: bad);
    }
  });

  test('portal tokens: 22 URL-safe characters, never the same', () {
    final a = newPortalToken(), b = newPortalToken();
    expect(a.length, 22);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(a), isTrue);
    expect(a, isNot(b));
  });

  test('WhatsApp gets the number in international form', () {
    expect(whatsapp('052-123-4567', 'שלום').toString(), startsWith('https://wa.me/972521234567?text='));
    expect(whatsapp('+972 52 123 4567', 'x').path, '/972521234567');
    expect(whatsapp('', 'x').path, '/');
  });

  test('the "ready" message names the customer, the order and the link, in the portal language', () {
    expect(readyMessage('דנה', 'דגל מיקרופון', 'https://x/p/t'), 'שלום דנה, ההזמנה שלך מוכנה: דגל מיקרופון 🎉\nכל הפרטים כאן:\nhttps://x/p/t');
    expect(readyMessage('Dana', 'Mic flag', 'https://x/p/t', lang: 'en'), startsWith('Hi Dana, your order is ready: Mic flag'));
  });

  test('picked files map to the upload fields the Pi expects', () {
    expect(uploadField('flag_v557.PNG'), 'preview');
    expect(uploadField('flag.3mf'), 'model');
    expect(uploadField('flag.json'), 'recipe');
    expect(uploadField('flag_plate.glb'), null); // meshes never reach the client
    expect(uploadField('notes.txt'), isNull);
  });

  test('every status has a label', () {
    for (final s in statuses) {
      expect(statusLabels[s], isNotEmpty);
    }
  });

  test('what is owed: only after approval, never below zero', () {
    expect(owes('draft'), isFalse);
    expect(owes('waiting'), isFalse);
    expect(owes('declined'), isFalse);
    for (final st in ['approved', 'printing', 'ready', 'delivered', 'paid']) {
      expect(owes(st), isTrue, reason: st);
    }
    expect(leftToPay(42480, 10000), 32480);
    expect(leftToPay(42480, 42480), 0);
    expect(leftToPay(42480, 50000), 0); // overpaid
    // A payment clearing a delivered request's balance marks it paid; a part payment or an earlier status does not.
    expect(settles(status: 'delivered', left: 32480, amount: 32480), isTrue);
    expect(settles(status: 'delivered', left: 32480, amount: 10000), isFalse);
    expect(settles(status: 'approved', left: 32480, amount: 32480), isFalse);
    expect(settles(status: 'delivered', left: 0, amount: 100), isFalse);
  });

  test('real profit: the approved price before VAT minus Gift Factory\'s actual cost', () {
    const quote = {'unit': 27100, 'qty': 105, 'vatPercent': 18};
    Map<String, dynamic> request(String status, Object? cost) => {
          'status': status,
          if (cost != null) 'production': {'actualCost': {'total': cost}},
        };
    expect(profit(request('delivered', 2272000), quote), 2845500 - 2272000); // VAT is not profit
    expect(profit(request('paid', 3000000), quote), -154500); // a loss shows as one
    expect(profit(request('delivered', null), quote), isNull); // no report yet: "—"
    expect(profit(request('delivered', 1000), null), isNull);
    expect(profit(request('waiting', 1000), quote), isNull); // an offer, not a sale
    expect(productionOf({}), isEmpty);
  });

  test("a customer's balance: approved orders only, a deposit counts as paid, overpaying one order doesn't pay another", () {
    final b = balance([
      (status: 'approved', total: 42480, paid: 10000),
      (status: 'delivered', total: 20000, paid: 25000), // overpaid by 50
      (status: 'waiting', total: 99900, paid: 5000), // an offer with a deposit
      (status: 'printing', total: null, paid: 0), // no price yet
    ]);
    expect(b, (billed: 62480, paid: 40000, left: 32480));
    expect(balance(const []), (billed: 0, paid: 0, left: 0));
  });

  test('deadlines: a day, counted in calendar days, gone once delivered', () {
    final today = DateTime(2026, 10, 29, 23, 30); // late in the day still counts as the 29th
    expect(isoDate(DateTime(2026, 3, 5)), '2026-03-05');
    expect(daysLeft({'deadline': '2026-11-01', 'status': 'printing'}, today), 3);
    expect(daysLeft({'deadline': '2026-10-29', 'status': 'approved'}, today), 0);
    expect(daysLeft({'deadline': '2026-10-27', 'status': 'ready'}, today), -2);
    expect(daysLeft({'deadline': '2026-10-27', 'status': 'delivered'}, today), isNull);
    expect(daysLeft({'status': 'draft'}, today), isNull);
    expect(daysLeft({'deadline': null, 'status': 'draft'}, today), isNull);
    // Across the clocks going back (25.10.2026 in Israel) still whole days.
    expect(daysLeft({'deadline': '2026-10-26', 'status': 'draft'}, DateTime(2026, 10, 24)), 2);
    expect([for (final n in [0, 1, 4, -1, -3]) daysLeftText(n)], ['היום', 'מחר', 'בעוד 4 ימים', 'עבר אתמול', 'עבר לפני 3 ימים']);
  });

  test("print days ahead from Gift Factory's numbers, as the Pi counts them", () {
    Map<String, dynamic> r(num? hours, {int done = 0, int total = 0}) => {
          'production': {'quote': {'printHours': hours}, 'progress': {'platesDone': done, 'platesTotal': total}},
        };
    expect(printDaysLeft({}), 1); // a microphone flag
    expect(printDaysLeft(r(7 * 24)), 7);
    expect(remindDays(r(7 * 24)), 9); // a phone stand: 9 days before
    expect(printDaysLeft(r(70.5)), 3);
    expect(printDaysLeft(r(7 * 24, done: 4, total: 7)), 3);
    expect(printDaysLeft(r(7 * 24, done: 7, total: 7)), 0);
  });

  // The same cases as server/test_api.py's SCHEDULE.
  final schedule = <String, Map<String, dynamic>>{
    'gift': {'deadline': '2026-11-20', 'status': 'approved', 'production': {'quote': {'printHours': 48}}},
    'flag': {'deadline': '2026-11-19', 'status': 'draft', 'qty': 2, 'estimate': {'printMinutes': 180}},
    'plain': {'deadline': '2026-11-25', 'status': 'waiting'},
    'done': {'deadline': '2026-11-21', 'status': 'ready'},
    'nodate': {'status': 'approved'},
  };

  test('print hours from Gift Factory, then the Flag Maker, then a day', () {
    expect(printHoursLeft(schedule['gift']!), 48);
    expect(printHoursLeft(schedule['flag']!), 6); // 180 minutes x 2
    expect(printHoursLeft(schedule['plain']!), 24);
    expect(printDaysLeft(schedule['flag']!), 1);
  });

  test('one printer: scheduled back from the deadlines, never two at once (C-2)', () {
    final got = {for (final e in printSchedule(schedule).entries) e.key: (e.value.start, e.value.end)};
    expect(got, {
      'plain': (DateTime.utc(2026, 11, 22), DateTime.utc(2026, 11, 23)),
      'gift': (DateTime.utc(2026, 11, 16), DateTime.utc(2026, 11, 18)),
      'flag': (DateTime.utc(2026, 11, 15, 18), DateTime.utc(2026, 11, 16)), // ends where the gift run starts
    });
  });

  test('isoDay shows a contract date the way the app writes days', () {
    expect(isoDay('2026-11-12'), '12.11');
    expect(isoDay(null), '');
    expect(isoDay('soon'), '');
  });

  test('names from a request title: the Hebrew "and" is not part of a name', () {
    expect(namesFrom('שרון וגל'), ['שרון', 'גל']);
    expect(namesFrom('שרון ו גל'), ['שרון', 'גל']);
    expect(namesFrom('דנה, רון ויעל'), ['דנה', 'רון', 'יעל']);
    expect(namesFrom('דנה וויקי'), ['דנה', 'ויקי']);
    expect(namesFrom('אנה מריה וגל'), ['אנה מריה', 'גל']);
    expect(namesFrom('Dan & Noa'), ['Dan', 'Noa']);
    expect(namesFrom('ורד'), ['ורד']);
    expect(namesFrom(['דנה', 'ורד'].join(' & ')), ['דנה', 'ורד']);
  });

  test('spin sheet: one long row of turns, or Gift Factory views a row per height', () {
    expect(spinSheetOf(null), (6, 6, 36, 0));
    expect(spinSheetOf({'spinGrid': 10}), (10, 10, 100, 0));
    expect(
        spinSheetOf({
          'views': {
            'cols': 24,
            'pitches': [75, 50, 25, 0, -25, -50, -75],
            'start': [2, 0],
            'tabs': ['Plate 1'],
          }
        }),
        (24, 7, 24, 48));
  });

  test('a pasted receipt message: name, number, link', () {
    final r = parseReceipt('לכבוד : לינוי רייזר \nקיבלת קבלה מספר : 60021 \nמאביטל חכם \nhttps://yeshbe.co/4pukND1eH3Ry6fvj2V');
    expect(r, (to: 'לינוי רייזר', number: '60021', url: 'https://yeshbe.co/4pukND1eH3Ry6fvj2V'));
    expect(parseReceipt('לכבוד : דנה, בלי קישור'), isNull);
    expect(parseReceipt('http://not-secure.example'), isNull);
  });

  test('the receipt name finds one customer, never a guess between two', () {
    const names = {'a': 'לינוי רייזר', 'b': 'דנה כהן', 'c': 'דנה לוי'};
    expect(matchCustomer('לינוי  רייזר', names), 'a');
    expect(matchCustomer('לינוי רייזר בע"מ', names), 'a'); // contains a customer's name
    expect(matchCustomer('דנה', names), isNull); // two Danas
    expect(matchCustomer('דנה כהן', names), 'b');
    expect(matchCustomer('', names), isNull);
  });

  test('a receipt pays each bill line, but never more than is still owed', () {
    final bill = {
      'lines': [
        {'requestId': 'r1', 'due': 10000},
        {'requestId': 'r2', 'due': 5000},
        {'requestId': 'r3', 'due': 2000},
      ],
    };
    final now = {'r1': (status: 'delivered', left: 10000), 'r2': (status: 'ready', left: 3000), 'r3': (status: 'paid', left: 0)};
    expect(billPayments(bill, now), [(requestId: 'r1', amount: 10000), (requestId: 'r2', amount: 3000)]);
  });

  test('who signs in with Google: gift customers and regular ones', () {
    expect(signsIn({'kind': 'gift'}), isTrue);
    expect(signsIn({'kind': 'mic', 'returning': true}), isTrue);
    expect(signsIn({'kind': 'mic'}), isFalse);
    expect(inviteMessage('לינוי', 'https://x/p/t'), contains('https://x/p/t'));
  });

  test('a bill to a customer who signs in invites to the portal and offers the pay page', () {
    final b = {'customerName': 'דנה', 'number': 7, 'due': 12000, 'lang': 'he'};
    final both = billMessage(b, 'https://x/p/t#tab=bills', payUrl: 'https://x/b/k');
    expect(both.indexOf('https://x/p/t'), lessThan(both.indexOf('https://x/b/k')));
    expect(billMessage(b, 'https://x/p/t#tab=bills'), isNot(contains('/b/')));
  });

  test('what is waiting: groups in urgency order, a deadline soonest first, empty ones left out', () {
    final now = DateTime(2026, 11, 22);
    final g = todayGroups([
      ('a', {'status': 'printing', 'deadline': '2026-11-27'}),
      ('b', {'status': 'approved', 'deadline': '2026-11-24', 'needsReply': true}),
      ('c', {'status': 'paid', 'deadline': '2026-11-23'}),
      ('d', {'status': 'delivered'}),
    ], now);
    expect(g.map((x) => x.$1), ['reply', 'soon', 'print', 'owed']);
    expect(g[1].$2, ['b', 'a']);
    expect(initials('דנה כהן'), 'דכ');
    expect(initials('Alex'), 'Al');
    expect(isActive('paid') || isActive('declined'), isFalse);
  });
}
