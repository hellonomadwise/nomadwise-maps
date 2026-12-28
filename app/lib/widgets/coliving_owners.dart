import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, Supabase;
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// Control centre > Coliving > Owners & requests (migration 444): what
/// the owners of coliving homes changed and we read first, and every
/// request for a room with what came of it.
class ColivingOwners extends StatefulWidget {
  /// How many changes wait, after every load.
  final void Function(int waiting)? onCount;
  const ColivingOwners({super.key, this.onCount});

  @override
  State<ColivingOwners> createState() => _ColivingOwnersState();
}

const _soft = TextStyle(fontSize: 13, height: 1.4, color: Brand.inkSecondary);

List<Map<String, dynamic>> _maps(Object? x) => [
      for (final e in (x is List ? x : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
String _s(Object? x) => x == null ? '' : '$x'.trim();
String _plain(Object e) => e is PostgrestException ? e.message : '$e';

String _when(Object? x) {
  final d = DateTime.tryParse(_s(x))?.toLocal();
  return d == null ? '' : '${d.day}/${d.month}';
}

class _ColivingOwnersState extends State<ColivingOwners> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _take(Object? r) {
    final d = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
    setState(() {
      _d = d;
      _error = null;
    });
    widget.onCount?.call(_maps(d['changes']).length);
  }

  Future<void> _load() async {
    try {
      final r = await Supabase.instance.client.rpc('admin_coliving_owners');
      if (mounted) _take(r);
    } catch (e) {
      if (mounted) setState(() => _error = _plain(e));
    }
  }

  Future<void> _decide(Map<String, dynamic> c, bool ok, [String? note]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await Supabase.instance.client.rpc('admin_coliving_change',
          params: {'p_id': c['id'], 'p_ok': ok, 'p_note': note});
      if (mounted) _take(r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_plain(e)), backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendBack(Map<String, dynamic> c) async {
    final t = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send back'),
        content: SizedBox(
          width: 420,
          child: TextField(
              controller: t,
              autofocus: true,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                  hintText: 'What should they change? They get these words by '
                      'email and in their account.',
                  border: OutlineInputBorder())),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, t.text.trim()),
              child: const Text('Send back')),
        ],
      ),
    );
    if (note != null && note.isNotEmpty) await _decide(c, false, note);
  }

  static String _part(Map<String, dynamic> c) => c['new_room'] == true
      ? 'New room'
      : switch (_s(c['part'])) {
          'room' => 'Room name or photos: ${_s(c['room'])}',
          'about' => 'Description',
          'costs' => 'Extra costs for guests',
          'included' => 'Included in the price',
          'shared' => 'Shared spaces',
          'photos' => 'Photos',
          'website' => 'Website',
          'offer' => 'Offer on the page',
          'whatsapp' => 'WhatsApp number',
          'instagram' => 'Instagram link',
          'stay' => 'Note about stays',
          final x => x,
        };

  /// A change in plain words; photos are drawn below it.
  static String _text(Object? x) {
    if (x == null) return '(nothing)';
    if (x is List) return x.isEmpty ? '(nothing)' : x.map((e) => '$e').join(', ');
    if (x is Map) {
      return [
        for (final k in const ['name', 'title', 'text', 'price', 'per', 'size', 'bathroom', 'free_from'])
          if (_s(x[k]).isNotEmpty) '${x[k]}',
        if (x['full'] == true) 'taken for now',
      ].join(', ');
    }
    return _s(x).isEmpty ? '(nothing)' : _s(x);
  }

  static List<String> _photos(Map<String, dynamic> c, String k) {
    final x = c[k];
    final l = x is Map ? x['photos'] : (c['part'] == 'photos' ? x : null);
    return [for (final e in (l is List ? l : const [])) '$e'];
  }

  Widget _box(Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Brand.surface,
            border: Border.all(color: Brand.border),
            borderRadius: BorderRadius.circular(8)),
        child: child,
      );

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
        child: Text(t,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      );

  Widget _name(Map<String, dynamic> x) => InkWell(
        onTap: () => launchUrl(
            Uri.parse('https://www.nomadwise.io/coliving/${_s(x['slug'])}'),
            mode: LaunchMode.externalApplication),
        child: Text(_s(x['home']),
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
      );

  Widget _change(Map<String, dynamic> c) {
    final photos = _photos(c, 'want');
    final isPhotos = c['part'] == 'photos';
    return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _name(c)),
        Text(_when(c['at']), style: _soft)
      ]),
      const SizedBox(height: 2),
      Text(_part(c), style: _soft),
      const SizedBox(height: 10),
      if (!isPhotos) ...[
        if (c['was'] != null)
          Text(_text(c['was']),
              style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: Brand.inkSecondary,
                  decoration: TextDecoration.lineThrough)),
        const SizedBox(height: 6),
        SelectableText(_text(c['want']),
            style: const TextStyle(fontSize: 14.5, height: 1.45)),
      ],
      if (photos.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in photos)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(u,
                  width: 150,
                  height: 112,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      width: 150,
                      height: 112,
                      color: Brand.field,
                      child: const Icon(Icons.photo_outlined))),
            ),
        ]),
      ],
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton(
            onPressed: _busy ? null : () => _decide(c, true),
            child: const Text('Put it on the page')),
        OutlinedButton(
            onPressed: _busy ? null : () => _sendBack(c),
            child: const Text('Send back')),
      ]),
    ]));
  }

  Widget _request(Map<String, dynamic> r) {
    final guest = switch (_s(r['guest'])) {
      'replied' => 'Guest: they replied',
      'waiting' => 'Guest: no reply yet'
          '${r['reminded'] != null ? ', reminded ${_when(r['reminded'])}' : ''}',
      'booked' => 'Guest: booked',
      'elsewhere' => 'Guest: went elsewhere',
      _ => r['asked'] != null
          ? 'Guest asked ${_when(r['asked'])}, no answer yet'
          : 'Guest asked three days after sending',
    };
    final home = switch (_s(r['home_says'])) {
      'booked' => 'Home: booked',
      'no' => 'Home: did not book',
      'not_yet' => 'Home: not yet',
      _ => '',
    };
    final sent = switch (_s(r['status'])) {
      'sent' || 'passed' => 'Sent to ${_s(r['to'])}',
      'waiting' => 'Waiting in Enquiries: no address for this home yet',
      final x => x,
    };
    final booked = r['guest'] == 'booked' || r['home_says'] == 'booked';
    return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _name(r)),
        if (booked)
          Text(r['partner'] == true ? 'Booked, agreement' : 'Booked, no agreement',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1F6B37))),
        const SizedBox(width: 10),
        Text(_when(r['at']), style: _soft),
      ]),
      const SizedBox(height: 4),
      SelectableText(
          [
            _s(r['name']),
            _s(r['email']),
            _s(r['room']),
            if (_s(r['start']).isNotEmpty) 'from ${_s(r['start'])}',
            _s(r['stay'])
          ].where((x) => x.isNotEmpty).join(', '),
          style: const TextStyle(fontSize: 14, height: 1.45)),
      const SizedBox(height: 4),
      Text([sent, guest, home].where((x) => x.isNotEmpty).join('  ·  '),
          style: _soft),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator(color: Brand.red))
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Text('This did not load.\n$_error', style: _soft));
    }
    final changes = _maps(d['changes']);
    final requests = _maps(d['requests']);
    final h = d['homes'] is Map ? d['homes'] as Map : const {};
    final none = [for (final x in (h['no_address'] as List? ?? const [])) '$x'];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
          children: [
            Text(
                '${h['live'] ?? 0} homes live, ${h['claimed'] ?? 0} looked after '
                'by their owner, ${h['partners'] ?? 0} with an agreement. A '
                'request goes to the home the moment it comes in.',
                style: _soft),
            _head('To read (${changes.length})'),
            if (changes.isEmpty)
              const Text('No changes from owners waiting.', style: _soft),
            for (final c in changes) _change(c),
            _head('Requests for a room (${requests.length})'),
            if (requests.isEmpty)
              const Text('None yet. Each one shows here with what came of it.',
                  style: _soft),
            for (final r in requests) _request(r),
            if (none.isNotEmpty) ...[
              _head('No email address yet (${none.length})'),
              Text(
                  'A request to one of these waits in Enquiries for you to pass '
                  'on: ${none.join(', ')}.',
                  style: _soft),
            ],
          ]),
    );
  }
}
