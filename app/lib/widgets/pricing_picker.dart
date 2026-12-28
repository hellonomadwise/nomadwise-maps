import 'package:flutter/material.dart';

import '../theme.dart';

/// What each plan gives, for the claim page and the pricing page alike.
/// Leonie's wording, 23 Oct (CR-29): regrouped, nothing taken away.
/// WiFi is not listed: owners do not edit it (it comes from tests).
const planFreeGets = [
  'Your page on Nomadwise, with your own photos and description',
  'Your Owner account, to keep your hours, prices and contact details '
      'up to date',
  'Optimised to be found on Google and by AI assistants',
  'A "Find us on Nomadwise" badge for your website and Instagram',
  '2 free requests from nomads',
];

/// The paid plan is Premium; the badge it brings is still called
/// Verified by Nomadwise.
const planPremiumAdds = [
  'Verified by Nomadwise badge, on your page and for your own website and Instagram',
  "Top positioning on your region's page",
  'Promote your events and offers on your page',
  'Unlimited requests from nomads, straight to your inbox',
  'Your Instagram and WhatsApp on your page',
  'Remove ads from your page',
];

/// The same two lists for a coliving home (Jonathan, 28 Dec 2026, from
/// the agreed mock-up). Both plans pay a percentage when a guest books.
const homeFreeGets = [
  'A full page with your rooms, photos and prices',
  'Shown in your city list and on the map',
  'Requests passed straight to you, never held',
  'Your Owner account to update rooms, prices and dates',
  'Your website as a small link in the details',
];
const homePremiumAdds = [
  'Featured first in your area and city lists',
  'Highlighted card and map pin',
  'Visit website button on your page',
  'Verified by Nomadwise badge',
  'An offer on your page, like a winter discount',
  'WhatsApp and Instagram links',
  'No ads and no other homes on your page',
];
const homeShareLine = '+ 5% of the rent on bookings we bring';
const homeShareRules = [
  '5% of the monthly rent, over the stay the guest first books.',
  'Only new guests who book within 60 days of their first request on '
      'Nomadwise. We match them by the reference on the request or by our '
      'link to your website.',
  'Deposits, fees and extras are not counted.',
  'No booking, nothing to pay.',
];

/// "How the 5% works", under the plans.
class HomeShareCard extends StatelessWidget {
  const HomeShareCard({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Brand.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('How the 5% works',
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 16, color: Brand.ink)),
          const SizedBox(height: 10),
          for (final t in homeShareRules)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.check_rounded, size: 18, color: Brand.success),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(t,
                        style: const TextStyle(
                            fontSize: 14, height: 1.45, color: Brand.ink))),
              ]),
            ),
          const SizedBox(height: 4),
          const Text(
              'Several homes? Each extra home is half price on Premium. '
              'Already have an agreement with us? It stays as it is.',
              style: TextStyle(
                  fontSize: 14, height: 1.45, color: Brand.inkSecondary)),
        ]),
      );
}

/// Money the way each currency writes it: "€10", "£8.50", "$17",
/// "A$25". Whole amounts drop the decimals.
String formatMoney(num minor, String currency) {
  final amount = minor / 100;
  final symbol = switch (currency) {
    'EUR' => '€',
    'GBP' => '£',
    'USD' => '\$',
    'AUD' => 'A\$',
    _ => '$currency ',
  };
  final text = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  return '$symbol$text';
}

/// What the Verified plan costs for one space, read from pricing_for()
/// (migration 115), and the two choices on it: monthly or yearly, and
/// the currency. Yearly is pre-selected and wears the "2 months free"
/// badge; the currency starts on the country's own and can be switched
/// unless the country locks it (the UK: pounds only).
class PricingChoice {
  final Map<String, dynamic> pricing;
  String period;
  String currency;

  // Yearly first, shown as its monthly figure next to the monthly
  // price (Jonathan, 10 Nov 2026, after trying monthly first: "toggled
  // to yearly, but show the per month price equivalent").
  PricingChoice(this.pricing, {this.period = 'yearly', String? currency})
      : currency = currency ?? '${pricing['currency'] ?? 'EUR'}';

  List<String> get currencies => [
        for (final c in (pricing['currencies'] as List? ?? const ['EUR'])) '$c'
      ];

  bool get locked => pricing['locked'] == true;

  /// Stripe has the prices, so Checkout can be used.
  bool get ready => pricing['ready'] == true;

  /// The country is known and in a pricing group. When it is not (no
  /// space picked yet, or an address we could not place) the amounts
  /// are the fallback group's, so headings name no figure.
  bool get mapped => pricing['mapped'] == true;

  /// The cheapest Verified price anywhere, in euro cents (migration 118).
  int? get fromMonthlyEur {
    final v = pricing['from_monthly_eur'];
    return v is num ? v.toInt() : null;
  }

  int? get fromYearlyEur {
    final v = pricing['from_yearly_eur'];
    return v is num ? v.toInt() : null;
  }

  int? amount(String period, [String? cur]) {
    final m = pricing[period];
    if (m is! Map) return null;
    final v = m[cur ?? currency];
    return v is num ? v.toInt() : null;
  }

  int? get monthly => amount('monthly');
  int? get yearly => amount('yearly');
  int? get chosen => amount(period);

  /// "€10 a month" or "€96 a year".
  String get words {
    final a = chosen;
    if (a == null) return '';
    return '${formatMoney(a, currency)} a ${period == 'monthly' ? 'month' : 'year'}';
  }

  /// "from €10 a month" for headings before a choice. With no country
  /// yet there is no figure, since the cheapest country's price reads
  /// as a bait everywhere else. Not "around a day pass a month" either
  /// (Jonathan, 12 Nov 2026: a day pass "varies quite a lot").
  String get fromWords {
    if (!mapped) return 'price shown before you pay';
    final a = monthly;
    return a == null ? '' : 'from ${formatMoney(a, currency)} a month';
  }

  /// The yearly saving against twelve monthly payments, in per cent:
  /// "Save 14%" (the yearly prices are whole months since 10 Nov 2026,
  /// so the saving is no longer a whole number of months).
  int get savePercent {
    final m = monthly, y = yearly;
    if (m == null || y == null || m == 0) return 0;
    return ((1 - y / (12 * m)) * 100).round();
  }

  /// The yearly saving against twelve monthly payments, as months.
  double get monthsFree {
    final m = monthly, y = yearly;
    if (m == null || y == null || m == 0) return 0;
    return 12 - y / m;
  }
}

/// Monthly / Yearly, the way pricing pages do it: the two words with a
/// switch between them and a "Save xx%" pill on the yearly side.
/// Tapping either word also switches.
class PeriodToggle extends StatelessWidget {
  final PricingChoice choice;
  final void Function(PricingChoice) onChanged;

  const PeriodToggle({super.key, required this.choice, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = choice;
    final yearly = c.period == 'yearly';
    final save = c.savePercent;

    Widget word(String label, String value) {
      final on = c.period == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(c..period = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(label,
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                  color: on ? Brand.ink : Brand.inkSecondary)),
        ),
      );
    }

    return Row(mainAxisSize: MainAxisSize.min, children: [
      word('Monthly', 'monthly'),
      const SizedBox(width: 8),
      SizedBox(
        height: 30,
        child: FittedBox(
          child: Switch(
            value: yearly,
            thumbColor: const WidgetStatePropertyAll(Colors.white),
            trackColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? Brand.red
                    : Brand.inkFaint),
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            onChanged: (v) => onChanged(c..period = v ? 'yearly' : 'monthly'),
          ),
        ),
      ),
      const SizedBox(width: 8),
      word('Yearly', 'yearly'),
      if (save >= 1) ...[
        const SizedBox(width: 8),
        // More room inside the pill (Jonathan, 10 Nov 2026: "the yearly
        // pill, to be padded better"); tapping it chooses yearly. It says
        // the saving in per cent ("Save 14%"), not months free.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(c..period = 'yearly'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: yearly ? Brand.successTint : Brand.field,
                borderRadius: BorderRadius.circular(8)),
            child: Text('Save $save%',
                style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: yearly ? Brand.success : Brand.inkSecondary)),
          ),
        ),
      ],
    ]);
  }
}

/// "Prices in: EUR", for countries that can pay in more than one
/// currency. Nothing is drawn when there is only one (the UK).
class CurrencyPicker extends StatelessWidget {
  final PricingChoice choice;
  final void Function(PricingChoice) onChanged;

  const CurrencyPicker(
      {super.key, required this.choice, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = choice;
    if (c.currencies.length < 2 || c.locked) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Text('Prices in',
          style: TextStyle(fontSize: 13, color: Brand.inkSecondary)),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
            color: Brand.field, borderRadius: BorderRadius.circular(9)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: c.currency,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.ink),
            items: [
              for (final cur in c.currencies)
                DropdownMenuItem(
                    value: cur,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(cur),
                    )),
            ],
            onChanged: (v) {
              if (v != null) onChanged(c..currency = v);
            },
          ),
        ),
      ),
    ]);
  }
}
