import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';
import 'pricing_picker.dart';
import 'ui.dart';

/// Owner account, "Plan & billing": the owner runs their own plan.
/// Their plan and its status, the next payment, the card on file, every
/// invoice to view or download, switching down to Free (cancel renewal,
/// with an optional reason) and back, and Stripe's secure page for the
/// card and billing details, opened straight at the right step. Read
/// live from Stripe (migration 107). Until billing is connected, the
/// plan shows from our own records with a way to reach us.
class BillingPanel extends StatefulWidget {
  final String venueId;
  final String venueName;
  final bool preview;
  // In a founder's preview: the plan being previewed, not the real one.
  final String? tierOverride;
  final VoidCallback onGoVerified;

  /// Opens Inbox & support in the Owner account, for billing
  /// questions (no email app is opened).
  final VoidCallback? onMessage;

  /// The space's country, for what Verified would cost (migration 115).
  final String? country;

  /// A coliving home (migration 464): its own lists, and the share it
  /// pays on both plans.
  final bool home;
  const BillingPanel({
    super.key,
    required this.venueId,
    required this.venueName,
    required this.onGoVerified,
    this.onMessage,
    this.preview = false,
    this.tierOverride,
    this.country,
    this.home = false,
  });
  @override
  State<BillingPanel> createState() => _BillingPanelState();
}

class _BillingPanelState extends State<BillingPanel> {
  final _supabase = SupabaseService();
  PricingChoice? _pricing;
  Map<String, dynamic>? _b;
  String? _error;
  String? _busy; // which action is running

  // The same lists as the claim page (Leonie's wording, 23 Oct).
  // The paid plan is Premium; its badge is still Verified by Nomadwise.
  List<String> get _benefits => widget.home ? homePremiumAdds : _spaceBenefits;
  List<String> get _freeGets => widget.home ? homeFreeGets : _spaceFreeGets;

  // A home: its own agreement when it has one, and half price for a
  // second or later Premium home.
  Map<String, dynamic> _homeInfo = const {};
  bool get _agreed => _homeInfo['partner'] == true;
  bool get _half => _homeInfo['extra_half'] == true;
  String get _share => !widget.home
      ? ''
      : _agreed
          ? '+ the percentage in our agreement'
          : homeShareLine;

  static const _spaceBenefits = [
    'Verified by Nomadwise badge, on your page and for your own website and Instagram',
    "Top positioning on your region's page",
    'Promote your events and offers on your page',
    'Unlimited requests from nomads, straight to your inbox',
    'Your Instagram and WhatsApp on your page',
    'Remove ads from your page',
  ];
  static const _spaceFreeGets = [
    'Your page on Nomadwise, with your own photos and description',
    'Your Owner account, to keep your hours, prices and contact details '
        'up to date',
    'Optimised to be found on Google and by AI assistants',
    'A "Find us on Nomadwise" badge for your website and Instagram',
    '2 free requests from nomads',
  ];

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.home) {
      Supabase.instance.client.rpc('owner_home',
          params: {'p_venue': widget.venueId}).then((r) {
        final h = r is Map ? r['home'] : null;
        if (mounted && h is Map) {
          setState(() => _homeInfo = Map<String, dynamic>.from(h));
        }
      }, onError: (_) {});
    }
    _supabase.pricingFor(widget.country).then((p) {
      if (mounted && p != null) setState(() => _pricing = PricingChoice(p));
    });
  }

  Future<void> _load() async {
    try {
      final b = await _supabase.ownerBilling(widget.venueId);
      if (mounted) {
        setState(() {
          _b = b;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _b = {};
          _error = '$e'.contains('owner_billing')
              ? null // not installed yet: fall back quietly
              : 'Could not load your billing just now. Please try again.';
        });
      }
    }
  }

  // ---- helpers ----
  static String _money(num? cents, String? currency) {
    if (cents == null) return '';
    final c = (currency ?? 'EUR').toUpperCase();
    final v = cents / 100;
    final amount = v == v.roundToDouble()
        ? NumberFormat('#,##0').format(v)
        : NumberFormat('#,##0.00').format(v);
    const sym = {'EUR': '€', 'GBP': '£', 'USD': '\$'};
    return sym.containsKey(c) ? '${sym[c]}$amount' : '$amount $c';
  }

  static String _day(dynamic iso) {
    final d = DateTime.tryParse('${iso ?? ''}');
    return d == null ? '' : DateFormat('d MMMM yyyy').format(d.toLocal());
  }

  static String _brand(String? b) => switch ((b ?? '').toLowerCase()) {
        'visa' => 'Visa',
        'mastercard' => 'Mastercard',
        'amex' => 'American Express',
        'discover' => 'Discover',
        'jcb' => 'JCB',
        'unionpay' => 'UnionPay',
        '' => 'Card',
        final x => x[0].toUpperCase() + x.substring(1),
      };

  void _say(String text, {bool bad = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text), backgroundColor: bad ? Brand.red : null));
  }

  Future<void> _portal(String flow) async {
    if (widget.preview) {
      _say('Preview: this would open Stripe\'s secure billing page.');
      return;
    }
    setState(() => _busy = flow);
    try {
      final url = await _supabase.ownerBillingPortal(widget.venueId, flow);
      if (url != null) {
        await launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
      }
    } catch (e) {
      _say('That did not open. Please try again in a moment.', bad: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _action(String action, {String? reason}) async {
    if (widget.preview) {
      _say('Preview: nothing changes.');
      return;
    }
    setState(() => _busy = action);
    try {
      await _supabase.ownerBillingAction(widget.venueId, action,
          reason: reason);
      await _load();
      if (mounted) {
        _say(action == 'cancel'
            ? 'Done. Your renewal is off; you keep Premium until the end of your paid year.'
            : 'Welcome back! Your Premium plan will renew as before.');
      }
    } catch (e) {
      _say('That did not go through. Please try again.', bad: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _confirmCancel(String until) async {
    final reasons = [
      'It costs too much for us',
      'Not enough requests yet',
      'We are closing or moving',
      'We only wanted to try it',
      'Something else',
    ];
    String? picked;
    final other = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          title: const Text('Switch to the free plan?'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Your Premium plan will not renew. You keep Premium until '
                        '$until; after that your page stays on Nomadwise on '
                        'the free plan, with your description, photos and '
                        'details.',
                        style: const TextStyle(fontSize: 14, height: 1.5)),
                    const SizedBox(height: 12),
                    const Text('From then on your page would not have:',
                        style: TextStyle(
                            fontSize: 13, color: Brand.inkSecondary)),
                    const SizedBox(height: 6),
                    for (final b in _benefits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.remove,
                                  size: 16, color: Brand.inkMuted),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(b,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: Brand.inkSecondary))),
                            ]),
                      ),
                    const SizedBox(height: 16),
                    const Text('Would you tell us why? (optional)',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13.5)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final r in reasons)
                        ChoiceChip(
                          label: Text(r),
                          selected: picked == r,
                          showCheckmark: false,
                          selectedColor: Brand.logoTealTint,
                          // a light chosen colour: the words stay dark
                          labelStyle: const TextStyle(color: Brand.ink),
                          onSelected: (on) => set(() => picked = on ? r : null),
                        ),
                    ]),
                    if (picked == 'Something else') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: other,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText: 'Tell us more',
                            border: OutlineInputBorder()),
                      ),
                    ],
                  ]),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                child: const Text('Switch to free')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, false),
                style: FilledButton.styleFrom(backgroundColor: Brand.red),
                child: const Text('Keep Premium')),
          ],
        ),
      ),
    );
    final reason = picked == 'Something else'
        ? (other.text.trim().isEmpty ? 'Something else' : other.text.trim())
        : picked;
    other.dispose();
    if (go == true) await _action('cancel', reason: reason);
  }

  // ---- building blocks ----
  Widget _card({required Widget child, Color? border}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 600 ? 16 : 20),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border ?? Brand.border),
        ),
        child: child,
      );

  Widget _title(String t, {String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if (sub != null) ...[
            const SizedBox(height: 3),
            Text(sub,
                style: const TextStyle(
                    fontSize: 12.5, height: 1.4, color: Brand.inkMuted)),
          ],
        ]),
      );

  Widget _pill(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(t,
            style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w800, color: fg)),
      );

  Widget _spin() => const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white));

  @override
  Widget build(BuildContext context) {
    final b = _b;
    if (b == null) {
      return _card(
          child: const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator(color: Brand.red)),
      ));
    }
    final tier = widget.tierOverride ?? '${b['tier'] ?? 'free'}';
    final verified = tier == 'verified';
    final connected = b['connected'] == true;
    final sub = b['subscription'] is Map
        ? Map<String, dynamic>.from(b['subscription'] as Map)
        : null;
    final card = b['card'] is Map
        ? Map<String, dynamic>.from(b['card'] as Map)
        : null;
    final invoices = List<Map<String, dynamic>>.from(
        ((b['invoices'] ?? const []) as List)
            .map((x) => Map<String, dynamic>.from(x as Map)));
    final ending = sub?['cancel_at_period_end'] == true;
    final status = '${sub?['status'] ?? ''}';
    final trouble = status == 'past_due' || status == 'unpaid';
    final periodEnd = _day(sub?['current_period_end'] ?? b['renews_at']);
    final price = sub == null
        ? (_pricing?.fromWords.isNotEmpty == true
            ? _pricing!.fromWords
            // no price read: no figure (it was a fixed "€96 a year",
            // wrong for most countries)
            : 'price shown before you pay')
        : '${_money(sub['amount'] as num?, '${sub['currency']}')} a '
            '${sub['interval'] ?? 'year'}';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(_error!, style: const TextStyle(color: Brand.red)),
        ),

      // ---- your plan ----
      _card(
        border: trouble
            ? Brand.red
            : ending
                ? Brand.goldTextDark
                : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('Your plan',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Spacer(),
            if (verified)
              trouble
                  ? _pill('Payment problem', Brand.accentTint, Brand.red)
                  : ending
                      ? _pill('Ends $periodEnd', Brand.goldTint,
                          Brand.goldTextDark)
                      : _pill('Active', Brand.successTint, Brand.success)
            else
              _pill('Free', Brand.field, Brand.inkSecondary),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(verified ? 'Premium' : 'Free',
                style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 26,
                    letterSpacing: -0.4)),
            if (verified) ...[
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Icon(Icons.verified, color: Brand.success, size: 22),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(price,
                    style: const TextStyle(
                        fontSize: 14, color: Brand.inkSecondary)),
              ),
            ],
          ]),
          const SizedBox(height: 8),
          Text(
              !verified
                  ? 'Your page is on Nomadwise for free, and stays free.'
                  : trouble
                      ? 'Your last payment did not go through. Update your '
                          'card to keep Premium.'
                      : ending
                          ? 'You keep Premium until $periodEnd. After that '
                              'your page stays on Nomadwise on the free plan.'
                          : periodEnd.isEmpty
                              ? 'Premium is on.'
                              : 'Renews on $periodEnd'
                                  '${sub != null ? ' for ${_money(sub['amount'] as num?, '${sub['currency']}')}' : ''}.'
                                  ' Change or stop it any time here.',
              style: const TextStyle(fontSize: 14, height: 1.5)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (!verified)
              FilledButton(
                  onPressed: widget.onGoVerified,
                  style: FilledButton.styleFrom(backgroundColor: Brand.red),
                  child: const Text('Get Premium')),
            if (verified && trouble && connected)
              FilledButton.icon(
                  onPressed: _busy != null ? null : () => _portal('card'),
                  style: FilledButton.styleFrom(backgroundColor: Brand.red),
                  icon: _busy == 'card'
                      ? _spin()
                      : const Icon(Icons.credit_card, size: 18),
                  label: const Text('Update card')),
            if (verified && ending && connected)
              FilledButton(
                  onPressed: _busy != null ? null : () => _action('resume'),
                  style: FilledButton.styleFrom(backgroundColor: Brand.red),
                  child: _busy == 'resume'
                      ? _spin()
                      : const Text('Keep Premium')),
          ]),
        ]),
      ),

      // ---- plans side by side ----
      _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Plans',
              sub: 'Move between them whenever you like. Going down to free '
                  'keeps Premium until the end of the period you paid for.'),
          LayoutBuilder(builder: (context, box) {
            final two = box.maxWidth >= 560;
            final free = _planBox(
              name: 'Free',
              price: '€0',
              per: '',
              lines: _freeGets,
              share: _share,
              current: !verified || ending,
              currentLabel: ending ? 'From $periodEnd' : 'Current plan',
              action: verified && !ending && connected
                  ? TextButton(
                      onPressed: _busy != null
                          ? null
                          : () => _confirmCancel(periodEnd),
                      style: TextButton.styleFrom(
                          foregroundColor: Brand.inkSecondary),
                      child: _busy == 'cancel'
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Switch to free'))
                  : null,
            );
            final paid = _planBox(
              name: 'Premium',
              price: sub == null
                  ? (_pricing?.monthly != null
                      ? formatMoney(
                          _half ? _pricing!.monthly! / 2 : _pricing!.monthly!,
                          _pricing!.currency)
                      : '€96')
                  : _money(sub['amount'] as num?, '${sub['currency']}'),
              per: sub == null
                  ? (_pricing?.yearly != null
                      ? 'a month, or ${formatMoney(_half ? _pricing!.yearly! / 2 : _pricing!.yearly!, _pricing!.currency)} a year'
                          '${_half ? ', half price' : ''}'
                      : 'a year')
                  : 'a ${sub['interval'] ?? 'year'}',
              lines: _benefits,
              share: _share,
              plus: true,
              current: verified,
              currentLabel: ending ? 'Until $periodEnd' : 'Current plan',
              action: !verified
                  ? FilledButton(
                      onPressed: widget.onGoVerified,
                      style: FilledButton.styleFrom(backgroundColor: Brand.red),
                      child: const Text('Get Premium'))
                  : ending && connected
                      ? FilledButton(
                          onPressed:
                              _busy != null ? null : () => _action('resume'),
                          style: FilledButton.styleFrom(
                              backgroundColor: Brand.red),
                          child: const Text('Keep Premium'))
                      : null,
            );
            return two
                ? IntrinsicHeight(
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: free),
                          const SizedBox(width: 12),
                          Expanded(child: paid),
                        ]))
                : Column(children: [free, const SizedBox(height: 12), paid]);
          }),
        ]),
      ),

      // ---- what a home pays on a booking ----
      if (widget.home)
        _agreed
            ? _card(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _title('Our agreement'),
                      Text('${_homeInfo['partner_words'] ?? ''}',
                          style: const TextStyle(fontSize: 14, height: 1.5)),
                    ]))
            : const Padding(
                padding: EdgeInsets.only(bottom: 14), child: HomeShareCard()),

      if (verified && connected) ...[
        // ---- payment method and billing details ----
        _card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Payment method and billing details'),
            Row(children: [
              Container(
                width: 46,
                height: 32,
                decoration: BoxDecoration(
                  color: Brand.bg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Brand.border),
                ),
                child: const Icon(Icons.credit_card,
                    size: 18, color: Brand.inkSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    card == null
                        ? 'No card on file'
                        : card['last4'] == null
                            ? _brand('${card['type']}')
                            : '${_brand('${card['brand']}')} ending ${card['last4']}'
                                '${card['exp_month'] != null ? '  ·  expires ${card['exp_month'].toString().padLeft(2, '0')}/${'${card['exp_year']}'.substring('${card['exp_year']}'.length - 2)}' : ''}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ]),
            if ('${b['email'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Receipts go to ${b['email']}',
                  style: const TextStyle(
                      fontSize: 13, color: Brand.inkSecondary)),
            ],
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              OutlinedButton.icon(
                  onPressed: _busy != null ? null : () => _portal('card'),
                  icon: _busy == 'card'
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.credit_card, size: 18),
                  label: const Text('Update card')),
              OutlinedButton.icon(
                  onPressed: _busy != null ? null : () => _portal('home'),
                  icon: _busy == 'home'
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('Billing name, address and tax ID')),
            ]),
            const SizedBox(height: 10),
            const Row(children: [
              Icon(Icons.lock_outline, size: 14, color: Brand.inkMuted),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                    'Card details are handled by Stripe and never touch our '
                    'servers.',
                    style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
              ),
            ]),
          ]),
        ),

        // ---- invoices ----
        _card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Invoices and receipts',
                sub: 'Every payment, ready to view or download for your '
                    'accounts.'),
            if (invoices.isEmpty)
              const Text('No invoices yet.',
                  style: TextStyle(color: Brand.inkMuted, fontSize: 13))
            else
              for (var i = 0; i < invoices.length; i++) _invoiceRow(invoices[i], i),
          ]),
        ),
      ],

      if (verified && !connected)
        _card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Card, invoices and receipts'),
            const Text(
                'Your card and invoices are not linked to this account yet, '
                'so they cannot show here. Need an invoice, or to change '
                'your card? Send us a message and we will sort it out.',
                style: TextStyle(fontSize: 13.5, height: 1.5)),
            if (widget.onMessage != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                  onPressed: widget.onMessage,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Message us about billing')),
            ],
          ]),
        ),

      const Padding(
        padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
        child: Text(
            'Questions about billing? Message us in Inbox & support, we are '
            'happy to help.',
            style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
      ),
    ]);
  }

  Widget _planBox({
    required String name,
    required String price,
    required String per,
    required List<String> lines,
    required bool current,
    required String currentLabel,
    bool plus = false,
    String share = '',
    Widget? action,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: current ? Brand.bg : Brand.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: current ? Brand.ink : Brand.border, width: current ? 1.6 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(name,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Spacer(),
            if (current) _pill(currentLabel, Brand.ink, Colors.white),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(price,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 24, height: 1)),
            const SizedBox(width: 6),
            Flexible(
                child: Text(per,
                    style: const TextStyle(
                        fontSize: 13, color: Brand.inkSecondary))),
          ]),
          if (share.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(share,
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Brand.ink)),
          ],
          const SizedBox(height: 12),
          if (plus)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('Everything in Free, plus:',
                  style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
            ),
          for (final l in lines)
            PlanFeatureRow(l, extra: plus, fontSize: 13.5),
          if (action != null) ...[const SizedBox(height: 8), action],
        ]),
      );

  Widget _invoiceRow(Map<String, dynamic> inv, int i) {
    final status = '${inv['status'] ?? ''}';
    final paid = status == 'paid';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: i == 0
            ? null
            : const Border(top: BorderSide(color: Brand.hairline)),
      ),
      child: Row(children: [
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_day(inv['date']),
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
            if ('${inv['number'] ?? ''}'.isNotEmpty)
              Text('${inv['number']}',
                  style: const TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
          ]),
        ),
        Expanded(
          flex: 2,
          child: Text(_money(inv['amount'] as num?, '${inv['currency']}'),
              style: const TextStyle(fontSize: 13.5)),
        ),
        _pill(paid ? 'Paid' : status == 'open' ? 'Due' : 'Unpaid',
            paid ? Brand.successTint : Brand.accentTint,
            paid ? Brand.success : Brand.red),
        const SizedBox(width: 8),
        if ('${inv['view'] ?? ''}'.startsWith('http'))
          TextButton(
              onPressed: () => launchUrl(Uri.parse('${inv['view']}'),
                  mode: LaunchMode.externalApplication),
              child: const Text('View')),
        if ('${inv['pdf'] ?? ''}'.startsWith('http'))
          IconButton(
              tooltip: 'Download PDF',
              onPressed: () => launchUrl(Uri.parse('${inv['pdf']}'),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.download_outlined, size: 20)),
      ]),
    );
  }
}
