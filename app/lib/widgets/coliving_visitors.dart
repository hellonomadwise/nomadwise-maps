import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';

/// Control centre > Pages > Coliving > Visitors (migration 470): every
/// person who used the coliving pages in the last two weeks, without us
/// and without known bots. Tap one for what they did, step by step.
/// Jonathan, 29 Dec 2026: "I want to be able to easily see the actually
/// activity going on for each user", from the mock-up he approved.
class ColivingVisitors extends StatefulWidget {
  final SupabaseService supabase;

  /// How many came today.
  final void Function(int today)? onCount;
  const ColivingVisitors({super.key, required this.supabase, this.onCount});

  @override
  State<ColivingVisitors> createState() => _ColivingVisitorsState();
}

class _ColivingVisitorsState extends State<ColivingVisitors> {
  List<Map<String, dynamic>>? _all;
  String? _error;
  String _show = 'person';

  // Real visitors first; robots and our own browsers each under their own
  // heading (Jonathan, 29 Dec 2026: "distinguish between real visitors and
  // bots and me").
  static const _filters = [
    ('person', 'Real visitors'),
    ('closely', 'Looked closely'),
    ('asked', 'Asked'),
    ('robot', 'Robots or unsure'),
    ('us', 'Us'),
  ];

  static bool _in(Map<String, dynamic> v, String show) {
    final kind = '${v['kind'] ?? 'person'}';
    return switch (show) {
      'robot' => kind == 'robot' || kind == 'unsure',
      'us' => kind == 'us',
      'person' => kind == 'person',
      _ => kind == 'person' && v[show] == true,
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _day(DateTime d) => '${d.year}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    try {
      final r = await widget.supabase.colivingVisits();
      if (!mounted) return;
      setState(() {
        _all = r;
        _error = null;
      });
      final today = _day(DateTime.now());
      widget.onCount?.call(
          r.where((v) => v['day'] == today && _in(v, 'person')).length);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  static String _dayName(String day) {
    final now = DateTime.now();
    if (day == _day(now)) return 'Today';
    if (day == _day(DateTime(now.year, now.month, now.day - 1))) {
      return 'Yesterday';
    }
    final d = DateTime.tryParse(day);
    if (d == null) return day;
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December',
    ];
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
      'Sunday',
    ];
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  Future<void> _open(Map<String, dynamic> v) async {
    await launchUrl(Uri.parse('https://nomadmaps.io/visit/?v=${v['key']}'),
        mode: LaunchMode.externalApplication);
  }

  /// The first pages they looked at: "Co.Lisbon, then the home page".
  static String _pages(Map<String, dynamic> v) {
    final names = <String>[];
    for (final s in (v['steps'] is List ? v['steps'] as List : const [])) {
      if (s is! Map || (s['i'] != 'in' && s['i'] != 'page')) continue;
      final n = '${s['n'] ?? ''}';
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    if (names.isEmpty) return 'Just arrived';
    final first = names.take(3).join(', then ');
    return names.length > 3 ? '$first and ${names.length - 3} more' : first;
  }

  Widget _row(Map<String, dynamic> v, bool last) {
    final where = [v['city'], v['country'] ?? 'Country unknown']
        .where((x) => x != null && '$x'.isNotEmpty)
        .join(', ');
    final source = '${v['source'] ?? ''}';
    final before = (v['before'] as num?)?.toInt() ?? 0;
    final tag = v['asked'] == true
        ? ((v['requests'] as num?)?.toInt() ?? 0) > 0
            ? 'Sent a request'
            : 'Opened the request form'
        : v['closely'] == true
            ? 'Looked closely'
            : null;
    const small =
        TextStyle(fontSize: 13, height: 1.45, color: Brand.inkSecondary);
    return InkWell(
      onTap: () => _open(v),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: Brand.hairline))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$where, ${v['device'] ?? 'computer'}',
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Brand.ink)),
                  const SizedBox(height: 2),
                  Text('${_pages(v)}. ${v['long'] ?? ''}.', style: small),
                  Text(
                      before > 0
                          ? '$source. Has been here before.'
                          : '$source.',
                      style: small),
                  if (v['kind'] != 'person' && v['why'] != null)
                    Text(
                        '${v['kind'] == 'robot' ? 'Probably a robot. ' : ''}'
                        '${v['why']}',
                        style: small),
                  if (tag != null)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Brand.accentTint,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(tag,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Brand.ink)),
                    ),
                ]),
          ),
          const SizedBox(width: 10),
          Text(v['here'] == true ? 'Here now' : '${v['time'] ?? ''}',
              style: small),
          const Icon(Icons.chevron_right, size: 20, color: Brand.inkMuted),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null && _error == null) {
      return const Center(child: CircularProgressIndicator(color: Brand.red));
    }
    if (all == null) {
      return ListView(padding: const EdgeInsets.all(24), children: [
        Text('The visitors could not be loaded.\n$_error',
            style: const TextStyle(color: Brand.inkSecondary)),
        const SizedBox(height: 10),
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
                onPressed: _load, child: const Text('Try again'))),
      ]);
    }
    final list = [
      for (final v in all)
        if (_in(v, _show)) v,
    ];
    final days = <String>[];
    for (final v in list) {
      final d = '${v['day']}';
      if (!days.contains(d)) days.add(d);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
          children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in _filters)
                ChoiceChip(
                  label: Text('${f.$2} ${all.where((v) => _in(v, f.$1)).length}'),
                  selected: _show == f.$1,
                  onSelected: (_) => setState(() => _show = f.$1),
                ),
            ]),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                  'The coliving pages in the last 14 days. A real visitor '
                  'moved the mouse, tapped or scrolled; robots never do. '
                  'Known robot networks and our own marked browsers are not '
                  'recorded at all. Tap one to see what they did. UK time.',
                  style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Brand.inkSecondary)),
            ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 24, 4, 0),
                child: Text('Nobody yet.',
                    style: TextStyle(color: Brand.inkSecondary)),
              ),
            for (final d in days) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Text(_dayName(d),
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Brand.ink)),
              ),
              () {
                final rows = list.where((v) => '${v['day']}' == d).toList();
                return Material(
                  color: Brand.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Brand.border)),
                  child: Column(children: [
                    for (var i = 0; i < rows.length; i++)
                      _row(rows[i], i == rows.length - 1),
                  ]),
                );
              }(),
            ],
          ]),
    );
  }
}
