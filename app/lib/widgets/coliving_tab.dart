import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';
import 'coliving_owners.dart';
import 'coliving_visitors.dart';
import 'market_view.dart';
import '../services/site_pages.dart';

/// Control centre > Pages > Coliving (migration 426). Every coliving
/// home on its way to nomadwise.io: Found, Checked, Ready to approve,
/// Approved, Live or Turned down. Claude reads the home's own website
/// and answers our criteria; the founder opens a home, sees each answer
/// with the page it came from and the rooms, corrects what is wrong and
/// says yes or no. Jonathan, 23 Dec 2026: "build out a master database
/// of all coliving spaces that meet our criteria", set up "within
/// nomadmaps, in terms of the control panel".
///
/// Approving puts nothing on the website: it marks the home as one to
/// set up, and its page still goes through Ready to approve.
///
/// Since 23 Dec 2026 the control centre's Coworking & cafes / Coliving
/// switch shows each step in its own row of the control centre: then
/// [stage] is the step to show, and this tab draws no row of its own.
class ColivingTab extends StatefulWidget {
  final SupabaseService supabase;

  /// The step to show, chosen in the control centre's row; null: this
  /// tab's own row of steps.
  final String? stage;

  /// How many homes are at each step, after every load.
  final void Function(Map<String, int> counts)? onCounts;

  const ColivingTab(
      {super.key,
      required this.supabase,
      this.stage,
      this.onCounts});

  /// The steps, in order: (key, label).
  static const stages = _stages;

  @override
  State<ColivingTab> createState() => _ColivingTabState();
}

const _stages = [
  ('ready', 'Ready to approve'),
  ('checked', 'Checked'),
  ('found', 'Found'),
  ('approved', 'Approved'),
  ('live', 'Live'),
  ('turned_down', 'Turned down'),
  // Who used the coliving pages, and what they did
  // (coliving_visitors.dart, migration 470)
  ('visitors', 'Visitors'),
  // What owners changed, and the requests for rooms (coliving_owners.dart)
  ('owners', 'Owners & requests'),
  // Every other coliving site beside ours, and decisions as options
  // (market_view.dart, migration 447)
  ('market', 'Market'),
];

const _reasons = [
  'Hostel or hotel',
  'Ordinary flat share',
  'Closed',
  'Not good enough',
  'No monthly stays',
];

Map<String, dynamic> _map(Object? x) =>
    x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? x) => [
      for (final e in (x is List ? x : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];

List<String> _words(Object? x) => [
      for (final e in (x is List ? x : const []))
        if ('$e'.trim().isNotEmpty) '$e'.trim(),
    ];

String _tick(Map<String, dynamic> home, String key) {
  final v = '${_map(_map(home['ticks'])[key])['is'] ?? 'unsure'}';
  return v == 'yes' || v == 'no' ? v : 'unsure';
}

Future<void> _open(String url) async {
  final u = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  if (u != null && (u.scheme == 'https' || u.scheme == 'http')) {
    await launchUrl(u, mode: LaunchMode.externalApplication);
  }
}

class _ColivingTabState extends State<ColivingTab> {
  List<Map<String, dynamic>> _homes = [];
  List<Map<String, dynamic>> _criteria = [];
  int _left = 0;
  bool _loading = true;
  String? _error;
  String _stage = 'ready';
  bool _picked = false;
  bool _busy = false;
  final Set<String> _chosen = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ColivingTab old) {
    super.didUpdateWidget(old);
    // Another step chosen in the control centre's row: nothing ticked.
    if (old.stage != widget.stage) _chosen.clear();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _plain(Object e) => e is PostgrestException
      ? e.message
      : '$e'.replaceFirst('Exception: ', '');

  List<Map<String, dynamic>> _in(String stage) =>
      _homes.where((h) => h['stage'] == stage).toList();

  Future<void> _load() async {
    try {
      final r = await widget.supabase.colivingBoard();
      if (!mounted) return;
      setState(() {
        _homes = _maps(r['homes']);
        _criteria = _maps(r['criteria']);
        _left = (r['left_today'] as num?)?.toInt() ?? 0;
        _loading = false;
        _error = null;
        if (!_picked) {
          _stage = _stages
              .firstWhere((s) => _in(s.$1).isNotEmpty,
                  orElse: () => _stages.first)
              .$1;
        }
      });
      widget.onCounts?.call({
        for (final s in _stages)
          if (!const {'owners', 'market', 'visitors'}.contains(s.$1))
            s.$1: _in(s.$1).length
      });
      // Answers take a minute or two: look again while any is out.
      _timer?.cancel();
      if (_homes.any((h) => h['checking'] == true)) {
        _timer = Timer(const Duration(seconds: 20), _load);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _plain(e);
      });
    }
  }

  void _snack(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        duration: Duration(seconds: bad ? 6 : 4),
        backgroundColor: bad ? Brand.red : null));
  }

  Future<void> _check(List<String> ids) async {
    if (ids.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final n = await widget.supabase.colivingCheck(ids);
      _snack('Claude is reading $n ${n == 1 ? 'website' : 'websites'}. '
          'It takes a minute or two.');
      _chosen.clear();
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHome(Map<String, dynamic> h) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ColivingHomePage(
            supabase: widget.supabase,
            home: h,
            criteria: _criteria,
            left: _left)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Brand.red));
    }
    if (_error != null && _homes.isEmpty) {
      return ListView(padding: const EdgeInsets.all(24), children: [
        Text('The list could not be loaded.\n$_error',
            style: const TextStyle(color: Brand.inkSecondary)),
        const SizedBox(height: 10),
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
                onPressed: _load, child: const Text('Try again'))),
      ]);
    }
    final outer = widget.stage;
    final stage = outer ?? _stage;
    if (stage == 'visitors') {
      return ColivingVisitors(
          supabase: widget.supabase,
          onCount: (n) => widget.onCounts?.call({'visitors': n}));
    }
    if (stage == 'market') {
      return MarketView(
          supabase: widget.supabase,
          onCount: (n) => widget.onCounts?.call({'market': n}));
    }
    if (outer == 'owners') {
      return ColivingOwners(
          onCount: (n) => widget.onCounts?.call({'owners': n}));
    }
    final list = _in(stage);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
          children: [
            if (outer == null)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in _stages)
                ChoiceChip(
                  label: Text('${s.$2} ${_in(s.$1).length}'),
                  selected: _stage == s.$1,
                  onSelected: (_) => setState(() {
                    _stage = s.$1;
                    _picked = true;
                    _chosen.clear();
                  }),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
              child: Text(_hint(stage),
                  style: const TextStyle(
                      fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
            ),
            if (stage == 'found' && list.isNotEmpty) _checkBar(list),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24, horizontal: 4),
                child: Text('Nothing here right now.',
                    style: TextStyle(color: Brand.inkMuted)),
              ),
            for (final h in list) _card(h),
          ]),
    );
  }

  static String _hint(String stage) => switch (stage) {
        'ready' => 'These meet the must-haves (room size may still be to '
            'confirm). Open one to see its rooms, then approve it or turn '
            'it down.',
        'checked' => 'Something is missing or still to confirm. Open one to '
            'see what, and ask the home or decide.',
        'found' => 'Not looked at yet. Tick the ones Claude should check: it '
            'reads each home\'s own website against our criteria.',
        'approved' => 'You said yes. Their rooms and photos are set up next, '
            'then the page comes to Page to approve.',
        'live' => 'On nomadwise.io now.',
        _ => 'Kept here so they are not suggested again.',
      };

  Widget _checkBar(List<Map<String, dynamic>> list) {
    final n = _chosen.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton(
                onPressed: n == 0 || n > _left || _busy
                    ? null
                    : () => _check(_chosen.toList()),
                child: Text(n == 0 ? 'Check the ticked ones' : 'Check $n')),
            Text(
                n > _left
                    ? 'Only $_left more in the budget. Untick a few.'
                    : '$_left checks left in the budget',
                style: const TextStyle(
                    fontSize: 12.5, color: Brand.inkSecondary)),
          ]),
    );
  }

  Widget _card(Map<String, dynamic> h) {
    final id = '${h['id']}';
    final musts = _criteria.where((c) => c['kind'] == 'must').toList();
    final no = musts.where((c) => _tick(h, '${c['key']}') == 'no').toList();
    final yes = musts.where((c) => _tick(h, '${c['key']}') == 'yes').length;
    final unsure = musts.length - yes - no.length;
    final checked = h['checked_at'] != null;
    final checking = h['checking'] == true;
    final rooms = _maps(h['rooms']);
    final place = [
      if ('${h['town'] ?? ''}'.isNotEmpty) '${h['town']}',
      if ('${h['country'] ?? ''}'.isNotEmpty) '${h['country']}',
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Brand.surface,
        shape: RoundedRectangleBorder(
            side: const BorderSide(color: Brand.border),
            borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openHome(h),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((widget.stage ?? _stage) == 'found' && !checking)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                        value: _chosen.contains(id),
                        onChanged: (v) => setState(() =>
                            v == true ? _chosen.add(id) : _chosen.remove(id))),
                  ),
                ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${h['name'] ?? ''}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(place,
                          style: const TextStyle(
                              fontSize: 12.5, color: Brand.inkSecondary)),
                      if (checking)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('Claude is reading its website now',
                              style: TextStyle(
                                  fontSize: 12.5, color: Brand.goldTextDark)),
                        )
                      else if (checked) ...[
                        const SizedBox(height: 6),
                        Text(
                            [
                              '$yes of ${musts.length} must-haves met',
                              if (unsure > 0) '$unsure to confirm',
                              if (rooms.isNotEmpty)
                                '${rooms.length} ${rooms.length == 1 ? 'room type' : 'room types'}',
                            ].join(', '),
                            style: const TextStyle(fontSize: 12.5)),
                        if (no.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                                'Not met: ${no.map((c) => '${c['label']}').join('; ')}',
                                style: const TextStyle(
                                    fontSize: 12.5, color: Brand.red)),
                          ),
                      ] else if ('${h['check_error'] ?? ''}'.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              'Last check did not work: ${h['check_error']}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Brand.red)),
                        ),
                      if ('${h['reason'] ?? h['note'] ?? ''}'.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${h['reason'] ?? h['note']}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Brand.inkSecondary)),
                        ),
                    ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Brand.inkMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One home: the answers, the rooms, and the decision.
class ColivingHomePage extends StatefulWidget {
  final SupabaseService supabase;
  final Map<String, dynamic> home;
  final List<Map<String, dynamic>> criteria;
  final int left;

  const ColivingHomePage(
      {super.key,
      required this.supabase,
      required this.home,
      required this.criteria,
      required this.left});

  @override
  State<ColivingHomePage> createState() => _ColivingHomePageState();
}

class _ColivingHomePageState extends State<ColivingHomePage> {
  late Map<String, dynamic> _h = widget.home;
  bool _busy = false;

  Map<String, dynamic> get _facts => _map(_h['facts']);

  Future<bool> _save(Map<String, dynamic> change) async {
    setState(() => _busy = true);
    try {
      await widget.supabase.colivingSet('${_h['id']}', change);
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: ${_ColivingTabState._plain(e)}'),
            backgroundColor: Brand.red));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setTick(String key, String value) async {
    if (!await _save({'tick': key, 'is': value}) || !mounted) return;
    final ticks = _map(_h['ticks']);
    ticks[key] = {..._map(ticks[key]), 'is': value, 'by': 'you'};
    setState(() => _h = {..._h, 'ticks': ticks});
  }

  Future<void> _move(String stage, {String? reason}) async {
    if (await _save({'stage': stage, 'reason': reason}) && mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _turnDown() async {
    final why = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
              title: Text('Turn down ${_h['name']}?'),
              children: [
                for (final r in _reasons)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, r), child: Text(r)),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel',
                        style: TextStyle(color: Brand.inkMuted))),
              ],
            ));
    if (why != null) await _move('turned_down', reason: why);
  }

  Future<void> _checkAgain() async {
    setState(() => _busy = true);
    try {
      await widget.supabase.colivingCheck(['${_h['id']}']);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_ColivingTabState._plain(e)),
            backgroundColor: Brand.red));
      }
    }
  }

  static const _grey = TextStyle(fontSize: 12.5, height: 1.4, color: Brand.inkSecondary);

  Widget _box(String title, List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Brand.surface,
            border: Border.all(color: Brand.border),
            borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );

  Widget _criterion(Map<String, dynamic> c) {
    final key = '${c['key']}';
    final t = _map(_map(_h['ticks'])[key]);
    final v = _tick(_h, key);
    final (icon, color, word) = switch (v) {
      'yes' => (Icons.check_circle_rounded, Brand.success, 'Yes'),
      'no' => (Icons.cancel_rounded, Brand.red, 'No'),
      _ => (Icons.help_rounded, Brand.gold, 'To confirm'),
    };
    final why = '${t['why'] ?? ''}'.trim();
    final url = '${t['url'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PopupMenuButton<String>(
          tooltip: '$word. Tap to change',
          enabled: !_busy,
          onSelected: (x) => _setTick(key, x),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'yes', child: Text('Yes')),
            PopupMenuItem(value: 'no', child: Text('No')),
            PopupMenuItem(value: 'unsure', child: Text('To confirm')),
          ],
          child: Padding(
              padding: const EdgeInsets.only(top: 1, right: 10),
              child: Icon(icon, size: 20, color: color, semanticLabel: word)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['label']}',
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
            if (why.isNotEmpty) Text(why, style: _grey),
            if (t['by'] == 'you') const Text('Changed by you', style: _grey),
            if (url.startsWith('http'))
              InkWell(
                onTap: () => _open(url),
                child: const Text('See the page',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Brand.ink)),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _room(Map<String, dynamic> r) {
    final bits = [
      if (r['size_m2'] is num) '${r['size_m2']} m\u00b2',
      if ('${r['bathroom'] ?? ''}'.isNotEmpty) '${r['bathroom']}',
      if (r['people'] is num) 'Sleeps ${r['people']}',
    ];
    final price = '${r['price_words'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['name'] ?? 'Room'}',
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
            if (bits.isNotEmpty) Text(bits.join(', '), style: _grey),
          ]),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(price.isEmpty ? 'No price shown' : price,
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: price.isEmpty ? FontWeight.w400 : FontWeight.w700,
                  color: price.isEmpty ? Brand.inkMuted : Brand.ink)),
        ),
      ]),
    );
  }

  Widget _line(String label, String value) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(TextSpan(children: [
            TextSpan(
                text: '$label  ',
                style: const TextStyle(color: Brand.inkSecondary)),
            TextSpan(text: value),
          ]), style: const TextStyle(fontSize: 13, height: 1.4)),
        );

  @override
  Widget build(BuildContext context) {
    final stage = '${_h['stage']}';
    final checked = _h['checked_at'] != null;
    final site = '${_h['website'] ?? ''}';
    final slug = '${_h['slug'] ?? ''}';
    final rooms = _maps(_h['rooms']);
    final ask = _words(_facts['to_confirm']);
    final seen = _words(_h['seen_in']);
    final musts = widget.criteria.where((c) => c['kind'] == 'must');
    final picks = widget.criteria.where((c) => c['kind'] == 'pick');
    String n(String k) => _facts[k] is num ? '${_facts[k]}' : '';
    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(title: Text('${_h['name'] ?? ''}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(14), children: [
            Text(
                [
                  if ('${_h['town'] ?? ''}'.isNotEmpty) '${_h['town']}',
                  if ('${_h['country'] ?? ''}'.isNotEmpty) '${_h['country']}',
                ].join(', '),
                style: const TextStyle(color: Brand.inkSecondary)),
            if ('${_facts['summary'] ?? ''}'.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${_facts['summary']}',
                      style: const TextStyle(height: 1.4))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (site.isNotEmpty)
                OutlinedButton(
                    onPressed: () => _open(site),
                    child: const Text('Open its website')),
              if (slug.isNotEmpty)
                OutlinedButton(
                    onPressed: () =>
                        _open('https://www.nomadwise.io${sitePath(slug)}'),
                    child: const Text('Open our page')),
              if (stage == 'found' || stage == 'checked' || stage == 'ready')
                TextButton(
                    onPressed: _busy || widget.left == 0 ? null : _checkAgain,
                    child: Text(checked ? 'Check again' : 'Check now')),
            ]),
            const SizedBox(height: 12),
            if (checked) ...[
              _box('Must have', [for (final c in musts) _criterion(c)]),
              if (ask.isNotEmpty)
                _box('Ask the home', [
                  for (final q in ask)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(q,
                            style: const TextStyle(fontSize: 13, height: 1.4))),
                ]),
              _box('Rooms and prices', [
                if (rooms.isEmpty)
                  const Text('No rooms found on its website.', style: _grey),
                for (final r in rooms) _room(r),
              ]),
              _box('Makes it a Nomadwise Pick',
                  [for (final c in picks) _criterion(c)]),
              _box('Details', [
                _line('Minimum stay',
                    n('min_stay_days').isEmpty ? '' : '${n('min_stay_days')} days'),
                _line('Bedrooms', n('bedrooms')),
                _line('Bathrooms', n('bathrooms')),
                _line('Included', _words(_facts['included']).join(', ')),
                _line('Costs extra', _words(_facts['extras']).join(', ')),
                _line('Shared spaces', _words(_facts['shared']).join(', ')),
                _line('Address', '${_facts['address'] ?? ''}'),
                _line('Email', '${_facts['email'] ?? ''}'),
                _line('Phone', '${_facts['phone'] ?? ''}'),
                _line(
                    'Rating',
                    n('rating').isEmpty
                        ? ''
                        : '${n('rating')} from ${n('review_count').isEmpty ? 'an unknown number of' : n('review_count')} reviews (${_facts['rating_from'] ?? 'source not given'})'),
              ]),
            ],
            if (seen.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text('Found on: ${seen.join(', ')}', style: _grey)),
            if (stage == 'ready' || stage == 'checked' || stage == 'found')
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (checked)
                  ElevatedButton(
                      onPressed: _busy ? null : () => _move('approved'),
                      child: const Text('Approve this home')),
                OutlinedButton(
                    onPressed: _busy ? null : _turnDown,
                    child: const Text('Turn down')),
              ])
            else if ((stage == 'approved' && _h['venue_id'] == null) ||
                stage == 'turned_down')
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                    onPressed: _busy ? null : () => _move('back'),
                    child: const Text('Put back')),
              ),
            const SizedBox(height: 30),
          ]),
        ),
      ),
    );
  }
}
