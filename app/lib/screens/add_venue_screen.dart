import 'dart:async';
import 'dart:typed_data';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter, TextEditingValue;
import 'package:image_picker/image_picker.dart';

import '../config.dart';
import '../models/discovered_place.dart';
import '../models/venue.dart';
import '../services/analytics_service.dart';
import '../services/coins_gate.dart';
import '../services/location_service.dart';
import '../services/places_service.dart';
import '../services/speed_test_service.dart';
import '../services/supabase_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// One form, two jobs:
///  • confirming == null  -> "Add a new venue"     (100 coins)
///  • confirming != null  -> "Confirm / update it" (30 coins)
///
/// Requires a photo and captures GPS so the submission can be verified
/// (photo + you-were-actually-there check) before coins unlock.
class AddVenueScreen extends StatefulWidget {
  final Venue? confirming;

  /// Set when the user tapped an unscreened (Google-discovered) pin -
  /// the place identity is prefilled and locked.
  final DiscoveredPlace? screening;
  final double? userLat, userLng;
  const AddVenueScreen(
      {super.key,
      this.confirming,
      this.screening,
      this.userLat,
      this.userLng});

  @override
  State<AddVenueScreen> createState() => _AddVenueScreenState();
}

class _AddVenueScreenState extends State<AddVenueScreen> {
  final _supabase = SupabaseService();
  final _places = PlacesService();
  final _formKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _neighbourhood = TextEditingController();

  // Neighbourhood suggestions from nomadwise.io's own area pages, so
  // most submissions arrive using the site's labels. Free text stays
  // allowed: a genuinely new area is a real thing.
  List<Map<String, dynamic>> _siteRegions = [];
  List<Map<String, dynamic>> _siteLocations = [];
  bool _siteAreasLoaded = false;

  Future<void> _loadSiteAreas() async {
    if (_siteAreasLoaded) return;
    _siteAreasLoaded = true;
    final r = await _supabase.webflowRegions();
    final l = await _supabase.webflowLocations();
    if (mounted) setState(() { _siteRegions = r; _siteLocations = l; });
  }

  static const _cityAliases = {
    'kobenhavn': 'copenhagen', 'wien': 'vienna', 'munchen': 'munich',
    'lisboa': 'lisbon', 'firenze': 'florence', 'roma': 'rome',
    'milano': 'milan', 'napoli': 'naples', 'praha': 'prague',
    'athina': 'athens', 'sevilla': 'seville', 'koln': 'cologne',
    'bruxelles': 'brussels', 'antwerpen': 'antwerp',
    'ho chi minh city': 'saigon',
  };

  static String _norm(String? x) {
    var n = (x ?? '').trim().toLowerCase();
    const folds = {
      'å': 'a', 'ä': 'a', 'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a',
      'ö': 'o', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o',
      'ü': 'u', 'ú': 'u', 'ù': 'u', 'é': 'e', 'è': 'e', 'ê': 'e',
      'í': 'i', 'ç': 'c', 'ñ': 'n', 'ß': 'ss', 'æ': 'ae',
    };
    folds.forEach((k, v) => n = n.replaceAll(k, v));
    n = n.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    return _cityAliases[n] ?? n;
  }

  /// The nomadwise.io Region (city page) for this space's city, if
  /// there is one. "Lisboa" from Google finds "Lisbon" on the site.
  /// A Region the nomad picked by hand (the city Google gave was
  /// wrong, or matched nothing on the site).
  Map<String, dynamic>? _regionOverride;

  Map<String, dynamic>? _siteRegion() {
    if (_regionOverride != null) return _regionOverride;
    final city = _norm(_placeCity);
    if (city.isEmpty || _siteRegions.isEmpty) return null;
    for (final r in _siteRegions) {
      if (_norm(r['name']) == city) return r;
    }
    if (city.length >= 4) {
      for (final r in _siteRegions) {
        final n = _norm(r['name']);
        if (n.contains(city) || city.contains(n)) return r;
      }
    }
    return null;
  }

  /// The city as the site spells it (Lisbon, not Lisboa), else
  /// Google's spelling. Saved on the space so the app and the site
  /// use one name.
  String? get _cityForSave => _siteRegion()?['name'] as String? ?? _placeCity;

  /// The site's area pages for this space's city, A to Z. Empty when
  /// the city has no page, in which case the field is free text.
  List<String> _siteAreas() {
    final region = _siteRegion();
    if (region == null) return const [];
    return _siteLocations
        .where((l) => l['region_id'] == region['id'])
        .map((l) => '${l['name']}')
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Opens the searchable area list. The nomad can pick an area the
  /// site already has, type their own, or clear the field.
  Future<void> _pickArea() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _AreaPicker(
          city: _cityForSave ?? 'this city',
          areas: _siteAreas(),
          current: _neighbourhood.text.trim()),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _neighbourhood.text = chosen;
      _neighbourhood.selection =
          TextSelection.collapsed(offset: chosen.length);
    });
  }
  /// Opens the searchable list of the site's Regions (city pages).
  Future<void> _pickRegion() async {
    final regions = [..._siteRegions]
      ..sort((a, b) =>
          '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _CityPicker(
          regions: regions,
          currentId: _siteRegion()?['id'] as String?,
          googleCity: _placeCity),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      // 'google' keeps what Google said; otherwise a Region row.
      _regionOverride = chosen == 'google' ? null : chosen as Map<String, dynamic>;
      // An area from another city makes no sense any more.
      if (_neighbourhood.text.trim().isNotEmpty &&
          !_siteAreas().contains(_neighbourhood.text.trim())) {
        _neighbourhood.clear();
      }
    });
  }

  final _wifi = TextEditingController();
  final _wifiSsid = TextEditingController();
  // The cappuccino price as seen on the menu (Jonathan, 6 Dec 2026:
  // "When adding this space I still couldn't add the cappuccino price").
  // Goes on the space, and its page, once the review is verified
  // (migration 389).
  final _coffee = TextEditingController();
  String _type = 'cafe';

  /// The typed wifi speed, cleaned up: comma accepted as the decimal
  /// separator, rounded to one decimal place.
  num? _typedMbps() {
    final t = _wifi.text.trim().replaceAll(',', '.');
    final v = num.tryParse(t);
    if (v == null) return null;
    return double.parse(v.toDouble().toStringAsFixed(1));
  }

  /// Keeps the wifi field to numbers with at most one decimal place.
  static final _mbpsFormatter =
      TextInputFormatter.withFunction((oldValue, newValue) {
    final t = newValue.text;
    if (t.isEmpty) return newValue;
    return RegExp(r'^\d{0,4}([.,]\d?)?$').hasMatch(t)
        ? newValue
        : oldValue;
  });

  // WiFi speed measured live in this form (counts as a real wifi test).
  num? _measuredMbps;
  String? _measuredNetHash;
  String _measuredConnType = 'unknown';
  bool _testingWifi = false;
  String _testPhase = '';

  // New venues must be picked from Google so they're real places.
  String? _placeId;
  double? _placeLat, _placeLng;
  String? _placeCity;
  List<PlaceSuggestion> _suggestions = [];
  Timer? _debounce;
  Venue? _existing; // set when the picked place is already on the map

  // tri-state features: null = don't know
  final Map<String, bool?> _features = {
    'laptops_allowed': null,
    'power_outlets': null,
    'aircon': null,
    'comfortable_seating': null,
    'cozy': null,
    'quiet_space': null,
    'serves_food': null,
    // coworking-only questions (shown when type == coworking)
    'good_for_calls': null,
    'call_room': null,
    'monitor': null,
    'office_chairs': null,
    'access_24h': null,
  };

  Uint8List? _photo;
  bool _saving = false;
  int? _coinBalance; // shown in the header

  Future<void> _loadBalance() async {
    if (!_supabase.signedIn || CoinsGate.off) return;
    final w = await _supabase.wallet();
    if (mounted) setState(() => _coinBalance = w.total);
  }

  /// Google's photos of the place, shown so the reviewer can see what
  /// they're assessing. Reviewers tap photos that don't show the
  /// space well; verified reviews hide them for everyone.
  List<String> _refPhotos = [];
  List<String> _refNames = [];
  final Set<String> _badPhotos = {};
  num? _refRating;

  /// Plain links resolved for a place with no venue row yet; saved
  /// with the new venue so nobody pays for these photos again.
  Map<String, String> _resolvedNow = {};

  Future<void> _loadReference(String placeId) async {
    final live = await _places.details(placeId);
    if (mounted && live != null) {
      final names = live.photoNames.take(6).toList();
      // Resolve once (billed) what the venue row did not already carry.
      final fresh = await _places.resolvePhotos(names);
      if (!mounted) return;
      setState(() {
        _refNames = names;
        _refPhotos = _refNames
            .map((n) => PlacesService.photoUrl(n, maxWidth: 500))
            .toList();
        _refRating = live.rating;
        _placeCity ??= live.city;
      });
      _loadSiteAreas();
      if (fresh.isNotEmpty) {
        _resolvedNow.addAll(fresh);
        final v = _confirmTarget;
        if (v != null) _supabase.cacheGooglePhotos(v.id, fresh);
      }
    }
  }

  bool get isConfirm => _confirmTarget != null;
  Venue? get _confirmTarget => widget.confirming ?? _existing;

  String? _knownSsid;
  /// The wifi login a previous nomad recorded for this venue, offered
  /// as a one-tap fill (browsers cannot list nearby networks).
  Future<void> _loadKnownWifi([Venue? venue]) async {
    final v = venue ?? widget.confirming;
    if (v == null) return;
    final w = await _supabase.venueWifi(v.id);
    if (mounted && w != null) {
      setState(() {
        _knownSsid = (w['ssid'] as String?)?.trim();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadBalance();
    _prefillFrom(widget.confirming);
    _loadKnownWifi();
    final s = widget.screening;
    if (s != null) {
      _name.text = s.name;
      _placeId = s.placeId;
      _placeLat = s.lat;
      _placeLng = s.lng;
      if (s.primaryType == 'coworking_space') _type = 'coworking';
      _loadReference(s.placeId);
    } else if (widget.confirming?.googlePlaceId != null) {
      _loadReference(widget.confirming!.googlePlaceId!);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _prefillFrom(Venue? v) {
    if (v != null) {
      _name.text = v.name;
      _neighbourhood.text = v.neighbourhood ?? '';
      // The stored city (may be Google's spelling on older records).
      _placeCity ??= v.city;
      _loadSiteAreas();
      _type = v.type;
      if (v.wifiSpeedMbps != null) _wifi.text = v.wifiSpeedLabel ?? '';
      _features['laptops_allowed'] = v.laptopsAllowed;
      _features['power_outlets'] = v.powerOutlets;
      _features['aircon'] = v.aircon;
      _features['comfortable_seating'] = v.comfortableSeating;
      _features['cozy'] = v.cozy;
      _features['quiet_space'] = v.quietSpace;
      _features['serves_food'] = v.servesFood;
      _features['good_for_calls'] = v.goodForCalls;
      _features['call_room'] = v.callRoom;
      _features['monitor'] = v.monitorAvailable;
      _features['office_chairs'] = v.officeChairs;
      _features['access_24h'] = v.access24h;
    }
  }

  void _onNameChanged(String text) {
    if (isConfirm) return;
    _placeId = null;
    _placeLat = null;
    _placeLng = null;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final res = await _places.autocomplete(text,
          nearLat: widget.userLat, nearLng: widget.userLng);
      if (mounted) setState(() => _suggestions = res);
    });
  }

  Future<void> _pickSuggestion(PlaceSuggestion s) async {
    setState(() {
      _suggestions = [];
      _name.text = s.main;
    });
    // Is this place already on the map? Then confirm it instead (no dupes).
    final existing = await _supabase.venueByPlaceId(s.placeId);
    if (existing != null) {
      if (!mounted) return;
      setState(() {
        _existing = existing;
        _prefillFrom(existing);
      });
      _loadKnownWifi(existing);
      showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                title: const Text('Already on the map!'),
                content: DialogBody(child: Text(
                    '${existing.name} is already listed, so you\'re now '
                    'confirming it instead'
                    '${CoinsGate.t(', still worth ${AppConfig.coinsConfirmVenue} coins', '')}.')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Got it'))
                ],
              ));
      return;
    }
    final live = await _places.details(s.placeId);
    if (!mounted) return;
    // Resolve the reference photos once (billed) so the new venue
    // carries free links for everyone after.
    final fresh = live == null
        ? <String, String>{}
        : await _places.resolvePhotos(live.photoNames.take(6).toList());
    if (!mounted) return;
    _resolvedNow.addAll(fresh);
    setState(() {
      _placeId = s.placeId;
      _placeLat = live?.lat;
      _placeLng = live?.lng;
      _placeCity = live?.city;
      _regionOverride = null;
      _loadSiteAreas();
      if (live?.displayName != null) _name.text = live!.displayName!;
      if (live != null) {
        _refNames = live.photoNames.take(6).toList();
        _refPhotos = _refNames
            .map((n) => PlacesService.photoUrl(n, maxWidth: 500))
            .toList();
        _refRating = live.rating;
      }
      });
  }

  Future<void> _pickPhoto() async {
    // Gallery source shows the phone's native chooser, which on both
    // iPhone and Android offers the photo library AND taking a fresh
    // picture, so one tap covers every path.
    final picker = ImagePicker();
    final chosen = await picker.pickImage(
        source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
    if (chosen != null) {
      final bytes = await chosen.readAsBytes();
      setState(() => _photo = bytes);
    }
  }

  /// Measure the WiFi for real, right inside the form.
  /// Same protections as on the space page: mobile data is blocked when
  /// the browser can detect it, and there's an honesty check either way.
  Future<void> _testWifiHere() async {
    // What connection is the phone on? (Not all platforms can tell:
    // Android Chrome usually can, iPhone Safari can't.)
    String connType = 'unknown';
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.contains(ConnectivityResult.mobile)) {
        connType = 'cellular';
      } else if (results.contains(ConnectivityResult.wifi)) {
        connType = 'wifi';
      }
    } catch (_) {}
    if (!mounted) return;

    if (connType == 'cellular') {
      _snack('You\'re on mobile data. Connect to the space\'s WiFi '
          'first, then test.');
      return;
    }

    // Honesty gate (and a data-cost warning) before anything downloads.
    final ready = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Text('On the space\'s WiFi?'),
              content: const DialogBody(child: Text(
                  'Make sure you\'re connected to this space\'s WiFi, not '
                  'mobile data. Tests on mobile data don\'t count and this '
                  'uses about 12 MB.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('I\'m on the WiFi')),
              ],
            ));
    if (ready != true || !mounted) return;

    setState(() {
      _testingWifi = true;
      _testPhase = 'Starting…';
    });
    final mbps = await SpeedTestService.measureMbps(
        onPhase: (p) => mounted ? setState(() => _testPhase = p) : null);
    if (!mounted) return;
    setState(() => _testingWifi = false);
    if (mbps == null) {
      _snack('Could not measure. Check the connection and retry.');
      return;
    }
    Analytics.capture('wifi_test_measured',
        {'in_form': true, 'mbps': mbps, 'connection': connType});
    // Fingerprint the network while they're still on it.
    final netHash = await _supabase.networkFingerprint();
    if (!mounted) return;
    setState(() {
      _measuredMbps = mbps;
      _measuredNetHash = netHash;
      _measuredConnType = connType;
      _wifi.text = mbps.toString();
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_features['laptops_allowed'] == null) {
      _snack('Please answer the key question: are laptops allowed?');
      return;
    }
    if (!isConfirm && _placeId == null) {
      _snack('Please pick the space from the search suggestions.');
      return;
    }
    setState(() => _saving = true);
    try {
      // GPS check: where is the user right now? Proof of presence for
      // a nomad; a founder adding a place from a laptop may go without
      // (the reviewer then sees no distance on the card).
      final pos = await LocationService.current();
      if (pos == null && !await _supabase.isAdmin()) {
        _snack('Please allow location access to submit your update.');
        setState(() => _saving = false);
        return;
      }
      if (pos == null && (_placeLat == null && _confirmTarget?.lat == null)) {
        _snack('No location known for this space. Pick it from the '
            'search suggestions so the pin has somewhere to go.');
        setState(() => _saving = false);
        return;
      }
      double? distance;
      final v = _confirmTarget;
      if (pos != null && v?.lat != null && v?.lng != null) {
        distance = Venue.haversineM(
            pos.latitude, pos.longitude, v!.lat!, v.lng!);
      } else if (pos != null && _placeLat != null && _placeLng != null) {
        distance = Venue.haversineM(
            pos.latitude, pos.longitude, _placeLat!, _placeLng!);
      }

      final payload = {
        'name': _name.text.trim(),
        'type': _type,
        'neighbourhood': _neighbourhood.text.trim(),
        // The city as the site spells it, once a Region matches or the
        // reviewer picked one. Applied on the venue when verified.
        if (_siteRegion() != null) 'city': _cityForSave,
        if (_wifi.text.trim().isNotEmpty)
          'wifi_speed_mbps': _typedMbps(),
          if (_badPhotos.isNotEmpty)
            'hidden_photos': _badPhotos.toList(),
        if (_coffee.text.trim().isNotEmpty)
          'coffee_price': _coffee.text.trim(),
        ..._features,
      };

      String? venueId = _confirmTarget?.id;
      if (!isConfirm) {
        venueId = await _supabase.addPendingVenue({
          'name': _name.text.trim(),
          'type': _type,
          'neighbourhood': _neighbourhood.text.trim(),
          'google_place_id': _placeId,
          if (_resolvedNow.isNotEmpty) 'google_photo_urls': _resolvedNow,
          'city': _cityForSave,
          // Venue pin sits where Google says the place is.
          'lat': _placeLat ?? pos?.latitude,
          'lng': _placeLng ?? pos?.longitude,
          if (_wifi.text.trim().isNotEmpty)
            'wifi_speed_mbps': _typedMbps(),
            if (_badPhotos.isNotEmpty)
              'hidden_photos': _badPhotos.toList(),
          ..._features,
        });
      }

      await _supabase.submit(
        kind: isConfirm ? 'confirm' : 'new_venue',
        venueId: venueId,
        payload: payload,
        photoBytes: _photo,
        gpsLat: pos?.latitude,
        gpsLng: pos?.longitude,
        gpsDistanceM: distance,
      );

      // Bonus 1: a real measured WiFi test rides along (+100).
      final measuredNow = _measuredMbps != null &&
          _wifi.text.trim() == _measuredMbps.toString();
      if (measuredNow && venueId != null) {
        await _supabase.submit(
          kind: 'wifi_test',
          venueId: venueId,
          payload: {
            'wifi_speed_mbps': _measuredMbps,
            'connection_type': _measuredConnType,
            // Fingerprint captured at the moment of the test.
            if (_measuredNetHash != null)
              'network_hash': _measuredNetHash,
          },
          gpsLat: pos?.latitude,
          gpsLng: pos?.longitude,
          gpsDistanceM: distance,
        );
      }

      // Bonus 2: shared WiFi login rides along (+20).
      final sharedLogin = _wifiSsid.text.trim().isNotEmpty;
      if (sharedLogin && venueId != null) {
        final netHash =
            _measuredNetHash ?? await _supabase.networkFingerprint();
        await _supabase.submit(
          kind: 'wifi_login',
          venueId: venueId,
          payload: {
            'ssid': _wifiSsid.text.trim(),
            if (netHash != null) 'network_hash': netHash,
          },
          gpsLat: pos?.latitude,
          gpsLng: pos?.longitude,
          gpsDistanceM: distance,
        );
      }

      if (!mounted) return;
      Analytics.capture('submission_sent', {
        'kind': isConfirm ? 'confirm' : 'new_venue',
        'has_photo': _photo != null,
        'with_wifi_test': measuredNow,
        'with_wifi_login': sharedLogin,
      });
      final coins = (isConfirm
              ? AppConfig.coinsConfirmVenue
              : AppConfig.coinsNewVenue) +
          (measuredNow ? AppConfig.coinsWifiTest : 0) +
          (sharedLogin ? AppConfig.coinsWifiLogin : 0);
      showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                title: Row(children: [
                  Icon(
                      CoinsGate.off
                          ? Icons.check_circle_outline
                          : Icons.monetization_on,
                      color: CoinsGate.off ? Brand.success : Brand.amber),
                  const SizedBox(width: 8),
                  Text(CoinsGate.t('+$coins coins', 'Thank you')),
                ]),
                content: DialogBody(child: Text(CoinsGate.off
                    ? (isConfirm
                        ? 'Thanks! Your confirmation helps remote workers '
                            'know what to expect.'
                        : 'Thanks! New spaces get a quick once-over by the '
                            'Nomadwise team before they show on the map.')
                    : isConfirm
                    ? 'Thanks! Your coins will be credited after '
                        'verification, usually within a few days.'
                    : 'Thanks! New spaces get a quick once-over by the '
                        'Nomadwise team. Your coins are usually credited '
                        'within a day.')),
                actions: [
                  TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.pop(context);
                      },
                      child: const Text('Nice!'))
                ],
              ));
    } catch (e) {
      _snack('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg)));

  bool get _spacePicked =>
      isConfirm || widget.screening != null || _placeId != null;

  int get _pendingCoins =>
      (isConfirm
          ? AppConfig.coinsConfirmVenue
          : AppConfig.coinsNewVenue) +
      (_measuredMbps != null ? AppConfig.coinsWifiTest : 0) +
      (_wifiSsid.text.trim().isNotEmpty ? AppConfig.coinsWifiLogin : 0);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(
        title:
            Text(isConfirm ? 'Confirm this space' : 'Review a space'),
        actions: [
          if (_coinBalance != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child:
                  Center(child: CoinChip('$_coinBalance', height: 28)),
            ),
        ],
      ),
      bottomNavigationBar: _stickyFooter(),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (!CoinsGate.off) ...[
            _rewardCard(),
            const SizedBox(height: 14),
          ],
          if (!_spacePicked) ...[
            const FieldLabel('Space'),
            TextFormField(
              controller: _name,
              onChanged: _onNameChanged,
              decoration: const InputDecoration(
                hintText: 'Search for the space…',
                helperText:
                    'Start typing and pick it from the list. Spaces '
                    'must be real places on Google Maps.',
                helperMaxLines: 2,
                suffixIcon: Icon(Icons.search, color: Brand.inkMuted),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            if (_suggestions.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                    color: Brand.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Brand.border),
                    boxShadow: Brand.shadowFloating),
                child: Column(
                    children: _suggestions
                        .take(5)
                        .map((s) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.place_outlined,
                                  color: Brand.accent, size: 20),
                              title: Text(s.main),
                              subtitle: s.secondary.isEmpty
                                  ? null
                                  : Text(s.secondary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                              onTap: () => _pickSuggestion(s),
                            ))
                        .toList()),
              ),
          ] else
            _spaceCard(),
          const SizedBox(height: 16),
          const FieldLabel('Type'),
          DropdownButtonFormField<String>(
            value: _type,
            items: const [
              DropdownMenuItem(value: 'cafe', child: Text('Cafe')),
              DropdownMenuItem(
                  value: 'coworking', child: Text('Coworking space')),
            ],
            onChanged:
                isConfirm ? null : (v) => setState(() => _type = v!),
          ),
          if (_siteRegions.isNotEmpty) ...[
            const SizedBox(height: 14),
            const FieldLabel('City'),
            InkWell(
              onTap: _pickRegion,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  suffixIcon: const Icon(Icons.arrow_drop_down),
                  helperText: _siteRegion() == null
                      ? 'Not on nomadwise.io yet. Tap to choose the nearest '
                          'city page, or leave it and the founders will sort it.'
                      : (_siteRegion()!['country'] != null
                          ? '${_siteRegion()!['country']}'
                          : null),
                ),
                child: Text(
                  _cityForSave ?? 'Choose a city',
                  style: TextStyle(
                      color: _cityForSave == null ? Brand.inkMuted : null),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          const FieldLabel('Neighbourhood', optional: true),
          if (_siteAreas().isNotEmpty)
            // The site knows this city's areas: a searchable list, with
            // room to type a new one.
            TextFormField(
              controller: _neighbourhood,
              readOnly: true,
              onTap: _pickArea,
              decoration: InputDecoration(
                hintText: 'Choose an area of ${_cityForSave ?? 'the city'}',
                suffixIcon: _neighbourhood.text.trim().isEmpty
                    ? const Icon(Icons.arrow_drop_down)
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'Clear',
                        onPressed: () => setState(() => _neighbourhood.clear()),
                      ),
              ),
            )
          else
            TextFormField(
              controller: _neighbourhood,
              onChanged: (_) => setState(() {}),
              decoration:
                  const InputDecoration(hintText: 'e.g. Old town'),
            ),
          const SizedBox(height: 14),
          const FieldLabel('Cappuccino price', optional: true),
          TextFormField(
            controller: _coffee,
            maxLength: 40,
            decoration: const InputDecoration(
                hintText: 'e.g. £4.45 or 35k IDR',
                helperText: 'As on the menu, with the currency.',
                counterText: ''),
          ),
          const SizedBox(height: 24),
          SectionLabel('WIFI',
              trailing: Text(
                  'up to +${AppConfig.coinsWifiTest + AppConfig.coinsWifiLogin}',
                  style: const TextStyle(
                      color: Brand.goldLink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700))),
          const SizedBox(height: 12),
          _wifiTestTile(),
          const SizedBox(height: 8),
          const Text(
            'Runs a 10-second speed test from your phone.\n'
            'Only a measured test earns the bonus.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12.5, color: Brand.inkMuted, height: 1.45),
          ),
          const SizedBox(height: 14),
          FieldLabel(
              _measuredMbps != null
                  ? 'WiFi speed (Mbps), measured ✓'
                  : 'WiFi speed (Mbps)',
              optional: _measuredMbps == null),
          TextFormField(
            controller: _wifi,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_mbpsFormatter],
            onChanged: (_) {
              // Typed over the measured number? Then it no longer
              // counts as a real test (no bonus).
              if (_measuredMbps != null &&
                  _wifi.text.trim() != _measuredMbps.toString()) {
                setState(() => _measuredMbps = null);
              }
            },
            decoration: InputDecoration(
                hintText: 'Type it if you know it',
                helperText: _measuredMbps != null
                    ? CoinsGate.t(
                        'Measured just now, the +${AppConfig.coinsWifiTest} '
                            'coin bonus is locked in.',
                        'Measured just now.')
                    : null),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.key, size: 16, color: Brand.ink),
            const SizedBox(width: 6),
            const Expanded(
              child: Text('Know the WiFi login? Share it too.',
                  style: TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
            CoinChip('+${AppConfig.coinsWifiLogin}', height: 22),
          ]),
          const SizedBox(height: 8),
          const FieldLabel('WiFi network name', optional: true),
          TextFormField(
            controller: _wifiSsid,
            decoration: const InputDecoration(
              helperText: 'Type it exactly as it appears on your '
                  'device, so the next nomad finds it first try.',
              helperMaxLines: 2,
            ),
            // Rebuild so the footer's coin total updates live.
            onChanged: (_) => setState(() {}),
          ),
          if (_knownSsid != null &&
              _knownSsid!.isNotEmpty &&
              _wifiSsid.text.trim() != _knownSsid) ...[
            const SizedBox(height: 6),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () =>
                  setState(() => _wifiSsid.text = _knownSsid!),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Brand.goldTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi,
                      size: 14, color: Brand.goldTextDark),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text('Tap to use recorded: $_knownSsid',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Brand.goldTextDark)),
                  ),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const SectionLabel("WHAT'S IT LIKE?"),
          const SizedBox(height: 10),
          _amenityRow('Laptop-friendly', 'laptops_allowed', star: true),
          _amenityRow('Plug sockets', 'power_outlets'),
          _amenityRow('Aircon', 'aircon'),
          _amenityRow('Cozy', 'cozy'),
          _amenityRow('Quiet space', 'quiet_space'),
          _amenityRow('Calls OK', 'good_for_calls'),
          _amenityRow('Real food (lunch, not just pastries)',
              'serves_food'),
          if (_type == 'coworking') ...[
            const SizedBox(height: 16),
            const SectionLabel('COWORKING EXTRAS'),
            const SizedBox(height: 10),
            _amenityRow('Call/Skype room', 'call_room'),
            _amenityRow('Monitor available', 'monitor'),
            _amenityRow('Office chairs', 'office_chairs'),
            _amenityRow('24h access', 'access_24h'),
          ],
          const SizedBox(height: 8),
          DashedBorderBox(
            child: InkWell(
              onTap: _pickPhoto,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 54,
                alignment: Alignment.center,
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                          _photo == null
                              ? Icons.photo_camera_outlined
                              : Icons.check_circle,
                          size: 19,
                          color: _photo == null
                              ? Brand.ink
                              : Brand.success),
                      const SizedBox(width: 8),
                      Text(_photo == null ? 'Add a photo' : 'Photo added',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14)),
                      const SizedBox(width: 6),
                      Text(
                          _photo == null
                              ? 'optional · helps nomads'
                              : 'tap to retake',
                          style: const TextStyle(
                              fontSize: 13, color: Brand.inkMuted)),
                    ]),
              ),
            ),
          ),
          if (_photo != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(_photo!, height: 160,
                    width: double.infinity, fit: BoxFit.cover)),
            const SizedBox(height: 6),
            Text(
                'Your photo appears on the space page once the team '
                'has checked it.',
                style: TextStyle(
                    fontSize: 12, color: Colors.grey.shade600)),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _rewardCard() {
    final base = isConfirm
        ? AppConfig.coinsConfirmVenue
        : AppConfig.coinsNewVenue;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x80F4B23E)),
      ),
      child: Row(children: [
        Container(
          width: 42,
          height: 42,
          decoration: const BoxDecoration(
              color: Brand.goldTint, shape: BoxShape.circle),
          child: const Center(child: CoinDot(size: 20)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    isConfirm
                        ? 'Confirm what this place is really like'
                        : 'Be the first to review this space',
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: Brand.ink)),
                const SizedBox(height: 2),
                Text(
                    'Complete the ${isConfirm ? 'confirmation' : 'review'} '
                    'to earn $base coins',
                    style: const TextStyle(
                        fontSize: 12.5, color: Brand.inkSecondary)),
              ]),
        ),
        Text('+$base',
            style: const TextStyle(
                color: Brand.goldLink,
                fontSize: 16,
                fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _spaceCard() {
    final canChange = !isConfirm && widget.screening == null;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Brand.border),
      ),
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_refPhotos.isNotEmpty) ...[
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _refPhotos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 3),
              itemBuilder: (_, i) {
                final name =
                    i < _refNames.length ? _refNames[i] : null;
                final bad =
                    name != null && _badPhotos.contains(name);
                return GestureDetector(
                  onTap: name == null
                      ? null
                      : () => setState(() => bad
                          ? _badPhotos.remove(name)
                          : _badPhotos.add(name)),
                  child: Stack(children: [
                    Opacity(
                      opacity: bad ? .3 : 1,
                      child: Image.network(_refPhotos[i],
                          height: 120,
                          width: 150,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                              width: 150, color: Brand.field)),
                    ),
                    if (bad)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: Icon(Icons.visibility_off,
                            size: 18, color: Brand.ink),
                      ),
                  ]),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: Text(
                'Tap any photo that doesn\'t show the space well '
                '(food close-ups etc). Verified reviews hide them.',
                style: TextStyle(
                    fontSize: 11, color: Colors.grey.shade600)),
          ),
        ],
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(_name.text,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.check_circle,
                          size: 17, color: Brand.success),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                        [
                          if (_refRating != null) '★ $_refRating',
                          if (_refPhotos.isNotEmpty)
                            'photos from Google',
                        ].join(' · '),
                        style: const TextStyle(
                            fontSize: 12.5, color: Brand.inkMuted)),
                  ]),
            ),
            if (canChange)
              TextButton(
                onPressed: () => setState(() {
                  _placeId = null;
                  _placeLat = null;
                  _placeLng = null;
                  _placeCity = null;
                  _regionOverride = null;
                  _refPhotos = [];
                  _refRating = null;
                  _existing = null;
                  _name.clear();
                }),
                child: const Text('Change'),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _stickyFooter() {
    return Container(
      decoration: const BoxDecoration(
        color: Brand.surface,
        border: Border(top: BorderSide(color: Brand.hairline)),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PrimaryCta(
          label:
              isConfirm ? 'Submit confirmation' : 'Submit review',
          coins: '+$_pendingCoins',
          onPressed: _saving ? null : _submit,
          busyChild: _saving
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5))
              : null,
        ),
        const SizedBox(height: 7),
        Text(
          isConfirm
              ? CoinsGate.t(
                  'Coins are credited after verification, usually within a few days.',
                  'Checked by the Nomadwise team before it shows.')
              : 'Reviewed by another nomad before it goes live',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.inkMuted, fontSize: 12),
        ),
      ]),
    );
  }

  Widget _amenityRow(String label, String key, {bool star = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Brand.border),
      ),
      child: Row(children: [
        Expanded(
          child: Row(children: [
            Flexible(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w600)),
            ),
            if (star) ...[
              const SizedBox(width: 6),
              const Icon(Icons.star, size: 15, color: Brand.gold),
            ],
          ]),
        ),
        YesNoToggle(
          value: _features[key],
          onChanged: (v) => setState(() => _features[key] = v),
        ),
      ]),
    );
  }


  Widget _wifiTestTile() {
    if (_testingWifi) {
      return Container(
        height: 52,
        width: double.infinity,
        decoration: BoxDecoration(
            color: Brand.ink,
            borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white)),
          const SizedBox(width: 10),
          Text(_testPhase,
              style: const TextStyle(
                  fontWeight: FontWeight.w600, color: Colors.white)),
        ]),
      );
    }
    if (_measuredMbps != null) {
      return Container(
        width: double.infinity,
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
            color: Brand.successTint,
            borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.check_circle, color: Brand.success, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text('$_measuredMbps Mbps measured',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(
              onPressed: _testWifiHere, child: const Text('Re-test')),
        ]),
      );
    }
    return PrimaryCta(
      label: 'Test the WiFi now',
      coins: '+${AppConfig.coinsWifiTest}',
      navy: true,
      icon: Icons.speed,
      onPressed: _testWifiHere,
    );
  }
}

/// Searchable list of the areas nomadwise.io already has for a city.
/// Returns the chosen name, the typed name when nothing matches, or
/// an empty string to clear the field; null when dismissed.
class _AreaPicker extends StatefulWidget {
  final String city;
  final List<String> areas;
  final String current;
  const _AreaPicker(
      {required this.city, required this.areas, required this.current});
  @override
  State<_AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<_AreaPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final ql = q.toLowerCase();
    final rows = ql.isEmpty
        ? widget.areas
        : widget.areas.where((a) => a.toLowerCase().contains(ql)).toList();
    final exact = widget.areas.any((a) => a.toLowerCase() == ql);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 8),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .7,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Which area of ${widget.city}?',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            const Text(
                'These are the areas nomadwise.io already knows. Not listed? '
                'Type it and use it anyway.',
                style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search or type an area',
                  filled: true,
                  fillColor: Brand.field,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
              onChanged: (s) => setState(() => _q = s),
              onSubmitted: (s) {
                final t = s.trim();
                if (t.isNotEmpty) Navigator.pop(context, t);
              },
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(children: [
                if (q.isNotEmpty && !exact)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.add, size: 20),
                    title: Text("Use '$q'"),
                    subtitle: const Text('Not on the site yet',
                        style: TextStyle(fontSize: 12)),
                    onTap: () => Navigator.pop(context, q),
                  ),
                if (q.isEmpty && widget.current.isNotEmpty)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.close, size: 20),
                    title: const Text('No neighbourhood'),
                    onTap: () => Navigator.pop(context, ''),
                  ),
                for (final a in rows)
                  ListTile(
                    dense: true,
                    title: Text(a),
                    trailing: a == widget.current
                        ? const Icon(Icons.check, size: 18)
                        : null,
                    onTap: () => Navigator.pop(context, a),
                  ),
                if (rows.isEmpty && q.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No areas yet.',
                        style: TextStyle(color: Brand.inkMuted)),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}


/// Searchable list of the site's Regions (city pages), with the
/// country under each. Returns the Region row, 'google' to keep the
/// city Google gave, or null when dismissed.
class _CityPicker extends StatefulWidget {
  final List<Map<String, dynamic>> regions;
  final String? currentId;
  final String? googleCity;
  const _CityPicker(
      {required this.regions, required this.currentId, required this.googleCity});
  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = q.isEmpty
        ? widget.regions
        : widget.regions
            .where((r) =>
                '${r['name']} ${r['country'] ?? ''}'.toLowerCase().contains(q))
            .toList();
    final google = widget.googleCity?.trim() ?? '';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 8),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .7,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Which city is this space in?',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            const Text(
                'These are the city pages nomadwise.io already has.',
                style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search cities',
                  filled: true,
                  fillColor: Brand.field,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
              onChanged: (s) => setState(() => _q = s),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(children: [
                if (q.isEmpty && google.isNotEmpty)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined, size: 20),
                    title: Text("Keep Google's: $google"),
                    subtitle: const Text('Let the founders match it later',
                        style: TextStyle(fontSize: 12)),
                    onTap: () => Navigator.pop(context, 'google'),
                  ),
                for (final r in rows)
                  ListTile(
                    dense: true,
                    title: Text('${r['name']}'),
                    subtitle: r['country'] != null
                        ? Text('${r['country']}',
                            style: const TextStyle(fontSize: 12))
                        : null,
                    trailing: r['id'] == widget.currentId
                        ? const Icon(Icons.check, size: 18)
                        : null,
                    onTap: () => Navigator.pop(context, r),
                  ),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No city page with that name yet.',
                        style: TextStyle(color: Brand.inkMuted)),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
