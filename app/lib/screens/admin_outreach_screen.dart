import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/clipboard_stub.dart'
    if (dart.library.html) '../services/clipboard_web.dart' as rich;
import '../services/places_service.dart';
import '../services/supabase_service.dart';
import '../theme.dart';
import '../widgets/email_typo_hint.dart';
import 'admin_spaces_screen.dart';
import '../services/site_pages.dart';

/// Outreach (migration 121): every cafe, coworking or coliving space
/// we are talking to, in one list. Who they are, what they wrote,
/// which stage they are at, and a Reply button that fills one of our
/// templates with their details, sends it from jonathan@nomadwise.io and
/// logs it. Founders only.
class AdminOutreachScreen extends StatelessWidget {
  const AdminOutreachScreen(
      {super.key, this.initialStep, this.initialQuery, this.tidy = false});

  /// Opens the tidy-up of old "they replied" boxes at once (from Today).
  final bool tidy;

  /// Opens on one step of the path (from "Next up": the spaces that
  /// looked at claiming).
  final String? initialStep;

  /// Opens on the whole picture, searched for this (a space's name,
  /// from the control centre's search: "Write to them").
  final String? initialQuery;

  // The compact control-centre buttons (theme.dart) sit above the
  // screen, so every dialog it opens has them too (Jonathan, 26 Oct
  // 2026, on the write dialog's two send buttons: "Styling to be
  // consistent").
  @override
  Widget build(BuildContext context) => Theme(
        data: controlCentreButtons(Theme.of(context)),
        child: _OutreachBody(
            initialStep: initialStep, initialQuery: initialQuery, tidy: tidy),
      );
}

class _OutreachBody extends StatefulWidget {
  const _OutreachBody({this.initialStep, this.initialQuery, this.tidy = false});
  final String? initialStep;
  final String? initialQuery;
  final bool tidy;
  @override
  State<_OutreachBody> createState() => _AdminOutreachScreenState();
}

class _AdminOutreachScreenState extends State<_OutreachBody> {
  final _supabase = SupabaseService();
  // One for the screen, so a phone number looked up on Google is kept
  // and not paid for again on the next press.
  final _places = PlacesService();
  final _search = TextEditingController();
  List<Map<String, dynamic>>? _rows;

  /// Per space, the customers we sent it (enquiries passed on, or sent
  /// straight to a Verified space) and how many booked, by venue id
  /// (migration 193): the best opening for a hello.
  Map<String, Map<String, dynamic>> _customers = const {};
  // Business checks on email addresses (migration 222), by line.
  Map<String, Map<String, dynamic>> _business = const {};
  Map<String, int> _counts = {};
  List<Map<String, dynamic>> _templates = [];
  String _stage = 'new';
  // '' all, 'wrote' they wrote to us, 'listed' on the site and
  // unclaimed, 'prospect' spaces we found.
  String _group = '';
  String? _error;
  final Set<String> _expanded = {};

  // The path (migration 148): its numbers, the step whose spaces the
  // list is showing (null: the chips decide), and whether it is open.
  Map<String, dynamic>? _path;
  String? _step;
  bool _pathOpen = true;
  // The numbers were asked for at least once (so an empty card can
  // say they did not come, and not just be missing).
  bool _numbersAsked = false;

  // The whole picture (migration 153): every place counted once.
  Map<String, dynamic>? _whole;
  bool _wholeOpen = true;

  // The pages we approved, from live to signed in (migration 178).
  List<Map<String, dynamic>>? _newPages;

  // Which card is showing above the list: the new pages (migration
  // 178), the signs of interest (migration 154), the path, or the
  // whole picture.
  String _view = 'new';

  static const _stages = <(String, String)>[
    ('new', 'New'),
    ('contacted', 'Contacted'),
    ('replied', 'They wrote back: answer them'),
    ('claimed', 'Claimed'),
    ('verified', 'Premium'),
    ('not_now', 'Put aside'),
    ('declined', 'Declined'),
    ('unsubscribed', 'Unsubscribed'),
    ('', 'All'),
  ];

  // Spaces 2.0, step 1 (Jonathan, 25 Oct 2026): the stages worked
  // through every day stay in view; the ones that are rarely needed
  // (stepped off, set up by us, tests, not for outreach) sit behind
  // "More". Nothing is hidden from the lists themselves.
  static const _mainStages = {'new', 'contacted', 'replied', 'claimed', 'verified', ''};
  bool _moreOpen = false;

  static const _groups = <(String, String, String)>[
    ('', 'Everyone', ''),
    ('wrote', 'Wrote to us', '_wrote'),
    ('listed', 'Listed, unclaimed', '_listed'),
    ('prospect', 'Prospects', '_prospect'),
  ];

  static const _kinds = ['coworking', 'cafe', 'coliving', 'hotel', 'restaurant', 'other'];

  @override
  void initState() {
    super.initState();
    _step = widget.initialStep;
    final q = (widget.initialQuery ?? '').trim();
    // Opened for a search or a step: straight to Everything.
    if (q.isNotEmpty || _step != null) _tab = 'all';
    if (q.isNotEmpty) {
      _search.text = q;
      _view = 'whole';
      _stage = ''; // All stages, so a space already written to shows
    }
    if (q.isEmpty && _step == null) {
      _loadRemembered();
    } else {
      _load();
    }
    _supabase.outreachTemplates().then((t) {
      if (mounted) setState(() => _templates = t);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _searchWait?.cancel();
    _search.dispose();
    super.dispose();
  }

  // Counts the loads, so a slow earlier answer never overwrites the
  // tab picked after it.
  int _req = 0;

  // The group and stage last chosen, kept on this device, so Outreach
  // opens where it was left.
  static const _keyGroup = 'outreach_group';
  static const _keyStage = 'outreach_stage';
  static const _keyWho = 'outreach_who';

  // Whose boxes show (migration 235, Leonie 2 Nov 2026): '' everyone's,
  // a name, or 'none' for nobody's yet. Kept on this device, so each of
  // us opens on our own.
  static const _team = ['Jonathan', 'Leonie'];
  String _who = '';

  bool _whoOk(Map<String, dynamic>? c) {
    if (_who.isEmpty) return true;
    final a = '${c?['assigned_to'] ?? ''}'.trim();
    return _who == 'none' ? a.isEmpty : a == _who;
  }

  // The search box above the lists (Jonathan, 3 Nov 2026: "with auto
  // filtering on the name of a space, or region, or any keyword"). Every
  // word typed must appear somewhere on the line: its name, place,
  // person, address, notes, stage or why it is on the list.
  Timer? _searchWait;

  List<String> get _words => _search.text
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  static String _haystack(Iterable<Object?> parts) {
    final b = StringBuffer();
    void add(Object? x) {
      if (x == null) return;
      if (x is Map) {
        x.values.forEach(add);
      } else if (x is Iterable) {
        x.forEach(add);
      } else {
        b
          ..write(' ')
          ..write('$x'.toLowerCase());
      }
    }

    parts.forEach(add);
    return b.toString();
  }

  bool _hit(Iterable<Object?> parts) {
    final w = _words;
    if (w.isEmpty) return true;
    final h = _haystack(parts);
    return w.every(h.contains);
  }

  void _searchChanged() {
    setState(() {});
    // Everything asks the database (it holds more than is on screen):
    // once typing pauses.
    _searchWait?.cancel();
    if (_tab == 'all') {
      _searchWait = Timer(const Duration(milliseconds: 400), () {
        if (mounted) _load();
      });
    }
  }

  Widget _searchBox() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _search,
          onChanged: (_) => _searchChanged(),
          onSubmitted: (_) => _load(),
          decoration: InputDecoration(
            hintText: 'Search by space, city, country, person, email or any word',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _search.clear();
                      _searchWait?.cancel();
                      setState(() {});
                      _load();
                    }),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );

  /// Under a list the search has emptied: the way to look further.
  Widget _searchMiss() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          Text('Nothing here matches "${_search.text.trim()}".',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.inkMuted)),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () {
                setState(() => _tab = 'all');
                _load();
              },
              child: const Text('Search Everything')),
        ]),
      );

  void _setWho(String who) {
    setState(() => _who = who);
    SharedPreferences.getInstance()
        .then((p) => p.setString(_keyWho, who))
        .catchError((_) => false);
  }

  /// "Assign to ..." lines for a box's three dots.
  List<(String, String)> _assignMenu(Map<String, dynamic> c) {
    final a = '${c['assigned_to'] ?? ''}'.trim();
    return [
      for (final t in _team)
        if (t != a) ('assign:$t', 'Assign to $t'),
      if (a.isNotEmpty) ('assign:', 'Unassign'),
    ];
  }

  Future<void> _assign(Map<String, dynamic> c, String who) async {
    try {
      await _supabase.outreachAssign('${c['id']}', who.isEmpty ? null : who);
      if (!mounted) return;
      setState(() => c['assigned_to'] = who.isEmpty ? null : who);
      final name = '${c['space_name'] ?? 'This space'}';
      _snack(who.isEmpty ? '$name is nobody\'s now.' : '$name is $who\'s now.');
      _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// " 2 people asked about them through Nomadwise, none passed on."
  /// for a To do or Waiting line (migration 236); '' when nobody has.
  String _askedNote(Object? venueId) {
    final cu = _customers['${venueId ?? ''}'];
    if (cu == null) return '';
    final asked = (cu['asked'] as num?)?.toInt() ?? 0;
    final sent = (cu['sent'] as num?)?.toInt() ?? 0;
    if (asked == 0) return '';
    return ' $asked ${asked == 1 ? 'person' : 'people'} asked about them '
        'through Nomadwise'
        '${sent == 0 ? ', none passed on' : sent < asked ? ', $sent passed on' : ''}.';
  }

  /// The name on a box, as a small chip.
  Widget _whoChip(Map<String, dynamic>? c) {
    final a = '${c?['assigned_to'] ?? ''}'.trim();
    if (a.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
          color: Brand.logoTealTint, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.person_outline, size: 12, color: Brand.logoNavy),
        const SizedBox(width: 3),
        Text(a,
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Brand.logoNavy)),
      ]),
    );
  }

  Future<void> _loadRemembered() async {
    try {
      final p = await SharedPreferences.getInstance();
      final g = p.getString(_keyGroup);
      final st = p.getString(_keyStage);
      final who = p.getString(_keyWho);
      if (mounted) {
        setState(() {
          if (who != null && (who.isEmpty || who == 'none' || _team.contains(who))) {
            _who = who;
          }
          if (g != null && _groups.any((x) => x.$1 == g)) _group = g;
          if (st != null &&
              (_stages.any((x) => x.$1 == st) ||
                  const {'ours', 'tests', 'aside'}.contains(st))) {
            _stage = st;
            if (!_mainStages.contains(st)) _moreOpen = true;
          }
        });
      }
    } catch (_) {
      // Nothing remembered: the usual start.
    }
    if (mounted) _load();
  }

  void _remember() {
    if (_step != null || _search.text.trim().isNotEmpty) return;
    final g = _group;
    final st = _stage;
    SharedPreferences.getInstance().then((p) {
      p.setString(_keyGroup, g);
      p.setString(_keyStage, st);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    final n = ++_req;
    _remember();
    // To do, Waiting and Done are read again after anything changes.
    if (_tab != 'all' || _board == null) _loadBoard();
    // Started first and read last: it never throws, and the list does
    // not wait for it.
    _supabase.adminOutreachMenuParts().then((m) {
      if (mounted && m != null) setState(() => _menuParts = m);
    });
    final pathF = _supabase.outreachPath();
    final wholeF = _supabase.outreachWhole();
    final newF = _supabase.outreachNewPages();
    final customersF = _supabase.venueCustomers();
    final businessF = _supabase.outreachBusinessChecks();
    try {
      final rows = await _supabase.outreachList(
          stage: _stage,
          // The database looks for the first word; the rest narrow the
          // list on screen (_hit), so words can come in any order.
          query: _words.isEmpty ? '' : _words.first,
          group: _group,
          step: _step);
      final counts = await _supabase.outreachCounts(group: _group);
      final path = await pathF;
      final whole = await wholeF;
      final fresh = await newF;
      final customers = await customersF;
      final business = await businessF;
      if (!mounted || n != _req) return;
      setState(() {
        _rows = rows;
        _customers = customers;
        _business = business;
        _counts = counts;
        if (path != null) _path = path;
        if (whole != null) _whole = whole;
        if (fresh != null) _newPages = fresh;
        _numbersAsked = true;
        _error = null;
      });
    } catch (e) {
      // An earlier request that failed says nothing about this one.
      if (mounted && n == _req) setState(() => _error = '$e');
    }
  }

  void _snack(String text, {bool bad = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text), backgroundColor: bad ? Brand.red : null));
  }

  /// The database's own words for a refused action, whole (they can
  /// hold commas and braces, such as a placeholder's name).
  String _plain(Object e) {
    if (e is PostgrestException) return e.message;
    final s = '$e';
    final m = RegExp(r'message: (.*?), code: ', dotAll: true).firstMatch(s);
    return m?.group(1)?.trim() ?? s;
  }

  static String _when(dynamic iso) {
    final d = DateTime.tryParse('${iso ?? ''}');
    if (d == null) return '';
    return DateFormat('d MMM yyyy').format(d.toLocal());
  }

  static String _stageLabel(String s) =>
      _stages.firstWhere((x) => x.$1 == s, orElse: () => (s, s)).$2;

  // ------------------------------------------------------------ actions

  /// Moves a contact to another stage. The message that confirms it
  /// carries an Undo for a few seconds, which puts the contact back
  /// where it was (a slip of the finger on "They replied", say).
  Future<void> _setStage(Map<String, dynamic> c, String stage,
      {bool undoable = true}) async {
    final was = '${c['stage'] ?? ''}';
    final who = '${c['space_name'] ?? c['email']}';
    try {
      await _supabase.outreachUpdate('${c['id']}', {'stage': stage});
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            // An Undo button would otherwise keep it up until closed.
            duration: const Duration(seconds: 20),
            persist: false,
            content: Text('$who: ${_stageLabel(stage)}.'),
            action: undoable && was.isNotEmpty && was != stage
                ? SnackBarAction(
                    label: 'Undo',
                    onPressed: () => _setStage(
                        {...c, 'stage': stage}, was,
                        undoable: false))
                : null));
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  Future<void> _editNote(Map<String, dynamic> c) async {
    final note = TextEditingController(text: '${c['notes'] ?? ''}');
    final follow = TextEditingController(text: '${c['follow_up_on'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Note on ${c['space_name'] ?? c['email'] ?? 'this contact'}'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: note,
                maxLines: 5,
                decoration: const InputDecoration(
                    labelText: 'Notes', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
                controller: follow,
                decoration: const InputDecoration(
                    labelText: 'Follow up on (YYYY-MM-DD, or blank)',
                    border: OutlineInputBorder())),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _supabase.outreachUpdate('${c['id']}', {
        'notes': note.text,
        'follow_up_on': follow.text.trim(),
      });
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    }
  }

  Future<void> _logReply(Map<String, dynamic> c) async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('What they wrote'),
        content: SizedBox(
          width: 520,
          child: TextField(
              controller: text,
              maxLines: 8,
              autofocus: true,
              decoration: const InputDecoration(
                  hintText: 'Paste their reply from the inbox',
                  border: OutlineInputBorder())),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Keep it')),
        ],
      ),
    );
    if (ok != true || text.text.trim().isEmpty) return;
    try {
      await _supabase.outreachLogIn('${c['id']}', text.text);
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    }
  }

  /// A field of the contact form: compact, with a small icon, the
  /// label above the words once there are any.
  static InputDecoration _formDecoration(String label, IconData? icon) {
    OutlineInputBorder edge(Color color, [double width = 1]) =>
        OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: color, width: width));
    return InputDecoration(
      labelText: label,
      isDense: true,
      filled: true,
      fillColor: Brand.surface,
      prefixIcon:
          icon == null ? null : Icon(icon, size: 18, color: Brand.inkMuted),
      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      contentPadding: EdgeInsets.fromLTRB(icon == null ? 14 : 0, 13, 12, 13),
      labelStyle: const TextStyle(fontSize: 14, color: Brand.inkSecondary),
      floatingLabelStyle: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600, color: Brand.ink),
      alignLabelWithHint: true,
      border: edge(Brand.border),
      enabledBorder: edge(Brand.border),
      focusedBorder: edge(Brand.ink, 1.4),
    );
  }

  /// Add or edit a contact. [c] null means a new one.
  Future<void> _editContact(Map<String, dynamic>? c) async {
    String v(String k) => '${c?[k] ?? ''}';
    final space = TextEditingController(text: v('space_name'));
    final person = TextEditingController(text: v('person_name'));
    final email = TextEditingController(text: v('email'));
    final phone = TextEditingController(text: v('phone'));
    final city = TextEditingController(text: v('city'));
    final country = TextEditingController(text: v('country'));
    final website = TextEditingController(text: v('website'));
    final instagram = TextEditingController(text: v('instagram'));
    final message = TextEditingController();
    final notes = TextEditingController(text: v('notes'));
    String kind = _kinds.contains(v('kind')) ? v('kind') : 'coworking';
    String source = 'manual';

    // Jonathan, 21 Oct 2026, on a phone: the form was "big in terms of
    // text", with words cut off in half-width boxes. On a phone it is a
    // full page, one field to a line, in three short sections, with
    // Save at the top; on a laptop a dialog with two fields to a line.
    // The kind (and, for a new contact, how we know them) are pills
    // rather than drop-down menus.
    Widget field(TextEditingController t, String label,
            {IconData? icon, int lines = 1, TextInputType? type}) =>
        TextField(
          controller: t,
          minLines: lines > 1 ? 2 : 1,
          maxLines: lines,
          keyboardType: lines > 1 ? TextInputType.multiline : type,
          style: const TextStyle(fontSize: 15, color: Brand.ink),
          decoration: _formDecoration(label, icon),
        );

    Widget heading(String text, {bool first = false}) => Padding(
          padding: EdgeInsets.fromLTRB(2, first ? 2 : 18, 2, 8),
          child: Text(text,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                  color: Brand.inkMuted)),
        );

    const gap = SizedBox(height: 10, width: 10);
    Widget pair(bool narrow, Widget a, Widget b) => narrow
        ? Column(children: [a, gap, b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: a),
            gap,
            Expanded(child: b),
          ]);

    String capital(String k) =>
        k.isEmpty ? k : k[0].toUpperCase() + k.substring(1);

    List<Widget> form(bool narrow, StateSetter setD) => [
          heading('THE SPACE', first: true),
          field(space, 'Space name', icon: Icons.storefront_outlined),
          gap,
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in _kinds)
              _pill(capital(k),
                  on: kind == k,
                  idle: Brand.inkSecondary,
                  onTap: () => setD(() => kind = k)),
          ]),
          gap,
          pair(
              narrow,
              field(city, 'City', icon: Icons.location_city_outlined),
              field(country, 'Country', icon: Icons.public)),
          heading('HOW TO REACH THEM'),
          pair(
              narrow,
              field(person, 'Person', icon: Icons.person_outline),
              Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    field(email, 'Email',
                        icon: Icons.alternate_email,
                        type: TextInputType.emailAddress),
                    EmailTypoHint(controller: email),
                  ])),
          gap,
          field(phone, 'Phone or WhatsApp',
              icon: Icons.phone_outlined, type: TextInputType.phone),
          gap,
          pair(
              narrow,
              field(website, 'Website',
                  icon: Icons.language, type: TextInputType.url),
              field(instagram, 'Instagram', icon: Icons.camera_alt_outlined)),
          if (c == null) ...[
            heading('HOW WE KNOW THEM'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (k, label) in const [
                ('email', 'They emailed us'),
                ('prospect', 'We found them'),
                ('listing', 'Already listed'),
                ('manual', 'Other'),
              ])
                _pill(label,
                    on: source == k,
                    idle: Brand.inkSecondary,
                    onTap: () => setD(() => source = k)),
            ]),
            gap,
            field(message, 'What they wrote (optional)', lines: 5),
          ],
          heading('NOTES'),
          field(notes, 'Notes', lines: 4),
        ];

    final title = c == null ? 'Add a contact' : 'Edit contact';
    final narrow = MediaQuery.sizeOf(context).width < 600;

    // Jonathan, 25 Oct 2026: "after i clicked save, nothing happened ...
    // nothing had been saved". Save now saves from inside the form. If
    // the database says no, the form stays open with everything typed
    // still in it and the reason above the buttons; when it worked, a
    // short message says so.
    var busy = false;
    String? err;
    Map<String, dynamic> collect() => <String, dynamic>{
          'space_name': space.text.trim(),
          'person_name': person.text.trim(),
          'email': email.text.trim(),
          'phone': phone.text.trim(),
          'city': city.text.trim(),
          'country': country.text.trim(),
          'kind': kind,
          'website': website.text.trim(),
          'instagram': instagram.text.trim(),
          'notes': notes.text.trim(),
        };
    Future<void> save(BuildContext ctx, StateSetter setD) async {
      if (busy) return;
      setD(() {
        busy = true;
        err = null;
      });
      try {
        final fields = collect();
        if (c == null) {
          await _supabase.outreachAdd({
            ...fields,
            'source': source,
            'stage': 'new',
            if (message.text.trim().isNotEmpty) 'message': message.text.trim(),
            if (message.text.trim().isNotEmpty)
              'first_in_at': DateTime.now().toUtc().toIso8601String(),
          });
        } else {
          await _supabase.outreachUpdate('${c['id']}', fields);
        }
        if (ctx.mounted) Navigator.pop(ctx, true);
      } catch (e) {
        if (ctx.mounted) {
          setD(() {
            busy = false;
            err = _plain(e);
          });
        }
      }
    }

    Widget errorBox() => Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
              color: Brand.accentTint, borderRadius: BorderRadius.circular(10)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 1, right: 8),
              child: Icon(Icons.error_outline, size: 18, color: Brand.red),
            ),
            Expanded(
              child: Text(err ?? '',
                  style: const TextStyle(
                      fontSize: 13.5, height: 1.35, color: Brand.ink)),
            ),
          ]),
        );

    Widget saveButton(BuildContext ctx, StateSetter setD) => FilledButton(
          onPressed: busy ? null : () => save(ctx, setD),
          child: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : Text(c == null ? 'Add' : 'Save'),
        );

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        // Back (the phone's gesture, the browser's button) closes the
        // form only while nothing is being saved.
        builder: (ctx, setD) => PopScope(
          canPop: !busy,
          child: narrow
            // A phone: the whole screen, Save always in reach.
            ? Dialog.fullscreen(
                backgroundColor: Brand.bg,
                child: Scaffold(
                  backgroundColor: Brand.bg,
                  appBar: AppBar(
                    leading: IconButton(
                        tooltip: 'Cancel',
                        onPressed: busy ? null : () => Navigator.pop(ctx, false),
                        icon: const Icon(Icons.close)),
                    title: Text(title),
                    actions: [
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: saveButton(ctx, setD),
                      ),
                    ],
                  ),
                  body: SafeArea(
                    top: false,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      if (err != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                          child: errorBox(),
                        ),
                      Expanded(
                        child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                            children: form(true, setD)),
                      ),
                    ]),
                  ),
                ),
              )
            : AlertDialog(
                title: Text(title),
                content: SizedBox(
                  width: 560,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: form(false, setD)),
                      ),
                    ),
                    if (err != null) errorBox(),
                  ]),
                ),
                actions: [
                  TextButton(
                      onPressed: busy ? null : () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  saveButton(ctx, setD),
                ],
              ),
        ),
      ),
    );
    // The form takes a few frames to close before its fields can go.
    Future.delayed(const Duration(milliseconds: 400), () {
      for (final t in [
        space, person, email, phone, city, country, website, instagram,
        message, notes
      ]) {
        t.dispose();
      }
    });
    if (ok != true || !mounted) return;
    final name = space.text.trim().isEmpty ? 'the contact' : space.text.trim();
    _snack(c == null ? 'Added: $name' : 'Saved: $name');
    try {
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this contact?'),
        content: DialogBody(child: Text(
            'Everything we have on ${c['space_name'] ?? c['email']} goes, '
            'including the messages. For a space that asked not to be '
            'written to, use Declined or Unsubscribed instead, so we '
            'remember.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _supabase.outreachDelete('${c['id']}');
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    }
  }

  /// What a conversation was about (migration 171), as shown on the
  /// card and offered in its menu.
  static const _topics = <(String, String)>[
    ('listing', 'Listing'),
    ('booking', 'Booking'),
    ('partnership', 'Partnership'),
    ('other', 'Other business'),
    ('not_a_fit', 'Removed or not a fit'),
    ('recommendation', 'User recommendation'),
  ];

  static String? _topicLabel(Object? t) {
    for (final x in _topics) {
      if (x.$1 == t) return x.$2;
    }
    return null;
  }

  Future<void> _pickTopic(Map<String, dynamic> c) async {
    final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
              title: Text('What was it about with '
                  '${c['space_name'] ?? 'this space'}?'),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                      'Other business and Removed or not a fit move the '
                      'card to Not for outreach, unless the space has '
                      'claimed or pays.',
                      style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
                ),
                for (final t in _topics)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, t.$1),
                    child: Row(children: [
                      Icon(
                          c['topic'] == t.$1
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                          color: Brand.inkMuted),
                      const SizedBox(width: 10),
                      Text(t.$2),
                    ]),
                  ),
              ],
            ));
    if (picked == null || picked == c['topic']) return;
    try {
      await _supabase.outreachSetTopic('${c['id']}', picked);
      if (!mounted) return;
      final aside = (picked == 'other' || picked == 'not_a_fit') &&
          c['stage'] != 'claimed' &&
          c['stage'] != 'verified';
      _snack(aside
          ? '${c['space_name'] ?? 'It'}: ${_topicLabel(picked)}. Moved to Not '
              'for outreach.'
          : '${c['space_name'] ?? 'It'}: ${_topicLabel(picked)}.');
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// Marks a line as a test, or takes the mark off (migration 149):
  /// one of us trying things out, left out of every count. For a
  /// claimed space the owner's address is what is marked, so the other
  /// spaces claimed with it follow.
  Future<void> _setTest(Map<String, dynamic> c) async {
    final on = c['is_test'] != true;
    try {
      final n = await _supabase.outreachSetTest('${c['id']}', on);
      if (!mounted) return;
      final name = '${c['space_name'] ?? c['email'] ?? 'This line'}';
      final more = n > 1 ? ' (and ${n - 1} more of the same owner)' : '';
      _snack(on
          ? '$name is marked as a test and left out of the counts$more. '
              'It is under Tests.'
          : '$name is no longer a test$more.');
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// Rows copied from a spreadsheet (or typed as lines) into contacts.
  /// With a header row the columns are read by name; without one each
  /// cell is recognised by what it looks like: an address, a link, an
  /// Instagram handle, and the first plain cell as the space's name.
  static List<Map<String, dynamic>> _rowsFromText(String raw) {
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];
    final sep = lines.any((l) => l.contains('\t'))
        ? '\t'
        : lines.where((l) => l.contains(';')).length > lines.length / 2
            ? ';'
            : ',';
    List<String> cells(String l) => l
        .split(sep)
        .map((c) => c.trim().replaceAll(RegExp(r'^"|"$'), '').trim())
        .toList();

    String? field(String header) {
      final h = header.toLowerCase().trim();
      if (h.contains('mail')) return 'email';
      if (h.contains('instagram') || h == 'ig') return 'instagram';
      if (h.contains('web') || h.contains('url') || h == 'site') return 'website';
      if (h.contains('phone') || h.contains('whatsapp') || h == 'tel') return 'phone';
      if (h.contains('country')) return 'country';
      if (h.contains('city') || h.contains('town') || h.contains('location')) {
        return 'city';
      }
      if (h.contains('note') || h.contains('comment')) return 'notes';
      if (h == 'type' || h == 'kind') return 'kind';
      if (h.contains('person') || h.contains('contact') || h.contains('owner') ||
          h.contains('your name') || h.contains('first name')) {
        return 'person_name';
      }
      if (h.contains('space') || h.contains('business') || h.contains('venue') ||
          h.contains('listing') || h.contains('cafe') || h.contains('name')) {
        return 'space_name';
      }
      return null;
    }

    final first = cells(lines.first);
    final headers = [for (final c in first) field(c)];
    // A header row is made of column labels, matched whole: "Workspace
    // Cafe, Mexico City" is a space, not a header, and reading it as one
    // would drop the first contact and scramble the rest.
    const labels = {
      'space', 'space name', 'name', 'business', 'business name', 'venue',
      'cafe', 'coworking', 'listing', 'email', 'e-mail', 'email address',
      'mail', 'city', 'town', 'location', 'country', 'website', 'web', 'url',
      'site', 'instagram', 'ig', 'phone', 'whatsapp', 'tel', 'notes', 'note',
      'comment', 'comments', 'type', 'kind', 'person', 'contact',
      'contact name', 'owner', 'your name', 'first name',
    };
    final labelled =
        first.where((c) => labels.contains(c.toLowerCase())).length;
    final hasHeader = !first.any((c) => c.contains('@')) &&
        (labelled >= 2 ||
            (first.length == 1 && labelled == 1 && lines.length > 1));

    final out = <Map<String, dynamic>>[];
    for (final line in lines.skip(hasHeader ? 1 : 0)) {
      final cs = cells(line);
      final row = <String, dynamic>{};
      if (hasHeader) {
        for (var i = 0; i < cs.length && i < headers.length; i++) {
          final f = headers.elementAt(i);
          final v = cs.elementAt(i);
          if (f != null && v.isNotEmpty && !row.containsKey(f)) row[f] = v;
        }
      } else {
        final plain = <String>[];
        for (final v in cs) {
          if (v.isEmpty) continue;
          final low = v.toLowerCase();
          if (v.contains('@') && v.contains('.') && !v.contains(' ') &&
              !v.startsWith('@')) {
            row.putIfAbsent('email', () => v);
          } else if (low.contains('instagram.com') || v.startsWith('@')) {
            row.putIfAbsent('instagram', () => v);
          } else if (low.startsWith('http') || low.startsWith('www.')) {
            row.putIfAbsent('website', () => v);
          } else {
            plain.add(v);
          }
        }
        const order = ['space_name', 'city', 'country', 'notes'];
        for (var i = 0; i < plain.length && i < order.length; i++) {
          row[order.elementAt(i)] = plain.elementAt(i);
        }
      }
      if ('${row['email'] ?? ''}'.isEmpty && '${row['space_name'] ?? ''}'.isEmpty) {
        continue;
      }
      out.add(row);
    }
    return out;
  }

  /// Contacts from the clipboard: the backlog file (copied whole), or
  /// rows copied from a spreadsheet. Read straight from the clipboard,
  /// so a long list never has to be pasted into a box, and people's
  /// details never go through the code repository.
  Future<void> _importClipboard() async {
    String text;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = (data?.text ?? '').trim();
    } catch (_) {
      text = '';
    }
    List<dynamic> list = [];
    bool fromSheet = false;
    if (text.startsWith('[')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is List) list = decoded;
      } catch (_) {}
    }
    // A file that starts like the backlog but does not read as one (cut
    // short while copying) is refused, not guessed at as rows.
    if (list.isEmpty &&
        text.isNotEmpty &&
        !text.startsWith('[') &&
        !text.startsWith('{')) {
      list = _rowsFromText(text);
      fromSheet = true;
    }
    if (list.isEmpty) {
      _snack(
          'Nothing to import on the clipboard. Copy the contacts file, or '
          'the rows of a spreadsheet (space, email, city), then press '
          'Import again.',
          bad: true);
      return;
    }
    if (!mounted) return;
    String source = 'prospect';
    String line(dynamic r) {
      final m = r is Map ? r : const {};
      return [
        '${m['space_name'] ?? ''}',
        '${m['email'] ?? ''}',
        '${m['city'] ?? ''}',
      ].where((x) => x.isNotEmpty).join(' · ');
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Import ${list.length} contacts?'),
          content: SizedBox(
            width: 480,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('The first few, as they were read:',
                      style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
                  const SizedBox(height: 6),
                  for (final r in list.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(line(r),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5)),
                    ),
                  if (fromSheet) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: source,
                      decoration: const InputDecoration(
                          labelText: 'These are',
                          border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(
                            value: 'prospect',
                            child: Text('Prospects: spaces we found')),
                        DropdownMenuItem(
                            value: 'email',
                            child: Text('Spaces that wrote to us')),
                        DropdownMenuItem(
                            value: 'listing',
                            child: Text('Spaces already listed')),
                      ],
                      onChanged: (v) => setD(() => source = v ?? source),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                      'Anyone already here is left as they are. Nothing is '
                      'sent.',
                      style: TextStyle(fontSize: 13)),
                ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Import')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (fromSheet) {
      list = [
        for (final r in list)
          {...Map<String, dynamic>.from(r as Map), 'source': source}
      ];
    }
    try {
      final r = await _supabase.outreachImport(list);
      final skipped = (r['skipped'] as num?)?.toInt() ?? 0;
      _snack('Read ${r['filed'] ?? 0} rows'
          '${skipped > 0 ? ', $skipped could not be filed (${r['first_problem']})' : ''}.');
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    }
  }

  /// Every unclaimed space on nomadwise.io becomes a contact in the
  /// Listed group. Nothing is sent; addresses we do not have yet are
  /// looked up from each space's own website over the following hours.
  Future<void> _addListed() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bring in the listed spaces?'),
        content: const DialogBody(child: Text(
            'Every space on nomadwise.io that nobody has claimed gets a '
            'card here, in the Listed group. Nothing is sent. Where we do '
            'not have an email address yet, the sync reads the space\'s own '
            'website for one over the next day.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Bring them in')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await _supabase.outreachAddListed();
      _snack('Added ${r['added'] ?? 0} listed spaces, '
          '${r['with_email'] ?? 0} with an email address already.');
      await _load();
    } catch (e) {
      _snack(_plain(e), bad: true);
    }
  }

  // -------------------------------------------------------------- reply

  /// What goes inside <body> of the designed email: the part a mail
  /// program keeps when it is pasted in.
  static String _htmlFragment(String doc) {
    final start = doc.indexOf('<body');
    final open = start < 0 ? -1 : doc.indexOf('>', start);
    final end = doc.lastIndexOf('</body>');
    if (open < 0 || end <= open) return doc;
    return doc.substring(open + 1, end);
  }

  /// A second message to a space we have written to is offered only
  /// when there is a sign of interest since: the claim page was opened
  /// after our message, they have not answered, and we have written
  /// once. It is due three days after our message (Jonathan, 14 Oct
  /// 2026: no follow-ups without activity, and a good gap after the
  /// first message). Migration 187 holds its words.
  static const _followUpGap = Duration(days: 3);
  ({bool interest, DateTime? due}) _followUp(Map<String, dynamic> c) {
    final out = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    final look = c['claim_look'] is Map
        ? DateTime.tryParse('${(c['claim_look'] as Map)['last_at'] ?? ''}')
        : null;
    final once = (num.tryParse('${c['message_count'] ?? 0}') ?? 0) <= 1;
    if (out == null ||
        look == null ||
        c['last_in_at'] != null ||
        !once ||
        look.isBefore(out)) {
      return (interest: false, due: null);
    }
    return (interest: true, due: out.add(_followUpGap));
  }

  /// When a follow-up may go, and the rule that says so; null when
  /// writing now is not a follow-up (never written to, they wrote
  /// last, a space that has claimed, a test line).
  ///
  /// Jonathan, 13 Nov 2026: "Can we grey out the follow up so that by
  /// default follow-ups are not allowed until a certain amount of time
  /// after specific comms. Whatever time frame you think is best."
  ///   - a date set on the space by hand ("Note and follow-up date",
  ///     "Still talking: follow up in a week") is the day;
  ///   - after our first message: a week, or three days when they have
  ///     opened their claim page since (his ruling of 14 Oct);
  ///   - after a second message or more of ours with no answer: two
  ///     weeks;
  ///   - after our answer to something they wrote: a week.
  /// Until that day every button that would write again is grey and
  /// names the day; pressing it explains, and "Write anyway" is there
  /// for the day he knows better.
  static const _gapFirst = Duration(days: 7);
  static const _gapAgain = Duration(days: 14);
  ({DateTime from, String rule})? _followFrom(Map<String, dynamic> c) {
    final out = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    final inAt = DateTime.tryParse('${c['last_in_at'] ?? ''}');
    if (out == null || (inAt != null && inAt.isAfter(out))) return null;
    if (c['is_test'] == true ||
        c['stage'] == 'claimed' ||
        c['stage'] == 'verified') {
      return null;
    }
    final byHand = DateTime.tryParse('${c['follow_up_on'] ?? ''}');
    if (byHand != null && byHand.isAfter(out)) {
      return (from: byHand, rule: 'the follow-up date set on this space');
    }
    if (inAt != null) {
      return (from: out.add(_gapFirst), rule: 'a week after our answer to them');
    }
    final once = (num.tryParse('${c['message_count'] ?? 0}') ?? 0) <= 1;
    if (!once) {
      return (
        from: out.add(_gapAgain),
        rule: 'two weeks after our last message, as we have written more than once'
      );
    }
    if (_followUp(c).interest) {
      return (
        from: out.add(_followUpGap),
        rule: 'three days after our first message, as they have opened '
            'their claim page since'
      );
    }
    return (from: out.add(_gapFirst), rule: 'a week after our first message');
  }

  /// The day a follow-up is held until, or null when one may go now.
  DateTime? _heldUntil(Map<String, dynamic> c) {
    final f = _followFrom(c);
    return f != null && f.from.isAfter(DateTime.now()) ? f.from : null;
  }

  static String _heldWord(DateTime till) =>
      'Follow up from ${DateFormat('d MMM').format(till.toLocal())}';
  static final ButtonStyle _heldFilled = FilledButton.styleFrom(
      backgroundColor: Brand.field, foregroundColor: Brand.inkMuted);
  static final ButtonStyle _heldPlain =
      TextButton.styleFrom(foregroundColor: Brand.inkMuted);

  /// True when writing to the line may go ahead: it is not a follow-up
  /// held for later, or the founder said "Write anyway".
  Future<bool> _followOk(Map<String, dynamic> c) async {
    final f = _followFrom(c);
    if (f == null || !f.from.isAfter(DateTime.now())) return true;
    final name =
        '${c['space_name'] ?? c['venue_name'] ?? c['email'] ?? 'this space'}';
    final out = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Too soon to follow up'),
        content: SizedBox(
          width: 440,
          child: Text(
              'We wrote to $name ${out == null ? 'not long ago' : _ago(out.toLocal())}. '
              'A follow-up is held until '
              '${DateFormat('EEE d MMM').format(f.from.toLocal())}: ${f.rule}.\n\n'
              'If they have written to you, press They replied and answer '
              'as usual.',
              style: const TextStyle(height: 1.45)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Write anyway')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Leave it')),
        ],
      ),
    );
    return ok == true;
  }

  // ------------------------------------------------- do they know us

  /// Whether the space knows Nomadwise already (migration 331): what
  /// one of us said on the card, and when nobody has, a guess from what
  /// the card holds, a booking or a partnership talk. Most of what we
  /// know about a space is in our inboxes, so the card's switch is what
  /// counts; the guess only saves a tap.
  static bool _knowsUs(Map<String, dynamic> c) {
    final said = c['knows_us'];
    if (said is bool) return said;
    return c['topic'] == 'booking' || c['topic'] == 'partnership';
  }

  /// They wrote last and we have not answered yet.
  static bool _awaitsUs(Map<String, dynamic> c) {
    final lastIn = DateTime.tryParse('${c['last_in_at'] ?? ''}');
    if (lastIn == null) return false;
    final lastOut = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    return lastOut == null || lastIn.isAfter(lastOut);
  }

  /// The email for a space that knows us. One we put on Premium
  /// ourselves, with no owner yet, is told so (migration 229).
  static String _weKnowKey(Map<String, dynamic> c) =>
      '${c['listing_tier'] ?? ''}' == 'verified' &&
              '${c['listing_owner_email'] ?? ''}'.trim().isEmpty
          ? 'reply_we_know_you_premium'
          : 'reply_we_know_you';

  /// The first hellos that come in two kinds, for a space that knows us
  /// and one that does not: the email window offers the switch on them.
  static const _helloKeys = {
    'invite_listed',
    'invite_new_page',
    'reply_we_know_you',
    'reply_we_know_you_premium',
  };

  /// Says on the card whether the space knows us (null: not said, the
  /// app guesses again).
  Future<bool> _setKnows(Map<String, dynamic> c, bool? knows,
      {bool quiet = false}) async {
    try {
      await _supabase.outreachUpdate('${c['id']}', {'knows_us': knows});
      c['knows_us'] = knows;
      if (!mounted) return true;
      if (!quiet) {
        _snack(knows == true
            ? '${c['space_name'] ?? 'It'}: knows us. Emails skip the introduction.'
            : '${c['space_name'] ?? 'It'}: does not know us yet. Emails say who we are.');
        await _load();
      }
      return true;
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
      return false;
    }
  }

  /// The WhatsApp (and Instagram, Facebook) words for a space: the
  /// follow-up after our message, the note for a stranger who opened
  /// the claim page, or the first hello to a space we put on the site
  /// that has not heard from us (migration 221).
  String _waKey(Map<String, dynamic> c) {
    if (_followUp(c).interest) return 'followup_after_ours_wa';
    if (c['claim_look'] is Map) return 'claim_looked_wa';
    if (c['last_out_at'] == null && c['last_in_at'] == null) {
      // A space that knows us is not told who we are (migration 331).
      if (_knowsUs(c) &&
          c['on_site'] == true &&
          _templates.any((t) => t['key'] == 'reply_we_know_you_wa')) {
        return 'reply_we_know_you_wa';
      }
      // A page of ours from the last weeks says "we have added you"; a
      // page listed a while says "now yours to manage" (migration 284).
      final newPage = (_newPages ?? const [])
          .any((p) => p['venue_id'] != null && p['venue_id'] == c['venue_id']);
      return newPage || c['on_site'] != true ? 'invite_new_page_wa' : 'invite_listed_wa';
    }
    return 'claim_looked_wa';
  }

  // ------------------------------------------------- business check

  static const _freeMail = [
    'gmail.', 'googlemail.', 'hotmail.', 'outlook.', 'live.', 'msn.',
    'yahoo.', 'ymail.', 'icloud.', 'me.com', 'mac.com', 'aol.',
    'proton.me', 'protonmail.', 'pm.me', 'gmx.', 'web.de', 'mail.ru',
    'yandex.', 'qq.com', '163.com', '126.com', 'zoho.', 'tutanota.',
  ];

  /// Whether an email address may get a first email without consent
  /// (GDPR: we only write cold to businesses; Jonathan, 25 Oct 2026):
  /// 'ok' (on the space's own website domain, or checked by one of us),
  /// 'no' (checked: not a business's), or 'check' (still to check).
  String _bizState(Map<String, dynamic> c) {
    final email = '${c['email'] ?? ''}'.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@')) return 'check';
    final b = _business['${c['id']}'];
    if (b != null && '${b['email'] ?? ''}' == email) {
      return b['ok'] == true ? 'ok' : 'no';
    }
    final domain = email.split('@').last;
    if (_freeMail.any((f) => domain.startsWith(f) || domain == f)) {
      return 'check';
    }
    final site = '${c['website'] ?? ''}'.trim().toLowerCase();
    final host = (Uri.tryParse(site.contains('://') ? site : 'https://$site')
                ?.host ??
            '')
        .replaceFirst(RegExp(r'^www\.'), '');
    if (host.isNotEmpty &&
        (host == domain ||
            host.endsWith('.$domain') ||
            domain.endsWith('.$host'))) {
      return 'ok';
    }
    return 'check';
  }

  Widget _bizChip(Map<String, dynamic> c) {
    final email = '${c['email'] ?? ''}'.trim();
    if (email.isEmpty) return const SizedBox.shrink();
    final st = _bizState(c);
    final (String words, Color bg, Color fg) = switch (st) {
      'ok' => ('Business address', Brand.successTint, Brand.success),
      'no' => ('Personal address: no email', Brand.accentTint, Brand.red),
      _ => ('Check it is a business', Brand.goldTint, Brand.goldTextDark),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: st == 'ok' && _business['${c['id']}'] == null
            ? null
            : () => _confirmBusiness(c),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration:
              BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
          child: Text(words,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ),
      ),
    );
  }

  /// Asks whether the address is a business's and keeps the answer.
  /// True when it is.
  Future<bool> _confirmBusiness(Map<String, dynamic> c) async {
    final email = '${c['email'] ?? ''}'.trim();
    final space = '${c['space_name'] ?? c['venue_name'] ?? 'this space'}';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Is this a business address?'),
              content: DialogBody(child: Text(
                  '$email for $space.\n\n'
                  'Under GDPR we only write to a business address without '
                  'their consent. Check it belongs to the business: on '
                  'their website, Google listing or social pages, and not '
                  'a person\'s own address.',
                  style: const TextStyle(height: 1.45))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Not a business')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Yes, a business')),
              ],
            ));
    if (ok == null) return false;
    try {
      await _supabase.outreachBusinessCheck('${c['id']}', ok);
      if (mounted) {
        setState(() {
          _business = {
            ..._business,
            '${c['id']}': {
              'email': email.toLowerCase(),
              'ok': ok,
              'at': DateTime.now().toIso8601String(),
            },
          };
        });
      }
    } catch (e) {
      _snack(_plain(e), bad: true);
      return false;
    }
    return ok;
  }

  /// Writes to a line. [template] is the one to open with, when the
  /// caller knows better than the guess below (To do, migration 225).
  Future<bool> _reply(Map<String, dynamic> c, {String? template}) async {
    if ('${c['email'] ?? ''}'.isEmpty) {
      _snack('No email address for this contact yet. Edit it first.', bad: true);
      return false;
    }
    // A follow-up too soon after our last message is held (13 Nov
    // 2026); a caller that names its template knows what it is sending.
    if (template == null && !await _followOk(c)) return false;
    if (!mounted) return false;
    // A first email to someone who has not written to us goes only to
    // a business address (GDPR). Replies to people who wrote are fine.
    if (c['last_in_at'] == null) {
      final st = _bizState(c);
      if (st == 'no') {
        _snack('This address was marked as personal, so no email. Use '
            'WhatsApp, Instagram or a business address instead.', bad: true);
        return false;
      }
      if (st == 'check' && !await _confirmBusiness(c)) {
        if (mounted && _bizState(c) == 'no') {
          _snack('Marked as a personal address, so no email. Use WhatsApp, '
              'Instagram or a business address instead.', bad: true);
        }
        return false;
      }
      if (!mounted) return false;
    }
    if (_templates.isEmpty) {
      try {
        _templates = await _supabase.outreachTemplates();
      } catch (e) {
        _snack(_plain(e), bad: true);
        return false;
      }
    }
    if (_templates.isEmpty) {
      _snack('No templates found.', bad: true);
      return false;
    }
    if (!mounted) return false;
    // The likeliest template first: already on the site, or not.
    final onSite = c['on_site'] == true;
    // Somebody looked at their claim page: the follow-up comes first.
    // (each in turn, down to the plain reply, if one is not there)
    // A space that has claimed gets the way into its Owner account,
    // not an invitation to claim (seen 7 Oct 2026 with Lisbon-Cowork).
    final theirOwn = (c['stage'] == 'claimed' || c['stage'] == 'verified') &&
        !(c['owner'] is Map && (c['owner'] as Map)['mine'] == false);
    // A space we know from a booking or a partnership talk is not
    // thanked for asking to be listed (migration 171).
    // A space that knows us is not told who we are (16 Nov 2026,
    // migration 331): said on the card, or guessed from a booking or
    // partnership talk. Something of theirs waiting for an answer is
    // answered first.
    final known = _knowsUs(c) && !_awaitsUs(c);
    // They wrote to us at some point and nothing is waiting: the plain
    // "thank you for getting in touch" is not it either.
    final wroteBefore = c['knows_us'] != false &&
        c['first_in_at'] != null &&
        !_awaitsUs(c);
    // Never written to and never wrote to us: a first hello, not a
    // reply. A page we approved has its own (migration 178).
    final cold = c['last_in_at'] == null &&
        c['last_out_at'] == null &&
        (c['source'] == 'listing' || c['source'] == 'prospect');
    final newPage = (_newPages ?? const [])
        .any((p) => p['venue_id'] != null && p['venue_id'] == c['venue_id']);
    String key = <String>[
      if (template != null) template,
      if (theirOwn) 'owner_account_how',
      if (known && onSite) _weKnowKey(c),
      if (c['signup'] is Map) 'signed_up',
      if (_followUp(c).interest) 'followup_after_ours',
      if (c['claim_look'] is Map) 'claim_looked',
      if (cold && onSite && newPage) 'invite_new_page',
      if (cold && onSite) 'invite_listed',
      if (wroteBefore && onSite) _weKnowKey(c),
      onSite ? 'reply_already_listed' : 'reply_listing',
    ].firstWhere((k) => _templates.any((t) => t['key'] == k),
        orElse: () => '');
    if (key.isEmpty) {
      key = '${_templates.firstWhere((t) => !'${t['key']}'.endsWith('_wa'), orElse: () => _templates.first)['key']}';
    }
    final subject = TextEditingController();
    final body = TextEditingController();
    bool force = false;
    bool loading = true;
    bool started = false;
    // True once the email is ready to send from our own inbox (handed
    // to the mail app, or its parts offered to copy): the dialog then
    // asks whether it was sent.
    bool drafted = false;
    // The link that hands the draft to the mail app, and the part
    // last put on the clipboard.
    Uri? draftUri;
    // The designed email (migration 186), copied so that pasting it into
    // Spark keeps the button and signature; null when it could not be
    // made, and then the plain text is copied.
    String? richHtml;
    bool richCopied = false;
    String? copied;
    // True when the draft was handed over with the whole email in it as
    // text (the designed copy was refused): nothing to paste.
    bool bodyInDraft = false;
    // Spark on Windows cannot take an email link (Readdle: "you cannot
    // currently set Spark as your default email client"), so there the
    // parts are copied over by hand and no link is fired at whatever
    // other mail app Windows has (Jonathan, 7 Oct 2026: "this open in
    // mail app didn't do anything").
    final onWindows = defaultTargetPlatform == TargetPlatform.windows;
    String unsubLink = '';
    String? problem;
    // Why this email would be refused when sent, in the database's own
    // words (it does not point at the space's page; migrations 304 and
    // 308), shown as a note above the subject.
    String? pageNote;
    // The template was picked for the line, not by hand: the database
    // may say a better one (a space with several locations) once.
    var autoPicked = true;
    final lastOut = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    final recent = lastOut != null &&
        DateTime.now().difference(lastOut).inDays < 30;

    // [open] says whether the dialog is still on screen, so nothing is
    // redrawn after Cancel.
    bool open = true;
    Future<void> fill(String k, void Function(void Function()) setD) async {
      if (!open) return;
      setD(() {
        loading = true;
        problem = null;
      });
      try {
        final p = await _supabase.outreachPreview('${c['id']}', k);
        subject.text = '${p['subject'] ?? ''}';
        body.text = '${p['body'] ?? ''}';
        unsubLink = '${p['unsubscribe_link'] ?? ''}';
        final note = '${p['problem'] ?? ''}'.trim();
        pageNote = note.isEmpty ? null : note;
        // A space with several locations has an email of its own
        // (Jonathan, 10 Nov 2026, on WORX: "this template could be
        // better. the claim link looks dodgy").
        final better = '${p['suggest'] ?? ''}';
        if (autoPicked &&
            better.isNotEmpty &&
            better != k &&
            _templates.any((t) => t['key'] == better)) {
          autoPicked = false;
          key = better;
          await fill(better, setD);
          return;
        }
        autoPicked = false;
      } catch (e) {
        problem = _plain(e);
      }
      if (open) setD(() => loading = false);
    }

    // "They know us already", flipped in this window: said on the card,
    // and the other kind of first hello is put in.
    Future<void> knows(bool v, void Function(void Function()) setD) async {
      if (!await _setKnows(c, v, quiet: true)) return;
      if (!open) return;
      final k = v
          ? _weKnowKey(c)
          : (newPage ? 'invite_new_page' : 'invite_listed');
      if (!_templates.any((t) => t['key'] == k)) return;
      key = k;
      await fill(k, setD);
    }

    // The email as it leaves from our own inbox: the same words, with
    // the unsubscribe line the Postmark route adds by itself.
    String ownInboxBody() {
      final b = body.text.trimRight();
      if (b.contains('?unsubscribe=') || unsubLink.isEmpty) return b;
      return '$b\n\nIf you would rather not hear from us again: $unsubLink';
    }

    // The same email as it goes into Spark: whole, with the name and
    // role under "Kind regards," and the unsubscribe line last. From
    // 31 Oct to 12 Nov 2026 the name and role were left off for Spark's
    // own signature to follow ("it shouldn't include my signature if
    // I'm going to copy and paste it into spark"); but Spark puts its
    // signature under everything, so the unsubscribe line came between
    // "Kind regards," and the name, and with no Spark signature the
    // email ended at "Kind regards," (Jonathan, 13 Nov 2026: "it misses
    // out the end and the unsubscribe is above the default spark
    // signature"). So the email carries the agreed signature itself
    // (migration 327) and Spark's is set to "No signature".
    String pasteBody() => ownInboxBody();

    // Gets the email ready to be sent from our own mailbox by hand.
    // Where the computer's mail app can take a link (a Mac with Spark
    // as its default), the draft opens there; on Windows the address,
    // subject and text are offered to copy into Spark. The full text
    // also goes on the clipboard.
    Future<void> openDraft(void Function(void Function()) setD) async {
      setD(() {
        loading = true;
        problem = null;
      });
      try {
        // The same checks the other route makes in the database.
        final leftover = RegExp(r'\{[a-z_]+\}').firstMatch(body.text);
        final String? stop = subject.text.trim().isEmpty ||
                body.text.trim().isEmpty
            ? 'Subject and email are both needed.'
            : leftover != null
                ? 'The email still has a placeholder in it: ${leftover.group(0)}'
                : unsubLink.isEmpty && !body.text.contains('?unsubscribe=')
                    ? 'Pick the template again: the unsubscribe link did '
                        'not load.'
                    : null;
        if (stop != null) {
          if (open) {
            setD(() {
              loading = false;
              problem = stop;
            });
          }
          return;
        }
        final why = await _supabase.outreachCanSend('${c['id']}', force: force);
        if (why.isNotEmpty) {
          if (open) {
            setD(() {
              loading = false;
              problem = why;
            });
          }
          return;
        }
        // The whole email, signature and unsubscribe line included
        // (see pasteBody).
        final text = pasteBody();
        // The designed version first (Jonathan, 10 Oct 2026: Spark
        // showed the bare text, long links and no button); a browser
        // may refuse it, and then the plain text is copied. The draft
        // still opens, and the copy buttons are there.
        richHtml = await _supabase.outreachEmailHtml(text);
        richCopied = false;
        if (richHtml != null) {
          richCopied = await rich.copyRich(_htmlFragment(richHtml!), text);
        }
        if (richCopied) {
          copied = 'email';
        } else {
          try {
            await Clipboard.setData(ClipboardData(text: text));
            copied = 'email';
          } catch (_) {}
        }
        // Windows drops a link much over 2,000 characters without a
        // word, so there a long email goes over with its address and
        // subject only (for the "try this computer's mail app" button).
        // A copy to the shared inbox, so both founders see what went
        // out (the Round 1 plan of 8 Nov; Jonathan was adding it by
        // hand on each draft: "Added spaces@", 13 Nov 2026).
        final head = 'mailto:${c['email']}'
            '?subject=${Uri.encodeComponent(subject.text.trim())}'
            '&bcc=${Uri.encodeComponent('spaces@nomadwise.io')}';
        final full = '$head&body='
            '${Uri.encodeComponent(text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'))}';
        // With the designed email on the clipboard, the draft opens with
        // its address and subject only, for the email to be pasted in.
        // The same on a phone. For an hour on 13 Nov 2026 a phone's
        // draft carried the whole email as text, so nothing had to be
        // pasted; Jonathan, on seeing it: "Try again this looks not
        // good" (bare text, long links, and Spark's own signature under
        // ours). A mail app takes a designed email only by pasting.
        final withBody = !(richCopied || (onWindows && full.length > 1800));
        final uri = Uri.tryParse(withBody ? full : head);
        bodyInDraft = withBody && !onWindows;
        draftUri = uri;
        if (!onWindows && uri != null) {
          // The page cannot tell whether a mail app took the link, so
          // the next step also says what to do when nothing opened.
          try {
            await launchUrl(uri);
          } catch (_) {}
        }
        if (open) {
          setD(() {
            loading = false;
            drafted = true;
          });
        }
      } catch (e) {
        if (open) {
          setD(() {
            loading = false;
            problem = _plain(e);
          });
        }
      }
    }

    final sent = await showDialog<bool>(
      context: context,
      // Closed only by its buttons, so a send in flight is never lost.
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          if (!started) {
            started = true;
            // After this frame: the first fill redraws the dialog, which
            // cannot happen while it is being built.
            WidgetsBinding.instance
                .addPostFrameCallback((_) => fill(key, setD));
          }
          // On a phone (Jonathan, 9 Oct 2026: "Could look better on
          // mobile"): the box uses the screen's width, the email grows
          // to its full length, Cancel is the cross at the top and the
          // two ways to send sit side by side.
          final phone = MediaQuery.of(ctx).size.width < 600;
          final who = '${c['person_name'] ?? c['space_name'] ?? c['email']}';
          // Never written to and never wrote to us: a first email.
          final first = c['last_in_at'] == null && c['last_out_at'] == null;
          final title = first ? 'Write to $who' : 'Reply to $who';

          Future<void> sendHere() async {
            setD(() {
              loading = true;
              problem = null;
            });
            try {
              await _supabase.outreachSend('${c['id']}', subject.text, body.text,
                  templateKey: key, force: force);
              if (open && ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (!open) return;
              setD(() {
                loading = false;
                problem = _plain(e);
              });
            }
          }

          Future<void> logSent() async {
            setD(() {
              loading = true;
              problem = null;
            });
            try {
              await _supabase.outreachLogSent(
                  '${c['id']}', subject.text, ownInboxBody(),
                  templateKey: key, force: force);
              if (open && ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (!open) return;
              setD(() {
                loading = false;
                problem = _plain(e);
              });
            }
          }

          // The two buttons at the foot, side by side and the same width
          // on a phone.
          Widget pair(Widget a, Widget b) => Row(children: [
                Expanded(child: a),
                const SizedBox(width: 8),
                Expanded(child: b),
              ]);

          return AlertDialog(
            insetPadding: phone
                ? const EdgeInsets.symmetric(horizontal: 8, vertical: 16)
                : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            titlePadding: phone
                ? const EdgeInsets.fromLTRB(18, 14, 6, 0)
                : const EdgeInsets.fromLTRB(24, 24, 12, 0),
            contentPadding: phone
                ? const EdgeInsets.fromLTRB(18, 12, 18, 0)
                : const EdgeInsets.fromLTRB(24, 16, 24, 0),
            actionsPadding: phone
                ? const EdgeInsets.fromLTRB(18, 12, 18, 16)
                : const EdgeInsets.fromLTRB(24, 12, 24, 20),
            title: Row(children: [
              Expanded(
                  child: Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: phone ? 19 : 22,
                          fontWeight: FontWeight.w800))),
              if (phone && !drafted)
                IconButton(
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.pop(ctx, false),
                    icon: const Icon(Icons.close)),
            ]),
            content: SizedBox(
              width: 640,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    const Text('To: ', style: TextStyle(color: Brand.inkSecondary)),
                    Expanded(
                        child: Text('${c['email']}',
                            style: const TextStyle(fontWeight: FontWeight.w600))),
                  ]),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: key,
                    // the name is cut with dots, not under the arrow
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Template', border: OutlineInputBorder()),
                    items: [
                      // (the WhatsApp words are not an email)
                      for (final t in _templates)
                        if (!'${t['key']}'.endsWith('_wa'))
                          DropdownMenuItem(
                              value: '${t['key']}',
                              child: Text('${t['name']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)),
                    ],
                    // Once the draft is open the words are fixed, so
                    // what is recorded is what was sent.
                    onChanged: drafted
                        ? null
                        : (k) {
                            if (k == null) return;
                            key = k;
                            fill(k, setD);
                          },
                  ),
                  // The first hello comes in two kinds (migration 331):
                  // one tap says the space knows us, on its card too,
                  // and puts the other kind in.
                  if (!drafted && onSite && _helloKeys.contains(key))
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: loading
                          ? null
                          : () => knows(
                              !key.startsWith('reply_we_know_you'), setD),
                      child: Row(children: [
                        Switch(
                            value: key.startsWith('reply_we_know_you'),
                            onChanged: loading ? null : (v) => knows(v, setD)),
                        const SizedBox(width: 6),
                        const Expanded(
                            child: Text('They know us already (no introduction)',
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  if (pageNote != null && !loading)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                          color: Brand.goldTint,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text(pageNote!,
                          style: const TextStyle(
                              fontSize: 12.5, height: 1.4, color: Brand.goldTextDark)),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                      controller: subject,
                      readOnly: drafted,
                      // a long subject wraps instead of running off;
                      // Enter still moves on (no line break in a subject)
                      minLines: 1,
                      maxLines: 3,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                          labelText: 'Subject', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(
                      controller: body,
                      readOnly: drafted,
                      // On a phone the whole email shows and the box
                      // scrolls; on a computer it keeps its own scroll.
                      minLines: phone ? 8 : 10,
                      maxLines: phone ? null : 16,
                      style: const TextStyle(fontSize: 13.5, height: 1.4),
                      decoration: const InputDecoration(
                          labelText: 'Email', border: OutlineInputBorder())),
                  if (recent)
                    CheckboxListTile(
                      value: force,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                          'We wrote to them on ${_when(c['last_out_at'])}. Send anyway.',
                          style: const TextStyle(fontSize: 13)),
                      onChanged: (v) => setD(() => force = v == true),
                    ),
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(problem!,
                          style: const TextStyle(color: Brand.red, fontSize: 13)),
                    ),
                  const SizedBox(height: 6),
                  if (drafted)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: Brand.goldTint,
                          borderRadius: BorderRadius.circular(8)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                onWindows
                                    ? 'Spark on Windows cannot be handed an '
                                        'email from a web page, so copy it '
                                        'over: start a new email in Spark, '
                                        'then use the three buttons below '
                                        'and paste each part. '
                                        '${richCopied ? 'The email is copied with its design (the button and the signature): click in the body of the new email and press Ctrl+V. ' : ''}'
                                        'Send it there, then come back and '
                                        'press "I sent it" so the card '
                                        'moves on.'
                                    : bodyInDraft
                                        ? 'Your mail app should now be open '
                                            'with the whole email. Send it '
                                            'from jonathan@nomadwise.io, '
                                            'with Spark\'s own signature set '
                                            'to "No signature" (the email '
                                            'ends with yours). Then come '
                                            'back and press "I sent it" so '
                                            'the card moves on.'
                                        : richCopied
                                            ? 'Your mail app should now be '
                                                'open with the address and '
                                                'subject. The email is copied '
                                                'with its design (the button '
                                                'and your signature): tap or '
                                                'click in the body and paste '
                                                'it. Send it from '
                                                'jonathan@nomadwise.io, with '
                                                'Spark\'s own signature set to '
                                                '"No signature" so yours is '
                                                'not there twice. Then come '
                                                'back and press "I sent it" '
                                                'so the card moves on.'
                                            : 'Your mail app should now be '
                                                'open with the draft. Send '
                                                'it from '
                                                'jonathan@nomadwise.io, with '
                                                'Spark\'s own signature set to '
                                                '"No signature". Then come '
                                                'back and press "I sent it" '
                                                'so the card moves on.',
                                style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: Brand.goldTextDark)),
                            const SizedBox(height: 6),
                            Wrap(spacing: 4, children: [
                              for (final part in <(String, String)>[
                                ('address', '${c['email']}'),
                                ('subject', subject.text.trim()),
                                ('email', pasteBody()),
                              ])
                                TextButton.icon(
                                    onPressed: () async {
                                      try {
                                        // the email with its design when
                                        // the browser allows it
                                        final h = richHtml;
                                        final done = part.$1 == 'email' &&
                                            h != null &&
                                            await rich.copyRich(
                                                _htmlFragment(h), part.$2);
                                        if (!done) {
                                          await Clipboard.setData(
                                              ClipboardData(text: part.$2));
                                        }
                                        if (open) {
                                          setD(() {
                                            copied = part.$1;
                                            problem = null;
                                          });
                                        }
                                      } catch (_) {
                                        if (open) {
                                          setD(() => problem =
                                              'The browser did not allow '
                                              'the copy. Select the text '
                                              'above and copy it by hand.');
                                        }
                                      }
                                    },
                                    icon: Icon(
                                        copied == part.$1
                                            ? Icons.check
                                            : Icons.copy,
                                        size: 16),
                                    label: Text(copied == part.$1
                                        ? 'Copied the ${part.$1}'
                                        : 'Copy the ${part.$1}')),
                              if (draftUri != null)
                                TextButton(
                                    onPressed: () {
                                      final u = draftUri;
                                      if (u != null) {
                                        launchUrl(u)
                                            .catchError((_) => false);
                                      }
                                    },
                                    child: Text(onWindows
                                        ? 'Try this computer\'s mail app'
                                        : 'Nothing opened? Try again')),
                            ]),
                            if (!onWindows)
                              const Text(
                                  'If nothing opens, this computer has no '
                                  'mail app set for email links. On a Mac: '
                                  'Spark, Settings, General, "Make '
                                  'default". Until then, copy the three '
                                  'parts into a new email.',
                                  style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: Brand.goldTextDark)),
                          ]),
                    )
                  else
                    Text(
                        'Two ways to send. "${phone ? 'My own inbox' : 'From my own inbox'}" gets the '
                        'email ready to send by hand from Spark: use it '
                        'for invitations to spaces that have not written '
                        'to us. "Send from here" goes out at once from '
                        'jonathan@nomadwise.io, with a copy and any reply '
                        'to spaces@nomadwise.io: use it to answer someone who '
                        'wrote. Either way an unsubscribe line is added if '
                        'the email has none.',
                        style: const TextStyle(
                            fontSize: 12, height: 1.4, color: Brand.inkMuted)),
                ]),
              ),
            ),
            actions: drafted
                ? [
                    if (phone)
                      pair(
                          OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 46)),
                              child: const Text('Not sent')),
                          FilledButton(
                              onPressed: loading ? null : logSent,
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 46)),
                              child: Text(loading ? 'One moment' : 'I sent it')))
                    else ...[
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Not sent')),
                      FilledButton(
                          onPressed: loading ? null : logSent,
                          child: Text(loading ? 'One moment' : 'I sent it')),
                    ],
                  ]
                : [
                    if (phone)
                      pair(
                          OutlinedButton(
                              onPressed: loading ? null : () => openDraft(setD),
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 46),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8)),
                              child: const Text('My own inbox',
                                  textAlign: TextAlign.center)),
                          FilledButton(
                              onPressed: loading ? null : sendHere,
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 46),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8)),
                              child: Text(
                                  loading ? 'One moment' : 'Send from here',
                                  textAlign: TextAlign.center)))
                    else ...[
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      OutlinedButton(
                          onPressed: loading ? null : () => openDraft(setD),
                          child: const Text('From my own inbox')),
                      FilledButton(
                        onPressed: loading ? null : sendHere,
                        child: Text(loading ? 'One moment' : 'Send from here'),
                      ),
                    ],
                  ],
          );
        },
      ),
    );
    open = false;
    if (sent == true) {
      _snack(drafted
          ? 'Recorded as sent to ${c['email']}.'
          : 'Sent to ${c['email']}.');
      await _load();
    }
    return sent == true;
  }

  /// What a template can have filled in for it, with a word on each.
  static const _placeholders = <(String, String)>[
    ('{first_name}', 'their first name, or "there"'),
    ('{space}', 'the space\'s name'),
    ('{city}', 'its city'),
    ('{claim_link}', 'the claim form, opened on their space'),
    ('{page_link}', 'their page on nomadwise.io'),
    ('{price_words}', 'the Premium price for their country'),
    ('{unsubscribe_link}', 'the link that stops our emails'),
    // (migration 183: an email closes "Kind regards, Jonathan Heavens,
    // Cofounder - Nomadwise.io"; a WhatsApp message keeps the short one)
    ('{signoff}', 'Kind regards, Jonathan Heavens, Cofounder'),
  ];

  /// The templates: every one listed with its subject, each editable,
  /// and a button for a new one. The list comes back after each save,
  /// so several can be changed in one go.
  Future<void> _editTemplates() async {
    while (mounted) {
      try {
        _templates = await _supabase.outreachTemplates();
      } catch (e) {
        _snack(_plain(e), bad: true);
        return;
      }
      if (!mounted) return;
      final picked = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Templates'),
          contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final t in _templates)
                  ListTile(
                    title: Text('${t['name']}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${t['subject'] ?? ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.edit_outlined, size: 20),
                    onTap: () => Navigator.pop(ctx, t),
                  ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                      'Tap a template to change its name, subject or words. '
                      'New ones appear in the Reply box straight away.',
                      style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
            FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, <String, dynamic>{}),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New template')),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      await _editTemplate(picked.isEmpty ? null : picked);
    }
  }

  /// One template in the editor. [t] null means a new one. Saving
  /// happens inside the box, so a refused save (an unknown placeholder,
  /// say) keeps what was typed.
  Future<void> _editTemplate(Map<String, dynamic>? t) async {
    final name = TextEditingController(text: '${t?['name'] ?? ''}');
    final subject = TextEditingController(text: '${t?['subject'] ?? ''}');
    final body = TextEditingController(
        text: t == null
            ? 'Hi {first_name},\n\n\n\n{signoff}'
            : '${t['body'] ?? ''}');
    bool saving = false;
    bool open = true;
    String? problem;

    // Puts a placeholder where the cursor last was in the email.
    void insert(String token) {
      final text = body.text;
      final sel = body.selection;
      final start = sel.isValid ? sel.start : text.length;
      final end = sel.isValid ? sel.end : text.length;
      body.value = TextEditingValue(
        text: text.replaceRange(start, end, token),
        selection: TextSelection.collapsed(offset: start + token.length),
      );
    }

    final done = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(t == null ? 'New template' : 'Edit template'),
          content: SizedBox(
            width: 680,
            height: 600,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                      controller: name,
                      autofocus: t == null,
                      decoration: const InputDecoration(
                          labelText: 'Name (only we see this)',
                          hintText: 'Prospect: first hello',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(
                      controller: subject,
                      decoration: const InputDecoration(
                          labelText: 'Subject',
                          hintText: 'Listing {space} on Nomadwise',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  const Text('Tap to put one in the email, where the cursor is:',
                      style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final ph in _placeholders)
                      Tooltip(
                        message: ph.$2,
                        child: ActionChip(
                          label: Text(ph.$1,
                              style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => insert(ph.$1),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  Expanded(
                    child: TextField(
                        controller: body,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        style: const TextStyle(fontSize: 13.5, height: 1.4),
                        decoration: const InputDecoration(
                            labelText: 'Email',
                            alignLabelWithHint: true,
                            border: OutlineInputBorder())),
                  ),
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(problem!,
                          style:
                              const TextStyle(color: Brand.red, fontSize: 13)),
                    ),
                  const SizedBox(height: 6),
                  const Text(
                      'House rules: no em dashes, no promised times, prices '
                      'with their symbol, "Owner account" never "members '
                      'area". An unsubscribe line is added when an email is '
                      'sent if the template has none.',
                      style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
                ]),
          ),
          actions: [
            if (t != null)
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        final sure = await showDialog<bool>(
                          context: ctx,
                          builder: (c2) => AlertDialog(
                            title: const Text('Delete this template?'),
                            content: DialogBody(child: Text(
                                '"${t['name']}" goes for good. Emails already '
                                'sent with it stay in each space\'s history.')),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(c2, false),
                                  child: const Text('Keep')),
                              FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: Brand.red),
                                  onPressed: () => Navigator.pop(c2, true),
                                  child: const Text('Delete')),
                            ],
                          ),
                        );
                        if (sure != true || !open) return;
                        setD(() {
                          saving = true;
                          problem = null;
                        });
                        try {
                          await _supabase.outreachDeleteTemplate('${t['key']}');
                          if (open && ctx.mounted) Navigator.pop(ctx, 'deleted');
                        } catch (e) {
                          if (!open || !ctx.mounted) return;
                          setD(() {
                            saving = false;
                            problem = _plain(e);
                          });
                        }
                      },
                child: const Text('Delete', style: TextStyle(color: Brand.red)),
              ),
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setD(() {
                        saving = true;
                        problem = null;
                      });
                      try {
                        await _supabase.outreachUpsertTemplate(
                            key: t == null ? null : '${t['key']}',
                            name: name.text,
                            subject: subject.text,
                            body: body.text);
                        if (open && ctx.mounted) Navigator.pop(ctx, 'saved');
                      } catch (e) {
                        if (!open || !ctx.mounted) return;
                        setD(() {
                          saving = false;
                          problem = _plain(e);
                        });
                      }
                    },
              child: Text(saving ? 'One moment' : 'Save'),
            ),
          ],
        ),
      ),
    );
    open = false;
    if (done == 'saved') _snack('Template saved.');
    if (done == 'deleted') _snack('Template deleted.');
  }

  // ------------------------------------------------------------ the path
  // (migration 148, Jonathan 6 Oct 2026) Outreach as steps: where the
  // spaces stand before they claim and after, and what can be done
  // next on each step. Tapping a step shows its spaces below.

  /// Reaching them: key, words, what to do next.
  static const _reachSteps = <(String, String, String)>[
    (
      'no_email',
      'No address yet',
      'The nightly sync reads each space\'s own website for an address. '
          'Until it finds one, the ways in are their Instagram or the '
          'contact form on their site.'
    ),
    (
      'ready',
      'Ready to write to',
      'We hold an address and have sent nothing. Next: the first email.'
    ),
    (
      'waiting',
      'Written to, waiting',
      'We wrote and they have not answered. Next: a follow-up date on '
          'the ones worth a second try.'
    ),
    (
      'follow_up',
      'Follow-up due',
      'The date set for them has come. Next: write again, or mark Not now.'
    ),
    (
      'replied',
      'They wrote back: answer them',
      'They answered. Next: reply, and point them to claiming their page.'
    ),
    (
      'claim_looked',
      'Looked at the claim page',
      'A real sign the owner is interested: they began the claim form, or '
          'looked at the claim page from near the space on a normal '
          'connection, and we have never written. Data-centre (bot) and '
          'far-away looks never count, and a look alone never brings back '
          'a space we already wrote to. Next: one friendly note about their '
          'page. The words never say we saw them looking.'
    ),
  ];

  /// Once they have claimed: key, words, what to do next, then the
  /// spaces stuck before the next step: key, words, what to do.
  static const _ownerSteps = <(String, String, String, String, String, String)>[
    (
      'claimed',
      'Claimed their page',
      'Spaces whose owner claimed the page themselves, or has been in '
          'their Owner account.',
      'not_opened',
      'not signed in yet',
      'They claimed and never came back. Next: a short note that their '
          'Owner account is there, and the one thing worth doing in it.'
    ),
    (
      'opened',
      'Signed in to their Owner account',
      'They have been in at least once.',
      'opened_only',
      'changed nothing',
      'They looked and left. Next: point them at one thing to fill in '
          '(photos, prices or opening hours).'
    ),
    (
      'used',
      'Used it',
      'They changed their page, answered a question or voted on an '
          'idea. These are the likeliest to go for Premium. Next: tell them '
          'what Premium adds.',
      '',
      '',
      ''
    ),
    (
      'looked',
      'Looked at Premium',
      'They opened the payment step and did not finish. Next: ask what '
          'held them back.',
      '',
      '',
      ''
    ),
    (
      'verified',
      'On Premium',
      'On the Premium plan. Next: keep them, and ask what they would '
          'like added.',
      '',
      '',
      ''
    ),
  ];

  int _pathN(String band, String key) {
    final b = _path?[band];
    return b is Map ? ((b[key] as num?)?.toInt() ?? 0) : 0;
  }

  /// The words and the next step for the step now showing.
  (String, String) _stepWords(String key) {
    for (final s in _reachSteps) {
      if (s.$1 == key) return (s.$2, s.$3);
    }
    for (final s in _ownerSteps) {
      if (s.$1 == key) return (s.$2, s.$3);
      if (s.$4 == key) return ('${s.$2}, ${s.$5}', s.$6);
    }
    if (key == 'ours') {
      return (
        'Set up by us, not claimed yet',
        'We put these on Premium ourselves, or put the owner on for them: '
            'booking partners, and spaces that paid for a listing the old '
            'way. Nobody there has claimed the page or been in the Owner '
            'account. Next: write to say their Owner account is ready, and '
            'how to get in.'
      );
    }
    if (key == 'form_begun') {
      return (
        'Began the claim form and stopped',
        'Someone began claiming the space, typed an address, and left '
            'before the end. They got one reminder by itself the next '
            'morning. Next: a personal note. "Use that address" on the '
            'card puts the address they typed on the line.'
      );
    }
    if (key == 'signed_up') {
      return (
        'Made an account on the map, did not claim',
        'An account was made on Nomad Maps whose name or address '
            'matches the space. It can be the owner or someone who works '
            'there. Next: tell them the space has a page and that '
            'claiming it is free. "Use that address" puts the account\'s '
            'address on the line.'
      );
    }
    if (key == 'stepped_off') {
      return (
        'Stepped off',
        'Not now, Declined, Unsubscribed, or the address bounced. '
            'Nothing to send; a Not now with a follow-up date comes back '
            'by itself.'
      );
    }
    return (key, '');
  }

  /// The lines marked as tests, and nothing else.
  void _showTests() {
    setState(() {
      _stage = 'tests';
      _group = '';
      _step = null;
      _rows = null;
    });
    _load();
  }

  void _showStep(String? key) {
    setState(() {
      _step = key;
      // A step is counted over everyone, so the group goes back to
      // Everyone and the chips keep telling the truth.
      if (key != null) _group = '';
      _rows = null;
    });
    _load();
  }

  Widget _pathRow(String key, String words, int n, int most, Color colour,
      {String stuckKey = '', String stuckWords = '', int stuckN = 0}) {
    final on = _step == key;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _showStep(on ? null : key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
            color: on ? Brand.accentTint : null,
            borderRadius: BorderRadius.circular(8)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 46,
            child: Text('$n',
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 18,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: n == 0 ? Brand.inkMuted : Brand.ink)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(words,
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: most <= 0 ? 0 : (n / most).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Brand.field,
                      valueColor: AlwaysStoppedAnimation<Color>(colour),
                    ),
                  ),
                  if (stuckKey.isNotEmpty && stuckN > 0)
                    InkWell(
                      onTap: () =>
                          _showStep(_step == stuckKey ? null : stuckKey),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('$stuckN $stuckWords',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: _step == stuckKey
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: Brand.accent,
                                decoration: TextDecoration.underline)),
                      ),
                    ),
                ]),
          ),
        ]),
      ),
    );
  }

  Widget _pathBand(String title, List<Widget> rows) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Text(title.toUpperCase(),
                  style: const TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800,
                      color: Brand.inkMuted)),
            ),
            ...rows,
          ]);

  Widget _pathCard() {
    final p = _path;
    if (p == null) return _noNumbers();
    final reachMost = [
      for (final s in _reachSteps) _pathN('reach', s.$1)
    ].fold<int>(0, (a, b) => a > b ? a : b);
    final claimed = _pathN('owners', 'claimed');
    final off = _pathN('reach', 'stepped_off');
    final ours = _pathN('owners', 'ours');
    final paying = (p['paying'] as num?)?.toInt();
    final tests = (p['tests'] as num?)?.toInt() ?? 0;
    final since = _when(p['visits_since']);

    final reach = _pathBand('Reaching them', [
      for (final s in _reachSteps)
        _pathRow(s.$1, s.$2, _pathN('reach', s.$1), reachMost, Brand.logoNavy),
      if (off > 0)
        Padding(
          padding: const EdgeInsets.only(left: 66, right: 8),
          child: InkWell(
            onTap: () =>
                _showStep(_step == 'stepped_off' ? null : 'stepped_off'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('$off stepped off',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _step == 'stepped_off'
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: Brand.inkSecondary,
                      decoration: TextDecoration.underline)),
            ),
          ),
        ),
    ]);
    final owners = _pathBand('Once they have claimed', [
      for (final s in _ownerSteps)
        _pathRow(s.$1, s.$2, _pathN('owners', s.$1), claimed, Brand.success,
            stuckKey: s.$4,
            stuckWords: s.$5,
            stuckN: s.$4.isEmpty ? 0 : _pathN('owners', s.$4)),
      // Verified by us, or an owner we put on: not claimed, so not in
      // the steps above. The ones to invite.
      if (ours > 0)
        Padding(
          padding: const EdgeInsets.only(left: 66, right: 8),
          child: InkWell(
            onTap: () => _showStep(_step == 'ours' ? null : 'ours'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('$ours set up by us, not claimed yet',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _step == 'ours'
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: Brand.inkSecondary,
                      decoration: TextDecoration.underline)),
            ),
          ),
        ),
      if (paying != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(66, 4, 8, 0),
          child: Text('$paying paying through Stripe (the Money card)',
              style: const TextStyle(
                  fontSize: 12.5, color: Brand.inkSecondary)),
        ),
    ]);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 8),
          const Expanded(
            child: Text('The path',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          ),
          TextButton(
              onPressed: () => setState(() => _pathOpen = !_pathOpen),
              child: Text(_pathOpen ? 'Hide' : 'Show')),
        ]),
        if (_pathOpen) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Text(
                'Where the spaces stand, step by step. Tap a step to see '
                'its spaces and what can be done next.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
          ),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 620
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Expanded(child: reach),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 26, 4, 0),
                          child: Icon(Icons.arrow_forward_rounded,
                              size: 18, color: Brand.inkMuted),
                        ),
                        Expanded(child: owners),
                      ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        reach,
                        const Padding(
                          padding: EdgeInsets.fromLTRB(8, 8, 8, 8),
                          child: Icon(Icons.arrow_downward_rounded,
                              size: 18, color: Brand.inkMuted),
                        ),
                        owners,
                      ]),
          ),
          if (tests > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: InkWell(
                onTap: _showTests,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                      '$tests ${tests == 1 ? 'line' : 'lines'} marked as '
                      '${tests == 1 ? 'a test' : 'tests'} (one of us), left '
                      'out of these numbers',
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: Brand.goldTextDark,
                          decoration: TextDecoration.underline)),
                ),
              ),
            ),
          if (since.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Text(
                  'Openings of the Owner account are counted from $since. '
                  'Before that we only know whether an owner ever signed '
                  'in, and what they changed.',
                  style: const TextStyle(
                      fontSize: 12, height: 1.4, color: Brand.inkMuted)),
            ),
        ],
      ]),
    );
  }

  /// Which step's spaces the list is showing, what to do with them,
  /// and the way back. Under whichever card is open.
  Widget _showingBox() {
    final step = _step;
    if (step == null) return const SizedBox.shrink();
    final words = _stepWords(step);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 2),
      decoration: BoxDecoration(
          color: Brand.logoTealTint, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: 'Showing: ${words.$1}. ',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: words.$2),
              ]),
              style: const TextStyle(fontSize: 12.5, height: 1.45)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
              onPressed: () => _showStep(null),
              child: const Text('Back to the list')),
        ),
      ]),
    );
  }

  /// The three cards above the list, one at a time.
  Widget _viewSwitch() {
    Widget tab(String key, String label, [int? count]) => _pill(label,
        count: count,
        on: _view == key,
        idle: Brand.inkSecondary,
        onTap: () => setState(() => _view = key));

    final fresh = (_newPages ?? const []).where((p) => p['ours'] != true).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        tab('new', 'New pages', fresh > 0 ? fresh : null),
        tab('signs', 'Signs of interest'),
        tab('path', 'The path'),
        tab('whole', 'The whole picture'),
      ]),
    );
  }

  /// A filter pill: compact, with its number in a small badge (Jonathan,
  /// 21 Oct 2026: "the spacing on the pills filters could be closer
  /// together. Make it look more premium"). The chosen one is filled
  /// with [color]; the others are white with [idle] words. A zero is
  /// shown faint. No extra tap padding around it, which is what spread
  /// the old chips apart.
  Widget _pill(String label,
      {int? count,
      required bool on,
      Color color = Brand.logoNavy,
      Color idle = Brand.ink,
      required VoidCallback onTap}) {
    final words = on ? Colors.white : idle;
    return SelectionContainer.disabled(
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
        color: on ? color : Brand.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: on ? color : Brand.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 6, count == null ? 12 : 6, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                      color: words)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                      color: on
                          ? Colors.white.withValues(alpha: .22)
                          : Brand.field,
                      borderRadius: BorderRadius.circular(6)),
                  child: Text(NumberFormat.decimalPattern('en').format(count),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: on
                              ? Colors.white
                              : count == 0
                                  ? Brand.inkMuted
                                  : Brand.inkSecondary)),
                ),
              ],
            ]),
          ),
        ),
      ),
      ),
    );
  }

  /// Every way a space shows interest, as a row: what happened, how
  /// many spaces stand there now, what we know, and the one thing to
  /// do (Jonathan, 7 Oct 2026: "in a super clear way, look at these
  /// scenarios and go, right, how do we address this?").
  static const _signs = <(String, String, IconData, String, String, String)>[
    // band, step, icon, what happened, what we know, what to do
    (
      'reach', 'replied', Icons.mark_email_unread_outlined,
      'They wrote back',
      'Their address, and what they said.',
      'Reply, and point them to claiming their page.'
    ),
    (
      'reach', 'form_begun', Icons.edit_note_outlined,
      'Began the claim form and stopped',
      'The address they typed. One reminder goes by itself the next '
          'morning.',
      'A personal note after that: did something on the form not work?'
    ),
    (
      'reach', 'signed_up', Icons.person_add_alt_1_outlined,
      'Made an account on the map, did not claim',
      'The account\'s name and address, which match the space (its '
          'website, its own address, or its name). It can be an owner, '
          'or someone who works there.',
      'Tell them the space has a page, and that claiming it is free.'
    ),
    (
      'reach', 'claim_looked', Icons.visibility_outlined,
      'Looked at the claim page',
      'Which space, when, how far they got, and roughly where the '
          'visitor was. Not who: it can be anyone.',
      'Ask whether they had a question, by email or WhatsApp.'
    ),
    (
      'reach', 'follow_up', Icons.event_available_outlined,
      'A follow-up date has come',
      'We wrote before and set a date to try again.',
      'Write again, or mark Not now.'
    ),
    (
      'owners', 'not_opened', Icons.lock_clock_outlined,
      'Claimed, never been in their Owner account',
      'Their address. The page is theirs and nothing has been done '
          'with it.',
      'Remind them how to get in. Two reminders go by themselves, at '
          'day 7 and day 21: see Sequences in the menu.'
    ),
    (
      'owners', 'opened_only', Icons.hourglass_empty_outlined,
      'Been in their Owner account, changed nothing',
      'Their address, and how often they came.',
      'Ask what they were looking for.'
    ),
    (
      'owners', 'looked', Icons.sell_outlined,
      'Looked at Premium, did not pay',
      'Their address, and that they opened the payment step.',
      'Ask what held them back.'
    ),
    (
      'owners', 'ours', Icons.storefront_outlined,
      'Set up by us, not claimed yet',
      'Partners and spaces listed the old way, on Premium without an '
          'account of their own.',
      'Tell them their Owner account is ready.'
    ),
  ];

  /// A new page's line, read in full, then written to (or its address
  /// added). The line is found by the space's name.
  Future<void> _openNewPage(Map<String, dynamic> p, {required bool write}) =>
      _withLine(p, (c) => write ? _reply(c) : _editContact(c));

  /// Every page we approved, from the moment it went live: whether we
  /// have an address, wrote to it, and whether it claimed and signed
  /// in (Jonathan, 9 Oct 2026: "to see how many actually sign up").
  Widget _newPagesCard() {
    final all = _newPages;
    if (all == null) return _noNumbers();
    final pages = all.where((p) => p['ours'] != true).toList();
    int count(bool Function(Map<String, dynamic>) f) => pages.where(f).length;
    final steps = <(String, int)>[
      ('Live', pages.length),
      ('Have an address', count((p) => '${p['email'] ?? ''}'.isNotEmpty)),
      ('Written to', count((p) => p['written_at'] != null)),
      ('Opened the claim page',
          count((p) => p['looked_at'] != null || p['claimed_at'] != null)),
      ('Claimed', count((p) => p['claimed_at'] != null)),
      ('In their Owner account', count((p) => p['been_in'] == true)),
    ];

    // Every box the same size, filling the row: six across on a wide
    // screen, three on a phone (Jonathan, 20 Oct 2026: "the boxes are
    // different heights").
    Widget stat((String, int) x, double width) => Container(
          width: width,
          height: 72,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
              color: Brand.field, borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${x.$2}',
                style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: x.$2 > 0 ? Brand.ink : Brand.inkMuted)),
            Text(x.$1,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 11.5, height: 1.3, color: Brand.inkSecondary)),
          ]),
        );

    // Where it is, as a short coloured label (the pill beside the name),
    // and the detail with dates under it (Jonathan, 12 Oct 2026: a
    // premium, CRM-like list).
    ({String label, Color fg, Color bg, String detail}) stepOf(
        Map<String, dynamic> p) {
      final hasEmail = '${p['email'] ?? ''}'.isNotEmpty;
      if (p['ours'] == true) {
        return (
          label: 'Not in the test',
          fg: Brand.inkSecondary,
          bg: Brand.field,
          detail: 'Owner put on by us.'
        );
      }
      if (p['been_in'] == true) {
        return (
          label: 'In Owner account',
          fg: Brand.success,
          bg: Brand.successTint,
          detail: 'Claimed on ${_when(p['claimed_at'])} and been in their '
              'Owner account. Our emails went out by themselves when they '
              'claimed and when the claim was approved: nothing to send.'
        );
      }
      if (p['claimed_at'] != null) {
        final waiting = p['claim_status'] == 'free_pending' ||
            p['claim_status'] == 'awaiting_approval';
        return (
          label: waiting ? 'Claimed, to approve' : 'Claimed',
          fg: Brand.success,
          bg: Brand.successTint,
          detail: waiting
              ? 'Claimed on ${_when(p['claimed_at'])}, waiting for your '
                  'approval in Owners.'
              : 'Claimed on ${_when(p['claimed_at'])}, not in their Owner '
                  'account yet. Our emails went out by themselves when they '
                  'claimed and when the claim was approved.'
        );
      }
      if (p['looked_at'] != null) {
        return (
          label: 'Opened claim page',
          fg: Brand.goldTextDark,
          bg: Brand.goldTint,
          detail: 'Opened the claim page on ${_when(p['looked_at'])}, no '
              'claim yet.'
        );
      }
      if (p['written_at'] != null) {
        return (
          label: 'Written to',
          fg: Brand.logoNavy,
          bg: Brand.logoTealTint,
          detail: 'Written to on ${_when(p['written_at'])}. No visit to the '
              'claim page yet.'
        );
      }
      return hasEmail
          ? (
              label: 'Ready to write',
              fg: Brand.accent,
              bg: Brand.accentTint,
              detail: ''
            )
          : (
              label: 'Needs an address',
              fg: Brand.inkSecondary,
              bg: Brand.field,
              detail: ''
            );
    }

    String address(Map<String, dynamic> p) {
      final email = '${p['email'] ?? ''}';
      if (email.isNotEmpty) return email;
      if (p['contact_id'] == null) return 'No line in Outreach.';
      if ('${p['website'] ?? ''}'.isEmpty) {
        return 'No website to look on. Add an address by hand.';
      }
      return p['address_looked'] == true
          ? 'No address on its website. Add one by hand (a contact page '
              'or Instagram may have one).'
          : 'Looking on its website for an address.';
    }

    Widget pill(String text, Color fg, Color bg) => Container(
          padding: const EdgeInsets.fromLTRB(8, 3, 9, 3),
          decoration: BoxDecoration(
              color: bg, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 6,
                height: 6,
                decoration:
                    BoxDecoration(color: fg, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(text,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: fg)),
          ]),
        );

    Widget pageRow(Map<String, dynamic> p) {
      final w = stepOf(p);
      final place = [p['city'], p['country']]
          .where((x) => x != null && '$x'.isNotEmpty)
          .join(', ');
      final hasEmail = '${p['email'] ?? ''}'.isNotEmpty;
      final line = p['contact_id'] != null && p['ours'] != true;
      final cowork = p['type'] == 'coworking';

      // A square tile in place of a logo: what kind of place it is.
      final tile = Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
            color: cowork ? Brand.logoTealTint : Brand.goldTint,
            borderRadius: BorderRadius.circular(9)),
        child: Icon(
            cowork ? Icons.business_center_outlined : Icons.local_cafe_outlined,
            size: 18,
            color: cowork ? Brand.logoNavy : Brand.goldTextDark),
      );

      // Claimed: the claim emails already went out by themselves (when
      // they claimed, and when the claim was approved), so there is no
      // hello to write. Jonathan, 25 Oct 2026, on Dadai: "hasn't this
      // already been sent out". Writing stays possible, quietly.
      final claimed = p['claimed_at'] != null;
      final actions = <Widget>[
        if (line && hasEmail && p['written_at'] == null && !claimed)
          FilledButton.icon(
              onPressed: () => _openNewPage(p, write: true),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Write the hello')),
        if (line && !hasEmail && !claimed)
          OutlinedButton.icon(
              onPressed: () => _openNewPage(p, write: false),
              icon: const Icon(Icons.alternate_email),
              label: const Text('Add an address')),
        if (line && hasEmail && p['written_at'] != null && !claimed)
          OutlinedButton.icon(
              onPressed: () => _openNewPage(p, write: true),
              icon: const Icon(Icons.forward_to_inbox_outlined),
              label: const Text('Write again')),
        if (line && hasEmail && claimed)
          TextButton(
              onPressed: () => _openNewPage(p, write: true),
              style: TextButton.styleFrom(
                  foregroundColor: Brand.inkSecondary),
              child: const Text('Write to them')),
      ];

      final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${p['name'] ?? ''}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: Brand.ink)),
                  pill(w.label, w.fg, w.bg),
                ]),
            const SizedBox(height: 3),
            Text(
                [
                  cowork ? 'Coworking space' : 'Cafe',
                  if (place.isNotEmpty) place,
                  'live since ${_when(p['live_at'])}',
                ].join('  ·  '),
                style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
            const SizedBox(height: 8),
            Row(children: [
              Icon(hasEmail ? Icons.mail_outline : Icons.search,
                  size: 14, color: Brand.inkMuted),
              const SizedBox(width: 6),
              Flexible(
                  child: Text(address(p),
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              hasEmail ? FontWeight.w500 : FontWeight.w400,
                          color:
                              hasEmail ? Brand.ink : Brand.inkSecondary))),
            ]),
            if (w.detail.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(w.detail,
                  style: const TextStyle(
                      fontSize: 12, color: Brand.inkSecondary)),
            ],
          ]);

      return LayoutBuilder(builder: (context, box) {
        // Wide: the action sits on the right, as in a CRM list. Narrow
        // (a phone): under the text.
        final wide = box.maxWidth >= 640;
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Brand.hairline))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            tile,
            const SizedBox(width: 12),
            Expanded(
                child: wide || actions.isEmpty
                    ? info
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            info,
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, runSpacing: 8, children: actions),
                          ])),
            if (wide && actions.isNotEmpty) ...[
              const SizedBox(width: 16),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Wrap(spacing: 8, runSpacing: 8, children: actions),
              ),
            ],
          ]),
        );
      });
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Text(
              'Each page you approve in Pages comes here once it is live on '
              'nomadwise.io, and gets a line in Outreach (Listed, unclaimed, '
              'stage New). The sync looks on its own website for an email '
              'address. Nothing is sent by itself: you write the hello, and '
              'the numbers show how many go on to claim and sign in.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: LayoutBuilder(builder: (context, box) {
            const gap = 6.0;
            final cols = box.maxWidth >= 660 ? steps.length : 3;
            final w = (box.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (final x in steps) stat(x, w.floorToDouble()),
            ]);
          }),
        ),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Text(
                'No new page has gone live yet. The next one you approve '
                'appears here once it is published.',
                style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
          ),
        for (final p in all) pageRow(p),
      ]),
    );
  }

  /// In place of a card whose numbers did not come.
  Widget _noNumbers() => !_numbersAsked
      ? const SizedBox.shrink()
      : const Padding(
          padding: EdgeInsets.fromLTRB(8, 4, 8, 14),
          child: Text(
              'The numbers could not be read just now. The list below '
              'still works. Open Outreach again to try once more.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
        );

  Widget _signsCard() {
    final p = _path;
    if (p == null) return _noNumbers();
    // Of the looks at a claim page, the ones seen from the space's own
    // area or country (migration 154).
    final local = _pathN('reach', 'claim_looked_local');
    Widget band(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
          child: Text(title.toUpperCase(),
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: Brand.inkMuted)),
        );
    Widget row((String, String, IconData, String, String, String) s) {
      final n = _pathN(s.$1, s.$2);
      final on = _step == s.$2;
      final some = n > 0;
      final know = s.$2 == 'claim_looked' && local > 0
          ? '${s.$5} $local of them '
              '${local == 1 ? 'was' : 'were'} seen from the space\'s own '
              'area or country.'
          : s.$5;
      return Material(
          type: MaterialType.transparency,
          child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: some || on ? () => _showStep(on ? null : s.$2) : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(
              color: on ? Brand.logoTealTint : null,
              borderRadius: BorderRadius.circular(8)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 44,
              child: Text('$n',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: 19,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: some ? Brand.ink : Brand.inkMuted)),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(s.$3,
                  size: 18, color: some ? Brand.logoNavy : Brand.inkMuted),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.$4,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: some ? Brand.ink : Brand.inkSecondary)),
                    const SizedBox(height: 2),
                    Text.rich(
                        TextSpan(children: [
                          const TextSpan(
                              text: 'We know: ',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: '$know '),
                          const TextSpan(
                              text: 'Next: ',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: s.$6),
                        ]),
                        style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: Brand.inkSecondary)),
                  ]),
            ),
            if (some)
              const Padding(
                padding: EdgeInsets.only(left: 4, top: 2),
                child: Icon(Icons.chevron_right,
                    size: 20, color: Brand.inkMuted),
              ),
          ]),
        ),
      ));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, 2),
          child: Text(
              'Every way a space shows interest, the warmest first. The '
              'number is how many spaces stand there now and still wait '
              'for us. Tap a row to see them. Nothing is sent by itself.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
        ),
        band('Before they claim'),
        for (final s in _signs)
          if (s.$1 == 'reach') row(s),
        band('After they claim'),
        for (final s in _signs)
          if (s.$1 == 'owners') row(s),
      ]),
    );
  }

  /// What a claimed space's owner has done in their Owner account, in
  /// one sentence (the "owner" part of a row, migration 148).
  String _ownerLine(Map o) {
    int n(String k) => (o[k] as num?)?.toInt() ?? 0;
    String times(int x) => x == 1 ? 'once' : '$x times';
    if (o['mine'] == false) {
      return 'Set up by us. They have not claimed the page, and there is '
          'no sign of them in their Owner account yet.';
    }
    if (o['accessed'] != true) {
      return 'Owner account: not signed in yet.';
    }
    final parts = <String>[];
    final opens = n('opens');
    if (opens > 0) {
      final days = n('open_days');
      parts.add('opened ${times(opens)}'
          '${days > 1 ? ' over $days days' : ''}'
          '${_when(o['last_open']).isEmpty ? '' : ', last on ${_when(o['last_open'])}'}');
    } else if (_when(o['signed_in_at']).isNotEmpty) {
      parts.add('last signed in ${_when(o['signed_in_at'])}');
    } else {
      parts.add('has been in');
    }
    if (n('did') == 0) {
      parts.add('nothing changed yet');
    } else {
      final did = <String>[
        if (n('submitted') > 0)
          'sent changes ${times(n('submitted'))}'
        else if (n('edits') > 0)
          'started editing, nothing sent',
        if (n('answers') > 0)
          'answered ${n('answers')} ${n('answers') == 1 ? 'question' : 'questions'}',
        if (n('ideas') > 0)
          '${n('ideas')} ${n('ideas') == 1 ? 'idea' : 'ideas'} voted on or suggested',
        if (n('billing') > 0) 'used billing ${times(n('billing'))}',
      ];
      parts.add(did.join(', '));
    }
    if (o['looked'] == true) {
      parts.add(o['checkout'] == true
          ? 'reached the payment page for Premium and did not finish'
          : 'opened the Premium step and did not finish');
    }
    return 'Owner account: ${parts.join('; ')}.';
  }

  /// "How it works": the whole of Outreach on one card, for whoever
  /// opens it next month and has forgotten (Jonathan, 4 Oct 2026).
  static const _help = <(IconData, String, String)>[
    (
      Icons.forum_outlined,
      'What this is',
      'Every cafe, coworking and coliving space we are in conversation '
          'with, in one list. Nothing here sends anything by itself: every '
          'email is read and sent by one of us.'
    ),
    (
      Icons.checklist,
      'To do, Waiting, Done',
      'To do is what needs you, most urgent first: they wrote to us, they '
          'showed interest, new pages to contact, new pages that need an '
          'address. Each line has one button that says what to do. Work '
          'from the top; whatever is left waits for next time.\n'
          'Waiting: we wrote and the next move is theirs. Each line says '
          'when to follow up.\n'
          'Done: claimed, on Premium, said no, or taken off with a reason.\n'
          'Remove... takes a line off with a reason: no way to reach them, '
          'already in touch on another line (the two are joined), not a fit, '
          'or they said no. Nothing is sent, and Bring back undoes it.\n'
          'Everything holds the numbers and every list, as before.'
    ),
    (
      Icons.mark_email_read_outlined,
      'How messages get in here',
      'Emails to spaces@ (and to hello@, for older threads): a copy comes to '
          'Nomad Maps. A reply from a space '
          'in Outreach goes on its box (in History) and the box moves to '
          'Replied. An owner answering one of our chat emails goes into '
          'Chats. Anything else stays only in the inbox, in Spark.\n'
          'Emails we send from Outreach are logged by themselves. If you '
          'answer from Spark instead, press "I sent it" in the Reply '
          'window so the box moves on.\n'
          'WhatsApp, Instagram or a phone call: "Log what they wrote" in '
          'the box\'s three dots for their message, "Note and follow-up '
          'date" for our own note.\n'
          'Website forms on nomadwise.io go to the Control centre, under '
          'Enquiries to pass on. Every enquiry also shows on the space\'s '
          'box here ("2 people asked about them through Nomadwise"), '
          'passed on or not.\n'
          'Claims, owner changes and owner chats happen in the app, so '
          'they are here already.\n'
          'A space that waits on us for two days shows in Next up.'
    ),
    (
      Icons.person_outline,
      'Whose box it is',
      'In a box\'s three dots: Assign to Jonathan or Assign to Leonie. '
          'The name shows on the box, and "Showing:" at the top picks '
          'whose boxes you see. Each device remembers its choice. Nobody '
          'is told when a box is given to them; it appears in their view.'
    ),
    (
      Icons.groups_outlined,
      'Who is in it (the first row of chips)',
      'Wrote to us: they emailed us, filled in a form on the site, '
          'or claimed their page.\n'
          'Listed, unclaimed: they have a page on nomadwise.io that nobody '
          'has claimed.\n'
          'Prospects: spaces we found and would like to have.'
    ),
    (
      Icons.linear_scale,
      'Where each one is (the second row)',
      'New: not written to yet.\n'
          'Contacted: we wrote.\n'
          'Replied: they answered.\n'
          'Claimed and Premium: the owner claimed the page themselves, '
          'or has been in their Owner account. These two move by '
          'themselves, and a space that claims is added here if it was '
          'not in the list. Spaces we set up ourselves are under "Set up '
          'by us" until then.\n'
          'Not now, Declined, Unsubscribed: they stepped off, and we keep '
          'the reason so we do not ask again.'
    ),
    (
      Icons.route_outlined,
      'The path (the second card at the top)',
      'The same spaces as steps, with how many stand on each. First, '
          'reaching them: no address yet, ready to write to, written '
          'to, follow-up due, replied. Then, once they have claimed: '
          'signed in to their Owner account, used it, looked at '
          'Premium, on Premium.\n'
          'Tap a step to see its spaces and what can be done next. The '
          'red lines under a step are the spaces stuck there.\n'
          'A claimed space\'s card says what its owner has done in the '
          'Owner account, and how often.'
    ),
    (
      Icons.bolt_outlined,
      'Signs of interest',
      'The first of the three cards at the top. Every way a space shows '
          'interest is a row: they wrote back, began the claim form, made '
          'an account on the map, looked at the claim page, and, after '
          'claiming, never came in, changed nothing, or looked at '
          'Premium. Each row says how many spaces stand there now, what '
          'we know about them, and the one thing to do. Tap a row to see '
          'its spaces.\n'
          'A space leaves a row when we write to it, or when "Done for '
          'now" is pressed on its card.'
    ),
    (
      Icons.table_rows_outlined,
      'The whole picture',
      'Every place we know of, counted once, from the top down: found '
          'and not checked, candidates, in the queue, and live on the '
          'site. The live ones are split into claimed, set up by us and '
          'not claimed, and the unclaimed by how far we have got with '
          'them. Each indented group adds up to the line above it, for '
          'all places, coworking spaces and cafes.\n'
          '"The path" counts lines in Outreach instead, and a space can '
          'have two, so the two do not match one for one.'
    ),
    (
      Icons.visibility_outlined,
      'Looked at the claim page',
      'When someone opens the claim page for a space and leaves without '
          'claiming, the space shows under this step (and in "Next up"), '
          'with when, how often and how far they got. Our own devices '
          'are left out.\n'
          'From its card: Reply (the follow-up template is picked for '
          'you), WhatsApp (the number is yours to type, or looked up on '
          'Google), or Done for now. Writing to them, or Done for now, '
          'takes it off the step until the claim page is opened again.\n'
          'Snooze (on To do) is for leaving them to it: the space is off '
          'To do until the day you pick, whatever they open in the '
          'meantime. If they claim, it never comes back; if not, it is '
          'back that day. Waiting shows what is snoozed, and can end it.\n'
          'We do not know the visitor was the owner, so the words ask '
          '"if that was you".\n'
          'The card also says roughly where the visitor was: the '
          'space\'s own area, its country, or another country. That '
          'comes from their internet connection and from the time zone '
          'their device\'s clock is set to (a VPN moves the first, not '
          'the second). It is a hint, never proof. The nearer looks '
          'come first in the list.'
    ),
    (
      Icons.storefront_outlined,
      'Set up by us, not claimed yet',
      'Some spaces are on Premium, or have an owner, because we set '
          'them up: booking partners we agreed terms with, and spaces '
          'that paid for a listing the old way. Nobody there has claimed '
          'the page or been in the Owner account, so they are not '
          'counted under the Claimed or Premium chips. They have their '
          'own chip and their own line on the path, and are the ones to '
          'invite to their Owner account. A space leaves this group by '
          'itself when its owner claims the page, or opens the Owner '
          'account.'
    ),
    (
      Icons.science_outlined,
      'Tests (one of us trying things out)',
      'A claim or a form we filled in ourselves is not a real space '
          'talking to us. Mark it from the card\'s menu, "Mark as a '
          'test". It then shows under the Tests chip only, and is left '
          'out of every number here, of the path, of the number beside '
          'Outreach in the menu, and of the Money card\'s claimed and '
          'Premium.\n'
          'Marking a claimed space marks the owner\'s address, so '
          'everything else claimed with it follows. Addresses at '
          'nomadwise.io, our own sign-in addresses and people named '
          'just "Test" are marked by themselves, as they arrive or '
          'claim. "Not a test" in the same menu takes a mark off, and '
          'it stays off. When a space gets a new owner, the space is '
          'no longer a test.'
    ),
    (
      Icons.upload_file_outlined,
      'Getting spaces in',
      'Website forms arrive by themselves.\n'
          'The upload icon (top right) takes whatever you copied: the inbox '
          'file, or rows from a spreadsheet such as space, email, city.\n'
          'In the Listed group, "Bring in listed spaces" adds every '
          'unclaimed page. Missing email addresses are looked up from each '
          'space\'s own website over the next day.\n'
          'The person icon adds one space by hand.'
    ),
    (
      Icons.send_rounded,
      'Writing to a space',
      'Press Reply on its card and pick a template. Their name, space, '
          'claim link and price fill in. Read it and change anything.\n'
          '"Send from here" goes at once from jonathan@nomadwise.io, with a '
          'copy to spaces@nomadwise.io, where replies come too. Use it to '
          'answer someone who wrote to us.\n'
          '"From my own inbox" gets the email ready to send by hand from '
          'Spark: on a Mac the draft opens there; on Windows, where Spark '
          'cannot be handed an email, you copy the address, subject and '
          'text across. Use it for invitations, then press "I sent it".'
    ),
    (
      Icons.mark_email_read_outlined,
      'When they answer',
      'Replies land in the inbox, not here. Press "They replied" on the '
          'card, or open the three dots and choose "Log what they wrote" to '
          'keep their words. The same menu has notes, a follow-up date and '
          'the stage.\n'
          'Pressed it by mistake? The message at the bottom has an Undo for '
          'a few seconds, and a Replied card has "Did not reply", which '
          'puts it back.'
    ),
    (
      Icons.article_outlined,
      'Templates',
      'The page icon (top right). Tap one to change its name, subject or '
          'words, or press New template. The chips above the email put in '
          'the pieces that fill in per space.'
    ),
    (
      Icons.shield_outlined,
      'The rules built in',
      'No second email to the same space within 30 days, unless you tick '
          '"send anyway".\n'
          'No more than 40 emails a day.\n'
          'Every email carries an unsubscribe line, and nobody who used it '
          'is written to again.'
    ),
  ];

  void _showHelp() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How Outreach works'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final h in _help)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(h.$1, size: 20, color: Brand.logoNavy),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(h.$2,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14.5)),
                                    const SizedBox(height: 3),
                                    Text(h.$3,
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            height: 1.45,
                                            color: Brand.inkSecondary)),
                                  ]),
                            ),
                          ]),
                    ),
                ]),
          ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Got it')),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- build

  Widget _chip(String text, {Color? bg, Color? fg}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: bg ?? Brand.field, borderRadius: BorderRadius.circular(8)),
        child: Text(text,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg ?? Brand.inkSecondary)),
      );

  Widget _stageChip(String s) {
    final (bg, fg) = switch (s) {
      'new' => (Brand.accentTint, Brand.red),
      'replied' => (Brand.goldTint, Brand.goldTextDark),
      'claimed' || 'verified' => (Brand.successTint, Brand.success),
      'contacted' => (Brand.logoTealTint, Brand.logoNavy),
      _ => (Brand.field, Brand.inkSecondary),
    };
    return _chip(_stageLabel(s).toUpperCase(), bg: bg, fg: fg);
  }

  Widget _card(Map<String, dynamic> c) {
    final id = '${c['id']}';
    final name = '${c['space_name'] ?? ''}'.trim();
    final person = '${c['person_name'] ?? ''}'.trim();
    final email = '${c['email'] ?? ''}'.trim();
    final where = [
      '${c['city'] ?? ''}'.trim(),
      '${c['country'] ?? ''}'.trim(),
    ].where((x) => x.isNotEmpty).join(', ');
    final lastIn = '${c['last_in'] ?? ''}'.trim();
    final open = _expanded.contains(id);
    final onSite = c['on_site'] == true;
    final venueName = '${c['venue_name'] ?? ''}'.trim();
    final tier = '${c['listing_tier'] ?? ''}';
    final notes = '${c['notes'] ?? ''}'.trim();
    final follow = '${c['follow_up_on'] ?? ''}';
    // We set this space up (Verified by us, or an owner put on by
    // hand) and nobody there has claimed it: migration 150.
    final ours = c['owner'] is Map && (c['owner'] as Map)['mine'] == false;
    final source = switch ('${c['source']}') {
      'webflow_form' => 'Website form${c['form_name'] == null ? '' : ': ${c['form_name']}'}',
      'email' => 'Emailed us',
      'prospect' => 'Prospect',
      'listing' => 'Listed',
      'claim' => ours ? 'Set up by us' : 'Claimed their page',
      _ => 'Added by hand',
    };
    final slug = '${c['webflow_slug'] ?? ''}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(name.isEmpty ? (email.isEmpty ? 'Unknown space' : email) : name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15.5)),
                if ('${c['kind'] ?? ''}'.isNotEmpty) _chip('${c['kind']}'),
                if (ours)
                  _chip(
                      '${c['stage']}' == 'verified'
                          ? 'PREMIUM, SET UP BY US'
                          : 'NOT CLAIMED YET',
                      bg: Brand.logoTealTint,
                      fg: Brand.logoNavy)
                else
                  _stageChip('${c['stage']}'),
                if (c['is_test'] == true)
                  _chip('TEST', bg: Brand.goldTint, fg: Brand.goldTextDark),
                if ('${c['assigned_to'] ?? ''}'.trim().isNotEmpty) _whoChip(c),
                if (_topicLabel(c['topic']) != null)
                  _chip(_topicLabel(c['topic'])!.toUpperCase(),
                      bg: c['aside'] == true ? Brand.accentTint : Brand.field,
                      fg: c['aside'] == true ? Brand.red : Brand.inkSecondary),
                // said by one of us on the card (migration 331)
                if (c['knows_us'] == true)
                  _chip('KNOWS US', bg: Brand.field, fg: Brand.inkSecondary),
              ]),
              const SizedBox(height: 3),
              Text(
                  [
                    if (person.isNotEmpty) person,
                    if (email.isNotEmpty) email,
                    if (where.isNotEmpty) where,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 13, color: Brand.inkSecondary)),
              if (c['last_in_at'] == null) _bizChip(c),
              const SizedBox(height: 3),
              Text(
                  '$source'
                  '${c['first_in_at'] != null ? ', first wrote ${_when(c['first_in_at'])}' : ''}'
                  '${c['last_out_at'] != null ? ' · we last wrote ${_when(c['last_out_at'])}' : ''}',
                  style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
              if (venueName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: InkWell(
                    onTap: onSite && slug.isNotEmpty
                        ? () => launchUrl(
                            Uri.parse('https://www.nomadwise.io${sitePath(slug)}'))
                        : null,
                    child: Text(
                        '${onSite ? 'On nomadwise.io' : 'On the map'}: $venueName'
                        '${tier == 'verified' ? (ours ? ' (Premium, set up by us)' : ' (Premium)') : tier == 'free' && '${c['listing_owner_email'] ?? ''}'.isNotEmpty ? (ours ? ' (owner put on by us, Claimed)' : ' (Claimed)') : ''}',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: onSite ? Brand.logoNavy : Brand.inkSecondary,
                            decoration: onSite ? TextDecoration.underline : null)),
                  ),
                ),
              // Who asked about them through us (migrations 193, 236):
              // what a hello can open with, passed on or not (Leonie,
              // 2 Nov 2026: "so we can bring it up whenever we might
              // outreach to them").
              if (_customers['${c['venue_id']}'] case final cu?)
                Builder(builder: (_) {
                  final asked = (cu['asked'] as num?)?.toInt() ??
                      (cu['sent'] as num?)?.toInt() ??
                      0;
                  final sent = (cu['sent'] as num?)?.toInt() ?? 0;
                  final booked = (cu['booked'] as num?)?.toInt() ?? 0;
                  final lastAsked = _when(cu['last_asked'] ?? cu['last']);
                  final words = [
                    '$asked ${asked == 1 ? 'person' : 'people'} asked about '
                        'them through Nomadwise',
                    sent == 0
                        ? 'none passed on to them'
                        : sent == asked
                            ? 'all passed on'
                            : '$sent passed on',
                    if (booked > 0) '$booked booked',
                    if (lastAsked.isNotEmpty) 'last $lastAsked',
                  ].join(' · ');
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                          color: sent > 0 ? Brand.successTint : Brand.goldTint,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(words,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: sent > 0
                                  ? Brand.success
                                  : Brand.goldTextDark)),
                    ),
                  );
                }),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (k) => switch (k) {
              'profile' => openSpaceProfile(
                  context, '${c['venue_id']}', '${c['space_name'] ?? c['venue_name'] ?? ''}'),
              'edit' => _editContact(c),
              'note' => _editNote(c),
              'in' => _logReply(c),
              'test' => _setTest(c),
              'topic' => _pickTopic(c),
              'knows' => _setKnows(c, !_knowsUs(c)),
              'delete' => _delete(c),
              _ when k.startsWith('assign:') => _assign(c, k.substring(7)),
              _ => _setStage(c, k),
            },
            itemBuilder: (_) => [
              if (c['venue_id'] != null)
                const PopupMenuItem(value: 'profile', child: Text('Space overview')),
              const PopupMenuItem(value: 'edit', child: Text('Edit details')),
              const PopupMenuItem(value: 'note', child: Text('Note and follow-up date')),
              const PopupMenuItem(value: 'in', child: Text('Log what they wrote')),
              const PopupMenuItem(value: 'topic', child: Text('What it was about')),
              PopupMenuItem(
                  value: 'knows',
                  child: Text(_knowsUs(c)
                      ? 'They do not know us yet'
                      : 'They know us already')),
              const PopupMenuDivider(),
              for (final m in _assignMenu(c))
                PopupMenuItem(value: m.$1, child: Text(m.$2)),
              const PopupMenuDivider(),
              for (final s in _stages)
                if (s.$1.isNotEmpty && s.$1 != c['stage'] && s.$1 != 'verified')
                  PopupMenuItem(value: s.$1, child: Text('Mark ${s.$2}')),
              const PopupMenuDivider(),
              PopupMenuItem(
                  value: 'test',
                  child: Text(c['is_test'] == true
                      ? 'Not a test'
                      : 'Mark as a test')),
              const PopupMenuItem(value: 'delete', child: Text('Remove')),
            ],
          ),
        ]),
        if (lastIn.isNotEmpty) ...[
          const SizedBox(height: 10),
          InkWell(
            onTap: () => setState(() {
              if (!_expanded.remove(id)) _expanded.add(id);
            }),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Brand.bg, borderRadius: BorderRadius.circular(8)),
              child: Text(lastIn,
                  maxLines: open ? null : 4,
                  overflow: open ? null : TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ),
          ),
        ],
        if (c['owner'] is Map) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
                color: Brand.successTint,
                borderRadius: BorderRadius.circular(8)),
            child: Text(_ownerLine(c['owner'] as Map),
                style: const TextStyle(fontSize: 12.5, height: 1.4)),
          ),
        ],
        if (c['claim_look'] is Map) ...[
          const SizedBox(height: 10),
          _lookBox(c, c['claim_look'] as Map),
        ],
        if (c['signup'] is Map) ...[
          const SizedBox(height: 10),
          _signupBox(c, c['signup'] as Map),
        ],
        if (notes.isNotEmpty || follow.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
              [
                if (follow.isNotEmpty) 'Follow up $follow.',
                if (notes.isNotEmpty) notes,
              ].join(' '),
              style: const TextStyle(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  color: Brand.inkSecondary)),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.icon(
            onPressed: () => _reply(c),
            // Grey while a follow-up is held (13 Nov 2026).
            style: _heldUntil(c) != null ? _heldFilled : null,
            icon: const Icon(Icons.send_rounded, size: 16),
            // What the button does, read from the line (Jonathan, 25 Oct
            // 2026: "why does the button say Reply ... there is no
            // history"): Reply only when they wrote last.
            label: Text(_heldUntil(c) != null
                ? _heldWord(_heldUntil(c)!)
                : _writeLabel(c)),
          ),
          if ('${c['stage']}' == 'contacted')
            OutlinedButton(
                onPressed: () => _setStage(c, 'replied'),
                child: const Text('They replied')),
          // "Not now" said nothing about why (Jonathan, 25 Oct 2026): a
          // line now comes off with a reason (migration 225).
          if ('${c['stage']}' == 'new' ||
              '${c['stage']}' == 'replied' ||
              '${c['stage']}' == 'contacted')
            OutlinedButton(
                onPressed: () => _remove(
                    '${c['id']}', '${c['space_name'] ?? 'this space'}',
                    c: c),
                child: const Text('Remove...')),
          // For a card marked Replied by mistake: back to where it was
          // before, Contacted if we have written to them, otherwise New.
          if ('${c['stage']}' == 'replied')
            Tooltip(
              message: c['last_out_at'] == null
                  ? 'Marked Replied by mistake: back to New'
                  : 'Marked Replied by mistake: back to Contacted',
              child: TextButton(
                  onPressed: () => _setStage(
                      c, c['last_out_at'] == null ? 'new' : 'contacted'),
                  child: const Text('Did not reply')),
            ),
          TextButton(
              onPressed: () async {
                try {
                  final ms = await _supabase.outreachMessages(id);
                  if (!mounted) return;
                  _showHistory(c, ms);
                } catch (e) {
                  if (mounted) _snack(_plain(e), bad: true);
                }
              },
              child: Text('History (${c['message_count'] ?? 0})')),
        ]),
      ]),
    );
  }

  // ------------------------------------------- looked at the claim page

  static String _ago(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 2) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} minutes ago';
    if (d.inHours < 24) return d.inHours == 1 ? 'an hour ago' : '${d.inHours} hours ago';
    if (d.inDays == 1) return 'yesterday';
    if (d.inDays < 14) return '${d.inDays} days ago';
    // The year too when it was not this year ("on 5 Sep 2024").
    return at.year == DateTime.now().year
        ? 'on ${DateFormat('d MMM').format(at)}'
        : 'on ${DateFormat('d MMM y').format(at)}';
  }

  static String _lasted(int secs) => secs < 90
      ? '$secs seconds'
      : '${(secs / 60).round()} minutes';

  /// A visit to the claim page that came to nothing, in a sentence.
  String _lookLine(Map l) {
    int n(String k) => (l[k] as num?)?.toInt() ?? 0;
    final at = DateTime.tryParse('${l['last_at'] ?? ''}')?.toLocal();
    final opens = n('opens');
    final visitors = n('visitors');
    final secs = n('secs');
    final far = switch (n('furthest')) {
      3 => 'got as far as choosing a plan',
      // Since 30 Oct 2026 the plans come before the details (migration
      // 233): 2 is "saw the plans", 3 "chose one".
      2 => 'got as far as the plans and prices',
      1 => 'began adding a space',
      _ => 'looked and left',
    };
    final from = '${l['from'] ?? ''}'.trim();
    final sentVia = from.toLowerCase();
    final ref = '${l['referrer'] ?? ''}'.trim();
    final host = (Uri.tryParse(ref)?.host ?? '').replaceFirst('www.', '');
    final device = '${l['device'] ?? ''}'.trim();
    final parts = <String>[
      'Someone opened the claim page'
          '${at == null ? '' : ' ${_ago(at)}'}'
          '${opens > 1 ? ' ($opens times${visitors > 1 ? ', $visitors visitors' : ''})' : ''}',
      '$far${secs >= 5 ? ' after ${_lasted(secs)}' : ''}',
      // (a claim link we sent says so: from=whatsapp, from=email)
      if (sentVia == 'pricing_premium')
        'after choosing Premium on the pricing page'
      else if (sentVia == 'pricing_free')
        'from the pricing page (Free)'
      else if (sentVia == 'pricing')
        'from the pricing page'
      else if (sentVia == 'whatsapp')
        'through our WhatsApp message'
      else if (sentVia == 'email')
        'through our email'
      else if (sentVia == 'instagram')
        'through our Instagram message'
      else if (sentVia == 'facebook')
        'through our Facebook message'
      else if (from.startsWith('/'))
        'from nomadwise.io$from'
      else if (host.isNotEmpty)
        'from $host',
      if (device == 'app')
        'in the app'
      else if (device.isNotEmpty)
        'on a $device',
    ];
    return '${parts.join(', ')}. Still unclaimed.';
  }

  Widget _lookBox(Map<String, dynamic> c, Map l) {
    final email = '${c['email'] ?? ''}'.trim().toLowerCase();
    final formEmail = '${l['form_email'] ?? ''}'.trim().toLowerCase();
    final formName = '${l['form_name'] ?? ''}'.trim();
    // Roughly where the visitor was, against the space (migration
    // 154): a hint at whether it was someone from the space.
    final geo = l['geo'];
    final where = geo is Map ? '${geo['words'] ?? ''}'.trim() : '';
    final near = geo is Map ? '${geo['near'] ?? ''}' : '';
    // It followed our own message (migration 156): that says more
    // than where the visitor was.
    final answered = geo is Map && '${geo['via'] ?? ''}'.isNotEmpty;
    final (IconData whereIcon, Color whereColor) = answered
        ? (Icons.mark_chat_read_outlined, Brand.success)
        : switch (near) {
            'near' => (Icons.place, Brand.success),
            'country' => (Icons.public, Brand.goldTextDark),
            'far' => (Icons.flight_takeoff, Brand.inkSecondary),
            _ => (Icons.place_outlined, Brand.inkSecondary),
          };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 2),
      decoration: BoxDecoration(
          color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_lookLine(l),
            style: const TextStyle(
                fontSize: 12.5, height: 1.4, color: Brand.goldTextDark)),
        if (where.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 4),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1, right: 6),
                    child: Icon(whereIcon, size: 16, color: whereColor),
                  ),
                  Expanded(
                    child: Text(where,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            fontWeight: FontWeight.w700,
                            color: whereColor)),
                  ),
                ]),
          ),
        if (_followUp(c).interest)
          Builder(builder: (_) {
            final due = _followUp(c).due!;
            final ready = !DateTime.now().isBefore(due);
            return Padding(
              padding: const EdgeInsets.only(top: 4, right: 4),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1, right: 6),
                      child: Icon(
                          ready
                              ? Icons.reply_outlined
                              : Icons.schedule_outlined,
                          size: 16,
                          color: Brand.goldTextDark),
                    ),
                    Expanded(
                      child: Text(
                          ready
                              ? 'A follow-up is due: we wrote once, '
                                  'three days or more ago, and they have '
                                  'not answered. The message is ready.'
                              : 'Best to wait before following up: due '
                                  '${DateFormat('EEE d MMM').format(due.toLocal())}, '
                                  'three days after our message.',
                          style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: Brand.goldTextDark)),
                    ),
                  ]),
            );
          }),
        if (formEmail.isNotEmpty && formEmail != email)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'They began the claim form as '
                '${formName.isEmpty ? '' : '$formName, '}$formEmail.',
                style: const TextStyle(
                    fontSize: 12.5, height: 1.4, color: Brand.goldTextDark)),
          ),
        Wrap(spacing: 2, children: [
          TextButton.icon(
              onPressed: () => _whatsApp(c),
              icon: const Icon(Icons.chat_outlined, size: 16),
              label: const Text('WhatsApp')),
          // No number, or a landline: their Instagram or Facebook page
          // is the next best way to reach a cafe (Jonathan, 7 Oct 2026).
          TextButton.icon(
              onPressed: () => _social(c, 'instagram'),
              icon: const Icon(Icons.photo_camera_outlined, size: 16),
              label: const Text('Instagram')),
          TextButton.icon(
              onPressed: () => _social(c, 'facebook'),
              icon: const Icon(Icons.thumb_up_alt_outlined, size: 16),
              label: const Text('Facebook')),
          if (formEmail.isNotEmpty && email.isEmpty)
            TextButton(
                onPressed: () async {
                  try {
                    await _supabase
                        .outreachUpdate('${c['id']}', {'email': formEmail});
                    if (!mounted) return;
                    _snack('Address saved. Press Reply to write to them.');
                    await _load();
                  } catch (e) {
                    if (mounted) _snack(_plain(e), bad: true);
                  }
                },
                child: const Text('Use that address')),
          // A look that was plainly not a person (a bot, a preview, a
          // link checker): off the to-dos in one tap (Jonathan, 9 Nov
          // 2026: "I want to have an option where I can ignore this
          // particular one because I don't believe that it was a
          // human"). The visitor is marked as a machine, as in Claim
          // journeys, so it leaves the numbers too (migration 295); a
          // look by anyone else later shows again.
          TextButton.icon(
              onPressed: () async {
                try {
                  await _supabase.outreachLookNotPerson('${c['id']}');
                  if (!mounted) return;
                  _snack('Ignored, and off the to-dos. That visitor no longer '
                      'counts. If someone else opens their claim page, it shows again.');
                  await _load();
                } catch (e) {
                  if (mounted) _snack(_plain(e), bad: true);
                }
              },
              icon: const Icon(Icons.smart_toy_outlined, size: 16),
              label: const Text('Not a person')),
          TextButton(
              onPressed: () async {
                try {
                  await _supabase.outreachLookDone('${c['id']}');
                  if (!mounted) return;
                  _snack('Left until their claim page is opened again.');
                  await _load();
                } catch (e) {
                  if (mounted) _snack(_plain(e), bad: true);
                }
              },
              child: const Text('Done for now')),
        ]),
      ]),
    );
  }

  /// An account on the map that is plainly this space's (migration 154).
  Widget _signupBox(Map<String, dynamic> c, Map u) {
    final email = '${c['email'] ?? ''}'.trim().toLowerCase();
    final theirs = '${u['email'] ?? ''}'.trim().toLowerCase();
    final name = '${u['name'] ?? ''}'.trim();
    final at = DateTime.tryParse('${u['at'] ?? ''}')?.toLocal();
    final how = switch ('${u['how']}') {
      'address' => 'It is the address on the space\'s own website.',
      'website' => 'The address is at the space\'s own website.',
      'domain' => 'The address\'s domain is the space\'s name.',
      _ => 'The account carries the space\'s name.',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 2),
      decoration: BoxDecoration(
          color: Brand.logoTealTint, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'An account was made on Nomad Maps'
            '${at == null ? '' : ' ${_ago(at)}'}'
            '${name.isEmpty ? '' : ' as "$name"'}'
            '${theirs.isEmpty ? '' : ' ($theirs)'}. $how '
            'They have not claimed the page.',
            style: const TextStyle(fontSize: 12.5, height: 1.4)),
        Wrap(spacing: 2, children: [
          if (theirs.isNotEmpty && theirs != email)
            TextButton(
                onPressed: () async {
                  try {
                    await _supabase
                        .outreachUpdate('${c['id']}', {'email': theirs});
                    if (!mounted) return;
                    _snack('Address saved. Press Reply to write to them.');
                    await _load();
                  } catch (e) {
                    if (mounted) _snack(_plain(e), bad: true);
                  }
                },
                child: Text(email.isEmpty
                    ? 'Use that address'
                    : 'Use that address instead')),
          TextButton(
              onPressed: () async {
                try {
                  await _supabase.outreachSignupDone('${c['id']}');
                  if (!mounted) return;
                  _snack('Left until another such account is made.');
                  await _load();
                } catch (e) {
                  if (mounted) _snack(_plain(e), bad: true);
                }
              },
              child: const Text('Done for now')),
        ]),
      ]),
    );
  }

  /// A message to the space on Instagram or Facebook, for when there
  /// is no WhatsApp number. Neither lets a message be written from
  /// outside, so this copies the words and opens their page (or a
  /// search for it); the founder pastes and sends there, then presses
  /// "I sent it" so the card moves on. Nothing is sent from here.
  Future<void> _social(Map<String, dynamic> c, String channel) async {
    if (!await _followOk(c) || !mounted) return;
    final id = '${c['id']}';
    final insta = channel == 'instagram';
    final label = insta ? 'Instagram' : 'Facebook';
    final text = TextEditingController();
    bool busy = true;
    bool opened = false;
    bool started = false;
    bool open = true;
    String? problem;
    DateTime? openedAt;

    final spaceName =
        '${c['space_name'] ?? c['venue_name'] ?? ''}'.trim();
    final spaceCity = '${c['city'] ?? c['venue_city'] ?? ''}'.trim();
    Uri? webUri(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return null;
      final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
      return u != null && u.host.contains('.') ? u : null;
    }

    // Their own page when we hold it, else a search that finds it.
    // We keep Instagram names; a Facebook page is only known when the
    // space gave it as its website, which small cafes often do.
    final siteUri = webUri('${c['website'] ?? ''}');
    final siteHost = (siteUri?.host ?? '').toLowerCase();
    final instaRaw = '${c['instagram'] ?? ''}'.trim();
    final Uri? instaPage = instaRaw.isEmpty
        ? (siteHost.endsWith('instagram.com') ? siteUri : null)
        : instaRaw.contains('instagram.com')
            ? webUri(instaRaw)
            : instaRaw.contains('/')
                ? null
                : Uri.tryParse('https://www.instagram.com/'
                    '${Uri.encodeComponent(instaRaw.replaceAll('@', ''))}');
    final Uri? facebookPage =
        (siteHost.endsWith('facebook.com') || siteHost.endsWith('fb.com'))
            ? siteUri
            : null;
    final Uri? ownPage = insta ? instaPage : facebookPage;
    final searchUri = Uri.https('www.google.com', '/search',
        {'q': '$spaceName $spaceCity $label'.trim()});

    Future<void> fill(void Function(void Function()) setD) async {
      String body;
      try {
        final p = await _supabase.outreachPreview(id, _waKey(c));
        body = '${p['body'] ?? ''}';
      } catch (_) {
        body = 'Hi, this is Jonathan from Nomadwise. Someone opened the '
            'claim page for ${c['space_name'] ?? 'your space'} on our site '
            'recently. If that was you, did you have any questions?';
      }
      // The claim link says where it was sent, so a visit through it
      // is known as an answer to this message.
      text.text = body.replaceAll('from=whatsapp', 'from=$channel');
      if (open) setD(() => busy = false);
    }

    Future<void> copyAndOpen(
        Uri where, void Function(void Function()) setD) async {
      if (text.text.trim().isEmpty) {
        setD(() => problem = 'The message is empty.');
        return;
      }
      // First, while the press still counts as yours: a browser
      // blocks a new tab opened after a wait.
      // The copy is asked for first: a page that has lost the focus
      // to the new tab may be refused it.
      final copy = Clipboard.setData(ClipboardData(text: text.text.trim()));
      launchUrl(where, mode: LaunchMode.externalApplication)
          .catchError((_) => false);
      openedAt ??= DateTime.now();
      try {
        await copy;
        if (open) {
          setD(() {
            opened = true;
            problem = null;
          });
        }
      } catch (_) {
        if (open) {
          setD(() {
            opened = true;
            problem = 'The message could not be copied by itself: select '
                'it above and copy it by hand.';
          });
        }
      }
    }

    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        if (!started) {
          started = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => fill(setD));
        }
        return AlertDialog(
          title: Text('$label message to ${c['space_name'] ?? 'the space'}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Still editable once opened (Jonathan, 9 Nov 2026: "at
                // least be able to update the message that I will go onto
                // send ... so that it can get recorded what I messaged
                // them"): what is here when "I sent it" is pressed is
                // what is kept.
                TextField(
                    controller: text,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                        labelText: 'Message',
                        helperText: opened ? 'Changed it before sending? Make this match what you sent, so we keep the right message.' : null,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder())),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 2, children: [
                    if (ownPage != null)
                      TextButton.icon(
                          onPressed: busy
                              ? null
                              : () => copyAndOpen(ownPage, setD),
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: Text('Copy, and open their $label')),
                    TextButton.icon(
                        onPressed:
                            busy ? null : () => copyAndOpen(searchUri, setD),
                        icon: const Icon(Icons.search, size: 16),
                        label: Text(ownPage != null
                            ? 'Copy, and search for it instead'
                            : 'Copy, and find their $label')),
                    if (siteUri != null)
                      TextButton(
                          onPressed: () => launchUrl(siteUri,
                                  mode: LaunchMode.externalApplication)
                              .catchError((_) => false),
                          child: const Text('Their website')),
                  ]),
                ),
                if (problem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(problem!,
                        style:
                            const TextStyle(color: Brand.red, fontSize: 13)),
                  ),
                const SizedBox(height: 8),
                Text(
                    opened
                        ? 'The message is copied. On their $label page '
                            'press Message, paste it and send. Then come '
                            'back and press "I sent it" so the card moves '
                            'on.'
                        : '$label does not let a message be written from '
                            'here, so this copies the words and opens '
                            '${ownPage != null ? 'their page' : 'a search for their page'}'
                            '. You paste and send it there; nothing goes '
                            'by itself.',
                    style: const TextStyle(
                        fontSize: 12, height: 1.4, color: Brand.inkMuted)),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(opened ? 'Not sent' : 'Cancel')),
            if (opened)
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        setD(() {
                          busy = true;
                          problem = null;
                        });
                        try {
                          await _supabase.outreachLogMessage(
                              id, text.text.trim(), channel,
                              at: openedAt);
                          if (open && ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (!open) return;
                          setD(() {
                            busy = false;
                            problem = _plain(e);
                          });
                        }
                      },
                child: const Text('I sent it'),
              ),
          ],
        );
      }),
    );
    open = false;
    if (!mounted) return;
    if (sent == true) {
      _snack('Recorded as sent on $label.');
      await _load();
    }
  }

  /// A WhatsApp message to the space: the number (ours, or Google's
  /// for the place), the words from the template, WhatsApp opened with
  /// both, and "I sent it" so the card moves on. Nothing is sent from
  /// here.
  Future<void> _whatsApp(Map<String, dynamic> c) async {
    if (!await _followOk(c) || !mounted) return;
    final id = '${c['id']}';
    final placeId = '${c['place_id'] ?? ''}'.trim();
    final number = TextEditingController(text: '${c['phone'] ?? ''}'.trim());
    final text = TextEditingController();
    bool busy = true;
    bool opened = false;
    bool started = false;
    bool open = true;
    String? problem;
    // The number the line holds (so a new one is saved once), and
    // whether the one in the box came from Google just now.
    String held = '${c['phone'] ?? ''}'.trim();
    bool fromGoogle = false;
    String googled = '';
    bool changed = false;
    // When WhatsApp was opened with the message: that is when it was
    // sent, not when "I sent it" is pressed afterwards.
    DateTime? openedAt;

    // Where to find a number by hand: the place on Google Maps (its
    // page shows the phone, and often a WhatsApp or website link), a
    // search, and the space's own website and Instagram when we have
    // them. Jonathan, 7 Oct 2026: "prefilled with their likely
    // WhatsApp number, or a Google link where I can then find it".
    final spaceName =
        '${c['space_name'] ?? c['venue_name'] ?? ''}'.trim();
    final spaceCity = '${c['city'] ?? c['venue_city'] ?? ''}'.trim();
    final mapsUri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$spaceName $spaceCity'.trim(),
      if (placeId.isNotEmpty) 'query_place_id': placeId,
    });
    final searchUri = Uri.https('www.google.com', '/search',
        {'q': '$spaceName $spaceCity WhatsApp'.trim()});
    Uri? webUri(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return null;
      final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
      return u != null && u.host.contains('.') ? u : null;
    }

    final siteUri = webUri('${c['website'] ?? ''}');
    final instaRaw = '${c['instagram'] ?? ''}'.trim();
    final instaUri = instaRaw.isEmpty
        ? null
        : instaRaw.contains('instagram.com')
            ? webUri(instaRaw)
            : instaRaw.contains('/')
                ? null
                : Uri.tryParse('https://www.instagram.com/'
                    '${Uri.encodeComponent(instaRaw.replaceAll('@', ''))}');
    void openLink(Uri u) {
      launchUrl(u, mode: LaunchMode.externalApplication)
          .catchError((_) => false);
    }

    // Google's number for the place. Asked by itself the first time
    // the box opens with no number, then kept on the line, so Google
    // is asked once per space and not again.
    Future<void> lookUp(void Function(void Function()) setD,
        {bool byHand = false}) async {
      if (placeId.isEmpty) {
        if (open) setD(() => busy = false);
        return;
      }
      if (open) {
        setD(() {
          busy = true;
          if (byHand) problem = null;
        });
      }
      final live = await _places.details(placeId);
      final ph = (live?.phone ?? '').trim();
      if (!open) return;
      setD(() {
        busy = false;
        if (ph.isNotEmpty) {
          number.text = ph;
          fromGoogle = true;
          googled = ph;
          problem = null;
        } else if (byHand) {
          problem = live == null
              ? 'Google could not be reached just now. Try again.'
              : 'Google has no phone number for this place. Try their '
                  'page on Google Maps or their website, or close this '
                  'and use Instagram or Facebook on the card.';
        }
      });
      // Kept for next time only when the line has no number yet: a
      // number already there is not replaced by a lookup.
      if (ph.isNotEmpty && held.isEmpty) {
        try {
          await _supabase.outreachUpdate(id, {'phone': ph});
          held = ph;
          changed = true;
        } catch (_) {}
      }
    }

    Future<void> fill(void Function(void Function()) setD) async {
      try {
        final p = await _supabase.outreachPreview(id, _waKey(c));
        text.text = '${p['body'] ?? ''}';
      } catch (_) {
        text.text = 'Hi, this is Jonathan from Nomadwise. Someone opened '
            'the claim page for ${c['space_name'] ?? 'your space'} on our '
            'site recently. If that was you, did you have any questions?';
      }
      if (!open) return;
      if (number.text.trim().isEmpty && placeId.isNotEmpty) {
        await lookUp(setD);
      } else {
        setD(() => busy = false);
      }
    }

    Uri? link() {
      final raw = number.text.trim();
      final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
      // WhatsApp needs the country code, and only a "+" says it is
      // there (Google's own numbers have it).
      if (digits.length < 8 || !raw.startsWith('+')) return null;
      return Uri.tryParse('https://wa.me/$digits'
          '?text=${Uri.encodeComponent(text.text.trim())}');
    }

    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        if (!started) {
          started = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => fill(setD));
        }
        return AlertDialog(
          title: Text('WhatsApp to ${c['space_name'] ?? 'the space'}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: number,
                    readOnly: opened,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Their number, with the country code',
                        hintText: '+62 812 3456 7890',
                        border: OutlineInputBorder())),
                if (fromGoogle && !opened && number.text.trim() == googled)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(top: 6, left: 2),
                      child: Text(
                          'Filled in from Google. Check it on their page '
                          'if you are not sure.',
                          style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: Brand.inkMuted)),
                    ),
                  ),
                if (!opened)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(spacing: 2, children: [
                      if (placeId.isNotEmpty && !fromGoogle)
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => lookUp(setD, byHand: true),
                            child:
                                const Text('Look the number up on Google')),
                      TextButton.icon(
                          onPressed: () => openLink(mapsUri),
                          icon: const Icon(Icons.map_outlined, size: 16),
                          label: const Text('Their page on Google Maps')),
                      TextButton.icon(
                          onPressed: () => openLink(searchUri),
                          icon: const Icon(Icons.search, size: 16),
                          label: const Text('Search for their WhatsApp')),
                      if (siteUri != null)
                        TextButton(
                            onPressed: () => openLink(siteUri),
                            child: const Text('Their website')),
                      if (instaUri != null)
                        TextButton(
                            onPressed: () => openLink(instaUri),
                            child: const Text('Their Instagram')),
                    ]),
                  ),
                const SizedBox(height: 10),
                // Still editable once opened (Jonathan, 9 Nov 2026: "at
                // least be able to update the message that I will go onto
                // send ... so that it can get recorded what I messaged
                // them"): what is here when "I sent it" is pressed is
                // what is kept.
                TextField(
                    controller: text,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                        labelText: 'Message',
                        helperText: opened ? 'Changed it before sending? Make this match what you sent, so we keep the right message.' : null,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder())),
                if (problem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(problem!,
                        style:
                            const TextStyle(color: Brand.red, fontSize: 13)),
                  ),
                const SizedBox(height: 8),
                Text(
                    opened
                        ? 'WhatsApp should have opened with the message '
                            'written. Send it there, then come back and '
                            'press "I sent it" so the card moves on.'
                        : 'This opens WhatsApp with the message written; '
                            'nothing goes until you press send there. The '
                            'number Google holds is the business line, '
                            'which is often on WhatsApp but not always.',
                    style: const TextStyle(
                        fontSize: 12, height: 1.4, color: Brand.inkMuted)),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: busy && opened
                    ? null
                    : () => Navigator.pop(ctx, false),
                child: Text(opened ? 'Not sent' : 'Cancel')),
            if (opened)
              OutlinedButton(
                  onPressed: () {
                    final u = link();
                    if (u != null) {
                      launchUrl(u, mode: LaunchMode.externalApplication)
                          .catchError((_) => false);
                    }
                  },
                  child: const Text('Open WhatsApp again')),
            FilledButton(
              onPressed: busy
                  ? null
                  : opened
                      ? () async {
                          setD(() {
                            busy = true;
                            problem = null;
                          });
                          try {
                            await _supabase.outreachLogWhatsApp(
                                id, text.text.trim(),
                                at: openedAt);
                            if (open && ctx.mounted) Navigator.pop(ctx, true);
                          } catch (e) {
                            if (!open) return;
                            setD(() {
                              busy = false;
                              problem = _plain(e);
                            });
                          }
                        }
                      : () async {
                          final u = link();
                          if (u == null) {
                            setD(() => problem =
                                'Start the number with + and the country '
                                'code (+62 for Indonesia), with no 0 after '
                                'it.');
                            return;
                          }
                          if (text.text.trim().isEmpty) {
                            setD(() => problem = 'The message is empty.');
                            return;
                          }
                          // First, while the press still counts as
                          // yours: a browser blocks a new tab opened
                          // after a wait.
                          launchUrl(u, mode: LaunchMode.externalApplication)
                              .catchError((_) => false);
                          openedAt ??= DateTime.now();
                          setD(() {
                            opened = true;
                            problem = null;
                          });
                          // The number is kept on the line for next time.
                          final used = number.text.trim();
                          if (used != held) {
                            try {
                              await _supabase
                                  .outreachUpdate(id, {'phone': used});
                              held = used;
                              changed = true;
                            } catch (_) {}
                          }
                        },
              child: Text(opened ? 'I sent it' : 'Open WhatsApp'),
            ),
          ],
        );
      }),
    );
    open = false;
    if (!mounted) return;
    if (sent == true) {
      _snack('Recorded as sent on WhatsApp.');
      await _load();
    } else if (opened || changed) {
      // the number may have been saved: show it on the card
      await _load();
    }
  }

  // ---------------------------------------------------- the whole picture

  static final _thousands = NumberFormat('#,##0', 'en_US');

  /// Every place we know of, each counted once, top down (Jonathan,
  /// 7 Oct 2026: "an overall top down reconciliation... a very clear
  /// funnel or breakdown"). For all places, coworking spaces, and the
  /// cafes and others.
  Widget _wholeCard() {
    final w = _whole;
    if (w == null) return _noNumbers();
    int? one(String k, String col) {
      final m = w[k];
      if (m is! Map) return col == 'all' ? 0 : null;
      if (!m.containsKey(col)) return null;
      return (m[col] as num?)?.toInt() ?? 0;
    }

    // The sum over several keys; null when one of them has no split.
    int? sum(List<String> ks, String col) {
      var t = 0;
      for (final k in ks) {
        final v = one(k, col);
        if (v == null) {
          // a key that is simply absent counts as nothing
          if (w[k] is Map) return null;
          continue;
        }
        t += v;
      }
      return t;
    }

    const unclaimed = [
      'u_replied', 'u_waiting', 'u_ready', 'u_no_email', 'u_stepped', 'u_none',
    ];
    const openLive = ['claimed', 'ours', 'tests', ...unclaimed];
    const live = ['live_closed', ...openLive];
    const known = [
      'found_unchecked', 'candidates', 'map_only', 'queue', ...live,
    ];
    final rows = <(int, String, List<String>, String?)>[
      (0, 'Places we know of', known, null),
      (1, 'Found by the nightly search, not checked yet',
          ['found_unchecked'], null),
      (1, 'Candidates waiting for your yes or no', ['candidates'], null),
      (1, 'On the map only, no page', ['map_only'], null),
      (1, 'Said yes to, page on its way', ['queue'], null),
      (1, 'Live on nomadwise.io', live, null),
      (2, 'Closed for good, page to retire', ['live_closed'], null),
      (2, 'Open', openLive, null),
      (3, 'Claimed by the owner', ['claimed'], 'claimed'),
      (3, 'Set up by us, not claimed yet', ['ours'], 'ours'),
      (3, 'Tests (one of us)', ['tests'], null),
      (3, 'Not claimed', unclaimed, null),
      (4, 'They replied', ['u_replied'], null),
      (4, 'Written to, waiting', ['u_waiting'], null),
      (4, 'Address known, not written to', ['u_ready'], null),
      (4, 'No address yet', ['u_no_email'], null),
      (4, 'Stepped off', ['u_stepped'], null),
      (4, 'Not in Outreach yet', ['u_none'], null),
      (0, 'Also in Outreach, not matched to a place yet',
          ['off_wrote', 'off_prospect'], null),
      (1, 'Wrote to us', ['off_wrote'], null),
      (1, 'Prospects we found', ['off_prospect'], null),
    ];
    final look = one('look', 'all') ?? 0;
    final retired = one('retired', 'all') ?? 0;

    Widget cell(int? v, {bool strong = false}) => SizedBox(
          width: 62,
          child: Text(v == null ? '' : _thousands.format(v),
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: v == 0 ? Brand.inkMuted : Brand.ink)),
        );
    Widget head(String t) => SizedBox(
          width: 62,
          child: Text(t,
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .3,
                  color: Brand.inkMuted)),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 8),
          const Expanded(
            child: Text('The whole picture',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          ),
          TextButton(
              onPressed: () => setState(() => _wholeOpen = !_wholeOpen),
              child: Text(_wholeOpen ? 'Hide' : 'Show')),
        ]),
        if (_wholeOpen) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(
                'Every place we know of, each counted once, from the top '
                'down. Each indented group adds up to the line above it.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
            child: Row(children: [
              const Expanded(child: SizedBox()),
              head('ALL'),
              head('COWORKING'),
              head('CAFES'),
            ]),
          ),
          for (final r in rows)
            // a line of nothing says nothing, except the totals
            if (r.$1 <= 2 || (sum(r.$3, 'all') ?? 0) > 0)
              InkWell(
                onTap: r.$4 == null
                    ? null
                    : () => _showStep(_step == r.$4 ? null : r.$4),
                child: Container(
                  margin: EdgeInsets.only(top: r.$1 == 0 ? 6 : 0),
                  padding: EdgeInsets.fromLTRB(
                      8.0 + 10 * r.$1, 4, 8, 4),
                  decoration: r.$1 == 0
                      ? const BoxDecoration(
                          border: Border(
                              top: BorderSide(color: Brand.border)))
                      : null,
                  child: Row(children: [
                    Expanded(
                      child: Text(r.$2,
                          style: TextStyle(
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: r.$1 <= 1
                                  ? FontWeight.w800
                                  : r.$1 == 2 || r.$3.length > 1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              decoration: r.$4 == null
                                  ? null
                                  : TextDecoration.underline,
                              color: r.$1 >= 4
                                  ? Brand.inkSecondary
                                  : Brand.ink)),
                    ),
                    cell(sum(r.$3, 'all'), strong: r.$1 <= 1),
                    cell(sum(r.$3, 'cw'), strong: r.$1 <= 1),
                    cell(sum(r.$3, 'cafe'), strong: r.$1 <= 1),
                  ]),
                ),
              ),
          if (look > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: InkWell(
                onTap: () => _showStep(
                    _step == 'claim_looked' ? null : 'claim_looked'),
                child: Text(
                    look == 1
                        ? '1 unclaimed space had its claim page opened '
                            'and is still to follow up'
                        : '$look unclaimed spaces had their claim page '
                            'opened and are still to follow up',
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Brand.goldTextDark,
                        decoration: TextDecoration.underline)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
            child: Text(
                'Candidates and places not checked yet are not split by '
                'kind, so the top line shows a total only. "The path" '
                'counts lines in Outreach, not places: a space can '
                'have two lines (its own, and a person who wrote to us), '
                'and places with no live page are in it too, so its '
                'numbers do not match these one for one.'
                '${retired > 0 ? ' $retired retired ${retired == 1 ? 'page is' : 'pages are'} left out.' : ''}',
                style: const TextStyle(
                    fontSize: 12, height: 1.4, color: Brand.inkMuted)),
          ),
        ],
      ]),
    );
  }

  /// A span of time in words: "same day", "8 days", "3 weeks",
  /// "5 months", "1 year and 2 months".
  static String _span(Duration d) {
    final days = d.inDays.abs();
    if (days == 0) return 'the same day';
    if (days == 1) return '1 day';
    if (days < 14) return '$days days';
    if (days < 60) return '${(days / 7).round()} weeks';
    final months = (days / 30.44).round();
    if (months < 12) return '$months months';
    final y = months ~/ 12, m = months % 12;
    final ys = y == 1 ? '1 year' : '$y years';
    if (m == 0) return ys;
    return '$ys and ${m == 1 ? '1 month' : '$m months'}';
  }

  /// Every message with a space, as a timeline (Jonathan, 4 Nov 2026:
  /// "Jul 24 isn't big enough, it's too difficult to get a sense of
  /// timeline and which is the oldest to newest"). Newest first, as the
  /// latest is what the next step answers; one tap turns it round.
  void _showHistory(Map<String, dynamic> c, List<Map<String, dynamic>> ms) {
    DateTime? at(Map<String, dynamic> m) =>
        DateTime.tryParse('${m['at'] ?? ''}')?.toLocal();
    final sorted = List<Map<String, dynamic>>.from(ms)
      ..sort((a, b) => (at(a) ?? DateTime(1970)).compareTo(at(b) ?? DateTime(1970)));
    final first = sorted.isEmpty ? null : at(sorted.first);
    final last = sorted.isEmpty ? null : at(sorted.last);
    final now = DateTime.now();
    var newestFirst = true;
    final dayFmt = DateFormat('EEE d MMMM y');
    final timeFmt = DateFormat('HH:mm');

    Widget message(Map<String, dynamic> m, bool newest, bool oldest) {
      final out = m['direction'] == 'out';
      final d = at(m);
      final fg = out ? Brand.logoNavy : Brand.red;
      return Container(
        decoration: BoxDecoration(
            color: out ? Brand.logoTealTint : Brand.bg,
            border: Border.all(
                color: newest ? fg.withValues(alpha: .45) : Colors.transparent,
                width: 1.5),
            borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: fg, borderRadius: BorderRadius.circular(10)),
                  child: Text(out ? 'We wrote' : 'They wrote',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
                Text(d == null ? 'Date unknown' : dayFmt.format(d),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: Brand.ink)),
                if (d != null)
                  Text(
                      '${timeFmt.format(d)} · ${now.difference(d).inDays < 1 ? 'today' : '${_span(now.difference(d))} ago'}',
                      style: const TextStyle(fontSize: 13, color: Brand.inkSecondary)),
                if (newest)
                  const Text('NEWEST',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6,
                          color: Brand.inkSecondary)),
                if (oldest && !newest)
                  const Text('FIRST',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6,
                          color: Brand.inkSecondary)),
              ]),
          if (m['subject'] != null && '${m['subject']}'.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('${m['subject']}',
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600, color: Brand.ink)),
          ],
          if (m['send_error'] != null) ...[
            const SizedBox(height: 4),
            Text('Failed: ${m['send_error']}',
                style: const TextStyle(fontSize: 12.5, color: Brand.red)),
          ],
          const SizedBox(height: 8),
          SelectableText('${m['body'] ?? ''}',
              style: const TextStyle(fontSize: 13.5, height: 1.45)),
        ]),
      );
    }

    // The time between two messages, on the line that joins them.
    Widget gap(Duration d) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            const SizedBox(width: 18),
            Container(width: 2, height: 26, color: Brand.border),
            const SizedBox(width: 10),
            Text('${_span(d)}${d.inDays == 0 ? '' : ' between'}',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: Brand.inkSecondary)),
          ]),
        );

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final list = newestFirst ? sorted.reversed.toList() : sorted;
        return AlertDialog(
          title: Text('${c['space_name'] ?? c['email']}'),
          content: SizedBox(
            width: 640,
            height: 520,
            child: sorted.isEmpty
                ? const Text('Nothing yet.')
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                              '${sorted.length} ${sorted.length == 1 ? 'message' : 'messages'}'
                              '${first != null && last != null && sorted.length > 1 ? ' over ${_span(last.difference(first))}, ${DateFormat('MMM y').format(first)} to ${DateFormat('MMM y').format(last)}' : ''}'
                              '${last != null ? '. Last one ${now.difference(last).inDays < 1 ? 'today' : '${_span(now.difference(last))} ago'}.' : ''}',
                              style: const TextStyle(
                                  fontSize: 13.5, color: Brand.inkSecondary)),
                          if (sorted.length > 1)
                            TextButton.icon(
                                onPressed: () => set(() => newestFirst = !newestFirst),
                                icon: Icon(
                                    newestFirst ? Icons.arrow_downward : Icons.arrow_upward,
                                    size: 16),
                                label: Text(newestFirst
                                    ? 'Newest first (show oldest first)'
                                    : 'Oldest first (show newest first)')),
                        ]),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(children: [
                        for (var i = 0; i < list.length; i++) ...[
                          if (i > 0)
                            gap((at(list[i]) ?? now).difference(at(list[i - 1]) ?? now)),
                          message(list[i], identical(list[i], sorted.last),
                              identical(list[i], sorted.first)),
                        ],
                      ]),
                    ),
                  ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        );
      }),
    );
  }

  // =============================================== To do / Waiting / Done
  // Jonathan, 25 Oct 2026: "I'm really wanting to simplify so i can
  // understand clearly what action to take" and "make as if we're a
  // fully funded startup, with a premium setup". Outreach opens on To
  // do: one list, most urgent first, each line with the one thing to
  // do. Waiting holds the lines where the next move is theirs, Done the
  // ones with nothing to do. Everything is the old screen: the numbers
  // and every list. "Not now" is gone: a line leaves the lists with a
  // reason (migration 225).

  /// What a write button does, read from the line: Reply only when they
  /// wrote last.
  static String _writeLabel(Map<String, dynamic> c) {
    final inAt = DateTime.tryParse('${c['last_in_at'] ?? ''}');
    final outAt = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    if (inAt != null && (outAt == null || inAt.isAfter(outAt))) return 'Reply';
    if (inAt == null && outAt == null) return 'Make contact';
    return 'Follow up';
  }

  static String _agoOf(dynamic iso) {
    final d = DateTime.tryParse('${iso ?? ''}');
    return d == null ? '' : _ago(d.toLocal());
  }

  static String _kindWord(dynamic k) => switch ('${k ?? ''}') {
        'coworking' => 'Coworking space',
        'cafe' => 'Cafe',
        'coliving' => 'Coliving',
        'hotel' => 'Hotel',
        'restaurant' => 'Restaurant',
        '' || 'null' => '',
        final o => o[0].toUpperCase() + o.substring(1),
      };

  static String _placeLine(dynamic kind, dynamic city, dynamic country) => [
        _kindWord(kind),
        [city, country]
            .where((x) => x != null && '$x'.trim().isNotEmpty)
            .join(', '),
      ].where((x) => x.isNotEmpty).join(' · ');

  static String _clip(String s, int n) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= n ? t : '${t.substring(0, n).trimRight()}...';
  }

  String _tab = 'todo';

  /// What the number beside Outreach in the menu is made of, with names
  /// (migration 301), shown at the top of To do.
  Map<String, dynamic>? _menuParts;

  /// The top of To do: who is behind the number beside Outreach, each
  /// name a tap away from its line (Jonathan, 10 Nov 2026: "i want to be
  /// able to know how to action that 1").
  Widget _menuNumberBox() {
    final m = _menuParts;
    if (m == null) return const SizedBox.shrink();
    List<String> names(String k) =>
        (m[k] as List?)?.map((e) => '$e').toList() ?? const <String>[];
    final rows = <(String, String, String)>[
      for (final x in names('replied_names'))
        (x, 'wrote back and waits for your answer', 'They wrote back'),
      for (final x in names('follow_up_names'))
        (x, 'the follow-up date you set has come', 'They showed interest'),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
          color: Brand.accentTint, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Waiting on you (the number beside Outreach)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Brand.ink)),
        const SizedBox(height: 6),
        for (final r in rows)
          InkWell(
            onTap: () {
              _search.text = r.$1;
              _searchChanged();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                const Icon(Icons.circle, size: 8, color: Brand.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: r.$1,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: ': ${r.$2}. In the list under "${r.$3}".'),
                  ]), style: const TextStyle(fontSize: 13, height: 1.4)),
                ),
                const SizedBox(width: 6),
                const Text('Show',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: Brand.accent)),
              ]),
            ),
          ),
      ]),
    );
  }
  Map<String, List<Map<String, dynamic>>>? _board;
  String? _boardError;
  Map<String, Map<String, dynamic>> _asides = const {};
  Map<String, int> _allCounts = const {};
  final Map<String, List<Map<String, dynamic>>?> _doneRows = {};
  final Set<String> _doneOpen = {};
  final Set<String> _rowOpen = {};
  int _boardReq = 0;

  Future<void> _loadBoard() async {
    final n = ++_boardReq;
    try {
      final r = await Future.wait([
        _supabase.outreachList(stage: 'replied', limit: 300),
        _supabase.outreachList(stage: '', step: 'claim_looked', limit: 150),
        _supabase.outreachList(stage: '', step: 'signed_up', limit: 150),
        _supabase.outreachList(stage: '', step: 'follow_up', limit: 150),
        _supabase.outreachList(stage: 'ours', limit: 100),
        _supabase.outreachList(stage: '', step: 'waiting', limit: 300),
      ]);
      final asides = await _supabase.outreachAsides();
      final counts = await _supabase.outreachCounts();
      if (!mounted || n != _boardReq) return;
      setState(() {
        _board = {
          'replied': r[0],
          'looked': r[1],
          'signed': r[2],
          'due': r[3],
          'ours': r[4],
          'waiting': r[5],
        };
        _asides = asides;
        _allCounts = counts;
        _boardError = null;
      });
      if (widget.tidy && !_tidyOpened) {
        _tidyOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _tidyReplies();
        });
      }
      for (final k in _doneOpen.toList()) {
        _loadDone(k);
      }
    } catch (e) {
      if (mounted && n == _boardReq) setState(() => _boardError = _plain(e));
    }
  }

  Future<void> _loadDone(String key) async {
    try {
      final rows = await _supabase.outreachList(stage: key, limit: 200);
      if (mounted) setState(() => _doneRows[key] = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _doneRows[key] = const []);
      _snack(_plain(e), bad: true);
    }
  }

  /// We wrote after [at] (or after the line began, when [at] is null):
  /// the next move is theirs, so the line is waiting, not to do.
  static bool _wroteSince(Map<String, dynamic> c, dynamic at) {
    final out = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    if (out == null) return false;
    final a = DateTime.tryParse('${at ?? ''}');
    return a == null || !a.isAfter(out);
  }

  static bool _closedLine(Map<String, dynamic> c) =>
      const {'claimed', 'verified', 'declined', 'unsubscribed', 'not_now', 'bounced'}
          .contains('${c['stage']}') ||
      c['aside'] == true ||
      c['is_test'] == true;

  /// Everything that needs us, most urgent first; a line once only.
  /// A message older than this, on a space we set up, is history
  /// rather than something to answer.
  static const _staleWroteDays = 60;

  List<_Task> _tasks() {
    final b = _board;
    if (b == null) return const [];
    final seen = <String>{};
    final out = <_Task>[];

    void add(String kind, Map<String, dynamic> c, String why) {
      final id = '${c['id']}';
      if (!seen.add(id)) return;
      out.add(_Task(
          kind: kind,
          id: id,
          name: '${c['space_name'] ?? c['venue_name'] ?? c['email'] ?? 'A space'}',
          sub: _placeLine(c['kind'], c['city'] ?? c['venue_city'],
              c['country'] ?? c['venue_country']),
          why: why,
          c: c));
    }

    // 1. They wrote, and we have not answered since.
    for (final c in b['replied'] ?? const <Map<String, dynamic>>[]) {
      final inAt = DateTime.tryParse('${c['last_in_at'] ?? ''}');
      final outAt = DateTime.tryParse('${c['last_out_at'] ?? ''}');
      if (outAt != null && (inAt == null || !inAt.isAfter(outAt))) continue;
      if (c['aside'] == true || c['is_test'] == true) continue;
      final said = '${c['last_in'] ?? ''}'.trim();
      add(
          'reply',
          c,
          inAt == null
              ? 'Marked as replied. Their message is not in Outreach yet.'
              : 'Wrote to us ${_ago(inAt.toLocal())}'
                  '${said.isEmpty ? '.' : ': "${_clip(said, 110)}"'}');
    }

    // 2. Signs of interest.
    for (final c in b['signed'] ?? const <Map<String, dynamic>>[]) {
      if (_closedLine(c) || _snoozed(c)) continue;
      final u = c['signup'] is Map ? c['signup'] as Map : const {};
      if (_wroteSince(c, u['at'])) continue;
      add('follow_up', c,
          'Made an account on the map ${_agoOf(u['at'])} but has not claimed the page.');
    }
    for (final c in b['looked'] ?? const <Map<String, dynamic>>[]) {
      if (_closedLine(c) || _snoozed(c)) continue;
      final l = c['claim_look'] is Map ? c['claim_look'] as Map : const {};
      if (_wroteSince(c, l['last_at'])) continue;
      final form = '${l['form_email'] ?? ''}'.trim();
      // What decides whether to write again or leave them to it
      // (Jonathan, 11 Nov 2026: "I'm pretty sure they've already done
      // that before, and I don't want to repeatedly send them a
      // message"): how often they have looked, and when we last wrote.
      final opens = (l['opens'] as num?)?.toInt() ?? 1;
      final again = opens > 1 ? ', visit $opens in the last two months' : '';
      final wrote = c['last_out_at'] == null
          ? ''
          : ' We last wrote ${_agoOf(c['last_out_at'])}.';
      add(
          'follow_up',
          c,
          form.isNotEmpty
              ? 'Began the claim form ${_agoOf(l['last_at'])} and stopped.$wrote'
              : 'Looked at their claim page ${_agoOf(l['last_at'])} from '
                  'near the space$again. No claim yet. One friendly note, '
                  'then leave it.');
    }
    for (final c in b['due'] ?? const <Map<String, dynamic>>[]) {
      if (_closedLine(c) || _snoozed(c)) continue;
      add('follow_up', c,
          'We wrote ${_agoOf(c['last_out_at'])} and the follow-up date has come.');
    }

    // 3. New pages: an address to write to, or one to find.
    for (final p in _newPages ?? const <Map<String, dynamic>>[]) {
      final id = '${p['contact_id'] ?? ''}';
      if (id.isEmpty ||
          p['ours'] == true ||
          p['claimed_at'] != null ||
          p['written_at'] != null ||
          '${p['stage'] ?? 'new'}' != 'new') {
        continue;
      }
      if (!seen.add(id)) continue;
      final hasEmail = '${p['email'] ?? ''}'.isNotEmpty;
      final live = _agoOf(p['live_at']);
      out.add(_Task(
          kind: hasEmail ? 'make_contact' : 'add_address',
          id: id,
          name: '${p['name'] ?? 'A new page'}',
          sub: _placeLine(p['type'], p['city'], p['country']),
          why: hasEmail
              ? 'New page, live $live. They have not heard from us.'
              : p['address_looked'] != null &&
                          p['address_looked'] != false ||
                      '${p['website'] ?? ''}'.isEmpty
                  ? 'New page, live $live. No email on their website: add '
                      'one, or WhatsApp them.'
                  : 'New page, live $live. Still looking on their website '
                      'for an email.',
          page: p));
    }

    // 4. Set up by us, never claimed.
    for (final c in b['ours'] ?? const <Map<String, dynamic>>[]) {
      if (_wroteSince(c, c['last_in_at'])) continue; // waiting for them
      final inAt = DateTime.tryParse('${c['last_in_at'] ?? ''}');
      // A message from them in the last two months still wants an
      // answer. An old one (Ofis Voyvoda wrote in Sep 2024, and that
      // was dealt with at the time) is history: the next move is to
      // tell them about their Owner account (Jonathan, 29 Oct 2026).
      if (inAt != null &&
          DateTime.now().difference(inAt).inDays <= _staleWroteDays) {
        add('reply', c,
            'Wrote to us ${_ago(inAt.toLocal())}. Set up by us, not claimed yet.');
        continue;
      }
      add(
          'owner_ready',
          c,
          inAt == null
              ? 'Set up by us and never claimed. Tell them their Owner account is ready.'
              : 'Set up by us; last heard from them ${_ago(inAt.toLocal())}. '
                  'Tell them about their Owner account.');
    }
    return out;
  }

  /// Lines where we wrote and the next move is theirs.
  List<Map<String, dynamic>> _waitingRows(List<_Task> tasks) {
    final b = _board;
    if (b == null) return const [];
    final todo = {for (final t in tasks) t.id};
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final c in [...?b['waiting'], ...?b['replied'], ...?b['ours']]) {
      final id = '${c['id']}';
      if (todo.contains(id) || !seen.add(id)) continue;
      // Set up by us and written to: waiting too, whatever its stage.
      final ours = c['owner'] is Map && (c['owner'] as Map)['mine'] == false;
      if (ours && c['last_out_at'] == null) continue;
      if (!ours && !const {'contacted', 'replied'}.contains('${c['stage']}')) continue;
      if (c['aside'] == true || c['is_test'] == true) continue;
      out.add(c);
    }
    out.sort((a, b) => '${b['last_out_at'] ?? ''}'.compareTo('${a['last_out_at'] ?? ''}'));
    return out;
  }

  static const _doneKinds = <(String, String, String)>[
    ('claimed', 'Claimed their page',
        'The claim emails went out by themselves.'),
    ('verified', 'On Premium', 'Paying spaces.'),
    ('not_now', 'Put aside', 'No way to reach them. Bring back undoes it.'),
    ('declined', 'Said no', 'They told us they are not interested.'),
    ('aside', 'Not for outreach', 'Not a fit, or other business.'),
    ('unsubscribed', 'Unsubscribed', 'We never write to them again.'),
    ('bounced', 'Email bounced', 'The address did not work.'),
  ];

  int _doneCount(String key) =>
      key == 'aside' ? (_allCounts['_aside'] ?? 0) : (_allCounts[key] ?? 0);

  // ------------------------------------------------------------ views

  Widget _boardTabs(int todo, int waiting) {
    final done = _doneKinds.fold<int>(0, (a, k) => a + _doneCount(k.$1));
    Widget tab(String key, String label, int? count) => _pill(label,
        count: count,
        on: _tab == key,
        color: key == 'todo' ? Brand.red : Brand.ink,
        idle: Brand.ink,
        onTap: () {
          setState(() => _tab = key);
          if (key != 'all') {
            _loadBoard();
          } else if (_search.text.trim().isNotEmpty) {
            _load(); // what was typed on another tab, asked of the database
          }
        });
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        tab('todo', 'To do', _board == null ? null : todo),
        tab('waiting', 'Waiting', _board == null ? null : waiting),
        tab('done', 'Done', _board == null ? null : done),
        tab('all', 'Everything', null),
      ]),
    );
  }

  Widget _groupHeading(String text, int n) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
        child: Text('${text.toUpperCase()}  ·  $n',
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
                color: Brand.inkMuted)),
      );

  Widget _boardWaitBox() {
    if (_boardError != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(_boardError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.red)),
          const SizedBox(height: 8),
          TextButton(onPressed: _loadBoard, child: const Text('Try again')),
        ]),
      );
    }
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: CircularProgressIndicator(color: Brand.red)),
    );
  }

  // ------------------------------------------------- old replies tidy-up

  /// Boxes that say "they replied" where their last message is over a
  /// month old (Jonathan, 3 Nov 2026: in Today they kept asking for an
  /// answer that was given long ago, or never will be).
  static const _oldReplyDays = 30;
  bool _tidyOpened = false;

  List<Map<String, dynamic>> get _oldReplies {
    final cut = DateTime.now().subtract(const Duration(days: _oldReplyDays));
    return [
      for (final c in _board?['replied'] ?? const <Map<String, dynamic>>[])
        if ('${c['stage']}' == 'replied' &&
            c['is_test'] != true &&
            c['aside'] != true &&
            (DateTime.tryParse('${c['last_in_at'] ?? c['stage_at'] ?? ''}')
                    ?.isBefore(cut) ??
                false))
          c,
    ];
  }

  Widget _tidyBanner(int n) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
            color: Brand.goldTint, borderRadius: BorderRadius.circular(14)),
        child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                    '$n ${n == 1 ? 'box says' : 'boxes say'} they replied, but '
                    'the last message is over a month old. Settle '
                    '${n == 1 ? 'it' : 'them'} so To do only shows what '
                    'really waits for us.',
                    style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: Brand.goldTextDark)),
              ),
              FilledButton(
                  onPressed: _tidyReplies,
                  child: const Text('Tidy them, one tap each')),
            ]),
      );

  /// One window, one line per old reply: Still talking (back to
  /// Waiting, follow up in a week), Done with them (put aside, the
  /// reason noted), or Not now (put aside, comes back in 3 months).
  Future<void> _tidyReplies() async {
    final rows = List<Map<String, dynamic>>.from(_oldReplies);
    if (rows.isEmpty) {
      _snack('No old replies to tidy.');
      return;
    }
    final today = DateFormat('d MMM').format(DateTime.now());
    String iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
    String notes(Map<String, dynamic> c, String line) => [
          if ('${c['notes'] ?? ''}'.trim().isNotEmpty) '${c['notes']}'.trim(),
          line,
        ].join('\n');
    var done = 0;
    final busy = <String>{};
    // Lines showing the whole email (Jonathan, 3 Nov 2026: "I need to be
    // able to see the full email" to decide).
    final full = <String>{};
    // which line is on screen
    var at = 0;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Future<void> act(Map<String, dynamic> c, String how) async {
          // one press at a time for each line
          if (!busy.add('${c['id']}')) return;
          final now = DateTime.now();
          final fields = switch (how) {
            'talking' => {
                'stage': 'contacted',
                'follow_up_on': iso(now.add(const Duration(days: 7))),
                'notes': notes(c, 'Old reply tidied $today: still talking, '
                    'follow up in a week.'),
              },
            'done' => {
                'stage': 'not_now',
                'follow_up_on': '',
                'notes': notes(c, 'Old reply tidied $today: done with them.'),
              },
            _ => {
                'stage': 'not_now',
                'follow_up_on': iso(now.add(const Duration(days: 90))),
                'notes': notes(c, 'Old reply tidied $today: not now, ask '
                    'again in 3 months.'),
              },
          };
          try {
            await _supabase.outreachUpdate('${c['id']}', fields);
            done++;
            if (!ctx.mounted) return;
            set(() => rows.remove(c));
            if (rows.isEmpty) Navigator.pop(ctx);
          } catch (e) {
            busy.remove('${c['id']}');
            if (mounted) _snack(_plain(e), bad: true);
          }
        }

        // Most of the time the next step is the claim email (Jonathan,
        // 4 Nov 2026: "an option for this would be great straight
        // away"). It opens in the usual email window, to read first;
        // once sent, the line is settled.
        Future<void> invite(Map<String, dynamic> c) async {
          if (!busy.add('${c['id']}')) return;
          final theirOwn = c['stage'] == 'claimed' || c['stage'] == 'verified';
          final sent = await _reply(c,
              template: theirOwn
                  ? null
                  : (c['on_site'] == true ? 'reply_we_know_you' : 'reply_listing'));
          busy.remove('${c['id']}');
          if (!sent || !ctx.mounted) return;
          done++;
          set(() => rows.remove(c));
          if (rows.isEmpty) Navigator.pop(ctx);
        }

        // One at a time (Jonathan, 9 Nov 2026, on the phone: "Ui could be
        // better"): the space, what they wrote, and the choices fixed at
        // the bottom; deciding moves on to the next.
        if (rows.isEmpty) return const SizedBox.shrink();
        if (at >= rows.length) at = 0;
        final c = rows[at];
        final id = '${c['id']}';
        final msg = '${c['last_in'] ?? ''}'.trim();
        final open = full.contains(id);
        final many = ((c['message_count'] as num?) ?? 0) > 1;
        final theirOwn = c['stage'] == 'claimed' || c['stage'] == 'verified';
        final hasEmail = '${c['email'] ?? ''}'.trim().isNotEmpty;
        final narrow = MediaQuery.sizeOf(ctx).width < 600;

        Widget choice(String label, String how, String hint) => Expanded(
              child: Tooltip(
                message: hint,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  onPressed: () => act(c, how),
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5)),
                ),
              ),
            );

        final body = Column(
            mainAxisSize: narrow ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // header: what this is, where you are, close
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                child: Row(children: [
                  const Expanded(
                    child: Text('Old replies to settle',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                  Text('${at + 1} of ${rows.length}',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700,
                          color: Brand.inkSecondary)),
                  IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                      value: (done + at) / (done + rows.length).clamp(1, 1 << 30),
                      minHeight: 4,
                      backgroundColor: Brand.field,
                      color: Brand.success),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                fit: narrow ? FlexFit.tight : FlexFit.loose,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c['space_name'] ?? c['email'] ?? 'A space'}',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800,
                                color: Brand.ink, height: 1.25)),
                        const SizedBox(height: 4),
                        Text(
                            [
                              if ('${c['city'] ?? ''}'.trim().isNotEmpty)
                                '${c['city']}'.trim(),
                              'they wrote ${_agoOf(c['last_in_at'] ?? c['stage_at'])}',
                            ].join(' · '),
                            style: const TextStyle(
                                fontSize: 13, color: Brand.inkSecondary)),
                        const SizedBox(height: 14),
                        if (msg.isNotEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            decoration: BoxDecoration(
                                color: Brand.bg,
                                borderRadius: BorderRadius.circular(12)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText(
                                      open ? msg : _clip(msg.replaceAll(RegExp(r'\s+'), ' '), 260),
                                      style: const TextStyle(
                                          fontSize: 14, height: 1.5, color: Brand.ink)),
                                  if (msg.length > 260 || msg.contains('\n'))
                                    GestureDetector(
                                      onTap: () => set(() =>
                                          open ? full.remove(id) : full.add(id)),
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(open ? 'Show less' : 'Read the whole email',
                                            style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: Brand.accent)),
                                      ),
                                    ),
                                ]),
                          )
                        else
                          const Text('Their message is not in Outreach.',
                              style: TextStyle(fontSize: 13.5, color: Brand.inkMuted)),
                        if (many)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 4)),
                              onPressed: () async {
                                try {
                                  final ms = await _supabase.outreachMessages(id);
                                  if (!mounted) return;
                                  _showHistory(c, ms);
                                } catch (e) {
                                  if (mounted) _snack(_plain(e), bad: true);
                                }
                              },
                              icon: const Icon(Icons.forum_outlined, size: 17),
                              label: Text('See all ${c['message_count']} messages'),
                            ),
                          ),
                      ]),
                ),
              ),
              const Divider(height: 1),
              // the choices, always in reach
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasEmail)
                        FilledButton.icon(
                            style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10))),
                            onPressed: () => invite(c),
                            icon: const Icon(Icons.mail_outline, size: 18),
                            label: Text(theirOwn
                                ? 'Email their Owner account link'
                                : 'Invite to claim')),
                      const SizedBox(height: 8),
                      Row(children: [
                        choice('Still talking', 'talking',
                            'Back to Waiting, and a follow-up in a week'),
                        const SizedBox(width: 8),
                        choice('Done', 'done', 'Off the lists for good'),
                        const SizedBox(width: 8),
                        choice('Not now', 'later', 'Off the lists, back in To do in 3 months'),
                      ]),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Expanded(
                          child: Text(
                              'Still talking: follow up in a week · Done: off the '
                              'lists · Not now: back in 3 months',
                              style: TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
                        ),
                        if (rows.length > 1)
                          TextButton(
                              onPressed: () => set(() => at = (at + 1) % rows.length),
                              child: const Text('Skip')),
                      ]),
                    ]),
              ),
            ]);

        // A phone gets the whole screen; a wide screen a window.
        if (narrow) {
          return Dialog.fullscreen(child: SafeArea(child: body));
        }
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
              child: body),
        );
      }),
    );
    if (!mounted) return;
    if (done > 0) _snack('$done settled.');
    await _load();
  }

  Widget _todoView(List<_Task> tasks) {
    if (_board == null) return _boardWaitBox();
    if (tasks.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
            color: Brand.surface,
            border: Border.all(color: Brand.border),
            borderRadius: BorderRadius.circular(14)),
        child: const Column(children: [
          Icon(Icons.task_alt, size: 36, color: Brand.success),
          SizedBox(height: 10),
          Text('Nothing needs you right now',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          SizedBox(height: 4),
          Text('Replies, signs of interest and new pages show up here as '
              'they come in.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Brand.inkSecondary)),
        ]),
      );
    }
    final old = _oldReplies;
    const groups = <(String, String)>[
      ('reply', 'They wrote to us'),
      ('follow_up', 'They showed interest'),
      ('make_contact', 'New pages to contact'),
      ('add_address', 'New pages that need an address'),
      ('owner_ready', 'Set up by us, not claimed'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _menuNumberBox(),
      if (old.isNotEmpty) _tidyBanner(old.length),
      for (final g in groups)
        if (tasks.any((t) => t.kind == g.$1)) ...[
          _groupHeading(g.$2, tasks.where((t) => t.kind == g.$1).length),
          for (final t in tasks.where((t) => t.kind == g.$1)) _taskRow(t),
        ],
    ]);
  }

  /// Left alone until a day that has not come (migration 313).
  static bool _snoozed(Map<String, dynamic> c) {
    final till = DateTime.tryParse('${c['snooze_until'] ?? ''}');
    return till != null && till.isAfter(DateTime.now());
  }

  /// Snooze: leave the space alone for a while, to see whether they
  /// claim by themselves (Jonathan, 11 Nov 2026, on Madeira Friends Hub:
  /// "I want the opportunity to delay the suggestion, to wait if they
  /// try and claim again on their own"). It is off To do until the day
  /// picked, whatever they open in the meantime; a claim ends it for
  /// good; otherwise it is back that day.
  Future<void> _snooze(String id, String name) async {
    String day(int d) => DateFormat('EEE d MMM')
        .format(DateTime.now().add(Duration(days: d)));
    final days = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Give $name time'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Text(
                'It leaves To do until the day you pick, whatever they open '
                'in the meantime. If they claim before then, it never comes '
                'back. If they have not, it is back in To do that day.',
                style: TextStyle(
                    fontSize: 13.5, height: 1.4, color: Brand.inkSecondary)),
          ),
          for (final (d, label) in const [
            (3, '3 days'),
            (7, '1 week'),
            (14, '2 weeks'),
            (30, '1 month'),
          ])
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: Text('$label  ·  until ${day(d)}',
                    style: const TextStyle(fontSize: 15))),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(color: Brand.inkMuted))),
        ],
      ),
    );
    if (days == null || !mounted) return;
    try {
      await _supabase.outreachSnooze(id, days);
      if (!mounted) return;
      _snack('$name is left until ${day(days)}. Back in To do then, unless '
          'they claim first.');
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// Ends a snooze now: the space is judged again as it stands.
  Future<void> _wake(String id, String name) async {
    try {
      await _supabase.outreachSnooze(id, 0);
      if (!mounted) return;
      _snack('The snooze on $name is over.');
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// One line of To do: who, why, and the one thing to do.
  Widget _taskRow(_Task t) {
    final c = t.c;
    final p = t.page;
    final (IconData icon, Color fg, Color bg) = switch (t.kind) {
      'reply' => (Icons.mark_email_unread_outlined, Brand.red, Brand.accentTint),
      'follow_up' => (Icons.visibility_outlined, Brand.goldTextDark, Brand.goldTint),
      'owner_ready' => (Icons.storefront_outlined, Brand.logoNavy, Brand.logoTealTint),
      _ => (Icons.fiber_new_outlined, Brand.logoNavy, Brand.logoTealTint),
    };
    final String label = switch (t.kind) {
      'reply' => 'Reply',
      'follow_up' => 'Follow up',
      'make_contact' => 'Make contact',
      'add_address' => 'Add address',
      _ => 'Write to them',
    };
    Future<void> primary() async {
      switch (t.kind) {
        case 'make_contact':
          if (p != null) await _openNewPage(p, write: true);
        case 'add_address':
          if (p != null) await _openNewPage(p, write: false);
        case 'owner_ready':
          // Already on Premium because we put them on it: the email
          // says so instead of offering it (migration 229).
          if (c != null) {
            await _reply(c,
                template: '${c['listing_tier'] ?? ''}' == 'verified'
                    ? 'reply_we_know_you_premium'
                    : 'reply_we_know_you');
          }
        default:
          if (c != null) await _reply(c);
      }
    }

    Future<void> whatsApp() async {
      if (c != null) return _whatsApp(c);
      if (p != null) return _withLine(p, _whatsApp);
    }

    // A follow-up that would go too soon after our last message: its
    // buttons are grey and say from when (13 Nov 2026).
    final till = t.kind == 'follow_up' && c != null ? _heldUntil(c) : null;
    final heldNote = till == null
        ? ''
        : ' Too soon to write again: held until '
            '${DateFormat('EEE d MMM').format(till.toLocal())}.';
    final open = c != null && _rowOpen.contains(t.id);
    return _rowShell(
      icon: icon,
      fg: fg,
      bg: bg,
      name: t.name,
      sub: t.sub,
      why: t.why + heldNote + _askedNote(c?['venue_id'] ?? p?['venue_id']),
      open: open,
      onToggle: c == null
          ? null
          : () => setState(() => open ? _rowOpen.remove(t.id) : _rowOpen.add(t.id)),
      actions: [
        FilledButton.icon(
            onPressed: primary,
            style: till != null ? _heldFilled : null,
            icon: Icon(
                t.kind == 'add_address'
                    ? Icons.alternate_email
                    : Icons.send_rounded,
                size: 16),
            label: Text(till != null ? _heldWord(till) : label)),
        if (t.kind != 'reply')
          TextButton.icon(
              onPressed: whatsApp,
              style: till != null ? _heldPlain : null,
              icon: const Icon(Icons.chat_outlined, size: 16),
              label: const Text('WhatsApp')),
        // Their "website" is a Facebook page: a message there reaches
        // the business itself (Jonathan, 26 Oct 2026).
        if (t.kind != 'reply' &&
            RegExp(r'(^|[/.])(facebook\.com|fb\.com|fb\.me)(/|$)').hasMatch(
                '${c?['website'] ?? p?['website'] ?? ''}'.toLowerCase()))
          TextButton.icon(
              onPressed: () async {
                if (c != null) return _social(c, 'facebook');
                if (p != null) return _withLine(p, (x) => _social(x, 'facebook'));
              },
              icon: const Icon(Icons.facebook, size: 16),
              label: const Text('Facebook')),
        // Not now, and not never: leave them to claim by themselves.
        if (t.kind == 'follow_up' && c != null)
          TextButton.icon(
              onPressed: () => _snooze(t.id, t.name),
              icon: const Icon(Icons.snooze, size: 16),
              label: const Text('Snooze')),
      ],
      who: c,
      menu: [
        ('edit', 'Edit details'),
        if (c != null) ..._assignMenu(c),
        // A space set up by us has a page of its own: it is not
        // taken off, it waits until they claim.
        if (t.kind != 'owner_ready') ('remove', 'Remove from To do...'),
      ],
      onMenu: (k) async {
        if (k.startsWith('assign:')) {
          if (c != null) await _assign(c, k.substring(7));
        } else if (k == 'edit') {
          if (c != null) {
            await _editContact(c);
          } else if (p != null) {
            await _openNewPage(p, write: false);
          }
        } else {
          await _remove(t.id, t.name, c: c, page: p);
        }
      },
      detail: open && c != null ? _card(c) : null,
    );
  }

  /// The frame every line on To do, Waiting and Done shares.
  Widget _rowShell({
    required IconData icon,
    required Color fg,
    required Color bg,
    required String name,
    required String sub,
    required String why,
    required bool open,
    required VoidCallback? onToggle,
    required List<Widget> actions,
    required List<(String, String)> menu,
    required Future<void> Function(String) onMenu,
    Widget? detail,
    Map<String, dynamic>? who,
  }) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: Brand.ink)),
            if ('${who?['assigned_to'] ?? ''}'.trim().isNotEmpty) _whoChip(who),
          ]),
      if (sub.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(sub,
              style: const TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
        ),
      if (why.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(why,
              style: const TextStyle(
                  fontSize: 13.5, height: 1.4, color: Brand.inkSecondary)),
        ),
    ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
          color: Brand.surface,
          border: Border.all(color: Brand.border),
          borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (onToggle == null)
                      info
                    else
                      InkWell(
                          onTap: onToggle,
                          borderRadius: BorderRadius.circular(6),
                          child: info),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: actions),
                    ],
                  ]),
            ),
            if (onToggle != null && !narrow)
              IconButton(
                  tooltip: open ? 'Hide the details' : 'Show the details',
                  onPressed: onToggle,
                  icon: Icon(open ? Icons.expand_less : Icons.expand_more,
                      color: Brand.inkMuted)),
            if (menu.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_horiz, color: Brand.inkMuted),
                onSelected: (k) => onMenu(k),
                itemBuilder: (_) => [
                  for (final m in menu)
                    PopupMenuItem(value: m.$1, child: Text(m.$2)),
                ],
              ),
          ]),
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: detail,
          ),
      ]),
    );
  }

  Widget _waitingView(List<Map<String, dynamic>> rows) {
    if (_board == null) return _boardWaitBox();
    if (rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Text('Nobody to wait for. Lines show up here once we have written.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Brand.inkMuted)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final c in rows) _waitRow(c),
    ]);
  }

  Widget _waitRow(Map<String, dynamic> c) {
    final id = '${c['id']}';
    final outAt = DateTime.tryParse('${c['last_out_at'] ?? ''}');
    // When a follow-up may go (13 Nov 2026): held until then.
    final nextAt = _followFrom(c)?.from;
    final heldTill = _heldUntil(c);
    final wrote = outAt == null ? 'We wrote to them.' : 'We wrote ${_ago(outAt.toLocal())}.';
    final next = nextAt == null
        ? ''
        : nextAt.isAfter(DateTime.now())
            ? ' Follow up from ${DateFormat('EEE d MMM').format(nextAt.toLocal())} if they stay quiet.'
            : ' No answer yet: a follow-up can go now.';
    // Snoozed (migration 313): say until when, and offer to end it.
    final snoozed = _snoozed(c);
    final till = DateTime.tryParse('${c['snooze_until'] ?? ''}');
    final snoozeNote = snoozed && till != null
        ? ' Snoozed until ${DateFormat('EEE d MMM').format(till.toLocal())}: '
            'back in To do then, unless they claim first.'
        : '';
    final open = _rowOpen.contains(id);
    return _rowShell(
      icon: Icons.hourglass_empty,
      fg: Brand.inkSecondary,
      bg: Brand.field,
      name: '${c['space_name'] ?? c['venue_name'] ?? c['email'] ?? 'A space'}',
      sub: _placeLine(c['kind'], c['city'] ?? c['venue_city'],
          c['country'] ?? c['venue_country']),
      why: '$wrote${snoozed ? snoozeNote : next}${_askedNote(c['venue_id'])}',
      open: open,
      onToggle: () => setState(() => open ? _rowOpen.remove(id) : _rowOpen.add(id)),
      actions: [
        OutlinedButton(
            onPressed: () => _logReply(c), child: const Text('They replied')),
        TextButton(
            onPressed: () => _reply(c),
            style: heldTill != null ? _heldPlain : null,
            child: Text(heldTill != null ? _heldWord(heldTill) : 'Follow up now')),
      ],
      who: c,
      menu: [
        ('edit', 'Edit details'),
        ..._assignMenu(c),
        if (snoozed) ('wake', 'End the snooze'),
        if (!(c['owner'] is Map && (c['owner'] as Map)['mine'] == false))
          ('remove', 'Remove from Waiting...'),
      ],
      onMenu: (k) => k.startsWith('assign:')
          ? _assign(c, k.substring(7))
          : k == 'edit'
              ? _editContact(c)
              : k == 'wake'
                  ? _wake(id, '${c['space_name'] ?? 'this space'}')
                  : _remove(id, '${c['space_name'] ?? 'this space'}', c: c),
      detail: open ? _card(c) : null,
    );
  }

  Widget _doneView() {
    if (_board == null) return _boardWaitBox();
    final kinds = [
      for (final k in _doneKinds)
        if (_doneCount(k.$1) > 0 || _doneOpen.contains(k.$1)) k,
    ];
    if (kinds.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Text('Nothing here yet.',
            textAlign: TextAlign.center, style: TextStyle(color: Brand.inkMuted)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final k in kinds) ...[
        Material(
          color: Brand.surface,
          shape: RoundedRectangleBorder(
              side: const BorderSide(color: Brand.border),
              borderRadius: BorderRadius.circular(12)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              final opening = !_doneOpen.contains(k.$1);
              setState(() => opening ? _doneOpen.add(k.$1) : _doneOpen.remove(k.$1));
              if (opening && _doneRows[k.$1] == null) _loadDone(k.$1);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Row(children: [
                SizedBox(
                  width: 44,
                  child: Text('${_doneCount(k.$1)}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(k.$2,
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700)),
                        Text(k.$3,
                            style: const TextStyle(
                                fontSize: 12.5, color: Brand.inkSecondary)),
                      ]),
                ),
                Icon(
                    _doneOpen.contains(k.$1)
                        ? Icons.expand_less
                        : Icons.expand_more,
                    color: Brand.inkMuted),
              ]),
            ),
          ),
        ),
        if (_doneOpen.contains(k.$1))
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 0, 4),
            child: _doneRows[k.$1] == null
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                        child: CircularProgressIndicator(color: Brand.red)))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        for (final c in _doneRows[k.$1]!)
                          if (_whoOk(c) && _hit([c])) _doneRow(k.$1, c),
                        if (!_doneRows[k.$1]!.any((c) => _whoOk(c) && _hit([c])))
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('Nobody here.',
                                style: TextStyle(color: Brand.inkMuted)),
                          ),
                      ]),
          ),
        const SizedBox(height: 8),
      ],
    ]);
  }

  static String _asideWords(Map<String, dynamic>? a) {
    if (a == null) return '';
    final detail = '${a['detail'] ?? ''}'.trim();
    final words = switch ('${a['reason'] ?? ''}') {
      'unreachable' => 'No way to reach them',
      'not_fit' => 'Not a fit',
      'said_no' => 'They said no',
      'coliving_wait' => 'Coliving home, not contacting these yet',
      _ => '',
    };
    if (words.isEmpty) return '';
    return '$words${detail.isEmpty ? '' : ' ($detail)'}, ${_agoOf(a['at'])}.';
  }

  Widget _doneRow(String key, Map<String, dynamic> c) {
    final id = '${c['id']}';
    final aside = _asideWords(_asides[id]);
    final String why = switch (key) {
      'claimed' => 'Claimed ${_agoOf(c['stage_at'])}.',
      'verified' => 'On Premium since ${_agoOf(c['stage_at'])}.',
      'unsubscribed' => 'Unsubscribed ${_agoOf(c['unsubscribed_at'] ?? c['stage_at'])}.',
      _ => aside.isNotEmpty
          ? aside
          : key == 'not_now'
              ? 'Put aside ${_agoOf(c['stage_at'])}, before reasons were kept.'
              : '${_stageLabel('${c['stage']}')} ${_agoOf(c['stage_at'])}.',
    };
    final canBringBack = const {'not_now', 'declined', 'aside'}.contains(key) &&
        c['topic'] != 'other' &&
        c['stage'] != 'claimed' &&
        c['stage'] != 'verified';
    final open = _rowOpen.contains(id);
    return _rowShell(
      icon: key == 'claimed' || key == 'verified'
          ? Icons.verified_outlined
          : Icons.inventory_2_outlined,
      fg: key == 'claimed' || key == 'verified' ? Brand.success : Brand.inkMuted,
      bg: key == 'claimed' || key == 'verified' ? Brand.successTint : Brand.field,
      name: '${c['space_name'] ?? c['venue_name'] ?? c['email'] ?? 'A space'}',
      sub: _placeLine(c['kind'], c['city'] ?? c['venue_city'],
          c['country'] ?? c['venue_country']),
      why: why,
      open: open,
      onToggle: () => setState(() => open ? _rowOpen.remove(id) : _rowOpen.add(id)),
      actions: [
        if (canBringBack)
          OutlinedButton(
              onPressed: () => _bringBack(c), child: const Text('Bring back')),
      ],
      who: c,
      menu: [('edit', 'Edit details'), ..._assignMenu(c)],
      onMenu: (k) => k.startsWith('assign:')
          ? _assign(c, k.substring(7))
          : _editContact(c),
      detail: open ? _card(c) : null,
    );
  }

  // ---------------------------------------------------------- actions

  /// The line behind a new page, read in full, then [act] on it.
  Future<void> _withLine(Map<String, dynamic> p,
      Future<void> Function(Map<String, dynamic>) act) async {
    try {
      final rows = await _supabase.outreachList(
          stage: '', query: '${p['name'] ?? ''}', group: '', limit: 50);
      final c = rows.where((r) => r['id'] == p['contact_id']).firstOrNull;
      if (!mounted) return;
      if (c == null) {
        _snack('Its line in Outreach could not be found. Search for it under '
            'Everything.', bad: true);
        return;
      }
      await act(c);
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  Future<void> _bringBack(Map<String, dynamic> c) async {
    try {
      await _supabase.outreachSetAside('${c['id']}', null);
      if (!mounted) return;
      _snack('${c['space_name'] ?? 'It'} is back in the lists.');
      _doneRows.clear();
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// Takes a line off To do or Waiting with a reason. Nothing is sent.
  Future<void> _remove(String id, String name,
      {Map<String, dynamic>? c, Map<String, dynamic>? page}) async {
    const reasons = <(String, String, String)>[
      ('unreachable', 'No way to reach them',
          'No email, WhatsApp or Instagram found.'),
      ('join', 'Already in touch on another line',
          'Joins the two lines into one, with every message kept.'),
      ('not_fit', 'Not a fit',
          'Closed, a chain\'s head office, or a duplicate page.'),
      ('said_no', 'They said no', 'They told us they are not interested.'),
    ];
    const fits = ['Closed', 'Head office of a chain', 'Duplicate page', 'Other'];
    String? reason;
    String? fit;
    final picked = await showDialog<(String, String?)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Why take $name off?'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final r in reasons) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                            reason == r.$1
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: reason == r.$1 ? Brand.ink : Brand.inkMuted),
                        title: Text(r.$2,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(r.$3),
                        onTap: () => setD(() => reason = r.$1),
                      ),
                      if (reason == 'unreachable' && r.$1 == 'unreachable')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(40, 0, 0, 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                                onPressed: () =>
                                    Navigator.pop(ctx, ('whatsapp', null)),
                                icon: const Icon(Icons.chat_outlined, size: 16),
                                label: const Text(
                                    'Try WhatsApp first (we look up their number on Google)')),
                          ),
                        ),
                      if (reason == 'not_fit' && r.$1 == 'not_fit')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(40, 0, 0, 8),
                          child: Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final f in fits)
                              _pill(f,
                                  on: fit == f,
                                  idle: Brand.inkSecondary,
                                  onTap: () => setD(() => fit = f)),
                          ]),
                        ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                        'Nothing is sent to them. The line moves to Done, '
                        'where Bring back undoes it.',
                        style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: reason == null || (reason == 'not_fit' && fit == null)
                    ? null
                    : () => Navigator.pop(ctx, (reason!, fit)),
                child: Text(reason == 'join' ? 'Choose the other line' : 'Move to Done')),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (what, detail) = picked;
    if (what == 'whatsapp') {
      if (c != null) {
        await _whatsApp(c);
      } else if (page != null) {
        await _withLine(page, _whatsApp);
      }
      return;
    }
    if (what == 'join') {
      await _joinPicker(id, name);
      return;
    }
    try {
      await _supabase.outreachSetAside(id, what,
          detail: detail == 'Other' ? null : detail);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$name moved to Done.'),
        action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await _supabase.outreachSetAside(id, null);
                await _load();
              } catch (e) {
                if (mounted) _snack(_plain(e), bad: true);
              }
            }),
      ));
      _doneRows.clear();
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  /// Two lines for one space: pick the other one, then join them.
  Future<void> _joinPicker(String dropId, String name) async {
    final q = TextEditingController(
        text: name.split(RegExp(r'[\s\-(,]+')).firstWhere((w) => w.length > 2,
            orElse: () => name));
    List<Map<String, dynamic>>? found;
    String? problem;
    var started = false;
    var closed = false;
    Future<void> search(StateSetter setD) async {
      if (closed) return;
      setD(() {
        found = null;
        problem = null;
      });
      try {
        final r = await _supabase.outreachList(
            stage: '', query: q.text.trim(), group: '', limit: 20);
        if (closed) return;
        setD(() => found = r.where((x) => '${x['id']}' != dropId).toList());
      } catch (e) {
        if (closed) return;
        setD(() {
          found = const [];
          problem = _plain(e);
        });
      }
    }

    final keep = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        if (!started) {
          started = true;
          Future.microtask(() => search(setD));
        }
        return AlertDialog(
          title: Text('Join $name with which line?'),
          content: SizedBox(
            width: 520,
            height: 380,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: q,
                autofocus: true,
                onSubmitted: (_) => search(setD),
                decoration: InputDecoration(
                  hintText: 'Search by space, email or city',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                      tooltip: 'Search',
                      onPressed: () => search(setD),
                      icon: const Icon(Icons.arrow_forward)),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: found == null
                    ? const Center(
                        child: CircularProgressIndicator(color: Brand.red))
                    : found!.isEmpty
                        ? Center(
                            child: Text(problem ?? 'No other line found.',
                                style: TextStyle(
                                    color: problem == null
                                        ? Brand.inkMuted
                                        : Brand.red)))
                        : ListView(children: [
                            for (final x in found!)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('${x['space_name'] ?? x['email'] ?? ''}'),
                                subtitle: Text([
                                  '${x['email'] ?? ''}',
                                  _placeLine(null, x['city'], x['country']),
                                  _stageLabel('${x['stage']}'),
                                ].where((s) => s.trim().isNotEmpty).join(' · ')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.pop(ctx, x),
                              ),
                          ]),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
          ],
        );
      }),
    );
    closed = true;
    Future.delayed(const Duration(milliseconds: 400), q.dispose);
    if (keep == null || !mounted) return;
    final other = '${keep['space_name'] ?? keep['email'] ?? 'that line'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join the two lines?'),
        content: SizedBox(
          width: 460,
          child: Text(
              '$name joins $other. $other keeps its address and messages, '
              'and takes the page, phone and notes from $name. Nothing is '
              'sent to them. This cannot be undone.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Join the lines')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _supabase.outreachJoin('${keep['id']}', dropId);
      if (!mounted) return;
      _snack('Joined: $name is now part of $other.');
      _doneRows.clear();
      await _load();
    } catch (e) {
      if (mounted) _snack(_plain(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    // Compact, CRM-style buttons on this screen (theme.dart).
    return Theme(
      data: controlCentreButtons(Theme.of(context)),
      child: _screen(context, rows),
    );
  }

  Widget _screen(BuildContext context, List<Map<String, dynamic>>? rows) {
    final allTasks = _tasks();
    final waiting = _waitingRows(allTasks)
        .where((c) => _whoOk(c) && _hit([c, _askedNote(c['venue_id'])]))
        .toList();
    final tasks = allTasks
        .where((t) =>
            _whoOk(t.c) && _hit([t.name, t.sub, t.why, t.c, t.page]))
        .toList();
    final searching = _words.isNotEmpty;
    final intro = switch (_tab) {
      'todo' => 'What needs you, most urgent first. Work from the top; '
          'whatever is left waits for next time. Nothing is sent by itself.',
      'waiting' => 'We wrote and the next move is theirs. Each line says '
          'when to follow up.',
      'done' => 'Nothing to do here: claimed, on Premium, said no, or taken '
          'off with a reason.',
      _ => 'Every space we are talking to, the numbers, and every list. '
          'Nothing is sent by itself.',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Outreach'), actions: [
        IconButton(
            tooltip: 'Import contacts from the clipboard',
            onPressed: _importClipboard,
            icon: const Icon(Icons.upload_file_outlined)),
        IconButton(
            tooltip: 'Templates',
            onPressed: _editTemplates,
            icon: const Icon(Icons.article_outlined)),
        IconButton(
            tooltip: 'Add a contact',
            onPressed: () => _editContact(null),
            icon: const Icon(Icons.person_add_alt_1_outlined)),
      ]),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, style: const TextStyle(color: Brand.red)),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(intro,
                                style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.45,
                                    color: Brand.inkSecondary)),
                          ),
                          TextButton.icon(
                              onPressed: _showHelp,
                              icon: const Icon(Icons.help_outline, size: 18),
                              label: const Text('How it works')),
                        ]),
                        const SizedBox(height: 8),
                        // Whose boxes (migration 235).
                        Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text('Showing:',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: Brand.inkSecondary)),
                              for (final w in [
                                ('', 'Everyone\'s'),
                                for (final t in _team) (t, '$t\'s'),
                                ('none', 'Nobody\'s yet'),
                              ])
                                _pill(w.$2,
                                    on: _who == w.$1,
                                    onTap: () => _setWho(w.$1)),
                            ]),
                        const SizedBox(height: 8),
                        _boardTabs(tasks.length, waiting.length),
                        _searchBox(),
                        if (_tab == 'todo')
                          searching && tasks.isEmpty && _board != null
                              ? _searchMiss()
                              : _todoView(tasks)
                        else if (_tab == 'waiting')
                          searching && waiting.isEmpty && _board != null
                              ? _searchMiss()
                              : _waitingView(waiting)
                        else if (_tab == 'done')
                          _doneView()
                        else ...[
                        _viewSwitch(),
                        if (_view == 'new')
                          _newPagesCard()
                        else if (_view == 'signs')
                          _signsCard()
                        else if (_view == 'path')
                          _pathCard()
                        else
                          _wholeCard(),
                        _showingBox(),
                        const SizedBox(height: 10),
                        // Who: everyone, or one group.
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final g in _groups)
                            _pill(g.$2,
                                count: g.$3.isEmpty ? null : _counts[g.$3] ?? 0,
                                on: _group == g.$1, onTap: () {
                              setState(() {
                                _group = g.$1;
                                _step = null;
                                _rows = null;
                              });
                              _load();
                            }),
                        ]),
                        if (_group == 'listed') ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: Brand.logoTealTint,
                                borderRadius: BorderRadius.circular(10)),
                            child: Row(children: [
                              Expanded(
                                child: Text(
                                    'Spaces on nomadwise.io that nobody has '
                                    'claimed. ${_counts['_no_email'] ?? 0} of '
                                    'them have no email address yet; the sync '
                                    'reads each space\'s own website for one.',
                                    style: const TextStyle(
                                        fontSize: 12.5, height: 1.4)),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton(
                                  onPressed: _addListed,
                                  child: const Text('Bring in listed spaces')),
                            ]),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Builder(builder: (context) {
                          void pick(String stage) {
                            setState(() {
                              _stage = stage;
                              _step = null;
                              _rows = null;
                            });
                            _load();
                          }

                          // While a step of the path is showing, no
                          // stage is the chosen one.
                          Widget stagePill((String, String) s) => _pill(s.$2,
                              count: s.$1.isEmpty ? null : _counts[s.$1] ?? 0,
                              on: _step == null && _stage == s.$1,
                              color: Brand.ink,
                              onTap: () => pick(s.$1));
                          final rare = [
                            for (final s in _stages)
                              if (!_mainStages.contains(s.$1) &&
                                  ((_counts[s.$1] ?? 0) > 0 || _stage == s.$1))
                                s,
                          ];
                          final ours = _counts['ours'] ?? 0;
                          final tests = _counts['_tests'] ?? 0;
                          final aside = _counts['_aside'] ?? 0;
                          final moreCount = rare.fold<int>(
                                  0, (a, s) => a + (_counts[s.$1] ?? 0)) +
                              ours +
                              tests +
                              aside;
                          final moreOn = _step == null &&
                              !_mainStages.contains(_stage);
                          final hasMore = rare.isNotEmpty ||
                              ours > 0 ||
                              tests > 0 ||
                              aside > 0 ||
                              moreOn;
                          final open = _moreOpen || moreOn;
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(spacing: 6, runSpacing: 6, children: [
                                  for (final s in _stages)
                                    if (_mainStages.contains(s.$1))
                                      stagePill(s),
                                  // (While one of its stages is chosen the
                                  // row stays open, so no button.)
                                  if (hasMore && !moreOn)
                                    _pill(open ? 'Less' : 'More',
                                        count: open ? null : moreCount,
                                        on: false,
                                        idle: Brand.inkSecondary,
                                        onTap: () => setState(
                                            () => _moreOpen = !open)),
                                ]),
                                if (open && hasMore) ...[
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 6, runSpacing: 6, children: [
                                    for (final s in rare) stagePill(s),
                                    // Spaces we set up and nobody has
                                    // claimed: out of Claimed and Premium.
                                    if (ours > 0 || _stage == 'ours')
                                      _pill('Set up by us',
                                          count: ours,
                                          on: _step == null && _stage == 'ours',
                                          idle: Brand.logoNavy,
                                          onTap: () => pick('ours')),
                                    // Lines marked as tests (one of us):
                                    // here and in no other tab or number.
                                    if (tests > 0 || _stage == 'tests')
                                      _pill('Tests',
                                          count: tests,
                                          on: _step == null && _stage == 'tests',
                                          color: Brand.goldTextDark,
                                          idle: Brand.goldTextDark,
                                          onTap: _showTests),
                                    // Other business, and spaces that asked
                                    // to be removed or are not a fit: out
                                    // of the list, found by searching
                                    // (migration 171).
                                    if (aside > 0 || _stage == 'aside')
                                      _pill('Not for outreach',
                                          count: aside,
                                          on: _step == null && _stage == 'aside',
                                          color: Brand.inkSecondary,
                                          idle: Brand.inkSecondary,
                                          onTap: () => pick('aside')),
                                  ]),
                                ],
                              ]);
                        }),
                        const SizedBox(height: 14),
                        if (rows == null)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(
                                child: CircularProgressIndicator(color: Brand.red)),
                          )
                        else if (rows.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Nobody here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Brand.inkMuted)),
                          )
                        else ...[
                          for (final c in rows)
                            if (_whoOk(c) && _hit([c])) _card(c),
                          if (rows.length >= 200)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                  _step == null
                                      ? 'Showing the first 200. Search, or '
                                          'pick a stage, to narrow the list.'
                                      : 'Showing the first 200 on this '
                                          'step. Search to narrow the list.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 12.5, color: Brand.inkMuted)),
                            ),
                        ],
                        ],
                      ]),
                ),
              ),
            ),
    );
  }
}

/// nomadmaps.io/?unsubscribe=<token>: the link at the end of every
/// outreach email. One tap, no sign-in, and we never write again.
class UnsubscribeScreen extends StatefulWidget {
  final String token;
  const UnsubscribeScreen({super.key, required this.token});
  @override
  State<UnsubscribeScreen> createState() => _UnsubscribeScreenState();
}

class _UnsubscribeScreenState extends State<UnsubscribeScreen> {
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    SupabaseService().outreachUnsubscribe(widget.token).then((r) {
      if (mounted) setState(() => _result = r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Nomadwise')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: r == null
                ? const CircularProgressIndicator(color: Brand.red)
                : Text(
                    r['ok'] == true
                        ? 'Done. We will not email ${r['email'] ?? 'you'} again'
                            '${r['space'] != null ? ' about ${r['space']}' : ''}. '
                            'If you change your mind, write to spaces@nomadwise.io.'
                        : 'That link did not match anything, so there is nothing '
                            'to switch off. If you keep getting emails from us, '
                            'reply to one and we stop.',
                    style: const TextStyle(fontSize: 16, height: 1.5)),
          ),
        ),
      ),
    );
  }
}

/// One line on To do (migration 225): what to do, for whom, and why.
class _Task {
  /// reply, follow_up, make_contact, add_address or owner_ready.
  final String kind;

  /// The line's id in Outreach.
  final String id;
  final String name;
  final String sub;
  final String why;

  /// The line in full, when it was read (not for new pages).
  final Map<String, dynamic>? c;

  /// The new page's row (admin_new_pages), for new pages.
  final Map<String, dynamic>? page;
  const _Task(
      {required this.kind,
      required this.id,
      required this.name,
      required this.sub,
      required this.why,
      this.c,
      this.page});
}
