import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../services/google_meter.dart';
import '../services/supabase_service.dart';
import '../theme.dart';

/// What the founder chose on the map: a Location of the Region (its
/// Webflow id and name), 'none' for "Region page only", or 'other' to
/// open the full list of Locations.
class NearbyChoice {
  final String id;
  final String? name;
  const NearbyChoice(this.id, [this.name]);
}

/// The listed places around a space in review, each coloured by its
/// Location, with the verdict on which Location the space belongs to
/// (migration 155). Jonathan, 7 Oct 2026: "I would like to see
/// potential other spaces nearby on a map, because if a previous space
/// has been assigned a location, it makes it easier to decide if the
/// new space should also have that location (but not always)."
///
/// Pops a [NearbyChoice] when a Location is chosen, nothing otherwise.
class NearbySpacesScreen extends StatefulWidget {
  final String venueId;
  final String venueName;

  /// The Region the app shows for the space, and the area names it
  /// holds, for a space the sync has not prepared yet.
  final String? regionId;
  final List<String> areaNames;
  const NearbySpacesScreen(
      {super.key,
      required this.venueId,
      required this.venueName,
      this.regionId,
      this.areaNames = const []});

  @override
  State<NearbySpacesScreen> createState() => _NearbySpacesScreenState();
}

class _NearbySpacesScreenState extends State<NearbySpacesScreen> {
  final _supabase = SupabaseService();

  Map<String, dynamic>? _help;
  String? _error;
  bool _loading = true;
  bool _savingKind = false;

  // The Location picked in the legend (a Webflow id), if any, and
  // whether the founder picked it (and not the suggestion put there
  // to begin with, which follows the verdict when that changes).
  String? _picked;
  bool _pickedByHand = false;

  // Asking Claude (migration 169): the question's number, its answer,
  // a new Location picked from the answer, and the founder's reason,
  // which is kept with his choice so later answers learn from it.
  int? _askId;
  bool _asking = false;
  Map<String, dynamic>? _answer;
  String? _askError;
  String? _pickedNew;
  final _reason = TextEditingController();

  // "Something else" (Jonathan, 23 Oct 2026: "there should be a choose
  // alternative, and the why this choice, as well, so it learns from me
  // overriding"): a new Location typed by hand, when none of Claude's
  // options is right. _ownOn: the typed name is the choice.
  final _own = TextEditingController();
  bool _ownOn = false;

  // The page's layout is chosen by the tallest height seen at this
  // width, so the phone keyboard opening never switches it.
  double _layoutWidth = -1;
  double _tallest = 0;

  // One dot per colour, drawn once.
  final Map<int, BitmapDescriptor> _dots = {};
  BitmapDescriptor? _here;

  // Told apart at a glance, also by people who mix up red and green.
  static const _palette = <Color>[
    Color(0xFF1F77B4), // blue
    Color(0xFFFF7F0E), // orange
    Color(0xFF8E44AD), // purple
    Color(0xFF17A2B8), // teal
    Color(0xFFD62728), // red
    Color(0xFF8C564B), // brown
    Color(0xFFE377C2), // pink
    Color(0xFF2CA02C), // green
    Color(0xFFBCBD22), // olive
    Color(0xFF393B79), // navy
  ];
  static const _noLocation = Color(0xFF9AA3AD);
  static const _hereColor = Color(0xFF142032);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    _own.dispose();
    super.dispose();
  }

  /// Sends the question, then reads the answer every two seconds for
  /// up to a minute and a half.
  Future<void> _ask(Map<String, dynamic>? region) async {
    setState(() {
      _asking = true;
      _askError = null;
      _answer = null;
      _pickedNew = null;
      _ownOn = false;
    });
    try {
      final id = await _supabase.locationAsk(widget.venueId,
          regionId: '${region?['id'] ?? widget.regionId ?? ''}',
          areaNames: widget.areaNames);
      _askId = id;
      for (var i = 0; i < 45; i++) {
        await Future.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        final a = await _supabase.locationAnswer(id);
        final status = '${a['status'] ?? ''}';
        if (status == 'waiting') continue;
        if (!mounted) return;
        setState(() {
          _asking = false;
          if (status == 'done') {
            _answer = a;
            // The first option is pre-selected, like the suggestion.
            final first = _maps(a['options']).firstOrNull;
            if (first != null && !_pickedByHand) {
              if (first['kind'] == 'existing' &&
                  '${first['location_id'] ?? ''}'.isNotEmpty) {
                _picked = '${first['location_id']}';
              } else if (first['kind'] == 'new') {
                _picked = null;
                _pickedNew = '${first['name'] ?? ''}';
              }
            }
          } else {
            _askError = '${a['error'] ?? 'Something went wrong.'}';
          }
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _asking = false;
        _askError = 'No answer after a minute and a half. Try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _asking = false;
        _askError = _plain(e);
      });
    }
  }

  /// Keeps what was chosen after asking (and why), then closes the map
  /// with that choice.
  Future<void> _finish(NearbyChoice choice) async {
    final id = _askId;
    if (id != null && _answer != null && choice.id != 'other') {
      final kind = choice.id == 'none'
          ? 'none'
          : choice.id == 'new'
              ? 'new'
              : 'existing';
      try {
        await _supabase.locationAskChosen(id,
            kind: kind,
            name: choice.name,
            locationId: kind == 'existing' ? choice.id : null,
            reason: _reason.text.trim().isEmpty ? null : _reason.text.trim());
      } catch (_) {
        // Not keeping the lesson never stops the choice.
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop(choice);
  }

  static String _plain(Object e) => e is PostgrestException
      ? e.message
      : '$e'.replaceFirst('Exception: ', '');

  Future<void> _load() async {
    setState(() {
      // Only the first time: afterwards the map stays where it is.
      _loading = _help == null;
      _error = null;
    });
    try {
      final h = await _supabase.locationHelp(widget.venueId,
          regionId: widget.regionId, areaNames: widget.areaNames);
      // The dots first, so the map appears with its colours.
      final keys = _legend(h).map((e) => e.colorIndex).toSet();
      for (final k in keys) {
        _dots[k] ??= await _dot(k < 0 ? _noLocation : _palette[k]);
      }
      _here ??= await _dot(_hereColor, big: true);
      if (!mounted) return;
      final verdict = h['verdict'];
      final suggested = verdict is Map &&
              (verdict['verdict'] == 'assign' ||
                  verdict['verdict'] == 'suggest')
          ? '${verdict['location_id'] ?? ''}'
          : '';
      setState(() {
        _help = h;
        _loading = false;
        if (!_pickedByHand) _picked = suggested.isEmpty ? null : suggested;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _plain(e);
      });
    }
  }

  void _pick(String? id) => setState(() {
        _picked = id;
        _pickedNew = null;
        _ownOn = false;
        _pickedByHand = true;
      });

  /// A round dot with a white rim, as a map marker.
  Future<BitmapDescriptor> _dot(Color color, {bool big = false}) async {
    try {
      const px = 64.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const centre = Offset(px / 2, px / 2);
      canvas.drawCircle(centre, px / 2 - 2, Paint()..color = Colors.white);
      canvas.drawCircle(centre, px / 2 - 9, Paint()..color = color);
      if (big) {
        canvas.drawCircle(centre, px / 7, Paint()..color = Colors.white);
      }
      final image =
          await recorder.endRecording().toImage(px.toInt(), px.toInt());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return BitmapDescriptor.defaultMarker;
      final size = big ? 30.0 : 20.0;
      return BitmapDescriptor.bytes(data.buffer.asUint8List(),
          width: size, height: size);
    } catch (_) {
      return BitmapDescriptor.defaultMarker;
    }
  }

  static List<Map<String, dynamic>> _maps(Object? list) => [
        for (final x in (list is List ? list : const []))
          if (x is Map) Map<String, dynamic>.from(x),
      ];

  static double? _num(Object? x) => x is num ? x.toDouble() : null;

  /// The Locations seen among the nearby places, the one with the most
  /// places first, each with its colour; then "No Location".
  List<_LegendEntry> _legend(Map<String, dynamic> h) {
    final spots = _maps(h['spots']);
    final byId = <String, _LegendEntry>{};
    var none = 0;
    for (final s in spots) {
      final id = '${s['location_id'] ?? ''}';
      if (id.isEmpty) {
        none++;
        continue;
      }
      final name = '${s['location'] ?? ''}'.trim();
      final e = byId.putIfAbsent(
          id, () => _LegendEntry(id, name.isEmpty ? 'A Location' : name));
      e.count++;
    }
    final out = byId.values.toList()
      ..sort((a, b) => b.count != a.count
          ? b.count.compareTo(a.count)
          : a.name.compareTo(b.name));
    for (var i = 0; i < out.length; i++) {
      out[i].colorIndex = i % _palette.length;
    }
    if (none > 0) {
      out.add(_LegendEntry('', 'No Location')
        ..count = none
        ..colorIndex = -1);
    }
    return out;
  }

  Color _colorOf(int index) => index < 0 ? _noLocation : _palette[index];

  Future<void> _setKind(String regionId, String kind) async {
    setState(() => _savingKind = true);
    try {
      await _supabase.setRegionKind(regionId, kind);
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: ${_plain(e)}'),
          backgroundColor: Brand.red));
    } finally {
      if (mounted) setState(() => _savingKind = false);
    }
  }

  static String _kindWords(String kind) => switch (kind) {
        'island' => 'an island',
        'rural' => 'a rural or wide area',
        _ => 'a city',
      };

  @override
  Widget build(BuildContext context) {
    final name = widget.venueName.trim().isEmpty
        ? 'this space'
        : widget.venueName.trim();
    return Scaffold(
      appBar: AppBar(title: Text('Spaces near $name')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _help == null
              ? _message('The map could not be loaded.\n$_error', retry: true)
              : _body(_help ?? const {}, name),
    );
  }

  Widget _message(String text, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14, height: 1.45, color: Brand.inkSecondary)),
            if (retry) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ],
          ]),
        ),
      );

  Widget _body(Map<String, dynamic> h, String name) {
    final venue = h['venue'] is Map
        ? Map<String, dynamic>.from(h['venue'] as Map)
        : const <String, dynamic>{};
    final region = h['region'] is Map
        ? Map<String, dynamic>.from(h['region'] as Map)
        : null;
    final verdict = h['verdict'] is Map
        ? Map<String, dynamic>.from(h['verdict'] as Map)
        : const <String, dynamic>{};
    final lat = _num(venue['lat']);
    final lng = _num(venue['lng']);
    if (lat == null || lng == null) {
      return _message('$name has no position on the map yet, so the '
          'spaces around it cannot be shown.');
    }
    final spots = _maps(h['spots']);
    final legend = _legend(h);
    final colorOf = <String, int>{
      for (final e in legend) e.id: e.colorIndex,
    };
    // Wide enough to see the places that are compared: 1.5 km in a
    // city, 4 km on an island, 8 km in a rural or wide area.
    final compared = _num(verdict['radius_km']) ?? 8;
    final zoom = compared <= 1.5
        ? 13.5
        : compared <= 4
            ? 12.2
            : 11.2;

    final markers = <Marker>{
      for (final s in spots)
        if (_num(s['lat']) != null && _num(s['lng']) != null)
          Marker(
            markerId: MarkerId('${s['id']}'),
            position: LatLng(_num(s['lat'])!, _num(s['lng'])!),
            icon: _dots[colorOf['${s['location_id'] ?? ''}'] ?? -1] ??
                BitmapDescriptor.defaultMarker,
            anchor: const Offset(0.5, 0.5),
            infoWindow: InfoWindow(
                title: '${s['name'] ?? ''}',
                snippet: [
                  '${s['location'] ?? ''}'.trim().isEmpty
                      ? 'No Location'
                      : '${s['location']}',
                  if (region == null && '${s['region'] ?? ''}'.isNotEmpty)
                    '${s['region']}',
                  if (_num(s['km']) != null)
                    '${_num(s['km'])!.toStringAsFixed(1)} km away',
                ].join(' · ')),
            onTap: () {
              final id = '${s['location_id'] ?? ''}';
              if (region != null && id.isNotEmpty) _pick(id);
            },
          ),
      Marker(
        markerId: const MarkerId('this-space'),
        position: LatLng(lat, lng),
        icon: _here ?? BitmapDescriptor.defaultMarker,
        anchor: const Offset(0.5, 0.5),
        // ignore: deprecated_member_use
        zIndex: 10,
        infoWindow: InfoWindow(title: name, snippet: 'The space in review'),
      ),
    };

    final map = GoogleMap(
      initialCameraPosition:
          CameraPosition(target: LatLng(lat, lng), zoom: zoom),
      markers: markers,
      onMapCreated: (_) => GoogleMeter.countMapLoad(),
      myLocationButtonEnabled: false,
      zoomControlsEnabled: true,
      mapToolbarEnabled: false,
      style: '''[
        {"featureType": "poi.business",
         "stylers": [{"visibility": "off"}]}
      ]''',
    );
    final panel = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: _panel(h, region, legend, spots.length, name),
    );
    return LayoutBuilder(builder: (context, box) {
      // The keyboard does not count as a short window: switching layout
      // when it opens rebuilt the page with the typed box gone, back at
      // the map (Jonathan, 25 Oct 2026, typing "Something else" on his
      // phone). With the keyboard up the list below the map gets most
      // of the room instead.
      final keyboard = MediaQuery.viewInsetsOf(context).bottom;
      // A short window (a phone on its side): everything scrolls, the
      // map at a fixed height, so nothing is squeezed to nothing.
      // (Also when a browser reports the keyboard as a smaller window:
      // the tallest height seen at this width decides.)
      if (box.maxWidth != _layoutWidth) {
        _layoutWidth = box.maxWidth;
        _tallest = 0;
      }
      if (box.maxHeight + keyboard > _tallest) {
        _tallest = box.maxHeight + keyboard;
      }
      final squeezed = keyboard > 0 || box.maxHeight < _tallest - 80;
      if (_tallest < 460) {
        return ListView(children: [
          _verdictBox(verdict, region),
          if (_savingKind) const LinearProgressIndicator(minHeight: 2),
          SizedBox(height: 240, child: map),
          panel,
        ]);
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _verdictBox(verdict, region),
            if (_savingKind) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: map),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: box.maxHeight * (squeezed ? 0.6 : 0.42)),
              child: SingleChildScrollView(child: panel),
            ),
          ]);
    });
  }

  Widget _verdictBox(
      Map<String, dynamic> verdict, Map<String, dynamic>? region) {
    final kind = '${verdict['verdict'] ?? 'none'}';
    final noLocations =
        region != null && _maps(_help?['locations']).isEmpty;
    final why = noLocations && kind == 'none'
        ? '${region?['name'] ?? 'This Region'} has no Locations on nomadwise.io yet, so the '
            'page sits under the Region alone. Ask Claude below if the '
            'area has a well-known name worth creating as a Location.'
        : '${verdict['why'] ?? ''}'.trim();
    final location = '${verdict['location'] ?? ''}'.trim();
    final (String title, Color tint, Color ink) = switch (kind) {
      'assign' => (
          'Almost certain: $location',
          Brand.successTint,
          Brand.ink
        ),
      'suggest' => ('Suggested: $location', Brand.goldTint, Brand.goldTextDark),
      _ => (
          region == null ? 'No Region yet' : 'No Location suggested',
          Brand.field,
          Brand.inkSecondary
        ),
    };
    return Container(
      width: double.infinity,
      color: tint,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800, color: ink)),
        if (why.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(why,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: ink)),
          ),
      ]),
    );
  }

  Widget _panel(Map<String, dynamic> h, Map<String, dynamic>? region,
      List<_LegendEntry> legend, int spotCount, String name) {
    final all = _maps(h['locations']);
    final nearIds = {for (final e in legend) e.id};
    final others = [
      for (final l in all)
        if (!nearIds.contains('${l['id']}')) l,
    ];
    String? pickedName;
    if (_picked != null) {
      for (final l in all) {
        if ('${l['id']}' == _picked) pickedName = '${l['name'] ?? ''}';
      }
      if ((pickedName ?? '').isEmpty) {
        for (final e in legend) {
          if (e.id == _picked) pickedName = e.name;
        }
      }
    }
    final regionName = '${region?['name'] ?? ''}';
    final kind = '${region?['kind'] ?? 'city'}';
    final reach = _num((h['verdict'] is Map
            ? (h['verdict'] as Map)['radius_km']
            : null)) ??
        1.5;

    Widget chip(String id, String label, {Color? dot}) {
      final on = region != null && id.isNotEmpty && _picked == id;
      final canPick = region != null && id.isNotEmpty;
      return Material(
        color: on ? Brand.logoTealTint : Brand.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: on ? Brand.logoNavy : Brand.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: canPick ? () => _pick(on ? null : id) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (dot != null) ...[
                Container(
                  width: 11,
                  height: 11,
                  decoration:
                      BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          spotCount == 0
              ? 'No listed places are near enough to show.'
              : '$spotCount listed ${spotCount == 1 ? 'place' : 'places'} '
                  'nearby, coloured by Location. The dark dot is $name.'
                  '${region == null ? '' : ' Tap a Location to choose it.'}',
          style: const TextStyle(
              fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
      if (legend.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in legend)
            chip(e.id, '${e.name} (${e.count})',
                dot: _colorOf(e.colorIndex)),
        ]),
      ],
      if (region != null && others.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Other Locations in $regionName with no listed places nearby',
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: .4,
                color: Brand.inkMuted)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final l in others) chip('${l['id']}', '${l['name'] ?? ''}'),
        ]),
      ],
      if (region != null) ...[
        const SizedBox(height: 12),
        _askSection(region, all),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 4, children: [
          if ((_pickedNew ?? '').isNotEmpty)
            ElevatedButton(
                onPressed: () => _finish(NearbyChoice('new', _pickedNew)),
                child: Text('Create "$_pickedNew" as a new Location'))
          else
            ElevatedButton(
                onPressed: _picked == null || (pickedName ?? '').isEmpty
                    ? null
                    : () => _finish(NearbyChoice(_picked!, pickedName)),
                child: Text((pickedName ?? '').isNotEmpty
                    ? 'Use $pickedName'
                    : all.isEmpty
                        ? 'No Locations in $regionName yet'
                        : 'Choose a Location above')),
          TextButton(
              onPressed: () => _finish(const NearbyChoice('none')),
              child: const Text('No Location (Region page only)')),
          TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(const NearbyChoice('other')),
              child: const Text('Full list')),
        ]),
        const SizedBox(height: 8),
        Text(
            '$regionName counts as ${_kindWords(kind)}: listed places '
            'within ${reach == reach.roundToDouble() ? reach.round() : reach} '
            'km are compared. If that is the wrong kind of Region:',
            style: const TextStyle(
                fontSize: 12, height: 1.4, color: Brand.inkMuted)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in const [
            ('city', 'City (1.5 km)'),
            ('island', 'Island (4 km)'),
            ('rural', 'Rural or wide area (8 km)'),
          ])
            // Colours set here: left to the theme, the chosen one was
            // dark text on a dark chip, so its words could not be read.
            ChoiceChip(
                label: Text(k.$2,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            kind == k.$1 ? FontWeight.w700 : FontWeight.w500,
                        color: kind == k.$1 ? Colors.white : Brand.ink)),
                selected: kind == k.$1,
                selectedColor: Brand.ink,
                checkmarkColor: Colors.white,
                backgroundColor: Brand.surface,
                onSelected: (_) {
                  if (_savingKind || kind == k.$1) return;
                  _setKind('${region['id']}', k.$1);
                }),
        ]),
      ],
    ]);
  }

  /// "Ask Claude": the button, then the options to choose from (each
  /// with its reason) and a box for the founder's own reason.
  Widget _askSection(
      Map<String, dynamic> region, List<Map<String, dynamic>> all) {
    final answer = _answer;
    final options = _maps(answer?['options']);
    final note = '${answer?['note'] ?? ''}'.trim();
    const small = TextStyle(fontSize: 12.5, height: 1.4, color: Brand.inkSecondary);

    Widget option(Map<String, dynamic> o) {
      final isNew = o['kind'] == 'new';
      final name = '${o['name'] ?? ''}';
      final lid = '${o['location_id'] ?? ''}';
      final on = isNew ? _pickedNew == name : (_picked == lid && _pickedNew == null);
      final reason = '${o['reason'] ?? ''}'.trim();
      final conf = '${o['confidence'] ?? ''}';
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: on ? Brand.logoTealTint : Brand.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: on ? Brand.logoNavy : Brand.border)),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() {
              _pickedByHand = true;
              _ownOn = false;
              if (isNew) {
                _picked = null;
                _pickedNew = name;
              } else {
                _picked = lid;
                _pickedNew = null;
              }
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                    size: 18, color: on ? Brand.logoNavy : Brand.inkMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            [
                              name,
                              if (isNew) '(new Location)',
                              if (conf.isNotEmpty) '· $conf confidence',
                            ].join(' '),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        if (reason.isNotEmpty) Text(reason, style: small),
                      ]),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    // "Something else": a new Location typed by hand. An existing one
    // is chosen by tapping it on the map's list above.
    Widget other() {
      final on = _ownOn && _own.text.trim().isNotEmpty;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: on ? Brand.logoTealTint : Brand.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: on ? Brand.logoNavy : Brand.border)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 18, color: on ? Brand.logoNavy : Brand.inkMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Something else',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                      const Text(
                          'Tap another Location in the list above, or type '
                          'a new one here.',
                          style: small),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _own,
                        maxLength: 80,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                            isDense: true,
                            counterText: '',
                            hintText: 'New Location, for example HRBR Layout',
                            border: OutlineInputBorder()),
                        onChanged: (v) => setState(() {
                          final t = v.trim();
                          _pickedByHand = true;
                          if (t.isNotEmpty) {
                            _ownOn = true;
                            _picked = null;
                            _pickedNew = t;
                          } else if (_ownOn) {
                            _ownOn = false;
                            _pickedNew = null;
                          }
                        }),
                      ),
                    ]),
              ),
            ]),
          ),
        ),
      );
    }

    // The choice, when it is none of Claude's options: said in so
    // many words, so the reason box is not overlooked.
    String? overrideName;
    if (answer != null) {
      final newNames = {
        for (final o in options)
          if (o['kind'] == 'new') '${o['name'] ?? ''}'.trim().toLowerCase()
      };
      final ids = {
        for (final o in options)
          if (o['kind'] != 'new') '${o['location_id'] ?? ''}'
      };
      final pn = (_pickedNew ?? '').trim();
      if (pn.isNotEmpty && !newNames.contains(pn.toLowerCase())) {
        overrideName = '"$pn" (new)';
      } else if (pn.isEmpty && _picked != null && !ids.contains(_picked)) {
        for (final l in all) {
          if ('${l['id']}' == _picked) overrideName = '${l['name'] ?? ''}';
        }
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: Brand.field, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
            child: Text('ASK CLAUDE',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .4,
                    color: Brand.inkMuted)),
          ),
          TextButton.icon(
              onPressed: _asking ? null : () => _ask(region),
              icon: const Icon(Icons.auto_awesome_outlined, size: 16),
              label: Text(answer == null ? 'Ask Claude' : 'Ask again')),
        ]),
        if (_asking) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          const Text('Asking Claude. This takes up to half a minute.',
              style: small),
        ] else if (_askError != null)
          Text(_askError!,
              style: const TextStyle(fontSize: 12.5, color: Brand.red))
        else if (answer == null)
          const Text(
              'Claude looks at where the space is, the Locations of the '
              'Region, the places already listed there and your earlier '
              'choices, and offers the options.',
              style: small)
        else ...[
          if (options.isEmpty)
            Text(
                'No Location fits${note.isEmpty ? '.' : ': $note'} The '
                'Region page alone is fine.',
                style: small)
          else ...[
            if (note.isNotEmpty) ...[
              Text(note, style: small),
              const SizedBox(height: 6),
            ],
            ...options.map(option),
          ],
          other(),
          if (overrideName != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
              child: Text(
                  'You chose $overrideName, not one of Claude\'s options. '
                  'Saying why below helps Claude get it right next time.',
                  style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: Brand.logoNavy)),
            ),
          const SizedBox(height: 4),
          TextField(
            controller: _reason,
            minLines: 1,
            maxLines: 3,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Brand.surface,
                hintText: 'Why this choice? (optional; Claude learns from '
                    'it, also when you choose something else)',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none)),
          ),
        ],
      ]),
    );
  }
}

class _LegendEntry {
  final String id;
  final String name;
  int count = 0;
  int colorIndex = -1;
  _LegendEntry(this.id, this.name);
}

/// The nearby-places map, small, on a card in Ready to approve: the
/// space as the dark dot and the listed places around it coloured by
/// their Location, with the Locations named under it. Tapping it opens
/// the full map. Jonathan, 28 Nov 2026: "I'm opening up the choose from
/// map, to assess whether it looks like it's in the correct area, as
/// well as assessing it compared with the others that have been
/// assigned. Maybe the map on this screen?"
///
/// Built only while the card is on screen (the list builds cards as
/// they scroll in), so a Google map load is counted per card seen.
class NearbyMiniMap extends StatefulWidget {
  final String venueId;
  final String? regionId;
  final List<String> areaNames;
  final VoidCallback onOpen;
  const NearbyMiniMap(
      {super.key,
      required this.venueId,
      required this.onOpen,
      this.regionId,
      this.areaNames = const []});

  @override
  State<NearbyMiniMap> createState() => _NearbyMiniMapState();
}

class _NearbyMiniMapState extends State<NearbyMiniMap> {
  static const _palette = _NearbySpacesScreenState._palette;
  static const _noLocation = _NearbySpacesScreenState._noLocation;
  static const _hereColor = _NearbySpacesScreenState._hereColor;

  // The help for each space, kept while the app is open, so scrolling
  // back to a card does not ask again.
  static final Map<String, Map<String, dynamic>> _cache = {};
  static final Map<int, BitmapDescriptor> _dots = {};
  static BitmapDescriptor? _here;

  Map<String, dynamic>? _help;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final h = _cache[widget.venueId] ??
          await SupabaseService().locationHelp(widget.venueId,
              regionId: widget.regionId, areaNames: widget.areaNames);
      _cache[widget.venueId] = h;
      for (final e in _legend(h)) {
        _dots[e.colorIndex] ??= await _dot(
            e.colorIndex < 0 ? _noLocation : _palette[e.colorIndex]);
      }
      _here ??= await _dot(_hereColor, big: true);
      if (mounted) setState(() => _help = h);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  static Future<BitmapDescriptor> _dot(Color color, {bool big = false}) async {
    try {
      const px = 64.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const centre = Offset(px / 2, px / 2);
      canvas.drawCircle(centre, px / 2 - 2, Paint()..color = Colors.white);
      canvas.drawCircle(centre, px / 2 - 9, Paint()..color = color);
      if (big) {
        canvas.drawCircle(centre, px / 7, Paint()..color = Colors.white);
      }
      final image =
          await recorder.endRecording().toImage(px.toInt(), px.toInt());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return BitmapDescriptor.defaultMarker;
      final size = big ? 24.0 : 16.0;
      return BitmapDescriptor.bytes(data.buffer.asUint8List(),
          width: size, height: size);
    } catch (_) {
      return BitmapDescriptor.defaultMarker;
    }
  }

  static List<Map<String, dynamic>> _maps(Object? list) => [
        for (final x in (list is List ? list : const []))
          if (x is Map) Map<String, dynamic>.from(x),
      ];

  static double? _num(Object? x) => x is num ? x.toDouble() : null;

  static List<_LegendEntry> _legend(Map<String, dynamic> h) {
    final byId = <String, _LegendEntry>{};
    var none = 0;
    for (final s in _maps(h['spots'])) {
      final id = '${s['location_id'] ?? ''}';
      if (id.isEmpty) {
        none++;
        continue;
      }
      final name = '${s['location'] ?? ''}'.trim();
      byId
          .putIfAbsent(
              id, () => _LegendEntry(id, name.isEmpty ? 'A Location' : name))
          .count++;
    }
    final out = byId.values.toList()
      ..sort((a, b) => b.count != a.count
          ? b.count.compareTo(a.count)
          : a.name.compareTo(b.name));
    for (var i = 0; i < out.length; i++) {
      out[i].colorIndex = i % _palette.length;
    }
    if (none > 0) {
      out.add(_LegendEntry('', 'No Location')
        ..count = none
        ..colorIndex = -1);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final border = BorderRadius.circular(8);
    Widget frame(Widget child) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: ClipRRect(
              borderRadius: border,
              child: SizedBox(height: 190, width: double.infinity, child: child)),
        );
    if (_failed) return const SizedBox.shrink();
    final h = _help;
    if (h == null) {
      return frame(Container(
          color: Brand.field,
          alignment: Alignment.center,
          child: const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2))));
    }
    final venue = h['venue'] is Map
        ? Map<String, dynamic>.from(h['venue'] as Map)
        : const <String, dynamic>{};
    final lat = _num(venue['lat']);
    final lng = _num(venue['lng']);
    if (lat == null || lng == null) return const SizedBox.shrink();
    final verdict = h['verdict'] is Map
        ? Map<String, dynamic>.from(h['verdict'] as Map)
        : const <String, dynamic>{};
    final legend = _legend(h);
    final colorOf = {for (final e in legend) e.id: e.colorIndex};
    final compared = _num(verdict['radius_km']) ?? 8;
    final zoom = compared <= 1.5
        ? 13.2
        : compared <= 4
            ? 12.0
            : 11.0;
    final spots = _maps(h['spots']);
    final markers = <Marker>{
      for (final s in spots)
        if (_num(s['lat']) != null && _num(s['lng']) != null)
          Marker(
            markerId: MarkerId('${s['id']}'),
            position: LatLng(_num(s['lat'])!, _num(s['lng'])!),
            icon: _dots[colorOf['${s['location_id'] ?? ''}'] ?? -1] ??
                BitmapDescriptor.defaultMarker,
            anchor: const Offset(0.5, 0.5),
          ),
      Marker(
        markerId: const MarkerId('this-space'),
        position: LatLng(lat, lng),
        icon: _here ?? BitmapDescriptor.defaultMarker,
        anchor: const Offset(0.5, 0.5),
        // ignore: deprecated_member_use
        zIndex: 10,
      ),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      frame(Stack(children: [
        GoogleMap(
          initialCameraPosition:
              CameraPosition(target: LatLng(lat, lng), zoom: zoom),
          markers: markers,
          onMapCreated: (_) => GoogleMeter.countMapLoad(),
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          mapToolbarEnabled: false,
          style: '''[
            {"featureType": "poi.business",
             "stylers": [{"visibility": "off"}]}
          ]''',
        ),
        // Over the map, so the page still scrolls past it and a tap
        // opens the full map. On the web the map is a page element of its
        // own, and a click on a dialog drawn over it could reach Google's
        // links underneath: Jonathan, 1 Dec 2026, Google's "Keyboard
        // shortcuts" box opened while approving ("why is this
        // appearing"). The interceptor keeps every click off the map.
        Positioned.fill(
          child: PointerInterceptor(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpen,
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned(
          right: 6,
          bottom: 6,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            elevation: 1,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: widget.onOpen,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.open_in_full, size: 13, color: Brand.ink),
                  SizedBox(width: 4),
                  Text('Open map',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Brand.ink)),
                ]),
              ),
            ),
          ),
        ),
      ])),
      Wrap(spacing: 10, runSpacing: 2, children: [
        _key(_hereColor, 'This space'),
        for (final e in legend)
          _key(e.colorIndex < 0 ? _noLocation : _palette[e.colorIndex],
              '${e.name} (${e.count})'),
      ]),
    ]);
  }

  Widget _key(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(fontSize: 11.5, color: Brand.inkSecondary)),
      ]);
}
