import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../services/site_pages.dart';

/// Founders only: how many listing page views land on a page with 5 or
/// more photos (Jonathan, 7 Dec 2026: "I want to work through increasing
/// the number of pages that have fewer than 5 photos ... see what % of
/// page views see listings that have less than 5 photos compared with
/// those that have 5 photos", like Prices overview). One read:
/// admin_photos_dashboard (migration 393). Opened from Pages short of
/// photos.
class PhotosOverviewScreen extends StatefulWidget {
  const PhotosOverviewScreen({super.key});
  @override
  State<PhotosOverviewScreen> createState() => _PhotosOverviewScreenState();
}

int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

Map<String, dynamic> _m(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _l(dynamic v) => [
      for (final x in (v is List ? v : const []))
        if (x is Map) Map<String, dynamic>.from(x)
    ];

String _pct(int part, int whole) =>
    whole <= 0 ? '0%' : '${(part * 100 / whole).round()}%';

final _num = NumberFormat.decimalPattern();

class _PhotosOverviewScreenState extends State<PhotosOverviewScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  String _chart = 'views';
  int? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Supabase.instance.client.rpc('admin_photos_dashboard');
      if (!mounted) return;
      setState(() {
        _data = _m(r);
        _error = null;
        _picked = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() =>
          _error = e is PostgrestException ? e.message : 'Could not load: $e');
    }
  }

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Brand.border)),
        child: child,
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      );

  Widget _small(String t) => Text(t,
      style: const TextStyle(
          fontSize: 12.5, height: 1.4, color: Brand.inkSecondary));

  Widget _tile(String big, String label, String under) => _card(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Brand.inkSecondary)),
            const SizedBox(height: 4),
            Text(big,
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            _small(under),
          ]));

  Widget _choice(String value, String label) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
            label: Text(label),
            selected: _chart == value,
            onSelected: (_) => setState(() {
                  _chart = value;
                  _picked = null;
                })),
      );

  Widget _top(Map<String, dynamic> d) {
    final now = _m(d['now']);
    final m = _m(d['last30']);
    final pages = _n(now['pages']);
    final good = _n(now['good']);
    final under = _n(now['under']);
    final vAll = _n(m['views_all']);
    final vGood = _n(m['views_good']);
    final vUnder = _n(m['views_under']);
    final tiles = [
      _tile(_pct(vGood, vAll), 'Views that saw 5+ photos, last 30 days',
          '${_num.format(vGood)} of ${_num.format(vAll)} views. '
              '${_num.format(vUnder)} (${_pct(vUnder, vAll)}) saw a page '
              'with fewer than 5.'),
      _tile('${_num.format(good)} of ${_num.format(pages)}',
          'Live pages with 5+ photos',
          '${_pct(good, pages)} of live listing pages. '
              '${_num.format(under)} have fewer than 5: '
              '${_n(now['b1'])} with 1, ${_n(now['b2'])} with 2, '
              '${_n(now['b3'])} with 3, ${_n(now['b4'])} with 4.'),
    ];
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 640) {
        return Column(children: [
          tiles[0],
          const SizedBox(height: 10),
          tiles[1],
        ]);
      }
      return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: tiles[0]),
          const SizedBox(width: 10),
          Expanded(child: tiles[1]),
        ]),
      );
    });
  }

  Widget _overTime(Map<String, dynamic> d) {
    final all = _l(d['days']);
    final views = _chart == 'views';
    // "Pages with 5+" only exists from the first daily snapshot on.
    final days = views ? all : all.where((x) => _n(x['pages_all']) > 0).toList();
    var max = 1;
    for (final x in days) {
      final v = _n(x[views ? 'views_all' : 'pages_all']);
      if (v > max) max = v;
    }
    String dayLabel(Map<String, dynamic> x) {
      final t = DateTime.tryParse('${x['d'] ?? ''}');
      return t == null ? '' : DateFormat('d MMM').format(t);
    }

    final from = DateTime.tryParse('${d['history_from'] ?? ''}');
    final at = days.isEmpty
        ? null
        : days[(_picked ?? days.length - 1).clamp(0, days.length - 1).toInt()];
    final allKey = views ? 'views_all' : 'pages_all';
    final goodKey = views ? 'views_good' : 'pages_good';
    const h = 170.0;
    return _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('Over time'),
          _small(views
              ? 'Each day on its own. Grey is every view of a listing page; '
                  'red is the part that saw a page with 5 or more photos. '
                  'Tap a bar for that day.'
              : 'Live listing pages each day. Grey is all of them; red is '
                  'those with 5 or more photos. Tap a bar for that day.'),
          if (views && from != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _small('Before ${DateFormat('d MMM').format(from)}, '
                  "each page's photo count today is used for every day."),
            ),
          const SizedBox(height: 8),
          Wrap(runSpacing: 6, children: [
            _choice('views', 'Views'),
            _choice('pages', 'Pages with 5+'),
          ]),
          const SizedBox(height: 10),
          if (at != null)
            Text(
                views
                    ? '${dayLabel(at)}: ${_num.format(_n(at['views_good']))} '
                        'of ${_num.format(_n(at['views_all']))} views saw '
                        '5+ photos'
                        '${_n(at['views_all']) > 0 ? ' (${_pct(_n(at['views_good']), _n(at['views_all']))})' : ''}'
                    : '${dayLabel(at)}: ${_num.format(_n(at['pages_good']))} '
                        'of ${_num.format(_n(at['pages_all']))} pages had 5+ '
                        'photos (${_pct(_n(at['pages_good']), _n(at['pages_all']))})',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (days.isEmpty)
            _small('Nothing to show yet. The first daily count is taken today.')
          else ...[
            SizedBox(
              height: h,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < days.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _picked = i),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 0.75),
                              height: (h * _n(days[i][allKey]) / max)
                                  .clamp(1.0, h)
                                  .toDouble(),
                              alignment: Alignment.bottomCenter,
                              decoration: BoxDecoration(
                                  color: (_picked ?? days.length - 1) == i
                                      ? Brand.inkMuted
                                      : Brand.inkFaint,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(2))),
                              child: Container(
                                height: _n(days[i][goodKey]) <= 0
                                    ? 0.0
                                    : (h * _n(days[i][goodKey]) / max)
                                        .clamp(3.0, h)
                                        .toDouble(),
                                color: Brand.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: _small(dayLabel(days.first))),
              _small(dayLabel(days.last)),
            ]),
          ],
        ]));
  }

  Widget _pageLink(String slug) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => launchUrl(
            Uri.parse('https://www.nomadwise.io${sitePath(slug)}'),
            webOnlyWindowName: '_blank'),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Open page',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE8464E))),
            SizedBox(width: 3),
            Icon(Icons.open_in_new, size: 13, color: Color(0xFFE8464E)),
          ]),
        ),
      );

  Widget _fixFirst(Map<String, dynamic> d) {
    final rows = _l(d['fix_first']);
    return _card(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('Fix these first'),
          _small('Pages with fewer than 5 photos, most viewed in the last 30 '
              'days first. Adding photos here moves the red share most.'),
          const SizedBox(height: 8),
          if (rows.isEmpty) _small('None. Every live page has 5 or more.'),
          for (final r in rows)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Brand.hairline))),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r['name'] ?? ''}',
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600)),
                        _small([
                          if ('${r['city'] ?? ''}'.isNotEmpty) '${r['city']}',
                          if ('${r['type'] ?? ''}'.isNotEmpty) '${r['type']}',
                          '${_n(r['photos'])} photo${_n(r['photos']) == 1 ? '' : 's'}',
                          '${_num.format(_n(r['views']))} views',
                        ].join(' · ')),
                      ]),
                ),
                if ('${r['slug'] ?? ''}'.isNotEmpty) _pageLink('${r['slug']}'),
              ]),
            ),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final Widget body;
    if (_error != null) {
      body = Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, style: const TextStyle(color: Brand.accent)),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _load, child: const Text('Try again')),
              ])));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(14),
          child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(children: [
                  _top(d),
                  const SizedBox(height: 10),
                  _overTime(d),
                  const SizedBox(height: 10),
                  _fixFirst(d),
                  const SizedBox(height: 10),
                  _small('A view is one visitor opening one listing page, '
                      'counted once per visit, people only. Photos are '
                      "counted from the page (or the owner's photos when they "
                      'have set their own).'),
                ])),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(title: const Text('Photos overview')),
      body: body,
    );
  }
}
