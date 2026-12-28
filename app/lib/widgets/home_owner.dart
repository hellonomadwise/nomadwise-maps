import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, Supabase;
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';

/// My listing and Requests in the Owner account of a coliving home
/// (migration 444; Jonathan, 24 Dec 2026, from the mock-up). A home has
/// rooms, prices and dates, not passes and opening hours. Prices and
/// dates go on the page at once; words, photos and new rooms are read by
/// us first. Every request is shown in full. What Premium adds is greyed
/// with a lock that opens Plan & billing (Jonathan, 28 Dec 2026).
class HomeOwner extends StatefulWidget {
  final String venueId;

  /// Requests, or My listing.
  final bool requests;
  final bool wide;

  /// Opens the Requests tab.
  final VoidCallback onRequests;

  /// Opens Plan & billing.
  final VoidCallback onPlan;

  const HomeOwner(
      {super.key,
      required this.venueId,
      required this.requests,
      required this.wide,
      required this.onRequests,
      required this.onPlan});

  @override
  State<HomeOwner> createState() => _HomeOwnerState();
}

const _line = Color(0xFFE4E6EB);
const _edge = Color(0xFFCBD2D9);
const _redDark = Color(0xFFC4202B);
const _muted = TextStyle(fontSize: 14, height: 1.45, color: Brand.inkSecondary);
const _words = TextStyle(fontSize: 15, height: 1.5, color: Brand.ink);
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

Map<String, dynamic> _map(Object? x) =>
    x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<Map<String, dynamic>> _maps(Object? x) => [
      for (final e in (x is List ? x : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
List<String> _texts(Object? x) =>
    [for (final e in (x is List ? x : const [])) '$e'];
String _s(Object? x) => x == null ? '' : '$x'.trim();

String _plain(Object e) => e is PostgrestException
    ? e.message
    : '$e'.replaceFirst('Exception: ', '');

String _day(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 180000 -> 180,000; a price with cents keeps them.
String _amount(Object? x) {
  final n = num.tryParse('$x');
  if (n == null) return '';
  final whole = n.truncate().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
    b.write(whole[i]);
  }
  final cents = n == n.truncate() ? '' : '.${n.toStringAsFixed(2).split('.').last}';
  return '$b$cents';
}

/// A size as it was typed: 14, 7.5.
String _size(Object? x) =>
    _s(x).replaceFirst(RegExp(r'\.0+$'), '');

String _money(Object? price, String currency) {
  if (price == null) return 'Price on request';
  final sign = switch (currency) {
    'EUR' => '€',
    'GBP' => '£',
    'USD' => r'US$',
    _ => '$currency ',
  };
  return '$sign${_amount(price)}';
}

String _per(Object? per) => switch ('$per') {
      'night' => 'a night',
      'week' => 'a week',
      '4 weeks' => 'for 4 weeks',
      _ => 'a month',
    };

class _HomeOwnerState extends State<HomeOwner> {
  Map<String, dynamic>? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HomeOwner old) {
    super.didUpdateWidget(old);
    if (old.venueId != widget.venueId) {
      _d = null;
      _load();
    } else if (old.requests != widget.requests) {
      _load(); // a request may have come in since
    }
  }

  Future<Map<String, dynamic>> _rpc(
      String name, Map<String, dynamic> params) async {
    final r = await Supabase.instance.client.rpc(name, params: params);
    return _map(r);
  }

  Future<void> _load() async {
    final id = widget.venueId;
    try {
      final r = await _rpc('owner_home', {'p_venue': id});
      if (!mounted || id != widget.venueId) return;
      setState(() {
        _d = r;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _plain(e));
    }
  }

  Map<String, dynamic> get _home => _map(_d?['home']);
  List<Map<String, dynamic>> get _rooms => _maps(_d?['rooms']);
  List<Map<String, dynamic>> get _requests => _maps(_d?['requests']);
  String get _currency => _s(_home['currency']).isEmpty ? 'EUR' : _s(_home['currency']);
  bool get _partner => _home['partner'] == true;
  bool get _premium => _home['premium'] == true;

  bool _waits(String part, [String? room]) => _maps(_d?['waiting'])
      .any((w) => w['part'] == part && (room == null || _s(w['room']) == room));
  String? _back(String part, [String? room]) {
    for (final w in _maps(_d?['returned'])) {
      if (w['part'] == part && (room == null || _s(w['room']) == room)) {
        return _s(w['note']);
      }
    }
    return null;
  }

  // ------------------------------------------------------------ building

  @override
  Widget build(BuildContext context) {
    if (_d == null) {
      return _card(_error == null
          ? const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator(color: Brand.red)))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('This did not load. $_error', style: _words),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ]));
    }
    return widget.requests ? _requestsView() : _listingView();
  }

  Widget _card(Widget child, {EdgeInsets? pad, Color? edge}) => Container(
        width: double.infinity,
        padding: pad ?? EdgeInsets.all(widget.wide ? 24 : 16),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: edge ?? _line),
            borderRadius: BorderRadius.circular(8)),
        child: child,
      );

  Widget _title(String t, {double size = 20}) => Text(t,
      style: TextStyle(
          fontSize: size,
          height: 1.25,
          fontWeight: FontWeight.w700,
          color: Brand.ink));

  Widget _chip(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(t,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
      );

  Widget _editBtn(VoidCallback go, {String label = 'Edit', IconData? icon}) =>
      OutlinedButton.icon(
        onPressed: go,
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            foregroundColor: Brand.ink,
            backgroundColor: Colors.white,
            side: const BorderSide(color: _edge),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8))),
        icon: Icon(icon ?? Icons.edit_outlined, size: 16),
        label: Text(label, softWrap: false),
      );

  /// A part of the page: its heading, its Edit, what waits or came back.
  Widget _part(String title, String key, VoidCallback edit, Widget child,
      {double size = 20, String label = 'Edit', IconData? icon, String? room}) {
    final back = _back(key, room);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: _title(title, size: size)),
        const SizedBox(width: 10),
        _editBtn(edit, label: label, icon: icon),
      ]),
      if (_waits(key, room))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Align(
              alignment: Alignment.centerLeft,
              child: _chip('Your change is with us, we read it before it goes on',
                  Brand.goldTint, const Color(0xFF6E5212))),
        )
      else if (back != null && back.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _note('Could you look at this? $back')),
      const SizedBox(height: 12),
      child,
    ]);
  }

  Widget _note(String t) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
        child: Text(t,
            style: const TextStyle(
                fontSize: 14, height: 1.45, color: Color(0xFF6E5212))),
      );

  // ---- the way to an agreement ----

  Widget _talkCard() {
    final n = _requests.length;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('Your page is ready. Next, let us bring you guests.', size: 18),
      const SizedBox(height: 4),
      Text(
          n > 0
              ? 'We have sent you $n request${n == 1 ? '' : 's'} so far. '
                  'With Premium your home is shown first.'
              : 'Premium shows your home first in your city, with a button to '
                  'your website.',
          style: _muted),
    ]);
    final go = FilledButton(
        onPressed: widget.onPlan,
        style: FilledButton.styleFrom(backgroundColor: Brand.red),
        child: const Text('See Premium'));
    return _card(
        widget.wide
            ? Row(children: [Expanded(child: text), const SizedBox(width: 16), go])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                text,
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: go)
              ]),
        edge: Brand.red,
        pad: const EdgeInsets.all(18));
  }

  Widget _locked(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          button: true,
          label: '$t, part of Premium',
          child: InkWell(
            onTap: widget.onPlan,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F5),
                  border: Border.all(color: const Color(0xFFD5DAE0)),
                  borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                const Icon(Icons.lock_outline,
                    size: 17, color: Brand.inkSecondary),
                const SizedBox(width: 10),
                Expanded(child: Text(t, style: _muted)),
              ]),
            ),
          ),
        ),
      );

  Widget _steps(bool across) {
    const steps = [
      (
        'We bring you guests',
        'Remote workers find your home on Nomadwise and ask about a room.'
      ),
      (
        'You deal with them directly',
        'You reply to the guest yourself, and they book with you.'
      ),
      (
        'You pay only if they book',
        '5% of the rent for the stay they book first. No booking, nothing to '
            'pay.'
      ),
    ];
    Widget one((String, String) s) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.$1,
              style: const TextStyle(
                  fontSize: 15.5, fontWeight: FontWeight.w700, color: Brand.ink)),
          const SizedBox(height: 3),
          Text(s.$2, style: _muted),
        ]);
    return across
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const SizedBox(width: 24),
              Expanded(child: one(steps[i])),
            ]
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              one(steps[i]),
            ]
          ]);
  }

  Widget _agreement() => _card(
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Our agreement', size: 18),
          const SizedBox(height: 6),
          Text(_s(_home['partner_words']), style: _words),
          if (DateTime.tryParse(_s(_home['partner_since'])) != null) ...[
            const SizedBox(height: 6),
            Text(
                'Since ${_day(DateTime.parse(_s(_home['partner_since'])))} '
                '${DateTime.parse(_s(_home['partner_since'])).year}',
                style: _muted),
          ],
        ]),
      );

  // ---- My listing ----

  Widget _listingView() {
    final h = _home;
    final place = [
      if (_s(h['area']).isNotEmpty && h['area'] != h['city']) _s(h['area']),
      _s(h['city'])
    ].where((x) => x.isNotEmpty).join(', ');
    final photos = _texts(h['photos']);
    const gap = SizedBox(height: 30);
    final main = _card(
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _title('${_s(h['name'])}${place.isEmpty ? '' : ' in $place'}',
            size: widget.wide ? 26 : 22),
        const SizedBox(height: 4),
        Text(
            [
              'Coliving',
              if (h['bedrooms'] != null) '${h['bedrooms']} bedrooms',
              if (h['min_stay'] != null) 'stays from ${h['min_stay']} nights',
            ].join(', '),
            style: _muted),
        gap,
        _roomsPart(),
        gap,
        _part('Photos', 'photos', _editPhotos, _photoRow(photos)),
        gap,
        _part(
            'About ${_s(h['name'])}',
            'about',
            () => _editText('About ${_s(h['name'])}', 'about', _s(h['about']),
                hint: 'Who lives there, the house, the neighbourhood.',
                lines: 7,
                max: 1200),
            Text(_s(h['about']).isEmpty ? 'Nothing here yet.' : _s(h['about']),
                style: _words)),
        gap,
        _part('Included in the price', 'included',
            () => _editList('Included in the price', 'included', h['included']),
            _tags(h['included'])),
        gap,
        _part('Shared spaces', 'shared',
            () => _editList('Shared spaces', 'shared', h['shared']),
            _tags(h['shared'])),
        if (_premium) ...[
          gap,
          _part(
              'Offer on your page',
              'offer',
              _editOffer,
              Text(
                  _s(_map(h['offer'])['title']).isEmpty
                      ? 'No offer right now.'
                      : '${_s(_map(h['offer'])['title'])}\n${_s(_map(h['offer'])['text'])}',
                  style: _words)),
        ],
      ]),
    );
    Widget side(String title, String key, VoidCallback edit, String text) =>
        _card(
            _part(title, key, edit,
                Text(text.isEmpty ? 'Nothing here yet.' : text, style: _words),
                size: 17),
            pad: const EdgeInsets.all(18));
    final sides = <Widget>[
      if (_partner) _agreement(),
      if (!_premium)
        _card(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _title('Part of Premium', size: 17),
              const SizedBox(height: 12),
              _locked('First in your city list'),
              _locked('Visit website button'),
              _locked('An offer on your page'),
              _locked('WhatsApp and Instagram links'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: widget.onPlan,
                    style: TextButton.styleFrom(
                        foregroundColor: _redDark, padding: EdgeInsets.zero),
                    child: const Text('Compare the plans')),
              ),
            ]),
            pad: const EdgeInsets.all(18)),
      side('Length of stay', 'stay', _editStay, [
        if (h['min_stay'] != null) 'At least ${h['min_stay']} nights.',
        _s(h['stay_note']),
      ].where((x) => x.isNotEmpty).join(' ')),
      side(
          'Extra costs for guests',
          'costs',
          () => _editText(
              'Extra costs for guests', 'costs', _s(h['price_note']),
              hint: 'For example: a deposit of one month, returned at the end.',
              intro: 'What a guest pays you on top of the rent, such as a '
                  'deposit, a move-in fee or electricity. It shows beside '
                  'your prices, so there are no surprises.',
              lines: 5,
              max: 500),
          _s(h['price_note'])),
      side('Requests go to', 'requests_to', _editRequestsTo,
          _s(h['requests_to'])),
      side(
          'Website',
          'website',
          () => _editText('Website', 'website', _s(h['website']), max: 200),
          _s(h['website']).replaceFirst(RegExp(r'^https?://(www\.)?'), '')),
      if (_premium) ...[
        side(
            'WhatsApp',
            'whatsapp',
            () => _editText('WhatsApp', 'whatsapp', _s(h['whatsapp']),
                hint: '+34 600 123 456',
                intro: 'The number guests can write to, with its country '
                    'code. Leave it empty to take the link off.',
                max: 30),
            _s(h['whatsapp'])),
        side(
            'Instagram',
            'instagram',
            () => _editText('Instagram', 'instagram', _s(h['instagram']),
                hint: '@yourhome',
                intro: 'Your Instagram name or link. Leave it empty to take '
                    'the link off.',
                max: 120),
            _s(h['instagram']).replaceFirst(
                RegExp(r'^https?://(www\.)?instagram\.com/'), '@')),
      ],
    ];
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < sides.length; i++) ...[
        if (i > 0) const SizedBox(height: 16),
        sides[i],
      ]
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!_premium) ...[_talkCard(), const SizedBox(height: 16)],
      LayoutBuilder(
          builder: (_, box) => box.maxWidth >= 860
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: main),
                  const SizedBox(width: 18),
                  SizedBox(width: 290, child: column),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [main, const SizedBox(height: 16), column])),
      const SizedBox(height: 14),
      const Text(
          'To change your name or address, go to Settings.',
          style: TextStyle(fontSize: 13, color: Brand.inkSecondary)),
    ]);
  }

  Widget _tags(Object? list) {
    final l = _texts(list);
    if (l.isEmpty) return const Text('Nothing here yet.', style: _words);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final t in l)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
              color: Brand.field, borderRadius: BorderRadius.circular(8)),
          child: Text(t, style: const TextStyle(fontSize: 14, color: Brand.ink)),
        )
    ]);
  }

  Widget _pic(String? url, double w, double h) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: w,
          height: h,
          color: const Color(0xFFE9EDF1),
          child: url == null
              ? const Icon(Icons.photo_outlined, color: Brand.inkMuted)
              : Image.network(url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.photo_outlined, color: Brand.inkMuted)),
        ),
      );

  Widget _photoRow(List<String> photos) => photos.isEmpty
      ? const Text('No photos yet.', style: _words)
      : Wrap(spacing: 10, runSpacing: 10, children: [
          for (final u in photos.take(10))
            _pic(u, widget.wide ? 124 : 100, widget.wide ? 93 : 75),
        ]);

  Widget _free(Map<String, dynamic> r) {
    if (r['full'] == true) {
      return _chip('Taken for now', const Color(0xFFEEF0F3), const Color(0xFF4A5561));
    }
    final d = DateTime.tryParse(_s(r['free_from']));
    if (d == null) {
      return _chip('No date yet', const Color(0xFFEEF0F3), const Color(0xFF4A5561));
    }
    if (!d.isAfter(DateTime.now())) {
      return _chip('Free now', Brand.successTint, const Color(0xFF1F6B37));
    }
    return _chip(
        'Free from ${_day(d)}', Brand.goldTint, const Color(0xFF6E5212));
  }

  Widget _roomsPart() {
    final news = _maps(_d?['waiting'])
        .where((w) => w['part'] == 'room' && w['room'] == null)
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: _title('Rooms and prices')),
        const SizedBox(width: 10),
        _editBtn(() => _editRoom(null),
            label: widget.wide ? 'Add a room' : 'Add', icon: Icons.add),
      ]),
      const SizedBox(height: 6),
      for (final r in _rooms) _roomRow(r),
      for (final w in news)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(
                child: Text(_s(_map(w['want'])['name']),
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w600))),
            const SizedBox(width: 10),
            _chip('New, with us to read', Brand.goldTint,
                const Color(0xFF6E5212)),
          ]),
        ),
    ]);
  }

  Widget _roomRow(Map<String, dynamic> r) {
    final id = _s(r['id']);
    final photos = _texts(r['photos']);
    final back = _back('room', id);
    final about = [
      if (r['size'] != null) '${_size(r['size'])} m²',
      if (_s(r['bathroom']).isNotEmpty)
        switch (_s(r['bathroom']).toLowerCase()) {
          'shared' => 'shared bathroom',
          'private' => 'private bathroom',
          _ => _s(r['bathroom']),
        },
    ].join(', ');
    final name = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_s(r['name']),
          style: const TextStyle(
              fontSize: 15.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: Brand.ink)),
      if (about.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(about, style: _muted)),
    ]);
    final price = Text.rich(TextSpan(children: [
      TextSpan(
          text: _money(r['price'], _s(r['currency'])),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      if (r['price'] != null)
        TextSpan(
            text: ' ${_per(r['per'])}',
            style: const TextStyle(fontSize: 13.5, color: Brand.inkSecondary)),
    ]));
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration:
          const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (_, box) {
          if (box.maxWidth >= 560) {
            return Row(children: [
              _pic(photos.isEmpty ? null : photos.first, 72, 54),
              const SizedBox(width: 14),
              Expanded(flex: 5, child: name),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: price),
              Expanded(
                  flex: 3,
                  child:
                      Align(alignment: Alignment.centerLeft, child: _free(r))),
              _editBtn(() => _editRoom(r)),
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _pic(photos.isEmpty ? null : photos.first, 84, 72),
              const SizedBox(width: 12),
              Expanded(child: name),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: price),
              const SizedBox(width: 8),
              _free(r)
            ]),
            const SizedBox(height: 10),
            _editBtn(() => _editRoom(r), label: 'Edit room'),
          ]);
        }),
        if (_waits('room', id))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: _chip('The new name or photos are with us to read',
                    Brand.goldTint, const Color(0xFF6E5212))),
          )
        else if (back != null && back.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _note('Could you look at this? $back')),
      ]),
    );
  }

  // ---- Requests ----

  Widget _requestsView() {
    final list = _requests;
    final booked = list.where((r) => r['answer'] == 'booked').length;
    final dated = list.where((r) => _s(r['start']).isNotEmpty).length;
    Widget stat(String l, int n) => _card(
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: _muted),
          const SizedBox(height: 2),
          Text('$n',
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w700, color: Brand.ink)),
        ]),
        pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 14));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(
          list.isEmpty
              ? 'No requests yet'
              : 'We have sent you ${list.length} request'
                  '${list.length == 1 ? '' : 's'}',
          size: widget.wide ? 26 : 22),
      const SizedBox(height: 4),
      Text(
          list.isEmpty
              ? 'When someone asks about a room, you get an email straight '
                  'away and see it here, with their dates and how long they '
                  'would like to stay.'
              : 'Each one also came to ${_s(_home['requests_to'])}. Reply to '
                  'the guest by email, and tell us here if they book.',
          style: _muted),
      const SizedBox(height: 16),
      if (list.isNotEmpty) ...[
        Row(children: [
          Expanded(child: stat('Requests', list.length)),
          const SizedBox(width: 12),
          Expanded(child: stat(widget.wide ? 'With dates in mind' : 'With dates', dated)),
          const SizedBox(width: 12),
          Expanded(child: stat('Booked', booked)),
        ]),
        const SizedBox(height: 16),
        for (final r in list) ...[_request(r), const SizedBox(height: 12)],
        const SizedBox(height: 4),
      ],
      if (_partner)
        _agreement()
      else
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title(list.isEmpty
              ? 'How we work with coliving homes'
              : 'Would you like more guests like these?'),
          const SizedBox(height: 14),
          _steps(widget.wide),
          const SizedBox(height: 18),
          Wrap(
              spacing: 16,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                    onPressed: _talk,
                    style: FilledButton.styleFrom(backgroundColor: Brand.red),
                    child: const Text('Talk to us')),
                const Text('Your page stays on Nomadwise for free either way.',
                    style: _muted),
              ]),
        ])),
    ]);
  }

  Widget _request(Map<String, dynamic> r) {
    final sent = DateTime.tryParse(_s(r['sent']))?.toLocal();
    Widget fact(String l, String t) => t.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(right: 28, bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l,
                  style: const TextStyle(
                      fontSize: 13, color: Brand.inkSecondary)),
              Text(t, style: _words),
            ]),
          );
    return _card(
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: _title(_s(r['name']), size: 18)),
            if (sent != null) Text('Sent ${_day(sent)}', style: _muted),
          ]),
          const SizedBox(height: 10),
          Wrap(children: [
            fact('Room', _s(r['room'])),
            fact('Move in', _s(r['start'])),
            fact('Length of stay', _s(r['stay'])),
          ]),
          if (_s(r['words']).isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('“${_s(r['words'])}”', style: _words),
            const SizedBox(height: 10),
          ],
          SelectableText(
              [_s(r['email']), _s(r['phone'])]
                  .where((x) => x.isNotEmpty)
                  .join('   '),
              style: _words),
          const SizedBox(height: 14),
          Wrap(
              spacing: 18,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                FilledButton.icon(
                    onPressed: () => launchUrl(Uri(
                        scheme: 'mailto',
                        path: _s(r['email']),
                        query: 'subject=${Uri.encodeComponent('Your request for ${_s(_home['name'])}')}')),
                    style: FilledButton.styleFrom(backgroundColor: Brand.red),
                    icon: const Icon(Icons.mail_outline, size: 17),
                    label: const Text('Reply by email')),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Did they book?',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final (k, t) in const [
                      ('booked', 'Yes'),
                      ('no', 'No'),
                      ('not_yet', 'Not yet')
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _seg(t, r['answer'] == k, () => _answer(r, k)),
                      ),
                  ]),
                ]),
              ]),
        ]),
        pad: EdgeInsets.all(widget.wide ? 20 : 16));
  }

  Widget _seg(String t, bool on, VoidCallback? go) => Semantics(
        selected: on,
        child: OutlinedButton(
          onPressed: go,
          style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              foregroundColor: Brand.ink,
              backgroundColor: on ? Brand.accentTint : Colors.white,
              side: BorderSide(color: on ? Brand.red : _edge, width: on ? 2 : 1),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8))),
          child: Text(t, softWrap: false),
        ),
      );

  Future<void> _answer(Map<String, dynamic> r, String a) async {
    try {
      final d = await _rpc(
          'owner_home_answer', {'p_enquiry': _s(r['id']), 'p_answer': a});
      if (!mounted) return;
      setState(() => _d = d);
      _say(a == 'booked'
          ? 'Wonderful. Thank you for telling us.'
          : 'Thank you, noted.');
    } catch (e) {
      _say(_plain(e), bad: true);
    }
  }

  void _say(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t),
        duration: Duration(seconds: bad ? 7 : 4),
        backgroundColor: bad ? _redDark : null));
  }

  // ------------------------------------------------------------- windows

  /// One window for every change: the boxes, what saving does, and the
  /// answer from the database in plain words when something is not right.
  Future<void> _window(
      {required String title,
      String? intro,
      required List<Widget> Function(StateSetter upd, bool busy) boxes,
      required Future<void> Function() save,
      String button = 'Save change',
      String? foot,
      Widget Function(BuildContext ctx)? more}) async {
    String? wrong;
    var busy = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Theme(
        data: siteButtons(Theme.of(ctx), radius: 8),
        child: StatefulBuilder(builder: (ctx, upd) {
          return Dialog(
            backgroundColor: Colors.white,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(widget.wide ? 24 : 18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Expanded(child: _title(title)),
                        IconButton(
                            tooltip: 'Close',
                            onPressed: busy ? null : () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close)),
                      ]),
                      if (intro != null) ...[
                        const SizedBox(height: 4),
                        Text(intro, style: _muted),
                      ],
                      const SizedBox(height: 16),
                      ...boxes(upd, busy),
                      if (wrong != null) ...[
                        const SizedBox(height: 14),
                        Text(wrong!,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _redDark)),
                      ],
                      const SizedBox(height: 18),
                      if (foot != null) ...[
                        Text(foot, style: _muted),
                        const SizedBox(height: 14),
                      ],
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: Brand.red),
                          onPressed: busy
                              ? null
                              : () async {
                                  upd(() {
                                    busy = true;
                                    wrong = null;
                                  });
                                  try {
                                    await save();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      upd(() {
                                        busy = false;
                                        wrong = _plain(e);
                                      });
                                    }
                                  }
                                },
                          child: Text(busy ? 'One moment' : button),
                        ),
                        OutlinedButton(
                            onPressed: busy ? null : () => Navigator.pop(ctx),
                            child: const Text('Cancel')),
                        if (more != null && !busy) more(ctx),
                      ]),
                    ]),
              ),
            ),
          );
        }),
      ),
    );
  }

  static const _readFirst =
      'We read this first, and email you when it is on your page.';

  Future<void> _save(String part, Map<String, dynamic> body, String done) async {
    final d = await _rpc('owner_home_save',
        {'p_venue': widget.venueId, 'p_part': part, 'p': body});
    if (!mounted) return;
    setState(() => _d = d);
    _say(done);
  }

  Widget _label(String t, Widget box) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          box,
        ]),
      );

  InputDecoration _box([String? hint]) => InputDecoration(
      hintText: hint,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _edge)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _edge)));

  Future<void> _editText(String title, String part, String now,
      {String? hint, String? intro, int lines = 1, required int max}) {
    final c = TextEditingController(text: now);
    return _window(
      title: title,
      intro: intro,
      boxes: (_, busy) => [
        TextField(
            controller: c,
            enabled: !busy,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 6,
            maxLength: max,
            decoration: _box(hint)),
      ],
      foot: _readFirst,
      save: () => _save(part, {'text': c.text},
          'Thank you. We read it and put it on your page.'),
    );
  }

  Future<void> _editRequestsTo() {
    final c = TextEditingController(text: _s(_home['requests_to']));
    return _window(
      title: 'Requests go to',
      intro: 'New requests are sent to this address the moment they come in. '
          'Use the one you look at every day.',
      boxes: (_, busy) => [
        TextField(
            controller: c,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            decoration: _box('you@yourhome.com')),
      ],
      save: () => _save('requests_to', {'text': c.text},
          'Saved. New requests go to ${c.text.trim()}.'),
    );
  }

  Future<void> _editList(String title, String part, Object? now) {
    final c = TextEditingController(text: _texts(now).join('\n'));
    return _window(
      title: title,
      intro: 'One on each line, in a few words.',
      boxes: (_, busy) => [
        TextField(
            controller: c,
            enabled: !busy,
            minLines: 6,
            maxLines: 14,
            decoration: _box(part == 'shared'
                ? 'Kitchen\nWorkspace\nGarden'
                : 'Wi-Fi\nWater and electricity\nCleaning')),
      ],
      foot: _readFirst,
      save: () => _save(
          part,
          {
            'list': [
              for (final l in c.text.split('\n'))
                if (l.trim().isNotEmpty) l.trim()
            ]
          },
          'Thank you. We read it and put it on your page.'),
    );
  }

  Future<void> _editOffer() {
    final o = _map(_home['offer']);
    final t = TextEditingController(text: _s(o['title']));
    final w = TextEditingController(text: _s(o['text']));
    return _window(
      title: 'Offer on your page',
      intro: 'An offer, an event or news for guests. Empty both boxes to take '
          'it off.',
      boxes: (_, busy) => [
        _label(
            'Heading',
            TextField(
                controller: t,
                enabled: !busy,
                maxLength: 60,
                decoration: _box('For example: 10% off stays from three months'))),
        _label(
            'A sentence or two',
            TextField(
                controller: w,
                enabled: !busy,
                minLines: 3,
                maxLines: 6,
                maxLength: 240,
                decoration: _box())),
      ],
      foot: _readFirst,
      save: () => _save('offer', {'title': t.text, 'text': w.text},
          'Thank you. We read it and put it on your page.'),
    );
  }

  Future<void> _editStay() {
    final n = TextEditingController(text: _s(_home['min_stay']));
    final w = TextEditingController(text: _s(_home['stay_note']));
    return _window(
      title: 'Length of stay',
      boxes: (_, busy) => [
        _label(
            'Shortest stay, in nights',
            TextField(
                controller: n,
                enabled: !busy,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _box('30'))),
        _label(
            'Anything a guest should know about stays (optional)',
            TextField(
                controller: w,
                enabled: !busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 300,
                decoration: _box('For example: the house is closed in December.'))),
      ],
      foot: 'The number goes on your page straight away. We read the words '
          'first.',
      save: () => _save('stay', {'min_stay': n.text.trim(), 'note': w.text},
          'Saved. It is on your page.'),
    );
  }

  /// The photos in a window: add, put first, take off.
  Widget _photoEditor(List<String> list, StateSetter upd, bool busy, int max) {
    Future<void> add() async {
      try {
        final picked = await ImagePicker()
            .pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
        for (final x in picked.take(max - list.length)) {
          final bytes = await x.readAsBytes();
          final link = await SupabaseService().ownerUploadPhoto(
              bytes, x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg');
          upd(() => list.add(link));
        }
      } catch (e) {
        _say('The photo could not be added. ${_plain(e)}', bad: true);
      }
    }

    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (var i = 0; i < list.length; i++)
        SizedBox(
          width: 116,
          child: Column(children: [
            _pic(list[i], 116, 87),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              if (i == 0)
                const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Text('First',
                        style: TextStyle(
                            fontSize: 13, color: Brand.inkSecondary)))
              else
                TextButton(
                    onPressed: busy
                        ? null
                        : () => upd(() => list.insert(0, list.removeAt(i))),
                    style: TextButton.styleFrom(
                        foregroundColor: Brand.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 4)),
                    child:
                        const Text('Put first', style: TextStyle(fontSize: 13))),
              IconButton(
                  tooltip: 'Take this photo off',
                  onPressed: busy ? null : () => upd(() => list.removeAt(i)),
                  icon: const Icon(Icons.delete_outline, size: 19)),
            ]),
          ]),
        ),
      if (list.length < max)
        OutlinedButton(
            onPressed: busy ? null : add,
            style: OutlinedButton.styleFrom(
                fixedSize: const Size(116, 87),
                padding: const EdgeInsets.all(6),
                foregroundColor: Brand.ink,
                side: const BorderSide(color: _edge),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: const Text('Add photos', textAlign: TextAlign.center)),
    ]);
  }

  Future<void> _editPhotos() {
    final list = _texts(_home['photos']).toList();
    return _window(
      title: 'Photos',
      intro: 'Your page opens with the first five, so put your best ones '
          'first. Wide photos look best. Ten at most.',
      boxes: (upd, busy) => [_photoEditor(list, upd, busy, 10)],
      foot: _readFirst,
      save: () => _save('photos', {'photos': list},
          'Thank you. We look at them and put them on your page.'),
    );
  }

  Future<void> _editRoom(Map<String, dynamic>? r) {
    final fresh = r == null;
    final room = r ?? const <String, dynamic>{};
    final name = TextEditingController(text: _s(room['name']));
    final price = TextEditingController(
        text: room['price'] == null ? '' : _amount(room['price']).replaceAll(',', ''));
    final size = TextEditingController(
        text: room['size'] == null ? '' : _size(room['size']));
    var per = fresh ? 'month' : _s(room['per']);
    final bathNow = _s(room['bathroom']);
    final sh = RegExp('shared', caseSensitive: false).hasMatch(bathNow);
    final pr = RegExp('private', caseSensitive: false).hasMatch(bathNow);
    var bath = fresh
        ? 'private'
        : sh && !pr
            ? 'shared'
            : pr && !sh
                ? 'private'
                : 'keep';
    final was = DateTime.tryParse(_s(room['free_from']));
    var free = room['full'] == true
        ? 'full'
        : was == null
            ? (fresh ? 'now' : '')
            : was.isAfter(DateTime.now())
                ? 'date'
                : 'now';
    DateTime? from = was != null && was.isAfter(DateTime.now()) ? was : null;
    final photos = _texts(room['photos']).toList();
    final symbol = _money(0, fresh ? _currency : _s(room['currency']))
        .replaceAll('0', '')
        .trim();

    return _window(
      title: fresh ? 'Add a room' : 'Edit this room',
      boxes: (upd, busy) => [
        _label(
            'Room name',
            TextField(
                controller: name,
                enabled: !busy,
                maxLength: 80,
                decoration: _box('For example: Garden room with a desk'))),
        _label(
            'Price',
            Row(children: [
              Expanded(
                child: TextField(
                    controller: price,
                    enabled: !busy,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                    ],
                    decoration: _box().copyWith(prefixText: '$symbol ')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                    value: per,
                    isExpanded: true,
                    decoration: _box(),
                    items: const [
                      DropdownMenuItem(value: 'month', child: Text('a month')),
                      DropdownMenuItem(
                          value: '4 weeks', child: Text('for 4 weeks')),
                      DropdownMenuItem(value: 'week', child: Text('a week')),
                      DropdownMenuItem(value: 'night', child: Text('a night')),
                    ],
                    onChanged: busy ? null : (v) => upd(() => per = v ?? per)),
              ),
            ])),
        _label(
            'Is it free?',
            Wrap(spacing: 8, runSpacing: 8, children: [
              _seg('Free now', free == 'now',
                  busy ? null : () => upd(() => free = 'now')),
              _seg(
                  from == null ? 'From a date' : 'From ${_day(from!)}',
                  free == 'date',
                  busy
                      ? null
                      : () async {
                          final now = DateTime.now();
                          final d = await showDatePicker(
                              context: context,
                              initialDate: from ?? now.add(const Duration(days: 14)),
                              firstDate: now,
                              lastDate: now.add(const Duration(days: 720)));
                          if (d != null) {
                            upd(() {
                              from = d;
                              free = 'date';
                            });
                          }
                        }),
              _seg('Taken for now', free == 'full',
                  busy ? null : () => upd(() => free = 'full')),
            ])),
        _label(
            'Bathroom',
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                _seg('Private', bath == 'private',
                    busy ? null : () => upd(() => bath = 'private')),
                _seg('Shared', bath == 'shared',
                    busy ? null : () => upd(() => bath = 'shared')),
              ]),
              if (bath == 'keep' && bathNow.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Your page says: $bathNow', style: _muted)),
            ])),
        _label(
            'Size in m² (optional)',
            TextField(
                controller: size,
                enabled: !busy,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                ],
                decoration: _box())),
        _label('Photos of this room', _photoEditor(photos, upd, busy, 8)),
      ],
      foot: fresh
          ? 'We read a new room first, and email you when it is on your page.'
          : 'Prices and dates go on your page straight away. We read a new '
              'name and new photos first.',
      save: () => _save(
          'room',
          {
            if (!fresh) 'id': _s(room['id']),
            'name': name.text,
            'price': price.text.trim(),
            'per': per,
            'free': free.isEmpty ? 'keep' : free,
            if (free == 'date' && from != null) 'free_from': _iso(from!),
            'bathroom': bath,
            'size': size.text.trim(),
            'photos': photos,
          },
          fresh
              ? 'Thank you. We read it and put it on your page.'
              : 'Saved. The price and dates are on your page.'),
      more: fresh
          ? null
          : (ctx) => TextButton(
              style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: ctx,
                  builder: (c) => AlertDialog(
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    content: Text(
                        'Take ${_s(room['name'])} off your page? If it is only '
                        'taken for a while, choose "Taken for now" instead.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Keep it')),
                      TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Take it off')),
                    ],
                  ),
                );
                if (yes != true) return;
                if (ctx.mounted) Navigator.pop(ctx);
                try {
                  await _save('room_off', {'id': _s(room['id'])},
                      'The room is off your page.');
                } catch (e) {
                  _say(_plain(e), bad: true);
                }
              },
              child: const Text('Take this room off my page')),
    );
  }

  Future<void> _talk() {
    var how = 'Email';
    final name = TextEditingController();
    final contact = TextEditingController(text: _s(_home['requests_to']));
    final words = TextEditingController();
    return _window(
      title: 'Let us talk about working together',
      intro: 'Send this and Jonathan will get back to you. You are not agreeing '
          'to anything yet.',
      button: 'Send to Jonathan',
      boxes: (upd, busy) => [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Brand.field, borderRadius: BorderRadius.circular(8)),
          child: _steps(false),
        ),
        const SizedBox(height: 18),
        _label(
            'How should we get in touch?',
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final h in const ['Email', 'WhatsApp', 'A call'])
                _seg(
                    h,
                    how == h,
                    busy
                        ? null
                        : () => upd(() {
                              final wasMail = how == 'Email';
                              how = h;
                              if (wasMail && h != 'Email') contact.clear();
                              if (!wasMail && h == 'Email') {
                                contact.text = _s(_home['requests_to']);
                              }
                            })),
            ])),
        _label(
            how == 'Email' ? 'Your email' : 'Your phone number, with country code',
            TextField(
                controller: contact,
                enabled: !busy,
                decoration: _box(how == 'Email' ? null : '+81 90 1234 5678'))),
        _label('Your name',
            TextField(controller: name, enabled: !busy, decoration: _box())),
        _label(
            'Anything you would like to ask? (optional)',
            TextField(
                controller: words,
                enabled: !busy,
                minLines: 3,
                maxLines: 8,
                decoration: _box())),
      ],
      save: () async {
        await Supabase.instance.client.rpc('owner_home_talk', params: {
          'p_venue': widget.venueId,
          'p_how': how,
          'p_name': name.text,
          'p_contact': contact.text,
          'p_message': words.text,
        });
        _say('Thank you. Jonathan will get back to you. You can also follow it '
            'in Inbox & support.');
      },
    );
  }
}
