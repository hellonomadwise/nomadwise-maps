import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import '../theme.dart';

/// Control centre > Pages > Coliving > Market (migration 447): every
/// coliving directory beside Nomadwise, one chart to a question, and the
/// decisions waiting for a founder as numbered options. Jonathan, 24 Dec
/// 2026: "I can see the whole of market competition, within different
/// metrics".
class MarketView extends StatefulWidget {
  final SupabaseService supabase;
  final void Function(int open)? onCount;
  const MarketView({super.key, required this.supabase, this.onCount});

  @override
  State<MarketView> createState() => _MarketViewState();
}

class _MarketViewState extends State<MarketView> {
  Map<String, dynamic>? _d;
  String? _error;
  // The whole market first, Coliving.com included (Jonathan, 24 Dec 2026).
  bool _all = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static Map<String, dynamic> _map(Object? x) =>
      x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
  static List<Map<String, dynamic>> _maps(Object? x) => [
        for (final e in (x is List ? x : const []))
          if (e is Map) Map<String, dynamic>.from(e),
      ];

  Future<void> _load() async {
    try {
      final r = await widget.supabase.market();
      if (!mounted) return;
      setState(() {
        _d = r;
        _error = null;
      });
      widget.onCount
          ?.call(_maps(r['asks']).where((a) => a['chosen'] == null).length);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _choose(Map<String, dynamic> a, int? n) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.supabase.directionChoose((a['id'] as num).toInt(), n);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That was not saved. $e'),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _num(num n) {
    if (n is double && n != n.roundToDouble()) return n.toStringAsFixed(1);
    final s = n.round().toString();
    return s.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  }

  static const _h =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Brand.ink);
  static const _small =
      TextStyle(fontSize: 12.5, height: 1.45, color: Brand.inkSecondary);

  Widget _box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Brand.border)),
        child: child,
      );

  Widget _ask(Map<String, dynamic> a) {
    final chosen = (a['chosen'] as num?)?.toInt();
    final pick = (a['pick'] as num?)?.toInt();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(chosen == null ? 'YOUR DECISION' : 'YOU CHOSE $chosen',
            style: TextStyle(
                fontSize: 11,
                letterSpacing: .8,
                fontWeight: FontWeight.w800,
                color: chosen == null ? Brand.accent : Brand.success)),
        const SizedBox(height: 6),
        Text('${a['question'] ?? ''}', style: _h),
        if ('${a['why'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${a['why']}', style: _small),
        ],
        const SizedBox(height: 12),
        for (final o in _maps(a['options']))
          () {
            final n = (o['n'] as num?)?.toInt() ?? 0;
            final on = chosen == n;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: _busy || a['acted_at'] != null
                    ? null
                    : () => _choose(a, on ? null : n),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: on ? Brand.successTint : Brand.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: on ? Brand.success : Brand.border)),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                            width: 24,
                            child: Text('$n.',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: Brand.ink))),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  '${o['label'] ?? ''}'
                                  '${pick == n ? '  (recommended)' : ''}',
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Brand.ink)),
                              const SizedBox(height: 2),
                              Text('${o['what'] ?? ''}', style: _small),
                            ])),
                        if (on)
                          const Icon(Icons.check_circle,
                              size: 18, color: Brand.success),
                      ]),
                ),
              ),
            );
          }(),
      ])),
    );
  }

  /// One question, one bar for each site, the largest first. Nomadwise is
  /// red wherever it stands.
  Widget _bars(String title, String note, List<Map<String, dynamic>> sites,
      num? Function(Map<String, dynamic>) value) {
    final rows = [
      for (final s in sites)
        if (value(s) != null) (s, value(s)!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final top = rows.isEmpty
        ? 1.0
        : rows.map((r) => r.$2.toDouble()).reduce((a, b) => a > b ? a : b);
    return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: _h),
      const SizedBox(height: 3),
      Text(note, style: _small),
      const SizedBox(height: 14),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Tooltip(
            message: '${r.$1['note'] ?? r.$1['url'] ?? ''}',
            child: Row(children: [
              SizedBox(
                  width: 132,
                  child: Text('${r.$1['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: r.$1['ours'] == true
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: Brand.ink))),
              Expanded(
                child: LayoutBuilder(
                    builder: (_, c) => Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                              height: 16,
                              width: (c.maxWidth * (top <= 0 ? 0 : r.$2 / top))
                                  .clamp(2.0, c.maxWidth),
                              decoration: BoxDecoration(
                                  color: r.$1['ours'] == true
                                      ? Brand.accent
                                      : Brand.inkFaint,
                                  borderRadius: BorderRadius.circular(4))),
                        )),
              ),
              SizedBox(
                  width: 62,
                  child: Text(_num(r.$2),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: r.$1['ours'] == true
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: Brand.ink))),
            ]),
          ),
        ),
    ]));
  }

  Widget _trend(List<Map<String, dynamic>> sites) {
    final rows = [
      for (final s in sites)
        if ((s['history'] as List? ?? const []).length > 1) s,
    ]..sort((a, b) => ((b['history'] as List).last as num)
        .compareTo((a['history'] as List).last as num));
    return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Visits over the last year', style: _h),
      const SizedBox(height: 3),
      const Text(
          'Estimated visits from Google, month by month. Each line has its '
          'own scale, so compare the shapes, not the heights.',
          style: _small),
      const SizedBox(height: 14),
      for (final s in rows)
        () {
          final h = [for (final x in s['history'] as List) (x as num).toDouble()];
          final change = h.last - h.first;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              SizedBox(
                  width: 132,
                  child: Text('${s['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Brand.ink))),
              Expanded(
                  child: SizedBox(
                      height: 26,
                      child: CustomPaint(
                          painter: _Line(
                              h,
                              s['ours'] == true
                                  ? Brand.accent
                                  : Brand.inkSecondary),
                          child: const SizedBox.expand()))),
              SizedBox(
                  width: 104,
                  child: Text(
                      '${_num(h.first)} to ${_num(h.last)}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: change < 0
                              ? Brand.inkSecondary
                              : Brand.success))),
            ]),
          );
        }(),
      const Text(
          'Nomadwise joins this chart after its second monthly reading.',
          style: _small),
    ]));
  }

  Widget _tile(String big, String label, String sub) => _box(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(big,
            style: const TextStyle(
                fontSize: 26, fontWeight: FontWeight.w800, color: Brand.ink)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: Brand.ink)),
        const SizedBox(height: 4),
        Text(sub, style: _small),
      ]));

  Widget _quality(Map<String, dynamic> ours) {
    final q = _map(ours['quality']);
    final homes = (ours['homes'] as num?)?.toInt() ?? 0;
    Widget row(String label, String key) {
      final n = (q[key] as num?)?.toInt() ?? 0;
      final share = homes == 0 ? 0.0 : (n / homes).clamp(0.0, 1.0);
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(fontSize: 12.5, color: Brand.ink))),
            Text('$n of $homes',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Brand.ink)),
          ]),
          const SizedBox(height: 5),
          ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: share,
                  minHeight: 7,
                  color: Brand.accent,
                  backgroundColor: Brand.field)),
        ]),
      );
    }

    return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('How complete our pages are', style: _h),
      const SizedBox(height: 3),
      const Text('Counted from our own live pages, right now.', style: _small),
      const SizedBox(height: 14),
      row('A price for a room', 'price'),
      row('Photos of the rooms themselves', 'room_photos'),
      row('Five photos or more of the house', 'five_photos'),
      row('Checked in the last 60 days', 'fresh'),
    ]));
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static String _day(Object? x) {
    final d = DateTime.tryParse('$x')?.toLocal();
    return d == null ? '' : '${d.day} ${_months[d.month - 1]}';
  }

  /// Chosen, and already carried out.
  static bool _done(Map<String, dynamic> a) =>
      a['chosen'] != null && a['acted_at'] != null;

  Widget _decided(List<Map<String, dynamic>> asks) =>
      _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('What you decided', style: _h),
        const SizedBox(height: 12),
        for (final a in asks)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check_circle, size: 17, color: Brand.success),
              const SizedBox(width: 9),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('${a['question'] ?? ''}', style: _small),
                    for (final o in _maps(a['options']))
                      if (o['n'] == a['chosen'])
                        Text('${o['label'] ?? ''}',
                            style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Brand.ink)),
                  ])),
            ]),
          ),
      ]));

  Widget _logBox(List<Map<String, dynamic>> log) =>
      _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('What has been done', style: _h),
        const SizedBox(height: 12),
        for (final l in log)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                  width: 58,
                  child: Text(_day(l['at']),
                      style: const TextStyle(
                          fontSize: 12.5, color: Brand.inkMuted))),
              Expanded(
                  child: Text('${l['did'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 12.5, height: 1.4, color: Brand.ink))),
            ]),
          ),
      ]));

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator(color: Brand.red))
          : Center(
              child: OutlinedButton(
                  onPressed: _load,
                  child: const Text('It did not load. Try again')));
    }
    final ours = _map(d['ours']);
    final every = _maps(d['sites']);
    final nomad =
        every.where((s) => s['kind'] == 'directory').toList();
    final sites = _all ? every : nomad;
    final asks = _maps(d['asks']);
    final ranks = _maps(d['ranks']);
    final rank = ranks.isEmpty ? <String, dynamic>{} : ranks.last;
    num of(Map<String, dynamic> s, String k) => (s[k] as num?) ?? 0;
    int place(String k) {
      final me = nomad.where((s) => s['ours'] == true).firstOrNull;
      if (me == null) return 0;
      return 1 + nomad.where((s) => of(s, k) > of(me, k)).length;
    }

    final others = nomad.where((s) => s['ours'] != true);
    final best = others.isEmpty
        ? null
        : others.reduce((a, b) => of(a, 'visits') >= of(b, 'visits') ? a : b);
    final me = nomad.where((s) => s['ours'] == true).firstOrNull ??
        <String, dynamic>{};
    final charts = <Widget>[
      _bars('Homes listed', 'Counted on each site\'s own public pages. Ours is live.',
          sites, (s) => s['listings'] as num?),
      _bars('Visits a month from Google', 'Estimated by Ahrefs, the same way for every site.',
          sites, (s) => s['visits'] as num?),
      _bars('Visits for each home listed', 'How hard each listing works: visits divided by homes.',
          sites, (s) {
        final n = of(s, 'listings');
        return s['visits'] == null || n == 0
            ? null
            : (of(s, 'visits') / n * 10).round() / 10;
      }),
      _bars('Searches on page one of Google', 'How many different searches show the site in the first ten results.',
          sites, (s) => s['page_one'] as num?),
      _bars('Strength of the whole website', 'Ahrefs domain rating, 0 to 100. It grows as other sites link to it.',
          sites, (s) => s['strength'] as num?),
      _trend(sites),
      _quality(ours),
      _logBox(_maps(d['log'])),
    ];
    final tiles = [
      _tile(_num(of(ours, 'homes')), 'homes live',
          'Number ${place('listings')} of ${nomad.length} nomad directories. ${_num(of(ours, 'rooms'))} rooms in ${_num(of(ours, 'countries'))} countries.'),
      _tile(_num(of(me, 'visits')), 'visits a month from Google',
          best == null
              ? ''
              : 'The busiest nomad directory, ${best['name']}, gets about ${_num(of(best, 'visits'))}.'),
      _tile('${rank['page_one'] ?? 0} of ${rank['tracked'] ?? 0}', 'tracked searches on page one',
          '${rank['top20'] ?? 0} in the first twenty results.'),
      _tile(_num(of(ours, 'views_60')), 'views of our homes in 60 days',
          'Counted by us, from everywhere, not only Google.'),
    ];

    Widget grid(List<Widget> items, double width, double min) {
      final cols = (width / min).floor().clamp(1, items.length);
      final w = (width - 14 * (cols - 1)) / cols;
      return Wrap(spacing: 14, runSpacing: 14, children: [
        for (final i in items) SizedBox(width: w, child: i),
      ]);
    }

    Widget pill(String label, bool all) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _all = all),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
                color: _all == all ? Brand.ink : Brand.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: _all == all ? Brand.ink : Brand.border)),
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _all == all ? Colors.white : Brand.inkSecondary)),
          ),
        );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
        children: [
          LayoutBuilder(builder: (_, c) {
            final width = c.maxWidth;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Done with ones go to the foot of the page, so the
                  // market itself is at the top.
                  for (final a in asks)
                    if (!_done(a)) _ask(a),
                  grid(tiles, width, width < 900 ? 290 : 220),
                  const SizedBox(height: 22),
                  Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        pill('Whole market', true),
                        pill('Nomad directories', false),
                      ]),
                  const SizedBox(height: 6),
                  Text(
                      _all
                          ? 'With Coliving.com, which serves local renters too, and Outsite, which runs its own houses.'
                          : 'The sites that do what we do: help nomads find a coliving.',
                      style: _small),
                  const SizedBox(height: 14),
                  grid(charts, width, 440),
                  if (asks.any(_done)) ...[
                    const SizedBox(height: 14),
                    _decided(asks.where(_done).toList()),
                  ],
                  const SizedBox(height: 14),
                  Text('Other sites last read ${_day(d['as_of'])}.',
                      style: _small),
                ]);
          }),
        ],
      ),
    );
  }
}

class _Line extends CustomPainter {
  final List<double> v;
  final Color color;
  const _Line(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final top = v.reduce((a, b) => a > b ? a : b);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = size.width * i / (v.length - 1);
      final y = size.height - 3 - (size.height - 6) * (top <= 0 ? 0 : v[i] / top);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Line old) => old.v != v || old.color != color;
}
