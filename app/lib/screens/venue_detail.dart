import 'dart:async';
import 'dart:ui' as ui;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/venue.dart';
import '../services/analytics_service.dart';
import '../services/location_service.dart';
import '../services/places_service.dart';
import '../services/space_share.dart';
import '../services/speed_test_service.dart';
import '../services/story_card.dart';
import '../services/supabase_service.dart';
import '../services/coins_gate.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/google_photo.dart';
import 'auth_screen.dart';
import '../widgets/motion.dart';

class VenueDetailScreen extends StatefulWidget {
  final Venue venue;
  final VoidCallback onConfirm;
  const VenueDetailScreen(
      {super.key, required this.venue, required this.onConfirm});

  @override
  State<VenueDetailScreen> createState() => _VenueDetailScreenState();
}

class _VenueDetailScreenState extends State<VenueDetailScreen> {
  final _supabase = SupabaseService();
  final _places = PlacesService();
  List<String> _photos = [];
  bool _testingWifi = false;
  String _testPhase = '';
  // Real progress from the test (0..1) plus a gently animated shown
  // value, so the bar always visibly moves even between updates.
  double _testTarget = 0;
  double _testShown = 0;
  Timer? _testTicker;

  void _startTestTicker() {
    _testTicker?.cancel();
    _testTicker = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (!mounted) return;
      setState(() {
        final bound =
            (_testTarget + 0.30).clamp(_testTarget, 0.97).toDouble();
        var next = _testShown + (bound - _testShown) * 0.05;
        if (_testTarget >= 0.999) next = 1.0;
        if (next > _testShown) _testShown = next;
      });
    });
  }

  @override
  void dispose() {
    _testTicker?.cancel();
    _photoCtl.dispose();
    super.dispose();
  }
  String _wifiConnType = 'unknown';
  Map<String, dynamic>? _wifiLogin;
  String? _discoveredBy;
  String? _screenedBy;

  Future<void> _loadWifiLogin() async {
    final w = await _supabase.venueWifi(venue.id);
    if (mounted) setState(() => _wifiLogin = w);
  }

  Future<void> _loadCredits() async {
    final c = await _supabase.venueCredits(venue.id);
    if (mounted && c != null) {
      setState(() {
        _discoveredBy = c['discovered_by'] as String?;
        _screenedBy = c['screened_by'] as String?;
      });
    }
  }
  int _photoIndex = 0;
  // Drives the photo carousel from the arrow buttons (a mouse cannot
  // swipe it on a computer).
  final _photoCtl = PageController();

  Venue get venue => widget.venue;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
    _loadWifiLogin();
    _loadCredits();
    _loadAdmin();
    Analytics.capture('venue_viewed',
        {'venue': venue.name, 'type': venue.type});
  }

  // Photo curation: google photo name per carousel page (null =
  // community photo), the venue's hidden set, and admin powers.
  List<String?> _photoKeys = [];
  late final Set<String> _hidden = {...venue.hiddenPhotos};
  // Photos the nightly job judged to be food: out, like hidden ones,
  // unless nothing else is left. The founder can show one again.
  late final Set<String> _food = {...venue.foodPhotos};
  bool _isAdmin = false;
  List<String> _googleNames = [];
  List<String> _communityUrls = [];

  Future<void> _loadPhotos() async {
    // Google's listing photos first (curated), community photos after.
    // If this screen opened before the map fetched the live details,
    // fetch them ourselves so the photos always appear.
    // The map holds a light copy (one photo): the page asks for the
    // space in full first (migration 175).
    if (venue.isSlim) {
      final full = await _supabase.fullVenue(venue.id);
      if (full != null) {
        if (full.live != null) venue.live = full.live;
        _hidden.addAll(full.hiddenPhotos);
        _food.addAll(full.foodPhotos);
      }
    }
    var live = venue.live;
    if ((live == null || live.photoNames.isEmpty) &&
        venue.googlePlaceId != null) {
      live = await _places.details(venue.googlePlaceId!);
      if (live != null) venue.live = live;
    }
    _googleNames = (live?.photoNames ?? []).take(6).toList();
    _communityUrls = await _supabase.venuePhotoUrls(venue.id);
    if (mounted) setState(_rebuildPhotos);
  }

  /// A broken Google photo means its name has expired (about four
  /// weeks after issue). Fetch fresh names once and flag the venue so
  /// tonight's refresh fixes it for everyone.
  bool _healed = false;
  void _healPhotos() {
    if (_healed || venue.googlePlaceId == null) return;
    if (venue.websitePhotos.isNotEmpty) return;
    _healed = true;
    Future.microtask(() async {
      final live = await _places.details(venue.googlePlaceId!);
      _supabase.reportStalePhotos(venue.id);
      if (!mounted || live == null || live.photoNames.isEmpty) return;
      venue.live = live;
      _googleNames = live.photoNames.take(6).toList();
      setState(_rebuildPhotos);
    });
  }

  void _rebuildPhotos() {
    // The photos chosen for the nomadwise.io page, when there are any:
    // the app shows exactly what the website shows.
    if (venue.websitePhotos.isNotEmpty) {
      _photos = [...venue.websitePhotos.map((u) => PlacesService.photoUrl(u))];
      _photoKeys = venue.websitePhotos.map<String?>((_) => null).toList();
      if (_photoIndex >= _photos.length && _photos.isNotEmpty) {
        _photoIndex = _photos.length - 1;
      }
      return;
    }
    // Admins see every photo (hidden ones dimmed, to un-hide);
    // everyone else sees the curated set only.
    final kept = _googleNames.where((n) => !_hidden.contains(n)).toList();
    final noFood = kept.where((n) => !_food.contains(n)).toList();
    final names = _isAdmin
        ? _googleNames
        : (noFood.isEmpty && _communityUrls.isEmpty ? kept : noFood);
    _photos = [
      ...names.map((n) => PlacesService.photoUrl(n)),
      ..._communityUrls,
    ];
    _photoKeys = [
      ...names,
      ..._communityUrls.map((_) => null),
    ];
    if (_photoIndex >= _photos.length && _photos.isNotEmpty) {
      _photoIndex = _photos.length - 1;
    }
  }

  Future<void> _loadAdmin() async {
    final admin = await _supabase.isAdmin();
    if (mounted && admin) {
      setState(() {
        _isAdmin = true;
        _rebuildPhotos();
      });
      _loadCoffee();
    }
  }

  // ---- founders only: the cappuccino price (Jonathan, 5 Dec 2026, in
  // Gecko Coffeehouse: "I want to be able to add cappuccino price").
  // Saved as typed and written to the page's Cappuccino Price field by
  // the website push (migration 386).
  Map<String, dynamic>? _coffee;

  Future<void> _loadCoffee() async {
    try {
      final c = await _supabase.coffeePrice(venue.id);
      if (mounted) setState(() => _coffee = c);
    } catch (_) {}
  }

  String? _s(Object? x) {
    final t = '${x ?? ''}'.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _editCoffee() async {
    final c = _coffee ?? {};
    final mineSet = c['set_at'] != null;
    final current = mineSet ? _s(c['mine']) : _s(c['page']);
    final ctl = TextEditingController(text: current ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cappuccino price'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.pop(ctx, ctl.text),
          decoration: const InputDecoration(
            hintText: 'e.g. £3.80 or 35k IDR',
            helperText: 'With the currency. 35000 becomes 35k.',
          ),
        ),
        actions: [
          if (current != null)
            TextButton(
                onPressed: () => Navigator.pop(ctx, ''),
                child: const Text('Remove')),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctl.text),
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              child: const Text('Save')),
        ],
      ),
    );
    if (result == null || !mounted) return;
    try {
      final c2 = await _supabase.setCoffeePrice(venue.id, result.trim());
      if (!mounted) return;
      setState(() => _coffee = c2);
      final hasPage = c2['has_page'] == true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result.trim().isEmpty
              ? 'Removed. It comes off the page within a few minutes.'
              : hasPage
                  ? 'Saved as ${c2['mine'] ?? result.trim()}. It goes on the page within a few minutes.'
                  : 'Saved as ${c2['mine'] ?? result.trim()}. It goes on the page when the page is made.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e is PostgrestException
              ? e.message
              : 'Could not save the price. Try again in a moment.')));
    }
  }

  Widget _coffeeRow() {
    final c = _coffee;
    if (c == null) return const SizedBox.shrink();
    final owner = _s(c['owner']);
    final mineSet = c['set_at'] != null;
    final price = owner ?? (mineSet ? _s(c['mine']) : _s(c['page']));
    final note = owner != null
        ? 'set by the owner'
        : c['waiting'] == true
            ? 'going on the page'
            : (mineSet && price != null && c['has_page'] != true)
                ? 'goes on the page when it is made'
                : null;
    return Row(children: [
      Icon(Icons.coffee_outlined, size: 14, color: Colors.grey.shade500),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
            'Cappuccino: ${price ?? 'not added'}${note == null ? '' : ' ($note)'}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      ),
      if (owner == null)
        TextButton(
          onPressed: _editCoffee,
          child: Text(price == null ? 'Add price' : 'Change'),
        ),
    ]);
  }

  bool _isOut(String? name) =>
      name != null && (_hidden.contains(name) || _food.contains(name));

  void _toggleHidden(String name) {
    // A photo out because it was judged to be food: showing it again
    // clears that call, and the job does not make it twice.
    if (_food.contains(name)) {
      setState(() {
        _food.remove(name);
        _hidden.remove(name);
        _rebuildPhotos();
      });
      _supabase.setFoodPhotos(venue.id, _food.toList());
      _supabase.setHiddenPhotos(venue.id, _hidden.toList());
      return;
    }
    setState(() {
      _hidden.contains(name) ? _hidden.remove(name) : _hidden.add(name);
      _rebuildPhotos();
    });
    _supabase.setHiddenPhotos(venue.id, _hidden.toList());
  }

  bool _sharing = false;

  // Founders queue a space for nomadwise.io from here; the nightly
  // sync then creates the draft page. Mirrors venues.website_status.
  late String _websiteStatus = venue.websiteStatus ?? 'not_on_site';
  bool _queueBusy = false;

  Future<void> _setWebsiteStatus(String status) async {
    setState(() => _queueBusy = true);
    try {
      // Queueing starts the proposal afresh (the control centre shows
      // it once the nightly sync has prepared it); un-queueing clears
      // everything so the space can be queued again cleanly later.
      await _supabase.updateVenueFields(venue.id, {
        'website_status': status,
        'website_prepared': null,
        'website_approved_at': null,
        'website_dismissed_at': null,
        if (status != 'queued') 'website_region_override': null,
        if (status != 'queued') 'website_slug_override': null,
      });
      if (mounted) setState(() => _websiteStatus = status);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not update the website status')));
      }
    } finally {
      if (mounted) setState(() => _queueBusy = false);
    }
  }

  static String _websiteLabel(String? status) => switch (status) {
        'released' => 'Page live, in the sitemap',
        'published_hidden' => 'Page live, not in the sitemap yet',
        'queued' => 'Queued for a page',
        'removed' => 'Removed from the site',
        _ => 'No page yet',
      };

  /// A link that opens this space on the map, not just the app.
  String _shareLink() => SpaceShare.link(venue.googlePlaceId);

  /// The words that travel with the card in WhatsApp and friends.
  String _shareText() => SpaceShare.venueText(venue);

  /// Build the story card and hand it to the phone's share sheet
  /// (Instagram Stories, WhatsApp, wherever they like).
  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      // Best backdrop: the space's first Google photo.
      ui.Image? photo;
      try {
        final names = venue.displayPhotos;
        if (names.isNotEmpty) {
          await PlacesService.linkFor(names.first, venueId: venue.id);
          final res = await http
              .get(Uri.parse(
                  PlacesService.photoUrl(names.first, maxWidth: 1200)))
              .timeout(const Duration(seconds: 6));
          if (res.statusCode == 200) {
            final codec =
                await ui.instantiateImageCodec(res.bodyBytes);
            photo = (await codec.getNextFrame()).image;
          }
        }
      } catch (_) {} // no photo = brand gradient background

      final bytes = await StoryCard.build(venue, photo: photo);
      if (bytes == null) throw Exception('render failed');
      Analytics.capture('space_shared', {'venue': venue.name});
      await Share.shareXFiles(
        [
          XFile.fromData(bytes,
              mimeType: 'image/png', name: 'nomadwise_maps.png')
        ],
        text: _shareText(),
      );
    } catch (_) {
      // Device cannot share images (e.g. desktop): share the link.
      try {
        await Share.share(_shareText());
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: _shareLink()));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Link copied to clipboard.')));
        }
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _openDirections() async {
    Analytics.capture('directions_clicked', {'venue': venue.name});
    final lat = venue.lat, lng = venue.lng;
    if (lat == null || lng == null) return;
    final pid = venue.googlePlaceId;
    final url = Uri.parse('https://www.google.com/maps/dir/?api=1'
        '&destination=$lat,$lng'
        '${pid != null ? '&destination_place_id=$pid' : ''}');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final closing =
        venue.closingLabel(soonMinutes: AppConfig.closingSoonMinutes);
    // Comfortable reading width on desktop; full width on phones.
    final screenW = MediaQuery.of(context).size.width;
    final contentW = screenW > 760 ? 760.0 : screenW;
    final carouselH = (contentW * 0.55).clamp(180.0, 380.0);

    return Scaffold(
      appBar: AppBar(title: Text(venue.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: EdgeInsets.zero, children: [
        // ---- photo carousel ----
        _carousel(carouselH),

        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ---- header ----
                Row(children: [
                  Chip(
                      label: Text(
                          venue.type == 'coworking'
                              ? 'Coworking Space'
                              : 'Cafe',
                          style: const TextStyle(fontSize: 12))),
                  const SizedBox(width: 8),
                  if (venue.neighbourhood != null)
                    Expanded(
                      child: Text(venue.neighbourhood!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.grey.shade600)),
                    )
                  else
                    const Spacer(),
                  Text(venue.distanceLabel(),
                      style:
                          const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 12),

                // ---- action row ----
                Row(children: [
                  Expanded(
                    child: ElevatedButton.icon(
                        onPressed: _openDirections,
                        icon: const Icon(Icons.directions, size: 20),
                        label: const Text('Directions')),
                  ),
                  if (venue.website != null) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 52,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => launchUrl(
                            Uri.parse(venue.website!),
                            mode: LaunchMode.externalApplication),
                        style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero),
                        child: const Icon(Icons.language, size: 20),
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 52,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _sharing ? null : _share,
                      style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero),
                      child: _sharing
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Brand.ink))
                          : const Icon(Icons.ios_share, size: 20),
                    ),
                  ),
                ]),

                // ---- the space's page on nomadwise.io ----
                // Kept in step by the nightly Webflow sync; only shown
                // while the page is live.
                if (venue.websitePage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          Analytics.capture('website_link_tap', {
                            'venue': venue.name,
                            'slug': venue.webflowSlug,
                          });
                          launchUrl(venue.websitePage!,
                              mode: LaunchMode.externalApplication);
                        },
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('See the full guide on nomadwise.io'),
                      ),
                    ),
                  ),

                // ---- founders only: where this space stands on the
                // site, and the switch that queues it for a page ----
                if (_isAdmin)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(children: [
                      Icon(Icons.public,
                          size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            'nomadwise.io: ${_websiteLabel(_websiteStatus)}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600)),
                      ),
                      if (_websiteStatus == 'not_on_site' ||
                          _websiteStatus == 'removed')
                        TextButton(
                          onPressed: _queueBusy || venue.googlePlaceId == null
                              ? null
                              : () => _setWebsiteStatus('queued'),
                          child: Text(venue.googlePlaceId == null
                              ? 'Needs a Google match first'
                              : 'Queue for the site'),
                        ),
                      if (_websiteStatus == 'queued')
                        TextButton(
                          onPressed: _queueBusy
                              ? null
                              : () => _setWebsiteStatus('not_on_site'),
                          child: const Text('Remove from queue'),
                        ),
                    ]),
                  ),
                if (_isAdmin) _coffeeRow(),
                const SizedBox(height: 16),

                // ---- wifi hero + login + in-place speed test ----
                _wifiHero(),
                const SizedBox(height: 8),
                _wifiLoginCard(),
                const SizedBox(height: 8),
                _wifiTestButton(),
                const SizedBox(height: 14),

                // ---- Google live block ----
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: Brand.lightGrey,
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          if (venue.rating != null) ...[
                            const Icon(Icons.star, color: Brand.amber),
                            const SizedBox(width: 4),
                            Text('${venue.rating}',
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(width: 6),
                            if (venue.reviewCount != null)
                              Text('${venue.reviewCount} reviews',
                                  style: TextStyle(
                                      color: Colors.grey.shade600)),
                          ] else
                            Text('No Google rating yet',
                                style: TextStyle(
                                    color: Colors.grey.shade600)),
                          const Spacer(),
                          if (venue.openNow != null)
                            Text(venue.openNow! ? 'Open' : 'Closed',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: venue.openNow!
                                        ? Colors.green.shade700
                                        : Brand.red)),
                        ]),
                        if (closing != null) ...[
                          const SizedBox(height: 6),
                          Text(closing,
                              style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: closing.startsWith('Closing')
                                      ? Brand.red
                                      : Brand.charcoal)),
                        ],
                        if (venue.live?.weekdayDescriptions != null) ...[
                          const Divider(height: 24),
                          ...venue.live!.weekdayDescriptions!
                              .map((d) => Padding(
                                  padding:
                                      const EdgeInsets.only(bottom: 3),
                                  child: Text(d,
                                      style: const TextStyle(
                                          fontSize: 13)))),
                        ] else if (venue.fallbackHours != null) ...[
                          const Divider(height: 24),
                          ..._fallbackHourLines(),
                        ],
                      ]),
                ),
                const SizedBox(height: 20),

                // ---- community info: freshness + features ----
                Row(children: [
                  const Text('CAN I WORK HERE?',
                      style: TextStyle(
                          color: Brand.red,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          letterSpacing: 1)),
                  const Spacer(),
                  _freshnessBadge(),
                ]),
                const SizedBox(height: 10),
                _feature('Laptop-friendly', venue.laptopsAllowed,
                    highlight: true),
                _feature('Plug sockets', venue.powerOutlets),
                _feature('Aircon', venue.aircon),
                _feature('Cozy', venue.cozy),
                _feature('Quiet space', venue.quietSpace),
                _feature('Calls OK', venue.goodForCalls),
                _feature('Real food (lunch)', venue.servesFood),
                if (venue.type == 'coworking') ...[
                  _feature('Call/Skype room', venue.callRoom),
                  _feature('Monitor', venue.monitorAvailable),
                  _feature('Office chairs', venue.officeChairs),
                  _feature('24h access', venue.access24h),
                ],
                const SizedBox(height: 8),
                if (venue.instagram != null)
                  TextButton.icon(
                      onPressed: () => launchUrl(
                          Uri.parse(venue.instagram!),
                          mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.camera_alt_outlined,
                          size: 18),
                      label: const Text('Instagram')),
                const SizedBox(height: 8),

                // ---- confirm & earn ----
                if (venue.unansweredCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          color: Brand.amber.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(12)),
                      child: Row(children: [
                        Icon(
                            CoinsGate.off
                                ? Icons.info_outline
                                : Icons.monetization_on,
                            color: Brand.amber,
                            size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${venue.unansweredCount} detail${venue.unansweredCount == 1 ? '' : 's'} '
                            'missing. Help other nomads${CoinsGate.t(' and earn coins', '')}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 13),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onConfirm();
                  },
                  icon: const Icon(Icons.verified_outlined),
                  label: Text(
                      'Confirm this info is still correct${CoinsGate.t('  ·  earn ${AppConfig.coinsConfirmVenue} coins', '')}'),
                ),
                if (_creditsLine() != null) ...[
                  const SizedBox(height: 18),
                  Row(children: [
                    const Icon(Icons.explore_outlined,
                        size: 14, color: Brand.inkFaint),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(_creditsLine()!,
                          style: const TextStyle(
                              fontSize: 12, color: Brand.inkFaint)),
                    ),
                  ]),
                ],
                const SizedBox(height: 30),
              ]),
        ),
      ]),
        ),
      ),
    );
  }

  /// "Discovered by Anna · First screened by Lucas" (or the
  /// shorter variants when only one is known / both are the same).
  String? _creditsLine() {
    final d = _discoveredBy, s = _screenedBy;
    if (d == null && s == null) return null;
    if (d != null && s != null) {
      if (d == s) return 'Discovered and first screened by $d';
      return 'Discovered by $d · First screened by $s';
    }
    if (d != null) return 'Discovered by $d';
    return 'First screened by $s';
  }

  // ---------- widgets ----------

  Widget _carousel(double height) {
    if (_photos.isEmpty) {
      return InkWell(
        onTap: () {
          Navigator.pop(context);
          widget.onConfirm();
        },
        child: Container(
          height: 150,
          color: Brand.goldTint,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.add_a_photo_outlined,
                  size: 34, color: Brand.goldLink),
              const SizedBox(height: 8),
              Text(CoinsGate.t('No photos yet. Tap to add one & earn coins',
                      'No photos yet. Tap to add one'),
                  style: const TextStyle(
                      color: Brand.goldTextDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      child: Stack(children: [
        PageView.builder(
          controller: _photoCtl,
          itemCount: _photos.length,
          onPageChanged: (i) => setState(() => _photoIndex = i),
          itemBuilder: (_, i) {
            final key = i < _photoKeys.length ? _photoKeys[i] : null;
            if (key != null && !PlacesService.isResolved(key)) {
              // A Google photo without a link yet: made once, now.
              final box = Container(
                  color: Brand.lightGrey,
                  child: const Center(
                      child: Icon(Icons.broken_image_outlined,
                          color: Colors.grey)));
              final g = GooglePhoto(key,
                  venueId: venue.id,
                  onBroken: _healPhotos,
                  loading: Container(
                      color: Brand.lightGrey,
                      child: const Center(
                          child: CircularProgressIndicator(
                              color: Brand.red, strokeWidth: 2))),
                  broken: box);
              return _isOut(key) ? Opacity(opacity: .3, child: g) : g;
            }
            final img = Image.network(
              _photos[i],
              fit: BoxFit.cover,
              width: double.infinity,
              errorBuilder: (_, __, ___) {
                if (key != null) _healPhotos();
                return Container(
                    color: Brand.lightGrey,
                    child: const Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: Colors.grey)));
              },
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : Container(
                      color: Brand.lightGrey,
                      child: const Center(
                          child: CircularProgressIndicator(
                              color: Brand.red, strokeWidth: 2))),
            );
            final isHidden = _isOut(key);
            return isHidden ? Opacity(opacity: .3, child: img) : img;
          },
        ),
        // Admin curation: hide/unhide the current Google photo.
        if (_isAdmin &&
            _photoIndex < _photoKeys.length &&
            _photoKeys[_photoIndex] != null)
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.black.withValues(alpha: .45),
              shape: const CircleBorder(),
              child: IconButton(
                iconSize: 20,
                color: Colors.white,
                tooltip: _food.contains(_photoKeys[_photoIndex])
                    ? 'Hidden as food. Show this photo again'
                    : _hidden.contains(_photoKeys[_photoIndex])
                        ? 'Show this photo again'
                        : 'Hide this photo for everyone',
                icon: Icon(_isOut(_photoKeys[_photoIndex])
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () =>
                    _toggleHidden(_photoKeys[_photoIndex]!),
              ),
            ),
          ),
        // Arrows, just inside the middle of each side: see-through but
        // clear, only where there is a photo to move to.
        if (_photos.length > 1 && _photoIndex > 0)
          Positioned(
            left: 12,
            top: 0,
            bottom: 0,
            child: Center(
                child: _photoArrow(Icons.chevron_left, 'Previous photo',
                    () => Motion.toPage(
                        context, _photoCtl, _photoIndex - 1))),
          ),
        if (_photos.length > 1 && _photoIndex < _photos.length - 1)
          Positioned(
            right: 12,
            top: 0,
            bottom: 0,
            child: Center(
                child: _photoArrow(Icons.chevron_right, 'Next photo',
                    () => Motion.toPage(
                        context, _photoCtl, _photoIndex + 1))),
          ),
        // dots
        Positioned(
          bottom: 10,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
                _photos.length.clamp(0, 12),
                (i) => Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _photoIndex
                            ? Colors.white
                            : Colors.white.withValues(alpha: .45),
                      ),
                    )),
          ),
        ),
      ]),
    );
  }

  Widget _photoArrow(IconData icon, String label, VoidCallback onTap) =>
      Material(
        color: Colors.black.withValues(alpha: .38),
        shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: .55))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(
            message: label,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: Colors.white, size: 26,
                  semanticLabel: label),
            ),
          ),
        ),
      );

  Widget _wifiHero() {
    final speed = venue.wifiTested ? venue.wifiSpeedMbps : null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(
            color: speed != null
                ? Brand.red.withValues(alpha: .35)
                : Colors.grey.shade300),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Icon(Icons.wifi,
            size: 34, color: speed != null ? Brand.red : Colors.grey),
        const SizedBox(width: 14),
        if (speed != null) ...[
          Text(venue.wifiSpeedLabel!,
              style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  height: 1,
                  color: Brand.charcoal)),
          const SizedBox(width: 6),
          const Padding(
            padding: EdgeInsets.only(bottom: 3),
            child: Text('Mbps',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: Brand.charcoal)),
          ),
          const Spacer(),
          if (venue.confirmedAgoLabel != null)
            Text('updated\n${venue.confirmedAgoLabel}',
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 11, color: Colors.grey.shade600)),
        ] else
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('WiFi speed not measured yet',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Text('Sitting there right now? Test it below.',
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600)),
                ]),
          ),
      ]),
    );
  }

  Widget _wifiLoginCard() {
    // Reading is for everyone; only contributing needs an account.
    // (Hiding the most useful data contradicted the app's purpose.)
    final w = _wifiLogin;
    if (w == null) {
      return _wifiLoginShell(
        icon: Icons.key_outlined,
        child: Row(children: [
          Expanded(
            child: Text('Know the WiFi login here?',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800)),
          ),
          TextButton(
              onPressed: _shareWifiLogin,
              child:
                  Text(CoinsGate.t('Share it · +${AppConfig.coinsWifiLogin}', 'Share it'))),
        ]),
      );
    }

    Widget copyRow(String label, String value) => Row(children: [
          Text('$label  ',
              style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade600)),
          Expanded(
            child: Text(value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14)),
          ),
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  duration: const Duration(seconds: 1),
                  content: Text('$label copied')));
            },
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.copy, size: 16, color: Brand.red),
            ),
          ),
        ]);

    return _wifiLoginShell(
      icon: Icons.key,
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        copyRow('Network', w['ssid'] ?? ''),
        const SizedBox(height: 4),
        Text('Need the password? Ask the staff, it is theirs to share.',
            style:
                TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 2),
        Row(children: [
          const Spacer(),
          InkWell(
            onTap: _shareWifiLogin,
            child: Text(CoinsGate.t('Wrong? Update it · +${AppConfig.coinsWifiLogin}', 'Wrong? Update it'),
                style: const TextStyle(
                    fontSize: 11,
                    color: Brand.red,
                    fontWeight: FontWeight.w600)),
          ),
        ]),
      ]),
    );
  }

  Widget _wifiLoginShell({required IconData icon, required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
          color: Brand.lightGrey, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Icon(icon, size: 20, color: Brand.charcoal),
        const SizedBox(width: 10),
        Expanded(child: child),
      ]),
    );
  }

  Future<void> _shareWifiLogin() async {
    if (!_supabase.signedIn) {
      final ok = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => const AuthScreen()));
      if (ok != true || !mounted) return;
    }
    final ssid = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Text('Share the WiFi network name'),
              content: DialogBody(child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: ssid,
                    decoration: const InputDecoration(
                        labelText: 'Network name (SSID)',
                        helperText:
                            'Just the name. Passwords are the venue\'s '
                            'to share, so we do not collect them.',
                        helperMaxLines: 2)),
              ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(
                        CoinsGate.t('Share · +${AppConfig.coinsWifiLogin} coins', 'Share'))),
              ],
            ));
    if (ok != true || ssid.text.trim().isEmpty || !mounted) return;
    final pos = await LocationService.current();
    if (pos == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Location is needed to verify you\'re at the space.')));
      }
      return;
    }
    double? distance;
    if (venue.lat != null && venue.lng != null) {
      distance = Venue.haversineM(
          pos.latitude, pos.longitude, venue.lat!, venue.lng!);
    }
    final netHash = await _supabase.networkFingerprint();
    await _supabase.submit(
      kind: 'wifi_login',
      venueId: venue.id,
      payload: {
        'ssid': ssid.text.trim(),
        if (netHash != null) 'network_hash': netHash,
      },
      gpsLat: pos.latitude,
      gpsLng: pos.longitude,
      gpsDistanceM: distance,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            CoinsGate.t(
                'Thanks! +${AppConfig.coinsWifiLogin} coins after verification. '
                    '(Once per space per month.)',
                'Thanks! It appears once it is verified.'))));
    // If GPS verified it instantly, the login appears right away.
    await Future.delayed(const Duration(seconds: 2));
    _loadWifiLogin();
  }

  Widget _wifiTestButton() {
    if (_testingWifi) {
      // The button itself becomes the progress bar: gold fill grows
      // left to right behind the label while the test runs.
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Container(
              width: double.infinity, height: 50, color: Brand.goldTint),
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: _testShown.clamp(0.03, 1.0),
              child: Container(
                  color: Brand.gold.withValues(alpha: .55)),
            ),
          ),
          SizedBox(
            height: 50,
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.speed,
                      size: 18, color: Brand.charcoal),
                  const SizedBox(width: 8),
                  Text(
                      '$_testPhase  ${(_testShown * 100).round()}%',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: Brand.charcoal)),
                ]),
          ),
        ]),
      );
    }
    return PrimaryCta(
      label: venue.wifiSpeedMbps == null
          ? 'Test the WiFi here'
          : 'Re-test the WiFi',
      coins: '+${AppConfig.coinsWifiTest}',
      navy: true,
      icon: Icons.speed,
      onPressed: _testWifi,
    );
  }

  Future<void> _testWifi() async {
    if (!_supabase.signedIn) {
      final ok = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => const AuthScreen()));
      if (ok != true) return;
    }
    if (!mounted) return;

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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'You\'re on mobile data. Connect to the space\'s WiFi first, then retest.')));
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

    _wifiConnType = connType;
    setState(() {
      _testingWifi = true;
      _testPhase = 'Starting…';
      _testTarget = 0;
      _testShown = 0;
    });
    _startTestTicker();
    final mbps = await SpeedTestService.measureMbps(
        onPhase: (p) => mounted ? setState(() => _testPhase = p) : null,
        onProgress: (p) => _testTarget = p);
    _testTicker?.cancel();
    if (!mounted) return;
    setState(() => _testingWifi = false);
    if (mbps == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Could not measure. Check the connection and retry.')));
      return;
    }
    Analytics.capture('wifi_test_measured',
        {'venue': venue.name, 'mbps': mbps, 'connection': _wifiConnType});
    final submit = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Row(children: [
                const Icon(Icons.wifi, color: Brand.red),
                const SizedBox(width: 8),
                Text('$mbps Mbps'),
              ]),
              content: DialogBody(child: Text(
                  'Measured on the connection you\'re using right now. '
                  'Submit it for ${venue.name}?')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Discard')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(
                        CoinsGate.t('Submit  ·  +${AppConfig.coinsWifiTest} coins', 'Submit'))),
              ],
            ));
    if (submit != true || !mounted) return;
    final pos = await LocationService.current();
    if (pos == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Location is needed to verify you\'re at the space.')));
      }
      return;
    }
    double? distance;
    if (venue.lat != null && venue.lng != null) {
      distance = Venue.haversineM(
          pos.latitude, pos.longitude, venue.lat!, venue.lng!);
    }
    // Which network was this measured on? Same cafe WiFi = same
    // fingerprint, so later tests can be cross-checked automatically.
    final netHash = await _supabase.networkFingerprint();
    await _supabase.submit(
      kind: 'wifi_test',
      venueId: venue.id,
      payload: {
        'wifi_speed_mbps': mbps,
        // Audit trail: what the browser could tell about the connection.
        'connection_type': _wifiConnType,
        if (netHash != null) 'network_hash': netHash,
      },
      gpsLat: pos.latitude,
      gpsLng: pos.longitude,
      gpsDistanceM: distance,
    );
    if (!mounted) return;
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
                Text(CoinsGate.t('+${AppConfig.coinsWifiTest} coins', 'Thank you')),
              ]),
              content: DialogBody(child: Text(CoinsGate.t(
                  'Thanks! Coins are credited after verification, '
                  'usually within a few days. (WiFi tests pay once '
                  'per space per month.)',
                  'Thanks! Your WiFi test helps remote workers know '
                  'what to expect.'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Nice!'))
              ],
            ));
  }

  Widget _freshnessBadge() {
    final ago = venue.confirmedAgoLabel;
    final stale = venue.infoIsStale;
    final (text, color) = ago == null
        ? ('Not yet confirmed', Brand.amber)
        : stale
            ? ('Confirmed $ago · needs a refresh', Brand.amber)
            : ('Confirmed $ago', Colors.green.shade700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(10)),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, color: color, fontWeight: FontWeight.w700)),
    );
  }

  List<Widget> _fallbackHourLines() {
    const names = {
      'mon': 'Monday',
      'tue': 'Tuesday',
      'wed': 'Wednesday',
      'thu': 'Thursday',
      'fri': 'Friday',
      'sat': 'Saturday',
      'sun': 'Sunday',
    };
    return names.entries
        .where((e) => venue.fallbackHours![e.key] != null)
        .map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text('${e.value}: ${venue.fallbackHours![e.key]}',
                style: const TextStyle(fontSize: 13))))
        .toList();
  }

  Widget _feature(String label, bool? value, {bool highlight = false}) {
    final (icon, color, text) = switch (value) {
      true => (Icons.check_circle, Colors.green.shade600, 'Yes'),
      false => (Icons.cancel, Brand.red, 'No'),
      null => (Icons.help_outline, Colors.grey.shade400, 'Unknown'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label,
                style: TextStyle(
                    fontWeight:
                        highlight ? FontWeight.w700 : FontWeight.w400))),
        Text(text,
            style: TextStyle(
                color: value == null ? Colors.grey.shade500 : color,
                fontWeight: FontWeight.w500)),
      ]),
    );
  }
}
