import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, LogicalKeyboardKey;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/venue.dart';
import '../services/address_stub.dart'
    if (dart.library.html) '../services/address_web.dart' as addr;
import '../services/places_service.dart';
import '../services/supabase_service.dart';
import '../theme.dart';
import '../widgets/coliving_tab.dart';
import '../widgets/candidates_tab.dart';
import '../widgets/cleanup_chart.dart';
import '../widgets/reopen_ask.dart';
import '../widgets/email_html_stub.dart'
    if (dart.library.html) '../widgets/email_html_web.dart';
import '../widgets/no_location_tab.dart';
import '../widgets/control_extras.dart';
import '../widgets/home_view.dart';
import '../widgets/pass_on.dart';
import '../widgets/reply_suggestions.dart';
import '../widgets/phone_field.dart';
import '../widgets/resubmit_changes.dart';
import '../widgets/ui.dart';
import 'admin_analytics_screen.dart';
import 'admin_chats_screen.dart';
import 'admin_owner_flow_screen.dart';
import 'admin_sequences_screen.dart';
import 'admin_prices_screen.dart';
import 'admin_pricing_screen.dart';
import 'admin_outreach_screen.dart';
import 'admin_upgrades_screen.dart';
import 'admin_screen.dart';
import 'admin_users_screen.dart';
import 'claim_journeys_screen.dart';
import 'email_log_screen.dart';
import 'feedback_inbox_screen.dart';
import 'listing_updates_screen.dart';
import 'nearby_spaces_screen.dart';
import '../widgets/listings_goal_strip.dart';
import 'owner_insights_screen.dart';
import 'admin_owner_activity_screen.dart';
import 'admin_claim_plan_screen.dart';
import 'admin_spaces_screen.dart';
import 'admin_tool_group.dart';
import 'owner_screen.dart';
import 'region_help_screen.dart';
import 'space_trail_screen.dart';
import 'venue_detail.dart';
import '../widgets/claim_auto_card.dart';
import '../widgets/motion.dart';
import '../services/site_pages.dart';

/// Admin-only: the nomadwise.io control centre.
///
/// Four tabs. The INBOX is the only one that asks for decisions: new
/// spaces that are not on the site yet, queued spaces that need a
/// Region, and prepared proposals waiting for Approve. Acting on a
/// card moves it out, the count on the tab goes down, and an empty
/// inbox shows an all-clear. DRAFTS, RELEASED and SITEMAP are for
/// looking things up.
///
/// The nightly sync (scripts/webflow_sync.py) does the heavy lifting
/// between visits: it prepares proposals for queued spaces, creates the
/// Webflow draft for approved ones, and marks pages released once they
/// are live. So most actions here take effect "tonight".
class WebsiteScreen extends StatefulWidget {
  /// Opened from the team's own link (nomadmaps.io/admin) rather than
  /// from the map's menu: then the title bar also carries the other
  /// team tools and the way to the map.
  final bool standalone;

  /// A team tool to open on top as soon as the control centre is up
  /// ("upgrades", "prices", "analytics"...), for the links that go
  /// straight to one (nomadmaps.io/?admin=upgrades).
  final String? openTool;
  const WebsiteScreen({super.key, this.standalone = false, this.openTool});
  @override
  State<WebsiteScreen> createState() => _WebsiteScreenState();
}

class _WebsiteScreenState extends State<WebsiteScreen> {
  final _supabase = SupabaseService();
  final _places = PlacesService();

  // The tab row on a laptop: arrows appear when chips are cut off.
  final _tabScroll = ScrollController();
  bool _tabCanScrollLeft = false;
  bool _tabCanScrollRight = false;

  void _tabScrolled() {
    if (!_tabScroll.hasClients) return;
    final pos = _tabScroll.position;
    final left = pos.pixels > 4;
    final right = pos.pixels < pos.maxScrollExtent - 4;
    if (left != _tabCanScrollLeft || right != _tabCanScrollRight) {
      setState(() {
        _tabCanScrollLeft = left;
        _tabCanScrollRight = right;
      });
    }
  }

  void _tabNudge(bool left) {
    if (!_tabScroll.hasClients) return;
    final pos = _tabScroll.position;
    final target = (pos.pixels + (left ? -260 : 260))
        .clamp(0.0, pos.maxScrollExtent);
    Motion.scrollTo(context, _tabScroll, target);
  }

  Widget _tabArrow({required bool left}) => Positioned(
        left: left ? 0 : null,
        right: left ? null : 0,
        top: 0,
        bottom: 0,
        child: Container(
          width: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerRight : Alignment.centerLeft,
              end: left ? Alignment.centerLeft : Alignment.centerRight,
              colors: [Brand.bg.withValues(alpha: 0), Brand.bg],
            ),
          ),
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Material(
              color: Brand.surface,
              shape: const CircleBorder(side: BorderSide(color: Brand.border)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _tabNudge(left),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Icon(
                      left ? Icons.chevron_left : Icons.chevron_right,
                      size: 20,
                      color: Brand.ink),
                ),
              ),
            ),
          ),
        ),
      );

  List<Map<String, dynamic>>? _inbox;
  List<Map<String, dynamic>> _drafts = [];
  List<Map<String, dynamic>> _released = [];

  /// How many pages are live in all. The Released list itself only
  /// loads the newest 300, which is why its tab used to say 300
  /// (change request 10). Null until read, or if it could not be.
  int? _releasedTotal;
  List<Map<String, dynamic>> _sitemap = [];
  List<Map<String, dynamic>> _sitemapRegions = [];
  List<Map<String, dynamic>> _sitemapLocations = [];
  List<Map<String, dynamic>> _sitemapCountries = [];

  /// The coliving side's own Sitemap step: homes, and the places' pages
  /// (Jonathan, 24 Dec 2026: coliving entries do not belong in the
  /// Coworking & cafes one).
  List<Map<String, dynamic>> _sitemapHomes = [];
  List<Map<String, dynamic>> _sitemapPlaces = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _hidden = [];
  List<Map<String, dynamic>> _closed = [];
  List<Map<String, dynamic>> _paid = [];

  /// When each space's current owner was approved (latest claim), so
  /// the Owners tab lists the newest first.
  Map<String, DateTime?> _ownerSince = {};
  // Who claimed each space and their phone (venue id -> name, phone),
  // for the WhatsApp buttons on owner cards.
  Map<String, (String, String)> _ownerContact = {};

  /// Newest first: by the latest of the owner's claim being approved
  /// and the space going Verified, else when the space was added. So a
  /// free owner who upgrades today moves to the top.
  List<Map<String, dynamic>> _newestFirst(List<Map<String, dynamic>> rows) {
    DateTime when(Map<String, dynamic> v) =>
        _ownerDate(v)?.$2 ??
        DateTime.tryParse('${v['created_at']}') ??
        DateTime(2000);
    return [...rows]..sort((a, b) => when(b).compareTo(when(a)));
  }

  /// What last happened to a listing with an owner, and when: the
  /// claim approved ("Claimed") or the plan paid ("Verified"),
  /// whichever is later. Null when neither date is known.
  (String, DateTime)? _ownerDate(Map<String, dynamic> v) {
    final owner = _ownerSince['${v['id']}'];
    final paid = v['listing_tier'] == 'verified'
        ? DateTime.tryParse('${v['listing_paid_at']}')
        : null;
    if (paid != null && (owner == null || paid.isAfter(owner))) {
      return ('Premium', paid);
    }
    return owner == null ? null : ('Claimed', owner);
  }

  /// Listings with an owner: All, Verified or Free (Owners tab).
  String _ownerFilter = 'all';
  List<Map<String, dynamic>> _enquiries = [];
  List<Map<String, dynamic>> _orders = [];
  // Enquiries waiting to be passed on to a space (migration 113).
  List<Map<String, dynamic>> _passOn = [];
  // Enquiries held for Premium (migration 212) and the free limit.
  List<Map<String, dynamic>> _heldEnq = [];
  // Spaces that have used free enquiries, the fullest first (migration 341).
  List<Map<String, dynamic>> _freeUsed = [];
  int _freeLimit = 2;
  int _passed30 = 0;
  int _direct30 = 0;

  /// From the Enquiries list (migration 193): bookings in the last 30
  /// days, whether the "Did you find a place?" email is on, and the
  /// latest answers.
  int _booked30 = 0;
  // Enquiries whose nomad also asked for somewhere to stay, and all
  // enquiries, over 90 days (migration 315).
  int _stay90 = 0;
  int _all90 = 0;
  bool _followupOn = false;
  List<Map<String, dynamic>> _answers = const [];
  List<Map<String, dynamic>> _replies = const [];
  Map<String, dynamic>? _importNote;
  List<Map<String, dynamic>> _held = [];
  List<Map<String, dynamic>> _started = [];
  List<Map<String, dynamic>> _freeOwned = [];
  List<Map<String, dynamic>> _ownerDrafts = [];
  List<Map<String, dynamic>> _updates = [];
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _countries = [];
  String? _error;

  /// Spaces that signed up through our old forms and are not on the
  /// site yet (migration 188): first in "Next up", top of Candidates.
  List<Map<String, dynamic>> _signups = [];

  /// How many candidates wait (migration 129): places the nightly job
  /// found that look worth a page and are not spaces yet. Read once
  /// for the number on the tab; the tab keeps it right while open.
  int _candidateCount = 0;

  /// Live pages with no Location still to decide (migration 173).
  int _noLocationCount = 0;

  /// Pages shows cafes and coworking spaces ('work') or coliving homes
  /// ('coliving'): the switch under Owners · Pages (Jonathan, 23 Dec
  /// 2026: "flick between adding coworking/cafe spaces and coliving
  /// spaces").
  String _kind = 'work';

  /// Coliving homes at each step (ColivingTab.stages), for the row.
  Map<String, int> _colCounts = {};

  /// Bumped when a home is added by hand, so the list reads again.
  int _colivingRev = 0;

  /// A space belongs to the kind on show.
  bool _kindOk(Map<String, dynamic> v) =>
      _kind == 'coliving' ? v['type'] == 'coliving' : v['type'] != 'coliving';

  /// The groups that are coliving steps (ColivingTab.stages).
  static String _colKey(String stage) => 'col_$stage';

  /// Groups only cafes and coworking spaces have.
  static const _workOnly = {'sitemap', 'released', 'candidates'};

  /// Clean-up, day by day (migration 354): one row a day for the chart
  /// above the Closed and No Location lists.
  List<Map<String, dynamic>> _qualityDays = const [];

  /// The listings goal (migration 367): for Home's card and the strip
  /// at the top of Ready to approve.
  Map<String, dynamic>? _listingsGoal;

  void _loadListingsGoal() {
    _supabase.listingsGoal().then((g) {
      if (mounted) setState(() => _listingsGoal = g);
    }).catchError((_) {});
  }

  /// Claude's newest answer on the Location of each space in Ready to
  /// approve, asked by itself (migration 362), by venue id; and the
  /// spaces whose question is still out.
  Map<String, Map<String, dynamic>> _claudeLoc = const {};
  Set<String> _claudeWaiting = const {};

  /// Claude's check of each space's own website (migration 363), by
  /// venue id; and the spaces whose check is still out.
/// The photo checks for Ready to approve (migration 369), by venue id.
  Map<String, Map<String, dynamic>> _photoChecks = const {};

  Future<void> _loadPhotoChecks() async {
    try {
      final r = await _supabase.readyPhotoChecks();
      if (!mounted) return;
      setState(() => _photoChecks = {
            for (final e in r.entries)
              if (e.value is Map) e.key: Map<String, dynamic>.from(e.value as Map),
          });
    } catch (_) {
      // Not there yet: the photo line goes by the count alone.
    }
  }

  /// Homes that have a coworking page too, by venue id (migration 440).
  Map<String, Map<String, dynamic>> _pairs = const {};

  Future<void> _loadPairs() async {
    try {
      final r = await _supabase.colivingPairs();
      if (!mounted) return;
      setState(() => _pairs = {
            for (final e in r.entries)
              if (e.value is Map) e.key: Map<String, dynamic>.from(e.value as Map),
          });
    } catch (_) {
      // The card says nothing about a pair.
    }
  }

  /// "Two pages, one business" on a home's card.
  Widget _pairNote(Map<String, dynamic> v) {
    final t = _pairs['${v['id']}'];
    if (t == null) return const SizedBox.shrink();
    final kind = t['type'] == 'cafe' ? 'cafe' : 'coworking';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
          'Same business as our $kind page "${t['name']}". The two pages '
          'link to each other, one claim covers both, and '
          '${t['told'] == true ? 'they have already heard from us, so no second message goes out.' : 'they get one message about both.'}',
          style: const TextStyle(
              fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
    );
  }

  /// Photos of a home still on its own website: they do not show here
  /// until our copies are made, in the next website pushes (Jonathan,
  /// 24 Dec 2026: "these say ready for approval, however i cant see
  /// the photos"). Haaus is shown from its own site.
  int _photosComing(Map<String, dynamic> v) => v['type'] != 'coliving'
      ? 0
      : _pasted(v)
          .where((u) =>
              !u.contains('.supabase.co/storage/') &&
              !u.contains('googleusercontent.com'))
          .length;

  Map<String, Map<String, dynamic>> _siteCheck = const {};
  Set<String> _siteCheckWaiting = const {};

  Future<void> _loadSiteChecks() async {
    try {
      final r = await _supabase.listingChecksLatest();
      if (!mounted) return;
      final checks = r['checks'];
      setState(() {
        _siteCheck = {
          if (checks is Map)
            for (final e in checks.entries)
              if (e.value is Map)
                '${e.key}': Map<String, dynamic>.from(e.value as Map),
        };
        _siteCheckWaiting = {
          for (final id in (r['waiting'] as List? ?? const [])) '$id',
        };
      });
    } catch (_) {
      // Not there yet: the cards show no check.
    }
  }

  Future<void> _loadClaudeLoc() async {
    try {
      final r = await _supabase.locationAsksLatest();
      if (!mounted) return;
      final answers = r['answers'];
      setState(() {
        _claudeLoc = {
          if (answers is Map)
            for (final e in answers.entries)
              if (e.value is Map)
                '${e.key}': Map<String, dynamic>.from(e.value as Map),
        };
        _claudeWaiting = {
          for (final id in (r['waiting'] as List? ?? const [])) '$id',
        };
      });
    } catch (_) {
      // Not there yet: the cards keep the nearby-places suggestion.
    }
  }

  Future<void> _loadCandidateCount() async {
    try {
      final r = await _supabase.adminCandidates(limit: 1);
      if (!mounted) return;
      setState(() => _candidateCount = (r['total'] as num?)?.toInt() ?? 0);
    } catch (_) {
      // Not readable (yet): the tab itself says why when opened.
    }
  }

  @override
  void initState() {
    super.initState();
    _tabScroll.addListener(_tabScrolled);
    // Once laid out, decide whether the right arrow is needed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _tabScrolled());
    _load();
    _loadCandidateCount();
    _loadNextUp();
    _loadHome();
    // Today is where the team lands (Jonathan, 3 Nov 2026); the
    // control centre is ?admin=centre.
    _homeOpen = widget.openTool != 'centre';
    _loadToday();
    final tool = widget.openTool == 'centre' ? null : widget.openTool;
    if (widget.openTool == 'centre') _readLink();
    _markAddress(tool);
    if (tool != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showTool(tool);
      });
    }
  }

  /// The browser's address says which screen is open, so a reload
  /// comes back to it instead of the map (Jonathan, 22 Oct 2026).
  /// ?admin is the control centre; ?admin=<tool>&menu a tool beside
  /// the menu (plain ?admin=chats stays the phone's Chats on its own).
  void _markAddress(String? tool) {
    if (tool == null) {
      addr.setAddress(_homeOpen ? '/?admin' : '/?admin=centre');
    } else {
      addr.setAddress('/?admin=$tool&menu');
    }
  }

  @override
  void dispose() {
    // Opened from the map (not from nomadmaps.io/admin): back on the
    // map, the address is the map's again.
    if (!widget.standalone) addr.setAddress('/');
    _searchTimer?.cancel();
    _quickReload?.cancel();
    _convUndoTimer?.cancel();
    _convFocus.dispose();
    _photoWait?.cancel();
    _pageWatch?.cancel();
    _searchCtl.dispose();
    _cleanCtl.dispose();
    _tabScroll.dispose();
    _menuBell.dispose();
    super.dispose();
  }

  /// [light]: the 20-second reload while photos are being found. It
  /// reads the lists only, not the slower extras (Claude's Location
  /// picks, the website and photo checks, "Next up"), which a full
  /// reload or a decision reads again. On 30 Nov 2026 the database was
  /// slowed by these reloads repeating, and a chat would not open.
  Future<void> _load({bool light = false}) async {
    final firstLoad = _inbox == null;
    if ((!light || firstLoad) && _loadTries == 0) {
      _loadColCounts();
      _loadClaudeLoc();
      _loadSiteChecks();
      _loadPhotoChecks();
      _loadPairs();
    }
    try {
      final passOnF = _supabase.enquiriesToPassOn();
      final heldEnqF = _supabase.enquiriesHeld();
      final releasedTotalF = _supabase.websiteReleasedCount();
      final signupsF = _supabase.candidateSignups();
      // Owners' new names (migration 411) sit with Owner changes.
      final namesF = _supabase.ownerNameChanges();
      final colPlacesF = _supabase.sitemapPendingColivingPlaces();
      final results = await Future.wait([
        _supabase.websiteInbox(),
        _supabase.websiteDrafts(),
        _supabase.websiteReleased(),
        _supabase.sitemapPending(),
        _supabase.webflowRegions(),
        _supabase.websiteHidden(),
        _supabase.webflowLocations(),
        _supabase.webflowCountries(),
        _supabase.websiteClosed(),
        _supabase.websitePaid(),
        _supabase.enquiries(),
        _supabase.unmatchedStripeOrders(),
        _supabase.sitemapPendingRegions(),
        _supabase.sitemapPendingLocations(),
        _supabase.sitemapPendingCountries(),
        _supabase.heldClaims(),
        _supabase.openClaims(),
        _supabase.ownerDraftsToReview(),
        _supabase.websiteFreeOwned(),
        _supabase.approvedClaimDates(),
        _supabase.listingUpdates(),
      ]);
      final passOn = await passOnF;
      final heldEnq = await heldEnqF;
      final releasedTotal = await releasedTotalF;
      final signups = await signupsF;
      final names = await namesF;
      final colPlaces = await colPlacesF;
      if (!mounted) return;
      setState(() {
        _passOn = [
          for (final r in (passOn['waiting'] as List? ?? const []))
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        _heldEnq = [
          for (final r in (heldEnq['held'] as List? ?? const []))
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        _freeUsed = [
          for (final r in (heldEnq['free_used'] as List? ?? const []))
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        _freeLimit = (heldEnq['limit'] as num?)?.toInt() ?? 2;
        _passed30 = (passOn['passed_30d'] as num?)?.toInt() ?? 0;
        _direct30 = (passOn['direct_30d'] as num?)?.toInt() ?? 0;
        _booked30 = (passOn['booked_30d'] as num?)?.toInt() ?? 0;
        _stay90 = (passOn['stay_90d'] as num?)?.toInt() ?? 0;
        _all90 = (passOn['all_90d'] as num?)?.toInt() ?? 0;
        _followupOn = passOn['followup_on'] == true;
        _answers = [
          for (final r in (passOn['answers'] as List? ?? const []))
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        _replies = [
          for (final r in (passOn['replies'] as List? ?? const []))
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        _importNote = passOn['import'] is Map
            ? Map<String, dynamic>.from(passOn['import'])
            : null;
        _inbox = results[0];
        _drafts = results[1];
        _released = results[2];
        _releasedTotal = releasedTotal;
        _signups = signups;
        _sitemap =
            results[3].where((v) => v['type'] != 'coliving').toList();
        _sitemapHomes =
            results[3].where((v) => v['type'] == 'coliving').toList();
        _sitemapPlaces = colPlaces;
        _regions = results[4];
        _hidden = results[5];
        _locations = results[6];
        _countries = results[7];
        _closed = results[8];
        _paid = results[9];
        _enquiries = results[10];
        _orders = results[11];
        _sitemapRegions = results[12];
        _sitemapLocations = results[13];
        _sitemapCountries = results[14];
        _held = results[15];
        // Claims that stopped before paying, last 30 days: the owner
        // filled in the form, so a founder can still follow up.
        // Not once the same space has paid or been approved on a later
        // claim: NODE Bali paid for Premium on 11 Dec 2026 and its
        // week-old unfinished claim still said "Started, not paid".
        final claimsAll = results[16] as List<Map<String, dynamic>>;
        bool laterDone(Map<String, dynamic> c) => claimsAll.any((o) =>
            o['venue_id'] != null &&
            o['venue_id'] == c['venue_id'] &&
            (o['status'] == 'paid' ||
                o['status'] == 'free' ||
                o['status'] == 'awaiting_approval' ||
                o['status'] == 'free_pending') &&
            '${o['created_at']}'.compareTo('${c['created_at']}') > 0);
        _started = claimsAll
            .where((c) =>
                c['status'] == 'started' &&
                !laterDone(c) &&
                DateTime.tryParse('${c['created_at']}')
                        ?.isAfter(DateTime.now()
                            .subtract(const Duration(days: 30))) ==
                    true)
            .toList();
        _ownerDrafts = [...names, ...results[17]];
        _updates = results[20];
        _freeOwned = results[18];
        _ownerSince = {
          for (final r in results[19].reversed)
            '${r['venue_id']}': DateTime.tryParse('${r['approved_at']}'),
        };
        // Newest claim with a phone wins; an approved one over any other.
        final contact = <String, (String, String)>{};
        void note(Map r) {
          final phone = (r['owner_phone'] ?? '').toString().trim();
          if (r['venue_id'] == null || phone.isEmpty) return;
          contact['${r['venue_id']}'] =
              ((r['owner_name'] ?? '').toString().trim(), phone);
        }
        for (final r in (results[16] as List).reversed) {
          if (r['status'] != 'rejected' && r['status'] != 'abandoned') note(r);
        }
        for (final r in results[19].reversed) {
          note(r);
        }
        _ownerContact = contact;
        _error = null;
        // Something was decided in a job opened from "Next up": the
        // next of the turn-taking jobs is up, and the card opens out.
        if (_openedTurn != null) {
          _turn = _turns.indexOf(_openedTurn!) + 1;
          _openedTurn = null;
        }
        _nextUpFolded = false;
      });
      // A new Location or Region on its way: read the list again every
      // 20 seconds until the space has moved on.
      // Only for a space not waited on before: a Location that never
      // arrives (its request failed) kept this going forever, 21
      // readings every 20 seconds, which slowed the database for
      // everyone (9 Dec 2026).
      final awaiting = {
        for (final v in (_inbox ?? const []))
          if (v['website_status'] == 'queued' && _awaiting(v) != null)
            '${v['id']}',
      };
      if (awaiting.difference(_awaitSeen).isNotEmpty && _photoWait == null) {
        _awaitSeen.addAll(awaiting);
        _waitForPhotos();
      }
      _ringMenu();
      // Pages being built or going live are watched until they arrive.
      _watchPages();
      // The first reading was started with the page (initState).
      if (!firstLoad && !light) _loadNextUp();
      // Live pages without a Location (migration 173): their own
      // reading, so the rest never waits for it or fails with it.
      _supabase.liveWithoutLocation().then((r) {
        final todo = (r['todo'] as List?) ?? const [];
        final n = todo
            .where((x) =>
                x is Map && x['applying'] == null && x['waiting_for'] == null)
            .length;
        if (mounted && n != _noLocationCount) {
          setState(() => _noLocationCount = n);
        }
      }).catchError((_) {});
      _loadListingsGoal();
      // The days behind the Clean-up chart: their own reading too.
      _supabase.adminQualityHistory().then((r) {
        final days = [
          for (final x in (r['days'] as List? ?? const []))
            if (x is Map) Map<String, dynamic>.from(x),
        ];
        if (mounted) setState(() => _qualityDays = days);
      }).catchError((_) {});
      _loadTries = 0;
    } catch (e) {
      // Jonathan, 9 Dec 2026, on "Could not load the control centre":
      // "i always think theres something wrong when its doing this".
      // It is almost always the database too busy to answer within its
      // time limit (code 57014). Lists already on screen stay there; a
      // first load tries twice more before saying anything.
      if (!mounted) return;
      if (_inbox != null) {
        if (!light) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('The database was busy, so the lists were not '
                  'refreshed. They will update on the next reload.'),
              duration: Duration(seconds: 4)));
        }
        return;
      }
      if (_loadTries < 2) {
        _loadTries++;
        await Future.delayed(Duration(seconds: 3 * _loadTries));
        if (mounted) return _load(light: light);
        return;
      }
      _loadTries = 0;
      setState(() => _error = '$e');
    }
  }

  /// Quiet retries of a first load that timed out (see _load).
  int _loadTries = 0;

  /// Spaces already waited on for a new Location or Region.
  final Set<String> _awaitSeen = {};

  // ------------------------------------------------------------ creators

  Future<void> _newRegion() async {
    final made = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => _NewRegionPage(
                supabase: _supabase, countries: _countries, regions: _regions)));
    if (made != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$made is being created on nomadwise.io; it appears '
              'in the pickers within a minute or two.')));
    }
  }

  Future<void> _newCountry() async {
    final made = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => _NewRegionPage(
                supabase: _supabase,
                countries: _countries,
                regions: _regions,
                country: true)));
    if (made != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$made is being created on nomadwise.io; it appears '
              'in the Country picker within a minute or two.')));
    }
  }

  Future<void> _newLocation() async {
    final made = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => _NewLocationPage(
                supabase: _supabase, regions: _regions, locations: _locations)));
    if (made != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$made is being created on nomadwise.io; it appears '
              'in the pickers within a minute or two.')));
    }
  }

  /// Regions or Locations made in Webflow by hand (or by anything other
  /// than the app) reach the pickers on the nightly copy. This asks the
  /// sync to copy them now instead, so they can be used within minutes.
  Future<void> _refreshFromWebflow() async {
    try {
      await _supabase.createTaxonomyRequest(
          {'kind': 'refresh', 'name': 'Refresh from Webflow'});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Copying the site\'s Regions and Locations into '
              'Nomad Maps. Reload in a minute or two.'),
          duration: Duration(seconds: 5)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: $e'), backgroundColor: Brand.red));
    }
  }

  // ------------------------------------------------------------ actions

  Future<void> _update(Map<String, dynamic> v, Map<String, dynamic> fields,
      String toast) async {
    try {
      await _supabase.updateVenueFields(v['id'], fields);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(toast), duration: const Duration(seconds: 2)));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: $e'),
          backgroundColor: Brand.red));
    }
  }

  /// New space -> queued. The sync prepares a proposal tonight.
  Future<void> _queue(Map<String, dynamic> v) async {
    await _update(
        v,
        {
          'website_status': 'queued',
          'website_prepared': null,
          'website_approved_at': null,
          'website_dismissed_at': null,
        },
        '${v['name']} queued. Finding photos and preparing the page: a minute or two.');
    _waitForPhotos();
  }

  /// A queued space the sync is still preparing: no photos chosen and
  /// no proposal yet. Its card says photos are being found, and the
  /// list reloads by itself until they are there (Jonathan, 8 Nov 2026:
  /// on a phone the card showed "0 of 3 photos" and Add photos while
  /// the five suggested photos were a minute away).
  bool _findingPhotos(Map<String, dynamic> v) =>
      v['website_status'] == 'queued' &&
      _pasted(v).isEmpty &&
      v['website_photo_candidates_at'] == null &&
      (_prepared(v).isEmpty || v['website_photo_candidates'] == null);

  /// Jonathan, 10 Dec 2026, on Speira Cafe with no photos: "would have
  /// been better if there was a way where you could run the suggested
  /// photos". The photo finder looks on Google again; its five best are
  /// put on the card by themselves, as for a newly queued space.
  Future<void> _findPhotosAgain(Map<String, dynamic> v) async {
    await _update(
        v,
        {
          'website_photo_candidates': null,
          'website_photo_candidates_at': null,
        },
        'Looking for photos of ${v['name']}. They appear on its card in '
            'about ten minutes.');
    _awaitSeen.remove('${v['id']}');
    _waitForPhotos();
  }

  Timer? _photoWait;
  DateTime _photoWaitUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Reload every 20 seconds for up to 8 minutes, so the suggested
  /// photos appear without pulling down to refresh.
  void _waitForPhotos() {
    _photoWaitUntil = DateTime.now().add(const Duration(minutes: 8));
    _photoWait ??= Timer.periodic(const Duration(seconds: 20), (t) {
      if (!mounted || DateTime.now().isAfter(_photoWaitUntil)) {
        t.cancel();
        _photoWait = null;
        return;
      }
      // Not while the page is out of sight (another tab, the screen
      // locked): nobody is looking, and the reads still cost.
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == AppLifecycleState.hidden ||
          life == AppLifecycleState.paused) {
        return;
      }
      _load(light: true);
    });
  }

  // ---- pages on their way to the site, watched until they arrive
  //
  // Jonathan, 11 Nov 2026, on the green "being created" boxes: "how
  // will i know when these are available to be published. usually im
  // just waiting ... a loading bar, or something that gives me clarity
  // on where things are standing, and that it can auto update".
  // While a page is being built in Webflow, or going live, its state is
  // read every ten seconds (a small read of those pages only). The
  // boxes show how far along each one is, and when one arrives the
  // lists are read again and a line says so. Nothing to refresh.

  Timer? _pageWatch;
  // id -> what was last seen ("building", "draft", "going live")
  Map<String, String> _pageSeen = {};
  Map<String, String> _pageNames = {};
  DateTime _pageWatchUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// The pages worth watching now: approved and not built yet, and
  /// drafts whose Publish was pressed.
  Map<String, String> _pagesOnTheWay() => {
        // (an approved page that is waiting for something from him,
        // such as a third photo, is not on its way: nothing to watch)
        for (final v in _approvedTonight)
          if (_prepared(v)['error'] == null) '${v['id']}': 'building',
        for (final v in _drafts)
          if (v['website_publish_requested_at'] != null && !_publishWaits(v))
            '${v['id']}': 'going live',
      };

  void _watchPages() {
    final now = _pagesOnTheWay();
    // What arrived since the last look, in words.
    final said = <String>[];
    for (final e in _pageSeen.entries) {
      if (now.containsKey(e.key)) continue;
      final name = _pageNames[e.key] ?? 'A page';
      final draft = _drafts
          .where((d) => '${d['id']}' == e.key)
          .cast<Map<String, dynamic>?>()
          .firstWhere((_) => true, orElse: () => null);
      if (draft != null) {
        final c = _checkOf(draft);
        said.add(c.isNotEmpty && c['ok'] != true
            ? '$name is built, but the check found something to fix.'
            : '$name is built and checked: ready to publish.');
      } else if (_released.any((r) => '${r['id']}' == e.key)) {
        said.add('$name is live on nomadwise.io.');
      }
    }
    _pageSeen = now;
    _pageNames = {
      for (final v in [..._approvedTonight, ..._drafts])
        '${v['id']}': '${v['name'] ?? 'A page'}',
    };
    if (said.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(said.join('\n')),
          duration: const Duration(seconds: 6)));
    }
    if (now.isEmpty) {
      _pageWatch?.cancel();
      _pageWatch = null;
      return;
    }
    // A watch runs for at most half an hour after the last change.
    _pageWatchUntil = DateTime.now().add(const Duration(minutes: 30));
    _pageWatch ??= Timer.periodic(const Duration(seconds: 10), (t) async {
      if (!mounted || DateTime.now().isAfter(_pageWatchUntil)) {
        t.cancel();
        _pageWatch = null;
        return;
      }
      final watching = Map<String, String>.from(_pageSeen);
      final rows = await _supabase.websiteStates(watching.keys.toList());
      if (!mounted) return;
      var moved = false;
      for (final r in rows) {
        final was = watching['${r['id']}'];
        final status = '${r['website_status'] ?? ''}';
        if (was == 'building' && status != 'queued') moved = true;
        if (was == 'going live' && status != 'published_hidden') moved = true;
      }
      if (moved) {
        await _load();
      } else {
        // the bars move on with the clock
        setState(() {});
      }
    });
  }

  /// "3 min" since a time, for the boxes of pages on their way.
  static Duration _since(Object? ts) {
    final t = DateTime.tryParse('${ts ?? ''}');
    if (t == null) return Duration.zero;
    final d = DateTime.now().toUtc().difference(t.toUtc());
    return d.isNegative ? Duration.zero : d;
  }

  static String _mins(Duration d) => d.inSeconds < 60
      ? 'under a minute'
      : '${d.inMinutes} min';

  /// Where a page is on its way: the step in words, and a bar. Building
  /// takes two to four minutes, going live about one; the bar fills
  /// against that, and says so when it is taking longer.
  Widget _onTheWay(Map<String, dynamic> v, {required bool building}) {
    final d = _since(building
        ? v['website_approved_at']
        : v['website_publish_requested_at']);
    final usual = building ? 210 : 75; // seconds
    final late_ = d.inSeconds > (building ? 420 : 240);
    final goesLive = v['website_publish_requested_at'] != null;
    final String words;
    if (building) {
      words = late_
          ? 'Building the page in Webflow: ${_mins(d)} so far, longer than '
              'usual. It is tried again by itself within ten minutes.'
          : 'Building the page in Webflow: ${_mins(d)} so far, usually 2 '
              'to 4.';
    } else {
      words = late_
          ? 'Going live: ${_mins(d)} so far, longer than usual. It is tried '
              'again by itself within ten minutes.'
          : 'Going live on nomadwise.io: usually within a minute or two.';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
            // past the usual time nobody knows how far it is: the bar
            // just moves
            value: late_ ? null : (d.inSeconds / usual).clamp(0.04, 0.94),
            minHeight: 5,
            color: late_ ? Brand.gold : Brand.success,
            backgroundColor: building ? Colors.white : Brand.field),
      ),
      const SizedBox(height: 6),
      Text(words,
          style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: late_ ? Brand.goldTextDark : Brand.success)),
      if (building)
        Text(
            goesLive
                ? 'Next: it is checked and goes live by itself. Nothing for '
                    'you to do.'
                : 'Next: it is checked, then waits just below for you to '
                    'press Publish.',
            style: const TextStyle(
                fontSize: 12, height: 1.35, color: Brand.inkSecondary)),
    ]);
  }

  static const dismissReasons = [
    'Not really a place to work from',
    // A hostel, hotel or coliving: off the list, and found again
    // under this reason when the accommodation pages are built
    // (Jonathan, 5 Oct 2026).
    'A place to stay: keep for accommodation',
    'Closed, closing or unreliable',
    'Too small or a locals-only gem',
    'Chain or not on brand',
    'Duplicate of a space already on the site',
    'City has no page on nomadwise.io yet',
    'Waiting for photos or more info',
    'Other',
  ];

  /// Not for the site: leaves the inbox (status unchanged), with the
  /// reason kept so the decision makes sense later.
  Future<bool> _dismiss(Map<String, dynamic> v,
      {String? suggested,
      Map<String, dynamic> extra = const {},
      bool quick = false}) async {
    String? reason = v['website_dismiss_reason'] ?? suggested;
    final note = TextEditingController(text: v['website_dismiss_note'] ?? '');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, setLocal) => AlertDialog(
                title: Text('Why not ${v['name']}?'),
                content: DialogBody(child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                            'Kept with the space, so it is clear later why '
                            'it is on Nomad Maps but not on nomadwise.io.',
                            style: TextStyle(fontSize: 12.5, height: 1.4)),
                        const SizedBox(height: 8),
                        ...dismissReasons.map((r) => RadioListTile<String>(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(r,
                                  style: const TextStyle(fontSize: 13.5)),
                              value: r,
                              groupValue: reason,
                              onChanged: (x) => setLocal(() => reason = x),
                            )),
                        const SizedBox(height: 6),
                        TextField(
                            controller: note,
                            minLines: 1,
                            maxLines: 3,
                            onChanged: (_) => setLocal(() {}),
                            decoration: InputDecoration(
                                // "Other" says nothing by itself
                                labelText: reason == 'Other'
                                    ? 'The reason'
                                    : 'Note (optional)',
                                hintText: reason == 'Other'
                                    ? 'In a few words, for later'
                                    : 'Anything worth remembering')),
                      ]),
                )),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  ElevatedButton(
                      onPressed: reason == null ||
                              (reason == 'Other' && note.text.trim().isEmpty)
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: const Text('Not for the site')),
                ],
              ),
            ));
    if (ok != true) return false;
    final fields = <String, dynamic>{
      'website_dismissed_at': DateTime.now().toUtc().toIso8601String(),
      'website_dismiss_reason': reason,
      'website_dismiss_note':
          note.text.trim().isEmpty ? null : note.text.trim(),
      ...extra,
    };
    final toast = '${v['name']} marked as not for the site.';
    if (quick) {
      await _updateQuick(v, fields, toast);
    } else {
      await _update(v, fields, toast);
    }
    return true;
  }

  /// One-tap "Not for the site" with a preset reason, for the cases
  /// that need no thought (nomads said laptops are not welcome).
  Future<void> _dismissAs(Map<String, dynamic> v, String reason) => _update(
      v,
      {
        'website_dismissed_at': DateTime.now().toUtc().toIso8601String(),
        'website_dismiss_reason': reason,
        'website_dismiss_note': null,
      },
      '${v['name']} marked as not for the site: ${reason.toLowerCase()}.');

  /// Queued -> back to "New spaces" in the inbox, so it can be
  /// edited and queued again.
  Future<void> _unqueue(Map<String, dynamic> v) => _update(
      v,
      {
        'website_status': 'not_on_site',
        'website_prepared': null,
        'website_approved_at': null,
        'website_region_override': null,
        'website_slug_override': null,
        'website_dismissed_at': null,
      },
      '${v['name']} is back under New spaces.');

  /// Undo "Not for the site".
  Future<void> _restore(Map<String, dynamic> v) => _update(
      v,
      {
        'website_dismissed_at': null,
        'website_dismiss_reason': null,
        'website_dismiss_note': null,
      },
      '${v['name']} is back in the inbox.');

  /// Approve the proposal: the draft is created in Webflow tonight,
  /// with exactly the slug shown on the card.
  Future<void> _approve(Map<String, dynamic> v) async {
    final p = _prepared(v);
    final region = _regionFor(v);
    final slug = p['slug'] ?? (region != null ? _slugPreview(v, region) : null);
    final regionName = p['region'] ?? region?['name'];
    if (slug == null || regionName == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pick a Region first; the slug is built from it.')));
      return;
    }
    if (_photoCount(v) < minPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Add at least one photo first.')));
      return;
    }
    // Jonathan, 11 Nov 2026: "usually im just waiting for it to be
    // published ... in what scenario would i do something other than
    // publish button". Almost never, so approving now asks for both:
    // the run that builds the page publishes it as soon as it has
    // passed the check (the same check Publish always ran). First as a
    // choice beside "Approve only"; then, the same day, the only way:
    // "i was just thinking if its able to just go ahead and publish,
    // unless there is an error". A page whose check finds something is
    // not published: it waits under In Webflow, as before.
    final how = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Approve for nomadwise.io?'),
              content: DialogBody(child: Text(
                  'The page is built in Webflow, with your photos, at\n\n'
                  '${sitePath(slug, home: v['type'] == 'coliving')}\n\n'
                  'under $regionName. That takes 2 to 4 minutes, and Pages '
                  'shows how far it is. The address is used exactly as '
                  'shown and cannot be changed afterwards without a '
                  'redirect; if it is taken, the space comes back to you.\n\n'
                  'It then goes live by itself, once it has passed the '
                  'check. Only if the check finds a problem does it stop '
                  'and wait for you, under In Webflow.'
                  '${slug.length > _slugMax ? '\n\nThis slug is long (${slug.length} characters). Press Not yet and tap the slug to shorten it.' : ''}',
                  style: const TextStyle(height: 1.45))),
              actionsOverflowButtonSpacing: 4,
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Not yet')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, 'publish'),
                    child: const Text('Approve and publish')),
              ],
            ));
    if (how != null) {
      final publish = how == 'publish';
      final at = DateTime.now().toUtc().toIso8601String();
      await _update(
          v,
          {
            'website_approved_at': at,
            // Publish asked for now: the run that builds the page puts
            // it live once it has passed the check.
            if (publish) 'website_publish_requested_at': at,
            // Lock the slug you approved so it is used exactly.
            'website_slug_override': slug,
            if (region != null) 'website_region_override': region['id'],
            // Approving the suggested photos makes them yours.
            'website_photos_auto': false,
          },
          publish
              ? '${v['name']} approved. It is built, checked and goes live '
                  'by itself, in a few minutes. Pages shows how far it is.'
              : '${v['name']} approved. The draft is ready in 2 to 4 '
                  'minutes; Pages shows how far it is.');
      _recordPicks(v);
    }
  }

  Future<void> _editSlug(Map<String, dynamic> v) async {
    final p = _prepared(v);
    final region = _regionFor(v);
    final current = p['slug'] ??
        (region != null ? _slugPreview(v, region) : v['website_slug_override']);
    final ctl = TextEditingController(text: current ?? '');
    final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Change the slug'),
              content: DialogBody(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                    'This is the last chance to change it: after '
                    'approval the page address is fixed. Lowercase '
                    'letters, numbers and hyphens only.',
                    style: TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 12),
                TextField(
                    controller: ctl,
                    autofocus: true,
                    decoration: InputDecoration(
                        prefixText: sitePath('', home: v['type'] == 'coliving'),
                        labelText: 'Slug')),
              ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Save')),
              ],
            ));
    if (saved != true) return;
    await _saveSlug(v, ctl.text);
  }

  /// A new slug, shown at once (the screen does not reload).
  Future<void> _saveSlug(Map<String, dynamic> v, String raw) async {
    final p = _prepared(v);
    final slug = _slugify(raw);
    if (slug.isEmpty) return;
    // Shown immediately; the sync re-checks it is unique tonight and,
    // if approved, creates the page with it.
    final next = Map<String, dynamic>.from(p)
      ..['slug'] = slug
      ..['url'] = 'https://www.nomadwise.io${sitePath(slug, home: v['type'] == 'coliving')}';
    if (p['error'] == 'slug_taken') next.remove('error');
    await _updateQuick(
        v,
        {
          'website_slug_override': slug,
          'website_prepared': p['error'] == 'slug_taken' ? null : (p.isNotEmpty ? next : null),
        },
        'Slug saved: ${sitePath(slug, home: v['type'] == 'coliving')}');
  }

  /// The Country, picked from the site's Countries the same way as
  /// the Region. Saved on the space itself, so the Region picker can
  /// put that Country's Regions first.
  Future<void> _pickCountry(Map<String, dynamic> v) async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: _countries,
            forName: v['name'],
            onRefresh: _refreshFromWebflow,
            title: 'Which Country is ${v['name'] ?? 'this space'} in?',
            subtitle: 'Countries are the country pages on nomadwise.io. '
                'Pick the Country here, then the Region inside it.',
            hint: 'Search countries'));
    if (picked == null) return;
    await _update(
        v,
        {
          'country': picked['name'],
          // Nothing could be prepared without a Region; with the
          // Country known, the next try may find one.
          if (_regionFor(v) == null) 'website_prepared': null,
        },
        '${picked['name']} chosen.');
  }

  Future<void> _pickRegion(Map<String, dynamic> v) async {
    // The space's Country's Regions first, then all the others, so a
    // known Country narrows the list without hiding anything.
    final country = (_countryOf(v) ?? '').trim().toLowerCase();
    bool inCountry(Map<String, dynamic> r) =>
        country.isNotEmpty &&
        '${r['country'] ?? ''}'.trim().toLowerCase() == country;
    final ordered = [
      ..._regions.where(inCountry),
      ..._regions.where((r) => !inCountry(r)),
    ];
    final firstCount = _regions.where(inCountry).length;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: [
              {'id': 'new', 'name': 'Needs a new Region (not on the site yet)',
                'country': null},
              ...ordered,
            ],
            forName: v['name'],
            onRefresh: _refreshFromWebflow,
            subtitle: firstCount > 0
                ? 'Regions are the city pages on nomadwise.io. The '
                    '${_countryOf(v)} ones are at the top.'
                : null));
    if (picked == null || !mounted) return;
    if (picked['id'] == 'new') {
      await _requestNewRegion(v);
      return;
    }
    await _useRegion(v, '${picked['id']}', '${picked['name']}');
  }

  /// An existing Region for a space, kept as the founder's choice.
  Future<void> _useRegion(Map<String, dynamic> v, String id, String name) =>
      _update(
          v,
          {
            'website_region_override': id,
            'website_new_region': null,
            // Cleared so the card moves back to Queued with the new Region.
            'website_prepared': null,
          },
          '$name chosen. The proposal is prepared in a few minutes.');

  /// A Region not on the site yet: the same creator as on the Edit
  /// page, filled in from the space (city, Country, state for US and
  /// India addresses) or from Claude's answer. The sync makes the
  /// Region and links this space to it by name within a few minutes.
  Future<void> _requestNewRegion(Map<String, dynamic> v,
      {String? name, String? state}) async {
    final made = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => _NewRegionPage(
                supabase: _supabase,
                countries: _countries,
                regions: _regions,
                initialName: (name ?? '').trim().isNotEmpty
                    ? name!.trim()
                    : '${v['city'] ?? ''}'.trim(),
                initialCountry: _countryOf(v),
                state: (state ?? '').trim().isNotEmpty
                    ? state!.trim()
                    : _adminArea(v),
                lat: (v['lat'] as num?)?.toDouble(),
                lng: (v['lng'] as num?)?.toDouble(),
                venueId: v['id'] as String?)));
    if (made == null || !mounted) return;
    await _update(
        v,
        {
          'website_new_region': made,
          'website_region_override': null,
          'website_location_override': null,
          'website_new_location': null,
          'website_prepared': null,
        },
        '$made is being created on nomadwise.io. ${v['name']} is linked '
            'to it as soon as it exists.');
  }

  /// Which Region a space belongs to: the nearest Regions, a first
  /// verdict and Ask Claude (migration 189), like the Location on the
  /// map of the spaces nearby. The full list is one tap away.
  Future<void> _openRegionHelp(Map<String, dynamic> v) async {
    final choice = await Navigator.of(context).push<RegionChoice>(
        MaterialPageRoute(
            builder: (_) => RegionHelpScreen(
                venueId: '${v['id']}', venueName: '${v['name'] ?? ''}')));
    if (choice == null || !mounted) return;
    if (choice.id == 'other') {
      await _pickRegion(v);
    } else if (choice.id == 'new') {
      await _requestNewRegion(v, name: choice.name, state: choice.state);
    } else {
      await _useRegion(v, choice.id, choice.name ?? 'That Region');
    }
  }

  /// The full space page (photos, WiFi tests, facts, hours, who
  /// added it), the same one nomads see, plus the admin rows.
  Future<void> _openVenue(Map<String, dynamic> v) async {
    final venue = await _supabase.venueById(v['id']);
    if (!mounted) return;
    if (venue == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load that space.')));
      return;
    }
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => VenueDetailScreen(
                venue: venue,
                onConfirm: () {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'To review a space as a nomad, open it from the '
                          'map.')));
                })));
    await _load(); // it may have been queued or edited in there
  }

  /// Review and correct everything the app knows about a space before
  /// it goes to the site: names, place, links, facts and hours.
  Future<void> _editVenue(Map<String, dynamic> v) async {
    final venue = await _supabase.venueById(v['id']);
    if (!mounted) return;
    if (venue == null) return;
    final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _EditVenuePage(
                venue: venue,
                supabase: _supabase,
                countryGuess: _countryOf(v),
                regions: _regions,
                locations: _locations,
                countries: _countries,
                regionGuess: _regionFor(v),
                locationGuess: _locationGuess(
                    v, (_prepared(v)['region_id'] ?? _regionFor(v)?['id'])),
                googleAreas: _googleAreas(v),
                row: v)));
    if (changed == true) {
      // A prepared proposal stays approvable: the page is built from
      // the latest details on the night it is created.
      final p = _prepared(v);
      if (p.isNotEmpty && p['error'] == null) {
        await _supabase.updateVenueFields(v['id'], {
          'website_prepared': (Map<String, dynamic>.from(p)
            ..['edited_at'] = DateTime.now().toUtc().toIso8601String())
        });
      }
      await _load();
    }
  }

  /// The Location (neighbourhood page) is optional and easy to guess
  /// wrong, so the founder confirms it: pick one in the Region, or
  /// none.
  Future<void> _pickLocation(Map<String, dynamic> v) async {
    final p = _prepared(v);
    final regionId = p['region_id'] ?? _regionFor(v)?['id'];
    final regionName = '${p['region'] ?? _regionFor(v)?['name'] ?? ''}'.trim();
    final inRegion = _withRegion(
        _locations.where((l) => l['region_id'] == regionId), regionName);
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: [
              {'id': 'none', 'name': 'No Location (Region page only)',
                'country': null},
              ...inRegion,
            ],
            forName: v['name'],
            onRefresh: _refreshFromWebflow,
            hint: 'Search Locations',
            title: 'Which Location is ${v['name']} in?',
            subtitle: inRegion.isEmpty
                ? 'This Region has no Locations on the site yet, so the '
                    'page will sit under the Region only.'
                : 'Locations are the neighbourhood pages inside '
                    '${p['region'] ?? 'the Region'}. Only pick one you are '
                    'sure of; the Region alone is fine.'));
    if (picked == null) return;
    await _applyLocation(v, picked);
  }

  /// The founder's Location for a space ({id, name}; id 'none' for
  /// the Region page only): kept as their choice, and shown at once.
  Future<void> _applyLocation(
      Map<String, dynamic> v, Map<String, dynamic> picked) async {
    final p = _prepared(v);
    final none = picked['id'] == 'none';
    final next = Map<String, dynamic>.from(p)
      ..['location'] = none ? null : picked['name']
      ..['location_id'] = none ? null : picked['id']
      ..['location_chosen'] = true
      ..remove('location_note');
    await _updateQuick(
        v,
        {
          'website_location_override': picked['id'],
          if (p.isNotEmpty) 'website_prepared': next,
        },
        none ? 'No Location: Region page only.' : '${picked['name']} chosen.');
  }

  /// The listed places around a space on a map, coloured by Location,
  /// with the verdict on which one it belongs to (migration 155). A
  /// Location chosen there is kept like one chosen from the list.
  Future<void> _openNearby(Map<String, dynamic> v) async {
    final choice = await Navigator.of(context).push<NearbyChoice>(
        MaterialPageRoute(
            builder: (_) => NearbySpacesScreen(
                venueId: '${v['id']}',
                venueName: '${v['name'] ?? ''}',
                regionId: _regionFor(v)?['id'] as String?,
                areaNames: _googleAreas(v))));
    if (choice == null || !mounted) return;
    if (choice.id == 'other') {
      await _pickLocation(v);
      return;
    }
    if (choice.id == 'new') {
      await _createLocationFor(v, choice.name);
      return;
    }
    await _applyLocation(v, {'id': choice.id, 'name': choice.name});
  }

  /// A new Location from Claude's answer: the usual "new Location"
  /// page, filled in, and the space waits for it like one asked for
  /// from the editor. True when it was made.
  Future<bool> _createLocationFor(Map<String, dynamic> v, String? name) async {
    final made = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => _NewLocationPage(
                supabase: _supabase,
                regions: _regions,
                locations: _locations,
                initialRegionId: (_prepared(v)['region_id'] ??
                    _regionFor(v)?['id']) as String?,
                initialName: name,
                venueId: '${v['id']}',
                googleNames: _googleAreas(v))));
    if (made == null || !mounted) return false;
    await _updateQuick(
        v,
        {
          'website_new_location': made,
          'website_location_override': null,
          'website_prepared': null,
        },
        '$made is being created on nomadwise.io; ${v['name']} is linked '
            'to it once it exists.');
    return true;
  }

  /// A save that does not wait for the whole screen to reload
  /// (Jonathan, 11 Dec 2026: every Location choice held the screen
  /// while about twenty lists reloaded). The card changes at once,
  /// the save runs behind it, and one light reload follows a few
  /// seconds after the last change.
  Future<void> _updateQuick(Map<String, dynamic> v,
      Map<String, dynamic> fields, String toast) async {
    setState(() => v.addAll(fields));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(toast), duration: const Duration(seconds: 2)));
    try {
      await _supabase.updateVenueFields('${v['id']}', fields);
      _reloadSoon();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: $e'),
          backgroundColor: Brand.red));
      await _load();
    }
  }

  Timer? _quickReload;
  void _reloadSoon() {
    _quickReload?.cancel();
    _quickReload = Timer(const Duration(seconds: 4), () {
      if (mounted) _load(light: true);
    });
  }

  /// A new Location in one tap, with Claude's name and the site's usual
  /// slug (country-city-area). Falls back to the full "new Location"
  /// page when the Region is unknown or the slug is taken.
  Future<bool> _createLocationQuick(
      Map<String, dynamic> v, String name) async {
    final regionId =
        '${_prepared(v)['region_id'] ?? _regionFor(v)?['id'] ?? ''}';
    final region =
        _regions.where((r) => '${r['id']}' == regionId).firstOrNull;
    if (region == null || name.trim().isEmpty) {
      return _createLocationFor(v, name);
    }
    final slug = [
      _slugify('${region['country'] ?? ''}'),
      _slugify('${region['name'] ?? ''}'),
      _slugify(name),
    ].where((x) => x.isNotEmpty).join('-');
    if (_locations.any((l) =>
        l['slug'] == slug ||
        ('${l['region_id']}' == regionId &&
            '${l['name'] ?? ''}'.trim().toLowerCase() ==
                name.trim().toLowerCase()))) {
      return _createLocationFor(v, name);
    }
    try {
      await _supabase.createTaxonomyRequest({
        'kind': 'location',
        'name': name.trim(),
        'region_id': regionId,
        'slug': slug,
        'description': null,
        'venue_id': '${v['id']}',
      });
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(areaRefusal(e)),
          backgroundColor: Brand.red));
      return false;
    }
    if (!mounted) return false;
    await _updateQuick(
        v,
        {
          'website_new_location': name.trim(),
          'website_location_override': null,
          'website_prepared': null,
        },
        '${name.trim()} is being created on nomadwise.io; ${v['name']} is '
            'linked to it once it exists.');
    return true;
  }

  /// Claude's options for a space, in its order, with a "new" one that
  /// has been created since counted as the existing Location.
  List<Map<String, dynamic>> _claudeOptions(
      Map<String, dynamic> v, Map<String, dynamic> a) {
    final regionId = '${_prepared(v)['region_id'] ?? a['region_id'] ?? ''}';
    return [
      for (final x in (a['options'] as List? ?? const []))
        if (x is Map)
          () {
            final o = Map<String, dynamic>.from(x);
            if (o['kind'] != 'new') return o;
            final want = '${o['name'] ?? ''}'.trim().toLowerCase();
            final hit = _locations
                .where((l) =>
                    '${l['region_id']}' == regionId &&
                    '${l['name'] ?? ''}'.trim().toLowerCase() == want)
                .firstOrNull;
            if (hit == null) return o;
            return {...o, 'kind': 'existing', 'location_id': hit['id'],
              'name': hit['name']};
          }(),
    ];
  }

  // ------------------------------------------------ review one by one

  // Jonathan, 11 Dec 2026: "can this whole page be better utilised like
  // a conveyor belt". One page at a time, the choices large, the next
  // page straight after each decision, saves behind the scenes, and
  // keys on a computer: 1 to 3 for Claude's Locations, A approve,
  // S skip, N not for the site.
  bool _oneByOne = false;
  final _convDone = <String>{};
  final _convSkipped = <String>{};
  int _convStartTotal = 0;
  ({String id, String label, Map<String, dynamic> before})? _convUndo;
  Timer? _convUndoTimer;
  final _convFocus = FocusNode();

  void _armConvUndo() {
    _convUndoTimer?.cancel();
    _convUndoTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _convUndo = null);
    });
    _convFocus.requestFocus();
  }

  void _startOneByOne(int total) => setState(() {
        _oneByOne = true;
        _bulk = '';
        _convOnly = null;
        _groupKey = 'ready';
        _convDone.clear();
        _convSkipped.clear();
        _convUndo = null;
        _convStartTotal = total;
      });

  void _endOneByOne() {
    if (_convOnly != null) {
      _backToTickList();
      return;
    }
    _convUndoTimer?.cancel();
    setState(() {
      _oneByOne = false;
      _convUndo = null;
    });
    _load(light: true);
  }

  Future<void> _convApprove(Map<String, dynamic> v) async {
    final fields = _approveFields(v);
    if (fields == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This one needs a Region and a photo before it can '
              'be approved. Skip it, or fix it on the card.')));
      return;
    }
    final id = '${v['id']}';
    final before = <String, dynamic>{for (final k in fields.keys) k: v[k]};
    setState(() {
      _convDone.add(id);
      _convUndo = (id: id, label: 'Approved: ${v['name']}', before: before);
    });
    _armConvUndo();
    try {
      await _supabase.updateVenueFields(id, fields);
      v.addAll(fields);
      _recordPicks(v);
      _reloadSoon();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _convDone.remove(id);
        _convUndo = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${v['name']} did not save: $e'),
          backgroundColor: Brand.red));
    }
  }

  void _convSkip(Map<String, dynamic> v) {
    final id = '${v['id']}';
    setState(() {
      _convSkipped.add(id);
      _convUndo = (id: id, label: 'Skipped: ${v['name']}',
        before: const <String, dynamic>{});
    });
    _armConvUndo();
  }

  Future<void> _convNotForSite(Map<String, dynamic> v) async {
    final ok = await _dismiss(v, quick: true);
    if (!ok || !mounted) return;
    setState(() {
      _convDone.add('${v['id']}');
      _convUndo = null;
    });
    _convFocus.requestFocus();
  }

  Future<void> _convUndoLast() async {
    final u = _convUndo;
    if (u == null) return;
    _convUndoTimer?.cancel();
    setState(() {
      _convUndo = null;
      _convDone.remove(u.id);
      _convSkipped.remove(u.id);
    });
    _convFocus.requestFocus();
    if (u.before.isEmpty) return;
    try {
      await _supabase.updateVenueFields(u.id, u.before);
      _reloadSoon();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Undo did not save: $e'),
          backgroundColor: Brand.red));
    }
  }

  void _convPick(Map<String, dynamic> v, int n) {
    final p = _prepared(v);
    final a = p['location_chosen'] == true ? null : _claudeFor(v, p);
    if (a == null) return;
    final options = _claudeOptions(v, a);
    if (n < 1 || n > options.length) return;
    _useClaude(v, a, options[n - 1]);
  }

  // ------------------------------------------------ review in two steps

  // Jonathan, 11 Dec 2026: "the main thing I review here, are whether a
  // new location needs to be created ... with photos I'm finding that
  // I'm trusting the scoring ... and then its reviewing the slug to make
  // sure its not silly or too long. and then that the space is actually
  // one we would be comfortable to list". He picked "sort the new areas
  // first, then a tick list". Step 1: each new area Claude wants, decided
  // once for every space in it. Step 2: one row per page with its area,
  // web address and website check, approved in one go. Photos are left
  // to the scoring.
  String _bulk = ''; // '', 'areas' or 'list'
  final _bulkHidden = <String>{}; // spaces handled here
  final _bulkAreasDone = <String>{}; // area groups decided
  final _bulkTick = <String, bool>{};
  String? _bulkProgress;
  // A space opened from the tick list in the full card; back to the
  // tick list once it is handled.
  String? _convOnly;

  static const _bulkSlugLong = 50;
  static const _slugFluff = {
    'coworking', 'cowork', 'coliving', 'space', 'spaces', 'workspace',
    'workspaces', 'shared', 'office', 'offices'
  };

  bool get _beltOn => _oneByOne || _bulk.isNotEmpty;

  void _startBulk(List<Map<String, dynamic>> ready) {
    _bulkHidden.clear();
    _bulkAreasDone.clear();
    _bulkTick.clear();
    setState(() {
      _oneByOne = false;
      _convOnly = null;
      _groupKey = 'ready';
      _bulk = _newAreaGroups(ready).isEmpty ? 'list' : 'areas';
    });
  }

  void _endBulk() {
    setState(() => _bulk = '');
    _load(light: true);
  }

  void _openFromTickList(Map<String, dynamic> v) => setState(() {
        _convOnly = '${v['id']}';
        _bulk = '';
        _oneByOne = true;
        _convDone.clear();
        _convSkipped.clear();
        _convUndo = null;
        _convStartTotal = 1;
      });

  void _backToTickList() {
    _convUndoTimer?.cancel();
    setState(() {
      _bulkHidden.addAll(_convDone);
      _oneByOne = false;
      _convOnly = null;
      _convUndo = null;
      _bulk = 'list';
    });
  }

  /// Claude's first area for a page that has none yet and none chosen.
  Map<String, dynamic>? _claudeFirst(Map<String, dynamic> v) {
    final p = _prepared(v);
    if (p['location_chosen'] == true) return null;
    if ('${p['location'] ?? ''}'.trim().isNotEmpty) return null;
    final a = _claudeFor(v, p);
    if (a == null) return null;
    final o = _claudeOptions(v, a);
    return o.isEmpty ? null : o.first;
  }

  static int _confRank(String c) =>
      switch (c) { 'high' => 3, 'medium' => 2, 'low' => 1, _ => 0 };

  /// The new areas Claude wants, each with the waiting spaces it would
  /// hold, the biggest first.
  List<_AreaGroup> _newAreaGroups(List<Map<String, dynamic>> ready) {
    final groups = <String, _AreaGroup>{};
    for (final v in ready) {
      if (_bulkHidden.contains('${v['id']}')) continue;
      final top = _claudeFirst(v);
      if (top == null || top['kind'] != 'new') continue;
      final name = '${top['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final p = _prepared(v);
      final key = '${p['region_id'] ?? ''}|${name.toLowerCase()}';
      if (_bulkAreasDone.contains(key)) continue;
      final conf = '${top['confidence'] ?? ''}';
      final g = groups[key];
      if (g == null) {
        groups[key] = (
          key: key,
          name: name,
          region: '${p['region'] ?? ''}',
          spaces: [v],
          conf: conf,
        );
      } else {
        g.spaces.add(v);
        // A group is only as sure as its least sure space.
        if (_confRank(conf) < _confRank(g.conf)) {
          groups[key] = (
            key: g.key,
            name: g.name,
            region: g.region,
            spaces: g.spaces,
            conf: conf,
          );
        }
      }
    }
    return groups.values.toList()
      ..sort((a, b) {
        final c = b.spaces.length.compareTo(a.spaces.length);
        return c != 0 ? c : '${a.region} ${a.name}'.compareTo('${b.region} ${b.name}');
      });
  }

  Future<void> _bulkCreate(_AreaGroup g) async {
    final made = await _createLocationQuick(g.spaces.first, g.name);
    if (!made || !mounted) return;
    setState(() {
      _bulkAreasDone.add(g.key);
      for (final v in g.spaces) {
        _bulkHidden.add('${v['id']}');
      }
    });
    for (final v in g.spaces.skip(1)) {
      final fields = <String, dynamic>{
        'website_new_location': g.name,
        'website_location_override': null,
        'website_prepared': null,
      };
      try {
        await _supabase.updateVenueFields('${v['id']}', fields);
        v.addAll(fields);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${v['name']} did not save: $e'),
            backgroundColor: Brand.red));
      }
    }
    if (!mounted) return;
    final n = g.spaces.length;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${g.name} is being created. '
            '${n == 1 ? 'Its space comes' : 'Its $n spaces come'} back to the '
            'tick list in a few minutes.')));
    _reloadSoon();
  }

  Future<void> _bulkUseExisting(_AreaGroup g) async {
    final v0 = g.spaces.first;
    final p = _prepared(v0);
    final regionId = p['region_id'] ?? _regionFor(v0)?['id'];
    final regionName = '${p['region'] ?? _regionFor(v0)?['name'] ?? ''}'.trim();
    final inRegion = _withRegion(
        _locations.where((l) => l['region_id'] == regionId), regionName);
    final n = g.spaces.length;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: [
              {'id': 'none', 'name': 'No Location (Region page only)',
                'country': null},
              ...inRegion,
            ],
            forName: n == 1 ? '${v0['name']}' : '$n spaces',
            onRefresh: _refreshFromWebflow,
            hint: 'Search Locations',
            title: n == 1
                ? 'Which Location is ${v0['name']} in?'
                : 'Which Location are these $n spaces in?',
            subtitle: 'Instead of a new ${g.name}. Only pick one you are '
                'sure of; the Region alone is fine.'));
    if (picked == null || !mounted) return;
    setState(() => _bulkAreasDone.add(g.key));
    for (final v in g.spaces) {
      await _applyLocation(v, picked);
    }
  }

  /// Jonathan's own question to Claude about a new area ("i also want
  /// to be able to ask claude"). The answer replaces Claude's view of
  /// the first space, so the row updates when the sheet closes.
  Future<void> _askAboutArea(_AreaGroup g) async {
    final v0 = g.spaces.first;
    await showDialog<void>(
        context: context,
        builder: (_) => _AskClaudeDialog(
            venueId: '${v0['id']}',
            regionId: '${_prepared(v0)['region_id'] ?? ''}',
            title: '${g.region.isEmpty ? '' : '${g.region} › '}${g.name}',
            spaces: [for (final v in g.spaces) '${v['name'] ?? ''}'],
            supabase: _supabase));
    if (!mounted) return;
    await _loadClaudeLoc();
  }

  Future<void> _bulkCityOnly(_AreaGroup g) async {
    setState(() => _bulkAreasDone.add(g.key));
    for (final v in g.spaces) {
      await _applyLocation(v, {'id': 'none'});
    }
  }

  /// The web address in words, each marked when it is filler the
  /// shorter version leaves out. The first word of the name is always
  /// kept ("Spaces Finsbury Park" stays spaces-finsbury-park).
  static List<(String, bool)> _slugParts(
      String slug, String country, String region) {
    final pre = [_slugify(country), _slugify(region)]
        .where((x) => x.isNotEmpty)
        .join('-');
    if (pre.isEmpty || !slug.startsWith('$pre-')) {
      return [(slug, false)];
    }
    final rest = slug.substring(pre.length + 1).split('-');
    final out = <(String, bool)>[(pre, false)];
    for (var i = 0; i < rest.length; i++) {
      final w = rest[i];
      final pair = w == 'co' &&
          i + 1 < rest.length &&
          (rest[i + 1] == 'working' || rest[i + 1] == 'living');
      if (i > 0 && pair) {
        out.add(('co-${rest[i + 1]}', true));
        i++;
      } else {
        out.add((w, i > 0 && _slugFluff.contains(w)));
      }
    }
    return out;
  }

  static String _shorterSlug(List<(String, bool)> parts) {
    final kept = [for (final (w, cut) in parts) if (!cut) w];
    return kept.join('-');
  }

  _BulkInfo _bulkInfo(Map<String, dynamic> v) {
    final p = _prepared(v);
    final loc = '${p['location'] ?? ''}'.trim();
    var area = loc;
    var areaNote = '';
    var areaOk = true;
    var areaNew = false;
    if (loc.isEmpty) {
      final top = _claudeFirst(v);
      final conf = '${top?['confidence'] ?? ''}';
      if (top != null && top['kind'] == 'new') {
        area = '${top['name']}';
        areaNew = true;
        areaOk = false;
        areaNote = 'New area: decide it in step 1';
      } else if (top != null) {
        area = '${top['name']}';
        areaOk = conf == 'high';
        areaNote = conf == 'high'
            ? "Claude's pick"
            : "Claude's pick, ${conf == 'medium' ? 'fairly sure' : 'unsure'}";
      } else if (p['location_chosen'] == true) {
        area = 'City page only';
      } else {
        area = 'No area yet';
        areaOk = false;
      }
    }
    final region = _regionFor(v);
    final slug =
        '${p['slug'] ?? (region != null ? _slugPreview(v, region) : '')}';
    final parts = _slugParts(slug, '${p['country'] ?? ''}', '${p['region'] ?? ''}');
    final (state, words) = _checkWebsite(v);
    final c = _siteCheck['${v['id']}'] ?? const <String, dynamic>{};
    final why = '${c['watch_out'] ?? ''}'.trim().isNotEmpty
        ? '${c['watch_out']}'.trim()
        : '${c['reason'] ?? ''}'.trim();
    final site = '${c['website'] ?? ''}'.trim();
    return (
      area: area,
      areaOk: areaOk,
      areaNew: areaNew,
      areaNote: areaNote,
      slug: slug,
      parts: parts,
      siteState: state,
      siteWords: words.replaceFirst(RegExp(r'^(Website|Laptops): '), ''),
      siteWhy: why,
      siteUrl: site.startsWith('http') ? site : '',
    );
  }

  bool _bulkFine(Map<String, dynamic> v, _BulkInfo i) =>
      i.areaOk &&
      i.slug.isNotEmpty &&
      i.slug.length <= _bulkSlugLong &&
      i.siteState == 'ok' &&
      _photoCount(v) >= minPhotos;

  bool _bulkCanTick(Map<String, dynamic> v, _BulkInfo i) =>
      !i.areaNew && _approveFields(v) != null;

  bool _bulkTicked(Map<String, dynamic> v) {
    final i = _bulkInfo(v);
    return _bulkCanTick(v, i) && (_bulkTick['${v['id']}'] ?? _bulkFine(v, i));
  }

  Future<void> _bulkApprove(List<Map<String, dynamic>> ticked) async {
    if (ticked.isEmpty || _bulkProgress != null) return;
    final n = ticked.length;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(n == 1 ? 'Approve 1 page?' : 'Approve $n pages?'),
              content: DialogBody(
                  child: const Text(
                      'Each page is built in Webflow with its photos and goes '
                      'live by itself once it has passed the check. A page '
                      'whose check finds a problem waits for you under In '
                      'Webflow. The web addresses are used as shown and '
                      'cannot be changed afterwards without a redirect.',
                      style: TextStyle(height: 1.45))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Not yet')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(n == 1 ? 'Approve' : 'Approve $n')),
              ],
            ));
    if (ok != true || !mounted) return;
    var done = 0;
    final failed = <String>[];
    for (final v in ticked) {
      if (!mounted) return;
      setState(() => _bulkProgress = 'Approving ${done + failed.length + 1} of $n');
      final fields = _approveFields(v);
      if (fields == null) {
        failed.add('${v['name']}');
        continue;
      }
      // Claude's existing area goes with it, as if picked on the card.
      final top = _claudeFirst(v);
      final lid = '${top?['location_id'] ?? ''}';
      if (top != null && top['kind'] != 'new' && lid.isNotEmpty) {
        final p = _prepared(v);
        fields['website_location_override'] = lid;
        if (p.isNotEmpty) {
          fields['website_prepared'] = Map<String, dynamic>.from(p)
            ..['location'] = top['name']
            ..['location_id'] = lid
            ..['location_chosen'] = true
            ..remove('location_note');
        }
      }
      try {
        await _supabase.updateVenueFields('${v['id']}', fields);
        v.addAll(fields);
        _bulkHidden.add('${v['id']}');
        done++;
        _recordPicks(v);
        if (top != null && top['kind'] != 'new' && lid.isNotEmpty) {
          final ask = (_claudeFor(v, _prepared(v))?['ask'] as num?)?.toInt();
          if (ask != null) {
            try {
              await _supabase.locationAskChosen(ask,
                  kind: 'existing', name: '${top['name']}', locationId: lid);
            } catch (_) {
              // The area is set either way; only the learning is missed.
            }
          }
        }
      } catch (e) {
        failed.add('${v['name']}');
      }
    }
    if (!mounted) return;
    setState(() => _bulkProgress = null);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: failed.isEmpty ? null : Brand.red,
        content: Text(failed.isEmpty
            ? '$done approved. Each goes live by itself in a few minutes; '
                'Pages shows how far it is.'
            : '$done approved. Not saved: ${failed.join(', ')}.')));
    _reloadSoon();
  }

  Widget _reviewButtons(List<Map<String, dynamic>> ready) {
    final areas = _newAreaGroups(ready).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        ElevatedButton.icon(
            onPressed: () => _startBulk(ready),
            icon: const Icon(Icons.checklist, size: 18),
            label: Text(areas > 0
                ? 'Review: $areas new ${areas == 1 ? 'area' : 'areas'}, then the tick list'
                : 'Review as a tick list (${ready.length})')),
        OutlinedButton.icon(
            onPressed: () => _startOneByOne(ready.length),
            icon: const Icon(Icons.view_carousel_outlined, size: 18),
            label: const Text('One by one')),
      ]),
    );
  }

  Widget _bulkWhole(List<Map<String, dynamic>> ready) {
    final groups = _newAreaGroups(ready);
    final areas = _bulk == 'areas' && groups.isNotEmpty;
    final rows =
        ready.where((v) => !_bulkHidden.contains('${v['id']}')).toList();
    final ticked = rows.where(_bulkTicked).toList();
    final waiting = groups.fold<int>(0, (s, g) => s + g.spaces.length);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
        child: Row(children: [
          Flexible(
            child: Text(
                areas
                    ? 'Step 1 of 2 · New areas Claude wants to create'
                    : 'Step 2 of 2 · Web address and OK to list',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
                areas
                    ? '$waiting ${waiting == 1 ? 'page waits' : 'pages wait'} on '
                        '${groups.length} new ${groups.length == 1 ? 'area' : 'areas'}. '
                        'Decide each once and its spaces follow.'
                    : 'Photos are left to the scoring. Tap a name for the full card.',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
          ),
          if (areas)
            TextButton(
                onPressed: () => setState(() => _bulk = 'list'),
                child: const Text('Go to step 2'))
          else if (groups.isNotEmpty)
            TextButton(
                onPressed: () => setState(() => _bulk = 'areas'),
                child: Text('Step 1 (${groups.length} left)')),
          TextButton(
              onPressed: _endBulk, child: const Text('Back to the list')),
        ]),
      ),
      Expanded(
          child: areas ? _bulkAreasList(groups) : _bulkTickList(rows)),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: const BoxDecoration(
            color: Brand.surface,
            border: Border(top: BorderSide(color: Brand.border))),
        child: Row(children: [
          Expanded(
            child: Text(
                areas
                    ? 'Biggest areas first. Anything you leave waits in step 2, unticked.'
                    : (_bulkProgress ??
                        '${ticked.length} of ${rows.length} ticked'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Brand.inkSecondary)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 240,
            child: ElevatedButton(
                onPressed: areas
                    ? () => setState(() => _bulk = 'list')
                    : (ticked.isEmpty || _bulkProgress != null
                        ? null
                        : () {
                            _bulkApprove(ticked);
                          }),
                style:
                    ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
                child: Text(areas
                    ? 'Next: the tick list'
                    : 'Approve ${ticked.length} ticked')),
          ),
        ]),
      ),
    ]);
  }

  Widget _bulkAreasList(List<_AreaGroup> groups) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        itemCount: groups.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (_, i) => KeyedSubtree(
            key: ValueKey('area-${groups[i].key}'),
            child: _bulkAreaRow(groups[i])),
      );

  Widget _bulkAreaRow(_AreaGroup g) {
    final names = [for (final v in g.spaces) '${v['name'] ?? ''}'];
    final shown = names.take(3).join(', ') +
        (names.length > 3 ? ' +${names.length - 3}' : '');
    final n = g.spaces.length;
    final sure = switch (g.conf) {
      'high' => 'sure',
      'medium' => 'fairly sure',
      _ => 'unsure'
    };
    final title = Text.rich(
        TextSpan(children: [
          if (g.region.isNotEmpty)
            TextSpan(
                text: '${g.region} › ',
                style: const TextStyle(
                    color: Brand.inkSecondary, fontWeight: FontWeight.w600)),
          TextSpan(text: g.name),
        ]),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700));
    // Claude's reason is the evidence for the name (Google's area for
    // the address, the street, the space's own name), so it shows on the
    // row: Jonathan asked "how do i know?".
    final why = '${_claudeFirst(g.spaces.first)?['reason'] ?? ''}'.trim();
    final info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(shown,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Brand.ink)),
          if (why.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Why: $why',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, height: 1.35, color: Brand.inkSecondary)),
            ),
        ]);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: g.conf == 'high' ? Brand.field : Brand.goldTint,
          borderRadius: BorderRadius.circular(8)),
      child: Text('$n ${n == 1 ? 'space' : 'spaces'} · $sure',
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: g.conf == 'high' ? Brand.inkSecondary : Brand.goldTextDark)),
    );
    final actions = Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ElevatedButton(
              onPressed: () => _bulkCreate(g),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 36)),
              child: Text(n > 1 ? 'Create, use for all $n' : 'Create')),
          OutlinedButton(
              onPressed: () => _bulkUseExisting(g),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
              child: const Text('Use existing…')),
          TextButton(
              onPressed: () => _bulkCityOnly(g),
              child: const Text('City page only')),
          TextButton.icon(
              onPressed: () => _openNearby(g.spaces.first),
              icon: const Icon(Icons.map_outlined, size: 16),
              label: const Text('Map')),
          TextButton.icon(
              onPressed: () => _askAboutArea(g),
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: const Text('Ask Claude')),
        ]);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Brand.border)),
      child: LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 1000
              ? Row(children: [
                  SizedBox(width: 230, child: title),
                  const SizedBox(width: 12),
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  pill,
                  const SizedBox(width: 12),
                  actions,
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      title,
                      const SizedBox(height: 4),
                      info,
                      const SizedBox(height: 6),
                      pill,
                      const SizedBox(height: 8),
                      actions,
                    ])),
    );
  }

  Widget _bulkTickList(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return const Center(
          child: Text('All done. Nothing left to approve.',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)));
    }
    final infos = {for (final v in rows) '${v['id']}': _bulkInfo(v)};
    final fine = rows.where((v) => _bulkFine(v, infos['${v['id']}']!)).toList();
    final look = rows.where((v) => !_bulkFine(v, infos['${v['id']}']!)).toList();
    Widget section(String t, String sub) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
          child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Text(t,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
                Text(sub,
                    style:
                        const TextStyle(fontSize: 12, color: Brand.inkMuted)),
              ]),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      children: [
        if (look.isNotEmpty) ...[
          section('Needs a look · ${look.length}',
              'Tick once you are happy, or tap the name for the full card.'),
          for (final v in look) _bulkRow(v, infos['${v['id']}']!),
        ],
        if (fine.isNotEmpty) ...[
          section('Looks fine · ${fine.length}',
              'Ticked for you. Check each web address, untick anything you are not sure of.'),
          for (final v in fine) _bulkRow(v, infos['${v['id']}']!),
        ],
      ],
    );
  }

  Widget _bulkRow(Map<String, dynamic> v, _BulkInfo i) {
    final id = '${v['id']}';
    final canTick = _bulkCanTick(v, i);
    final ticked = canTick && (_bulkTick[id] ?? _bulkFine(v, i));
    final p = _prepared(v);
    final city = '${p['region'] ?? v['city'] ?? ''}';
    final tick = Tooltip(
      message: canTick
          ? ''
          : i.areaNew
              ? 'Create its area in step 1 first, or open the card'
              : 'Needs a Region and a photo: open the card',
      child: Checkbox(
          value: ticked,
          activeColor: Brand.accent,
          onChanged: canTick
              ? (x) => setState(() => _bulkTick[id] = x ?? false)
              : null),
    );
    final name = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _openFromTickList(v),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${v['name'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
          if (city.isNotEmpty)
            Text(city,
                style:
                    const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
        ]),
      ),
    );
    final area = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        if (i.areaNew) {
          setState(() => _bulk = 'areas');
        } else {
          _pickLocation(v);
        }
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
              color: i.areaNew
                  ? Brand.accentTint
                  : (i.areaOk ? Brand.field : Brand.goldTint),
              borderRadius: BorderRadius.circular(8)),
          child: Text(i.areaNew ? '+ ${i.area}' : i.area,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: i.areaNew
                      ? Brand.accent
                      : (i.areaOk ? Brand.ink : Brand.goldTextDark))),
        ),
        if (i.areaNote.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(i.areaNote,
                style: const TextStyle(fontSize: 11, color: Brand.inkMuted)),
          ),
      ]),
    );
    final long = i.slug.length > _bulkSlugLong;
    final shorter = _shorterSlug(i.parts);
    final canShorten = shorter.isNotEmpty && shorter != i.slug;
    const mono = TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
        fontSize: 12,
        color: Brand.ink);
    final slug = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _editSlug(v),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
              color: Brand.field, borderRadius: BorderRadius.circular(8)),
          child: Text.rich(
              TextSpan(children: [
                for (var k = 0; k < i.parts.length; k++) ...[
                  if (k > 0) const TextSpan(text: '-'),
                  TextSpan(
                      text: i.parts[k].$1,
                      style: k == 0 && i.parts.length > 1
                          ? const TextStyle(color: Brand.inkMuted)
                          : (i.parts[k].$2
                              ? const TextStyle(
                                  color: Brand.red,
                                  backgroundColor: Brand.accentTint)
                              : null)),
                ],
              ]),
              style: mono),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Wrap(spacing: 8, children: [
          Text('${i.slug.length} characters',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: long ? FontWeight.w700 : FontWeight.w400,
                  color: long ? Brand.red : Brand.inkMuted)),
          if (canShorten)
            InkWell(
              onTap: () => _saveSlug(v, shorter),
              child: Tooltip(
                message: 'Use ${sitePath(shorter)}',
                child: const Text('Shorten',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Brand.accent)),
              ),
            ),
        ]),
      ),
    ]);
    final siteColor = switch (i.siteState) {
      'ok' => Brand.success,
      'bad' => Brand.red,
      _ => Brand.goldTextDark,
    };
    final site = Tooltip(
      message: i.siteWhy,
      waitDuration: const Duration(milliseconds: 300),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
            i.siteState == 'ok'
                ? Icons.check_circle
                : (i.siteState == 'bad' ? Icons.cancel : Icons.error_outline),
            size: 16,
            color: siteColor),
        const SizedBox(width: 6),
        Flexible(
          child: Text(i.siteWords,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: siteColor)),
        ),
        if (i.siteUrl.isNotEmpty)
          InkWell(
            onTap: () => launchUrl(Uri.parse(i.siteUrl),
                webOnlyWindowName: '_blank'),
            child: const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Tooltip(
                  message: 'Open their website',
                  child: Icon(Icons.open_in_new,
                      size: 15, color: Brand.inkSecondary)),
            ),
          ),
      ]),
    );
    final drop = IconButton(
        tooltip: 'Not for the site',
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          final ok = await _dismiss(v, quick: true);
          if (ok && mounted) setState(() => _bulkHidden.add(id));
        },
        icon: const Icon(Icons.close, size: 18, color: Brand.inkMuted));
    return Container(
      key: ValueKey('bulk-$id'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      decoration: BoxDecoration(
          color: ticked ? Brand.surface : Brand.surface.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ticked ? Brand.accent.withValues(alpha: .35) : Brand.border)),
      child: LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 760
              ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  tick,
                  Expanded(flex: 5, child: name),
                  const SizedBox(width: 10),
                  Expanded(flex: 3, child: area),
                  const SizedBox(width: 10),
                  Expanded(flex: 6, child: slug),
                  const SizedBox(width: 10),
                  Expanded(flex: 4, child: site),
                  drop,
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [tick, Expanded(child: name), drop]),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          area,
                          const SizedBox(height: 6),
                          slug,
                          const SizedBox(height: 6),
                          site,
                        ]),
                  ),
                ])),
    );
  }

  /// The card in review one by one: wide on a computer, so a whole
  /// page fits without scrolling (Jonathan, 11 Dec 2026: "i dont want
  /// to need to scroll when on desktop"). Left: name and where it goes
  /// (with the map). Right: the checks, the website check, the heading,
  /// the photos and the facts. The usual Edit and Remove sit small at
  /// the foot; Approve, Skip and Not for the site are in the bar below.
  Widget _convCard(Map<String, dynamic> v) {
    final p = _prepared(v);
    final facts = Map<String, dynamic>.from(p['facts'] as Map? ?? {});
    final id = '${v['id']}';
    // Compact for a computer screen (Jonathan, 11 Dec 2026, second
    // pass: "i dont want to have to scroll"). Row 1 the name. Row 2
    // where it goes with its map side by side, the checks beside them.
    // Row 3 the photos with the facts and Edit. The website check box
    // opens only when its line in the checks is tapped.
    final chips = Wrap(spacing: 6, runSpacing: 6, children: [
      if (p['rating'] != null)
        StatusChip('★ ${p['rating']} (${p['reviews'] ?? 0})',
            dotColor: Brand.gold),
      if (p['wifi_mbps'] != null)
        StatusChip('${p['wifi_mbps']} Mbps', dotColor: Brand.success),
      if ('${p['kind'] ?? ''}'.isNotEmpty)
        StatusChip(p['kind'] ?? '', dotColor: Brand.inkMuted),
      ...facts.entries.map((e) => StatusChip('${e.key}: ${e.value}',
          dotColor: e.value == 'Yes' ? Brand.success : Brand.inkFaint)),
    ]);
    final tools = Wrap(spacing: 4, children: [
      TextButton.icon(
          onPressed: () => _editVenue(v),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Edit')),
      TextButton(
          onPressed: () async {
            await _unqueue(v);
            if (mounted) setState(() => _convDone.add(id));
          },
          style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
          child: const Text('Remove from queue')),
    ]);
    final checks = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _checklist(v),
          if (_siteOpen.contains(id)) ..._siteCheckBox(v),
        ]);
    return _card(
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 900) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title(v, badge: 'REVIEW'),
            _ownerNote(v),
            _wherePanel(v, p),
            checks,
            _photosRow(v),
            const SizedBox(height: 6),
            chips,
            tools,
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title(v, badge: 'REVIEW'),
          _ownerNote(v),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 13, child: _wherePanel(v, p, side: true)),
            const SizedBox(width: 14),
            Expanded(
                flex: 7,
                child: Padding(
                    padding: const EdgeInsets.only(top: 10), child: checks)),
          ]),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 13, child: _photosRow(v)),
            const SizedBox(width: 14),
            Expanded(
                flex: 7,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [const SizedBox(height: 8), chips, tools])),
          ]),
        ]);
      }),
    );
  }

  /// Review one by one as the whole area under the tabs: a thin header
  /// with progress, the card (scrolls by itself only if it must), and
  /// a bar fixed at the bottom so Approve is always in reach.
  Widget _conveyorWhole(List<Map<String, dynamic>> ready) {
    final only = _convOnly;
    final left = (only == null
            ? ready
            : ready.where((v) => '${v['id']}' == only))
        .where((v) =>
            !_convDone.contains('${v['id']}') &&
            !_convSkipped.contains('${v['id']}'))
        .toList();
    final total = only != null
        ? 1
        : (_convStartTotal < ready.length ? ready.length : _convStartTotal);
    final handled = _convDone.length + _convSkipped.length;
    final v = left.isEmpty ? null : left.first;
    final next = left.length > 1 ? left[1] : null;
    if (only != null && v == null) {
      // Opened from the tick list and now handled: straight back to it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _convOnly == only) _backToTickList();
      });
    }
    final keys = <ShortcutActivator, VoidCallback>{
      if (v != null) ...{
        const SingleActivator(LogicalKeyboardKey.digit1): () => _convPick(v, 1),
        const SingleActivator(LogicalKeyboardKey.digit2): () => _convPick(v, 2),
        const SingleActivator(LogicalKeyboardKey.digit3): () => _convPick(v, 3),
        const SingleActivator(LogicalKeyboardKey.keyA): () => _convApprove(v),
        const SingleActivator(LogicalKeyboardKey.keyS): () => _convSkip(v),
        const SingleActivator(LogicalKeyboardKey.keyN): () => _convNotForSite(v),
      },
      if (_convUndo != null)
        const SingleActivator(LogicalKeyboardKey.keyZ): _convUndoLast,
      const SingleActivator(LogicalKeyboardKey.escape): _endOneByOne,
    };
    Widget keyHint(String k, {bool light = false}) => Text(' $k',
        style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: light ? Colors.white70 : Brand.inkMuted));
    final undo = _convUndo;
    return CallbackShortcuts(
      bindings: keys,
      child: Focus(
        focusNode: _convFocus,
        autofocus: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
            child: Row(children: [
              Text(
                  v == null
                      ? 'Review one by one · all done'
                      : 'Review one by one · ${handled + 1 > total ? total : handled + 1} of $total',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(
                child: next == null
                    ? const SizedBox()
                    : Text('Next: ${next['name']}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: Brand.inkSecondary)),
              ),
              const Text('1-3 Location · A · S · N · Z undo · Esc',
                  style: TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
              TextButton(
                  onPressed: _endOneByOne,
                  child: const Text('Back to the list')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                  value: total == 0
                      ? 1
                      : (handled / total).clamp(0, 1).toDouble(),
                  minHeight: 4,
                  color: Brand.accent,
                  backgroundColor: Brand.field),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey('conv-scroll-${v?['id']}'),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: v == null
                  ? _card(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                _convSkipped.isEmpty
                                    ? 'All done. Nothing left to approve.'
                                    : 'All done, apart from ${_convSkipped.length} '
                                        'you skipped.',
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              if (_convSkipped.isNotEmpty)
                                ElevatedButton(
                                    onPressed: () =>
                                        setState(() => _convSkipped.clear()),
                                    child: Text(
                                        'Go through the ${_convSkipped.length} skipped')),
                              OutlinedButton(
                                  onPressed: _endOneByOne,
                                  child: const Text('Back to the list')),
                            ]),
                          ]),
                    )
                  : KeyedSubtree(
                      key: ValueKey('conv-${v['id']}'), child: _convCard(v)),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            decoration: const BoxDecoration(
                color: Brand.surface,
                border: Border(top: BorderSide(color: Brand.border))),
            child: Row(children: [
              if (undo != null) ...[
                const Icon(Icons.check, size: 16, color: Brand.success),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(undo.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13))),
                if (undo.before.isNotEmpty ||
                    undo.label.startsWith('Skipped'))
                  TextButton(
                      onPressed: _convUndoLast,
                      child: const Text('Undo')),
              ],
              const Spacer(),
              if (v != null) ...[
                TextButton(
                    onPressed: () => _convNotForSite(v),
                    style: TextButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        foregroundColor: Brand.inkSecondary),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Not for the site'),
                      keyHint('N'),
                    ])),
                const SizedBox(width: 8),
                OutlinedButton(
                    onPressed: () => _convSkip(v),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Skip'),
                      keyHint('S'),
                    ])),
                const SizedBox(width: 8),
                SizedBox(
                  width: 220,
                  child: ElevatedButton(
                      onPressed: _photoCount(v) >= minPhotos
                          ? () => _convApprove(v)
                          : null,
                      style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44)),
                      child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_photoCount(v) >= minPhotos
                                ? 'Approve'
                                : 'Add a photo first'),
                            keyHint('A', light: true),
                          ])),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  /// Claude's answer for this space, when it is about the Region the
  /// space has now.
  Map<String, dynamic>? _claudeFor(
      Map<String, dynamic> v, Map<String, dynamic> p) {
    final a = _claudeLoc['${v['id']}'];
    if (a == null) return null;
    final rid = '${p['region_id'] ?? ''}';
    if (rid.isNotEmpty && '${a['region_id'] ?? ''}' != rid) return null;
    return a;
  }

  /// One of Claude's options taken from the card: kept like a choice
  /// made after Ask Claude, so later questions learn from it.
  Future<void> _useClaude(Map<String, dynamic> v, Map<String, dynamic> a,
      Map<String, dynamic>? o) async {
    final ask = (a['ask'] as num?)?.toInt();
    final kind = o == null ? 'none' : (o['kind'] == 'new' ? 'new' : 'existing');
    final name = o == null ? null : '${o['name'] ?? ''}';
    final lid = o == null ? null : '${o['location_id'] ?? ''}';
    if (kind == 'new') {
      // Review one by one: one tap, with Claude's name (Jonathan,
      // 11 Dec 2026). The page goes back to be prepared again with
      // its new Location, so the belt moves on.
      final made = _oneByOne
          ? await _createLocationQuick(v, name!)
          : await _createLocationFor(v, name!);
      if (!made) return;
      if (_oneByOne && mounted) {
        setState(() {
          _convDone.add('${v['id']}');
          _convUndo = (
            id: '${v['id']}',
            label: '$name is being created. ${v['name']} comes back to '
                'Ready to approve in a few minutes.',
            before: const <String, dynamic>{},
          );
        });
        _armConvUndo();
      }
    } else {
      await _applyLocation(
          v, kind == 'none' ? {'id': 'none'} : {'id': lid, 'name': name});
    }
    if (ask != null) {
      try {
        await _supabase.locationAskChosen(ask,
            kind: kind, name: name, locationId: kind == 'existing' ? lid : null);
      } catch (_) {
        // The Location is set either way; only the learning is missed.
      }
    }
  }

  /// Claude's answer on the card: its first option with its reason, a
  /// button to use it, the other options, and the map.
  List<Widget> _claudeHint(Map<String, dynamic> v, Map<String, dynamic> p,
      Map<String, dynamic> a, Widget mapButton, String nearbyName) {
    // A "new" Location Claude suggested may have been created since it
    // answered (Jonathan, 27 Nov 2026: "its saying create CBD but CBD is
    // already created"): then it is offered as the existing one.
    final regionId = '${p['region_id'] ?? a['region_id'] ?? ''}';
    Map<String, dynamic> settle(Map<String, dynamic> o) {
      if (o['kind'] != 'new') return o;
      final want = '${o['name'] ?? ''}'.trim().toLowerCase();
      final hit = _locations
          .where((l) =>
              '${l['region_id']}' == regionId &&
              '${l['name'] ?? ''}'.trim().toLowerCase() == want)
          .firstOrNull;
      if (hit == null) return o;
      return {...o, 'kind': 'existing', 'location_id': hit['id'],
        'name': hit['name']};
    }
    final options = [
      for (final o in (a['options'] as List? ?? const []))
        if (o is Map) settle(Map<String, dynamic>.from(o)),
    ];
    final note = '${a['note'] ?? ''}'.trim();
    final current = '${p['location'] ?? ''}'.trim().toLowerCase();
    final first = options.isEmpty ? null : options.first;
    final firstName = '${first?['name'] ?? ''}'.trim();
    final agreesWithPage =
        first != null && current.isNotEmpty && firstName.toLowerCase() == current;
    final nearbyAgrees = first != null &&
        nearbyName.isNotEmpty &&
        nearbyName.toLowerCase() == firstName.toLowerCase();
    const body = TextStyle(fontSize: 12.5, height: 1.4, color: Brand.logoNavy);
    String title;
    if (first == null) {
      title = 'Claude: no Location fits, the Region page alone';
    } else {
      final conf = '${first['confidence'] ?? ''}';
      title = [
        agreesWithPage ? 'Claude agrees: $firstName' : 'Claude: $firstName',
        if (first['kind'] == 'new') '(new Location)',
        if (conf.isNotEmpty) '· $conf confidence',
      ].join(' ');
    }
    final why = first == null ? note : '${first['reason'] ?? ''}'.trim();
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 2, bottom: 6),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 2),
        decoration: BoxDecoration(
            color: Brand.logoTealTint, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 1, right: 6),
              child: Icon(Icons.auto_awesome_outlined,
                  size: 15, color: Brand.logoNavy),
            ),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Brand.logoNavy)),
            ),
          ]),
          if (why.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(why, style: body),
            ),
          if (nearbyAgrees && !agreesWithPage)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('The nearby listed places point the same way.',
                  style: body),
            ),
          Wrap(spacing: 2, children: [
            if (first == null)
              TextButton(
                  onPressed: () => _useClaude(v, a, null),
                  child: const Text('Use the Region page only'))
            else if (!agreesWithPage)
              TextButton(
                  onPressed: () => _useClaude(v, a, first),
                  child: Text(first['kind'] == 'new'
                      ? 'Create $firstName'
                      : 'Use $firstName')),
            for (final o in options.skip(1))
              TextButton(
                  onPressed: () => _useClaude(v, a, o),
                  child: Text('Or ${o['name']}'
                      '${o['kind'] == 'new' ? ' (new)' : ''}')),
            mapButton,
          ]),
        ]),
      ),
    ];
  }

  /// Under the Location line of a space in review: which Location is
  /// suggested and why, or why it was given the one it has, and the
  /// way to the map (migration 155).
  List<Widget> _locationHint(Map<String, dynamic> v, Map<String, dynamic> p) {
    final note = p['location_note'];
    final verdict = note is Map ? '${note['verdict'] ?? ''}' : '';
    final why = note is Map ? '${note['why'] ?? ''}'.trim() : '';
    final name = note is Map ? '${note['location'] ?? ''}'.trim() : '';
    final id = note is Map ? '${note['location_id'] ?? ''}'.trim() : '';
    final chosen = p['location_chosen'] == true;
    final suggested = !chosen &&
        p['location'] == null &&
        verdict == 'suggest' &&
        id.isNotEmpty &&
        name.isNotEmpty;
    final mapButton = TextButton.icon(
        onPressed: () => _openNearby(v),
        icon: const Icon(Icons.map_outlined, size: 16),
        label: const Text('Nearby spaces on a map'));
    // Claude's answer, asked by itself (migration 362), stands in for
    // the nearby-places suggestion: it is the one Jonathan trusts.
    final claude = chosen ? null : _claudeFor(v, p);
    if (claude != null) return _claudeHint(v, p, claude, mapButton, name);
    final asking = !chosen && _claudeWaiting.contains('${v['id']}');
    final askingLine = Padding(
      padding: const EdgeInsets.only(left: 26, bottom: 2),
      child: Text('Asking Claude about the Location. Its answer shows here '
          'in a minute or two.',
          style: const TextStyle(
              fontSize: 12, height: 1.4, color: Brand.inkMuted)),
    );
    if (!suggested) {
      return [
        if (asking) askingLine,
        if (!chosen && why.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 26, bottom: 2),
            child: Text(why,
                style: const TextStyle(
                    fontSize: 12, height: 1.4, color: Brand.inkMuted)),
          ),
        Padding(
          padding: const EdgeInsets.only(left: 14, bottom: 4),
          child: Align(alignment: Alignment.centerLeft, child: mapButton),
        ),
      ];
    }
    return [
      if (asking) askingLine,
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 2, bottom: 6),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 2),
        decoration: BoxDecoration(
            color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Suggested Location: $name',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Brand.goldTextDark)),
          if (why.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(why,
                  style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Brand.goldTextDark)),
            ),
          Wrap(spacing: 2, children: [
            TextButton(
                onPressed: () => _applyLocation(v, {'id': id, 'name': name}),
                child: Text('Use $name')),
            mapButton,
          ]),
        ]),
      ),
    ];
  }

  Future<void> _copy(String text, String toast) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(toast), duration: const Duration(seconds: 2)));
  }

  /// The log line under a directory page in the Sitemap tab: where it
  /// is, when it was set up, and whether Nomad Maps made it or it was
  /// made by hand in Webflow.
  String _logLine(Map<String, dynamic> row, String where) {
    final bits = <String>[];
    if (where.trim().isNotEmpty) bits.add(where.trim());
    final seen = DateTime.tryParse('${row['first_seen_at'] ?? ''}');
    if (seen != null) {
      final d = seen.toLocal();
      final fmt = DateFormat(
          d.year == DateTime.now().year ? 'd MMM' : 'd MMM yyyy');
      bits.add('set up ${fmt.format(d)}');
    }
    bits.add(row['source'] == 'app'
        ? 'from Nomad Maps'
        : 'made in Webflow');
    return bits.join('  ·  ');
  }

  // ------------------------------------------------------------ helpers

  static Map<String, dynamic> _prepared(Map<String, dynamic> v) =>
      Map<String, dynamic>.from(v['website_prepared'] as Map? ?? {});

  static String _slugify(String s) {
    // Apostrophes vanish rather than become hyphens (d'Arno -> darno),
    // as everywhere on the site.
    var x = s.trim().toLowerCase().replaceAll(RegExp("['\u2019\u2018`]"), '');
    const folds = {
      'å': 'a', 'ä': 'a', 'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a',
      'ö': 'o', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o',
      'ü': 'u', 'ú': 'u', 'ù': 'u', 'û': 'u', 'é': 'e', 'è': 'e',
      'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ç': 'c', 'ñ': 'n', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe',
    };
    folds.forEach((k, val) => x = x.replaceAll(k, val));
    x = x.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    x = x.replaceAll(RegExp(r'-{2,}'), '-');
    return x.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  /// Local spellings the app may hold for a city that has an English
  /// Region name on the site. Same list as the nightly sync.
  static const _cityAliases = {
    'kobenhavn': 'copenhagen', 'wien': 'vienna', 'munchen': 'munich',
    'lisboa': 'lisbon', 'firenze': 'florence', 'roma': 'rome',
    'milano': 'milan', 'napoli': 'naples', 'torino': 'turin',
    'venezia': 'venice', 'praha': 'prague', 'warszawa': 'warsaw',
    'athina': 'athens', 'sevilla': 'seville', 'koln': 'cologne',
    'bruxelles': 'brussels', 'brussel': 'brussels', 'antwerpen': 'antwerp',
    'den haag': 'the hague', 'geneve': 'geneva', 'goteborg': 'gothenburg',
    'bucuresti': 'bucharest', 'beograd': 'belgrade',
    'ho chi minh city': 'saigon',
  };

  static String _norm(String? x) {
    var n = _slugify(x ?? '').replaceAll('-', ' ');
    return _cityAliases[n] ?? n;
  }

  /// The Region the founder chose, else the sync's guess if there is
  /// one, else the app's own best match of city or neighbourhood
  /// against the site's Regions. Null when nothing matches: the space
  /// cannot go to the site until a Region is picked.
  Map<String, dynamic>? _regionFor(Map<String, dynamic> v) {
    final wantR = v['website_new_region'];
    if (wantR != null && '$wantR'.trim().isNotEmpty) return null;
    final chosen = v['website_region_override'];
    if (chosen != null) {
      for (final r in _regions) {
        if (r['id'] == chosen || _norm(r['name']) == _norm(chosen)) return r;
      }
    }
    final p = _prepared(v);
    if (p['region_id'] != null) {
      for (final r in _regions) {
        if (r['id'] == p['region_id']) return r;
      }
    }
    final names = [v['neighbourhood'], v['city']]
        .whereType<String>()
        .map(_norm)
        .where((n) => n.isNotEmpty)
        .toList();
    for (final n in names) {
      for (final r in _regions) {
        if (_norm(r['name']) == n) return r;
      }
    }
    for (final n in names) {
      if (n.length < 4) continue;
      for (final r in _regions) {
        final rn = _norm(r['name']);
        if (rn.contains(n) || n.contains(rn)) return r;
      }
    }
    return null;
  }

  /// "Region 'Mafra'" or "Location 'Saldanha'" while the founder waits
  /// for it to be created in Webflow; null otherwise.
  static String? _awaiting(Map<String, dynamic> v) {
    final r = v['website_new_region'];
    if (r != null && '$r'.trim().isNotEmpty) return "Region '$r'";
    final l = v['website_new_location'];
    if (l != null && '$l'.trim().isNotEmpty) return "Location '$l'";
    return null;
  }

  /// Google's own neighbourhood or district words for the place, most
  /// specific first, from the cached address parts.
  static List<String> _googleAreas(Map<String, dynamic> v) {
    final comps = v['address_components'];
    if (comps is! List) return const [];
    const wanted = [
      'neighborhood', 'sublocality_level_1', 'sublocality',
      'administrative_area_level_3', 'locality'
    ];
    final out = <String>[];
    for (final w in wanted) {
      for (final c in comps) {
        if (c is Map && (c['types'] as List?)?.contains(w) == true) {
          final n = c['longText'] ?? c['shortText'];
          if (n != null && !out.contains('$n')) out.add('$n');
        }
      }
    }
    return out;
  }

  /// Best Location guess inside a Region: exact name match against
  /// what Google or the nomad wrote, else a contains match, else null.
  Map<String, dynamic>? _locationGuess(
      Map<String, dynamic> v, String? regionId) {
    if (regionId == null) return null;
    final inRegion =
        _locations.where((l) => l['region_id'] == regionId).toList();
    final hints = [v['neighbourhood'], ..._googleAreas(v), v['city']]
        .whereType<String>()
        .map(_norm)
        .where((n) => n.isNotEmpty)
        .toList();
    for (final h in hints) {
      for (final l in inRegion) {
        if (_norm(l['name']) == h) return l;
      }
    }
    for (final h in hints) {
      if (h.length < 4) continue;
      for (final l in inRegion) {
        final n = _norm(l['name']);
        if (n.contains(h) || h.contains(n)) return l;
      }
    }
    return null;
  }

  /// What the slug will be, before the sync confirms it (the sync
  /// only adds -2, -3 if the exact slug is already taken).
  /// House rule: country-region-name, e.g. portugal-lisbon-lacs-anjos.
  String _slugPreview(Map<String, dynamic> v, Map<String, dynamic> region) {
    final typed = v['website_slug_override'];
    if (typed != null && '$typed'.isNotEmpty) return '$typed';
    final country = _countryOf(v) ?? region['country'] ?? '';
    return _pageSlug('$country', '${region['name'] ?? ''}', '${v['name'] ?? ''}');
  }

  // Same rule as the nightly sync (page_slug in webflow_sync.py):
  // the name before any tagline ("Arvian Workspaces - Virtual Office
  // & Coworking Space in Mansarovar, Jaipur" -> arvian-workspaces),
  // the Region left off the end when the name repeats it, and the
  // name trimmed word by word until the slug is 60 characters or less.
  static const _slugMax = 60;
  static const _nameCuts = [
    ' - ', ' \u2013 ', ' \u2014 ', ' | ', ' \u00b7 ', ': '
  ];

  static String _pageSlug(String country, String region, String name) {
    var n = name.trim();
    for (final cut in _nameCuts) {
      final head = n.split(cut).first.trim();
      if (head.isNotEmpty && _slugify(head).isNotEmpty) n = head;
    }
    final r = _slugify(region);
    var s = _slugify(n);
    if (r.isNotEmpty && s.endsWith('-$r')) {
      s = s.substring(0, s.length - r.length - 1);
    }
    final prefix =
        [_slugify(country), r].where((x) => x.isNotEmpty).join('-');
    final words = s.split('-');
    while (words.length > 1 &&
        prefix.length + 1 + words.join('-').length > _slugMax) {
      words.removeLast();
    }
    return [prefix, words.join('-')].where((x) => x.isNotEmpty).join('-');
  }

  /// An amber line under a slug longer than _slugMax: shorten it
  /// before approving, as the address is fixed after that.
  Widget _longSlugNote(String? slug) {
    if (slug == null || slug.length <= _slugMax) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
          'Long slug (${slug.length} characters). Tap it and shorten it '
          'to the space\'s name before approving; aim for $_slugMax or '
          'fewer.',
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFFB45309))),
    );
  }

  /// Inbox groups, in the order they are worth working through.
  ({
    List<Map<String, dynamic>> ready,
    List<Map<String, dynamic>> needsRegion,
    List<Map<String, dynamic>> preparing,
    List<Map<String, dynamic>> fresh,
  }) _groups() {
    final ready = <Map<String, dynamic>>[];
    final needsRegion = <Map<String, dynamic>>[];
    final preparing = <Map<String, dynamic>>[];
    final fresh = <Map<String, dynamic>>[];
    for (final v in _inbox ?? const <Map<String, dynamic>>[]) {
      if (v['website_status'] == 'queued') {
        if (v['website_approved_at'] != null) continue; // shown in Drafts
        final p = _prepared(v);
        if (_awaiting(v) != null) {
          // A Location or Region asked for from the app is created by
          // the next run, a minute or two: shown as on its way under
          // Queued, not as Blocked (Jonathan, 27 Nov 2026: "can we do
          // loading on new locations and regions").
          preparing.add(v);
        } else if (p.isEmpty) {
          // Not prepared yet: still show straight away whether a
          // Region is known, since without one nothing can happen.
          if (_regionFor(v) == null) {
            needsRegion.add(v);
          } else {
            preparing.add(v);
          }
        } else if (p['error'] != null) {
          needsRegion.add(v);
        } else {
          ready.add(v);
        }
      } else {
        fresh.add(v);
      }
    }
    return (
      ready: ready,
      needsRegion: needsRegion,
      preparing: preparing,
      fresh: fresh
    );
  }

  int get _inboxCount {
    final g = _groups();
    return g.ready.length + g.needsRegion.length + g.fresh.length;
  }

  List<Map<String, dynamic>> get _approvedTonight => (_inbox ?? const <Map<String, dynamic>>[])
      .where((v) =>
          v['website_status'] == 'queued' && v['website_approved_at'] != null)
      .toList();

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // A laptop has the room for a menu down the left, as in most
    // members' areas (Jonathan, 6 Oct 2026): the tools that sat behind
    // the two buttons at the top right are always in sight, the ones
    // seldom used at the bottom. A phone keeps the two buttons.
    final wide = MediaQuery.sizeOf(context).width >= _menuFrom;
    // Keyed, so that widening or narrowing the window moves the
    // control centre beside the menu (or back) as it is, without
    // starting it afresh.
    // Page upgrades (20 Oct 2026) takes the control centre's place
    // beside the menu: it shares its lists and keeps them up to date.
    final centre = KeyedSubtree(
        key: _centreKey,
        child: _upgradesOpen
            ? _upgradesHub(wide)
            : _homeOpen
                ? _homeScreen(wide)
                : _centre(wide));
    final current = _upgradesOpen ? 'upgrades' : (_homeOpen ? 'home' : null);
    return wide ? _besideMenu(current, centre) : _withBar(current, centre);
  }

  final _centreKey = GlobalKey();

  /// The menu down the left is shown from this width.
  static const double _menuFrom = 1000;

  /// A screen with the menu down its left; [current] is the tool shown
  /// (null: the control centre), so the menu can mark where you are.
  Widget _besideMenu(String? current, Widget screen) => CallbackShortcuts(
        // Ctrl+K (Cmd+K on a Mac) opens the search from any tool.
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _openSearch,
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
              _openSearch,
        },
        child: FocusScope(
          autofocus: true,
          child: Material(
            color: Brand.surface,
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sideMenu(current),
                  // The search across the top, in the middle, above
                  // every screen (Jonathan, 3 Nov 2026: "not
                  // immediately obvious ... should be top middle").
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 60,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: const BoxDecoration(
                                color: Brand.surface,
                                border: Border(
                                    bottom: BorderSide(color: Brand.border))),
                            child: Center(child: _topSearch()),
                          ),
                          Expanded(child: screen),
                        ]),
                  ),
                ]),
          ),
        ),
      );

  /// The menu item a tool lives under (Jonathan, 8 Nov 2026: fewer
  /// places, tools inside the one they belong to).
  static String? _groupOf(String? k) => switch (k) {
        'claimplan' || 'sequences' || 'outreach' => 'outreach',
        'owneractivity' || 'ownerflow' || 'owners' => 'owners',
        'feedback' || 'chats' => 'chats',
        _ => k,
      };

  /// The tools of the team menu, by their key. Outreach, Owners and
  /// Chats are tabs in one place each; the old keys open their tab.
  Widget _toolScreen(String k, {String? query}) => switch (k) {
        'analytics' => const AdminAnalyticsScreen(),
        'users' => const AdminUsersScreen(),
        'pricing' => const AdminPricingScreen(),
        'outreach' || 'claimplan' || 'sequences' => ToolGroupScreen(
            initial: switch (k) {
              'sequences' => 2,
              // Something waiting behind the number beside Outreach:
              // straight to Cards, whose To do says what it is
              // (Jonathan, 10 Nov 2026: "I can't work out what the 1
              // is").
              'outreach' => query != null || _menuCount('outreach').$1 > 0 ? 1 : 0,
              _ => 0,
            },
            tabs: [
              ('Plan', (_) => const AdminClaimPlanScreen()),
              ('Cards', (_) => AdminOutreachScreen(initialQuery: query)),
              ('Sequences', (_) => const AdminSequencesScreen()),
            ]),
        'chats' || 'feedback' => ToolGroupScreen(
            initial: k == 'feedback' ? 1 : 0,
            tabs: [
              ('Owners', (_) => const AdminChatsScreen()),
              ('Feedback inbox', (_) => const FeedbackInboxScreen()),
            ]),
        'owners' || 'owneractivity' || 'ownerflow' => ToolGroupScreen(
            initial: k == 'ownerflow' ? 1 : 0,
            tabs: [
              ('Activity', (_) => const AdminOwnerActivityScreen()),
              ('Flow', (_) => const AdminOwnerFlowScreen()),
              ('What they tell us', (_) => const OwnerInsightsScreen()),
            ]),
        'spaces' => const AdminSpacesScreen(),
        'upgrades' => const AdminUpgradesScreen(),
        'prices' => const AdminPricesScreen(),
        'review' => const AdminScreen(),
        _ => const FeedbackInboxScreen(),
      };

  /// From the menu down the left: the control centre (null) or a
  /// tool. Whatever tool was open is closed first, so the menu always
  /// swaps one screen for another and Back leads to the control
  /// centre. The tool keeps the menu beside it; the pages a tool
  /// opens itself (one page's review, one space's prices) take the
  /// whole screen as before.
  void _showTool(String? k, {String? query}) {
    // The control centre has gone (signed out in another tab, say)
    // while a tool's menu was still on screen.
    if (!mounted) return;
    final nav = Navigator.of(context);
    final home = ModalRoute.of(context);
    if (home != null) nav.popUntil((r) => r == home || r.isFirst);
    // Home (Jonathan, 9 Nov 2026), which took Today's place: an old
    // link to Today opens Home.
    if (k == null || k == 'today' || k == 'home') {
      setState(() {
        _upgradesOpen = false;
        _homeOpen = k != null;
      });
      _markAddress(null);
      _loadNextUp();
      if (k != null) _loadHome();
      return;
    }
    if (k == 'upgrades' || k == 'prices') {
      // Price check is a part of Quality (21 Oct 2026).
      _showUpgrades(k == 'prices' ? 'prices' : null);
      return;
    }
    _markAddress(k);
    // Keyed, so the tool is not started afresh when the window is
    // widened or narrowed past the width where the menu appears.
    final toolKey = GlobalKey();
    nav
        .push(PageRouteBuilder<void>(
          // no slide: the screen beside the menu just changes
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (ctx, _, __) {
            final tool = KeyedSubtree(
                key: toolKey, child: _toolScreen(k, query: query));
            return MediaQuery.sizeOf(ctx).width >= _menuFrom
                ? _besideMenu(_groupOf(k), tool)
                : _withBar(_groupOf(k), tool);
          },
        ))
        // back at the control centre: a Go given in a tool changes
        // what is next
        .then((_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        _markAddress(_upgradesOpen
            ? (_upgradesPart == 'prices' ? 'prices' : 'upgrades')
            : null);
      }
      _loadNextUp();
      // back on Home: its numbers may have moved
      if (_homeOpen) _loadHome();
    });
  }

  /// Rung whenever a number beside the menu may have changed. The
  /// menu beside an open tool is drawn by the tool's own screen, which
  /// does not redraw when the control centre does: it listens here.
  final ValueNotifier<int> _menuBell = ValueNotifier<int>(0);

  /// The less used tools under More, opened by hand (kept while the
  /// control centre is open).
  bool _moreOpen = false;

  /// Messages from owners nobody has opened (migration 161): the
  /// number beside Chats. Read whenever "Next up" is.
  int _chatsUnread = 0;

  /// What the number beside Outreach is made of (migration 296).
  Map<String, dynamic>? _outreachParts;
  // Owner requests not answered yet (Owner activity, migration 283).
  int _wishesNew = 0;
  void _ringMenu() => _menuBell.value++;

  /// When the tools' numbers were last read because the pointer came
  /// to the menu (at most every fifteen seconds).
  DateTime? _menuReadAt;
  void _menuPointed() {
    if (!mounted) return;
    final now = DateTime.now();
    final last = _menuReadAt;
    if (last != null && now.difference(last) < const Duration(seconds: 15)) {
      return;
    }
    _menuReadAt = now;
    _loadNextUp();
  }

  /// Everything the To do line counts: what waits in the control
  /// centre itself. Suggestions from visitors and closed places wait
  /// in Page upgrades, and are counted there.
  int get _todoCount {
    final g = _groups();
    return _passOn.length +
        _held.length +
        _orders.length +
        _ownerDrafts.length +
        g.ready.length +
        g.needsRegion.length +
        g.fresh.length +
        _drafts.length +
        _approvedTonight.length +
        _sitemapCount;
  }

  /// What is open behind a menu item (Jonathan, 6 Oct 2026), and what
  /// the number means in words. Zero: no number is shown.
  (int, String) _menuCount(String key) {
    int part(String k, [String f = 'n']) {
      final p = _nextUp?[k];
      return p is Map ? ((p[f] as num?)?.toInt() ?? 0) : 0;
    }

    return switch (key) {
      'home' => (
          _inbox == null || !_nextUpRead ? 0 : _homeWaiting(),
          'waiting on you: the red-dot lines at the top of Home'
        ),
      'centre' => (_todoCount, 'waiting in Pages (its To do line)'),
      'upgrades' => (
          _updates.length + _closed.length + part('drafts') + part('prices'),
          'waiting in Quality: suggestions from visitors, closed '
              'places to check, and drafts and price changes waiting for '
              'your Go'
        ),
      'prices' => (
          part('prices'),
          'price changes waiting for your Go, or needing a look'
        ),
      // The tooltip names the parts with their numbers (Jonathan,
      // 9 Nov 2026: "the same with the 12 for outreach. i need to be
      // able to easily see").
      'outreach' => (part('menu', 'outreach'), _outreachMeaning()),
      'review' => (
          part('menu', 'review'),
          'submissions and photos waiting to be checked'
        ),
      'feedback' => (part('menu', 'feedback'), 'messages not marked done'),
      'chats' => (
          _chatsUnread,
          'messages from owners that nobody has opened yet'
        ),
      'owneractivity' || 'owners' => (
          _wishesNew,
          'things owners asked for that nobody has answered yet'
        ),
      _ => (0, ''),
    };
  }

  /// The number beside Outreach in words, part by part, when the parts
  /// are known: "to do in Outreach: 2 spaces wrote back and wait for
  /// your answer · 1 looked at claiming or made an account".
  String _outreachMeaning() {
    const general = 'to do in Outreach: spaces that wrote back and wait '
        'for your answer, follow-ups that have come due, and spaces that '
        'looked at claiming or made an account in the last 2 weeks';
    final p = _outreachParts;
    final m = _nextUp?['menu'];
    final total = m is Map ? ((m['outreach'] as num?)?.toInt() ?? 0) : 0;
    if (p == null) return general;
    final replied = (p['replied'] as num?)?.toInt() ?? 0;
    final followUp = (p['follow_up'] as num?)?.toInt() ?? 0;
    final looked = total - replied - followUp;
    if (looked < 0) return general;
    String n(int k, String one, String many) => '$k ${k == 1 ? one : many}';
    String who(String k) {
      final l = (p[k] as List?)?.map((e) => '$e').toList() ?? const <String>[];
      return l.isEmpty ? '' : ' (${l.join(', ')})';
    }
    return 'to do in Outreach (open Outreach, then To do):\n'
        '• ${n(replied, 'space wrote', 'spaces wrote')} back and '
        '${replied == 1 ? 'waits' : 'wait'} for your answer${who('replied_names')}\n'
        '• ${n(followUp, 'follow-up has', 'follow-ups have')} come due'
        '${who('follow_up_names')}\n'
        '• ${n(looked, 'space', 'spaces')} looked at claiming or made an '
        'account (last 2 weeks)';
  }

  /// The menu down the left on a wide screen: the control centre and
  /// the tools used every day on top, what makes new pages on
  /// nomadwise.io in the middle, the tools seldom used at the bottom.
  Widget _sideMenu(String? current) => !mounted
      // the control centre has gone (signed out elsewhere) while a
      // tool's menu is still on screen: draw it, listen to nothing
      ? _sideMenuNow(current)
      : MouseRegion(
          onEnter: (_) => _menuPointed(),
          child: ValueListenableBuilder<int>(
              valueListenable: _menuBell,
              builder: (context, _, __) => _sideMenuNow(current)),
        );

  Widget _sideMenuNow(String? current) {
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
          child: Text(text,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: Brand.inkMuted)),
        );
    Widget item(IconData icon, String label, VoidCallback onTap,
        {bool on = false, bool quiet = false, String? countOf, Widget? trailing}) {
      final (count, meaning) =
          countOf == null ? (0, '') : _menuCount(countOf);
      final color = on
          ? Brand.accent
          : quiet
              ? Brand.inkMuted
              : Brand.ink;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: on ? Brand.accentTint : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: 10, vertical: quiet ? 7 : 9),
              child: Row(children: [
                Icon(icon, size: quiet ? 17 : 19, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: quiet ? 13 : 14,
                          fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                          color: color)),
                ),
                // How many are open behind it; nothing when none are.
                // Green, not the red of the item you are on: a number
                // is work waiting, not something wrong (Jonathan,
                // 7 Oct 2026: "these should be green", "the numbers").
                if (count > 0)
                  Tooltip(
                    message: '$count $meaning',
                    child: Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 1.5),
                      decoration: BoxDecoration(
                          color: on
                              ? Brand.success
                              : quiet
                                  ? Brand.field
                                  : Brand.successTint,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text(count > 999 ? '999+' : '$count',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: on
                                  ? Colors.white
                                  : quiet
                                      ? Brand.inkSecondary
                                      : Brand.success)),
                    ),
                  ),
                if (trailing != null) trailing,
              ]),
            ),
          ),
        ),
      );
    }

    Widget tool(String key, IconData icon, String label,
            {bool quiet = false}) =>
        item(icon, label, () {
          if (current != key) _showTool(key);
        }, on: current == key, quiet: quiet, countOf: key);

    final top = <Widget>[
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 18, 12, 10),
        child: Text('Nomadwise',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      // Home first: where we stand and what you could do (Jonathan,
      // 9 Nov 2026: "i dont think we should have today"). Pages is the
      // control centre's lists, mostly the pages on their way.
      item(Icons.home_outlined, 'Home', () => _showTool('home'),
          on: current == 'home', countOf: 'home'),
      // Six places, each tool inside the one it belongs to (Jonathan,
      // 8 Nov 2026, "reduce the potential for it to become
      // overwhelming"): Spaces (one overview per space, migration 285),
      // Outreach (Plan, Cards, Sequences), Chats (owners' chats and the
      // Feedback inbox), Quality (with Price check), Owners (Activity,
      // Flow, What they tell us).
      tool('spaces', Icons.storefront_outlined, 'Spaces'),
      item(Icons.article_outlined, 'Pages', () => _showTool(null),
          on: current == null, countOf: 'centre'),
      tool('outreach', Icons.mail_outline, 'Outreach'),
      tool('chats', Icons.forum_outlined, 'Chats'),
      tool('upgrades', Icons.auto_fix_high_outlined, 'Quality'),
      tool('owners', Icons.groups_outlined, 'Owners'),
      // Creating Country, City and Area pages moved to the Create
      // button at the top right of the control centre (Jonathan,
      // 22 Oct 2026: needed only from there, now and then).
    ];
    // Seldom used (Jonathan, 6 Oct 2026): folded away under More
    // (8 Nov 2026), open when one of them is the screen showing.
    final lessUsed = <Widget>[
      tool('analytics', Icons.insights_outlined, 'Analytics', quiet: true),
      tool('users', Icons.people_outline, 'Users', quiet: true),
      tool('pricing', Icons.payments_outlined, 'Pricing', quiet: true),
      tool('review', Icons.rate_review_outlined, 'Review submissions',
          quiet: true),
      if (widget.standalone)
        item(Icons.map_outlined, 'Open the map', () => _openTool('map'),
            quiet: true),
    ];
    final moreHere = const {'analytics', 'users', 'pricing', 'review'}.contains(current);
    final bottom = <Widget>[
      StatefulBuilder(builder: (context, setMore) {
        final open = _moreOpen || moreHere;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          item(Icons.more_horiz, 'More', () => setMore(() => _moreOpen = !_moreOpen),
              quiet: true,
              trailing: Icon(open ? Icons.expand_less : Icons.expand_more,
                  size: 18, color: Brand.inkMuted)),
          if (open) ...lessUsed,
        ]);
      }),
      const SizedBox(height: 10),
    ];
    return Container(
      width: 232,
      decoration: const BoxDecoration(
          color: Brand.surface,
          border: Border(right: BorderSide(color: Brand.border))),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => box.maxHeight < 640
              // A short window: one list, so nothing is cut off.
              ? ListView(children: [...top, ...bottom])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      Expanded(child: ListView(children: top)),
                      const Divider(height: 1, color: Brand.border),
                      ...bottom,
                    ]),
        ),
      ),
    );
  }

  /// On a phone: the tools along the bottom, as in most apps (Jonathan,
  /// 8 Nov 2026: "how it's like the menu bar of like all the different
  /// options"). Home, Spaces, Outreach, Chats and More; hidden while
  /// the keyboard is up.
  Widget _withBar(String? current, Widget screen) => Builder(builder: (context) {
        if (MediaQuery.viewInsetsOf(context).bottom > 0) return screen;
        return Material(
          color: Brand.surface,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
                child: MediaQuery.removePadding(
                    context: context, removeBottom: true, child: screen)),
            !mounted
                ? _phoneBar(current)
                : ValueListenableBuilder<int>(
                    valueListenable: _menuBell,
                    builder: (context, _, __) => _phoneBar(current)),
          ]),
        );
      });

  Widget _phoneBar(String? current) {
    final inMore = !const {'home', 'spaces', 'outreach', 'chats'}.contains(current);
    Widget badge(int n) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
              color: Brand.success, borderRadius: BorderRadius.circular(9)),
          child: Text(n > 99 ? '99+' : '$n',
              style: const TextStyle(
                  color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
        );
    Widget tab(String? key, IconData icon, String label,
        {int count = 0, String meaning = '', VoidCallback? onTap}) {
      final on = key == null ? inMore : current == key;
      final color = on ? Brand.red : Brand.inkSecondary;
      // Press and hold a tab with a number: what the number is made of
      // (Jonathan, 9 Nov 2026).
      Widget held(Widget child) => count > 0 && meaning.isNotEmpty
          ? Tooltip(
              message: '$count $meaning',
              triggerMode: TooltipTriggerMode.longPress,
              child: child)
          : child;
      return Expanded(
        child: held(Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: onTap ??
                () {
                  if (current != key) _showTool(key);
                },
            child: SizedBox(
              height: 60,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stack(clipBehavior: Clip.none, children: [
                  Icon(icon, size: 24, color: color),
                  if (count > 0) Positioned(right: -14, top: -6, child: badge(count)),
                ]),
                const SizedBox(height: 3),
                Text(label,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                        color: color)),
              ]),
            ),
          ),
        )),
      );
    }

    final moreCount = _menuCount('upgrades').$1 + _menuCount('owners').$1;
    return Container(
      decoration: const BoxDecoration(
          color: Brand.surface,
          border: Border(top: BorderSide(color: Brand.border))),
      child: SafeArea(
        top: false,
        child: Row(children: [
          tab('home', Icons.home_outlined, 'Home',
              count: _menuCount('home').$1, meaning: _menuCount('home').$2),
          tab('spaces', Icons.storefront_outlined, 'Spaces'),
          tab('outreach', Icons.mail_outline, 'Outreach',
              count: _menuCount('outreach').$1,
              meaning: _menuCount('outreach').$2),
          tab('chats', Icons.forum_outlined, 'Chats',
              count: _menuCount('chats').$1, meaning: _menuCount('chats').$2),
          tab(null, Icons.more_horiz, 'More',
              count: moreCount, onTap: () => _phoneMore(current)),
        ]),
      ),
    );
  }

  /// Pages > Coliving > Market or Visitors, in one tap from the phone's
  /// More.
  void _openColiving(String stage) {
    setState(() {
      _oneByOne = false;
      _bulk = '';
      _kind = 'coliving';
      _groupKey = _colKey(stage);
    });
    if (_tabScroll.hasClients) _tabScroll.jumpTo(0);
    _showTool(null);
  }

  /// More, on a phone: slides up from the bottom. Quality and Owners
  /// first, the less used tools under them.
  void _phoneMore(String? current) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Brand.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        Widget row(String? key, IconData icon, String label,
            {String? sub, int count = 0, bool quiet = false, VoidCallback? go}) {
          return ListTile(
            minTileHeight: quiet ? 46 : 54,
            leading: Icon(icon, color: quiet ? Brand.inkSecondary : Brand.ink),
            title: Text(label,
                style: TextStyle(
                    fontSize: quiet ? 15 : 16,
                    fontWeight: quiet ? FontWeight.w500 : FontWeight.w600,
                    color: quiet ? Brand.inkSecondary : Brand.ink)),
            subtitle: sub == null
                ? null
                : Text(sub, style: const TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            trailing: count > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
                    decoration: BoxDecoration(
                        color: Brand.successTint, borderRadius: BorderRadius.circular(10)),
                    child: Text('$count',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800, color: Brand.success)))
                : null,
            onTap: () {
              Navigator.pop(ctx);
              if (go != null) {
                go();
              } else if (key == 'map') {
                _openTool('map');
              } else if (key != current) {
                _showTool(key);
              }
            },
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              row(null, Icons.article_outlined, 'Pages',
                  sub: 'New pages, owners\' changes, enquiries',
                  count: _menuCount('centre').$1),
              row('upgrades', Icons.auto_fix_high_outlined, 'Quality',
                  count: _menuCount('upgrades').$1),
              row('owners', Icons.groups_outlined, 'Owners',
                  sub: 'Activity · Flow · What they tell us',
                  count: _menuCount('owners').$1),
              // Straight there: on a phone it was four taps down
              // (Jonathan, 24 Dec 2026: "I cant see coliving market").
              row('market', Icons.leaderboard_outlined, 'Coliving market',
                  sub: 'Where we stand, and your decisions',
                  count: _colCounts['market'] ?? 0,
                  go: () => _openColiving('market')),
              row('visitors', Icons.visibility_outlined, 'Coliving visitors',
                  sub: 'Who came, and what they did',
                  go: () => _openColiving('visitors')),
              const Divider(height: 16, indent: 16, endIndent: 16, color: Brand.hairline),
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 2),
                  child: Text('LESS USED',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6,
                          color: Brand.inkMuted)),
                ),
              ),
              row('analytics', Icons.insights_outlined, 'Analytics', quiet: true),
              row('users', Icons.people_outline, 'Users', quiet: true),
              row('pricing', Icons.payments_outlined, 'Pricing', quiet: true),
              row('review', Icons.rate_review_outlined, 'Review submissions', quiet: true),
              if (widget.standalone)
                row('map', Icons.map_outlined, 'Open the map', quiet: true),
              const SizedBox(height: 8),
            ]),
          ),
        );
      },
    );
  }

  /// The control centre itself. [wide]: the menu down the left carries
  /// the tools, so the two menu buttons at the top right are left out.
  Widget _centre(bool wide) {
    final inbox = _inbox;
    return Scaffold(
      appBar: AppBar(
        // What is waiting now shows in the To do line below, so the
        // title stays short enough for a phone beside the buttons.
        title: const Text('Pages'),
        actions: [
          IconButton(
              tooltip: 'Search spaces, owners and claims',
              onPressed: _openSearch,
              icon: const Icon(Icons.search)),
          const HealthButton(),
          // The team's other screens: on a phone, the bar along the
          // bottom (Home, Spaces, Outreach, Chats, More; Jonathan,
          // 8 Nov 2026); on a wide screen, the menu down the left.
          // The site's taxonomy, made from here: a Region (city page) or
          // a Location (neighbourhood page), built and published by the
          // sync within a minute or two, then in every picker.
          // On every screen size since 22 Oct 2026 (it left the menu
          // down the left): a labelled button on a laptop.
          PopupMenuButton<String>(
            tooltip: 'Create on nomadwise.io',
            icon: wide ? null : const Icon(Icons.add_location_alt_outlined),
            onSelected: (k) => k == 'region'
                ? _newRegion()
                : k == 'location'
                    ? _newLocation()
                    : k == 'country'
                        ? _newCountry()
                        : _refreshFromWebflow(),
            child: wide
                ? Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Brand.border)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_location_alt_outlined,
                          size: 18, color: Brand.ink),
                      SizedBox(width: 6),
                      Text('Create',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Brand.ink)),
                      Icon(Icons.arrow_drop_down, size: 20, color: Brand.ink),
                    ]),
                  )
                : null,
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'country',
                  child: Text('Create a Country (country page)')),
              PopupMenuItem(
                  value: 'region', child: Text('Create a Region (city page)')),
              PopupMenuItem(
                  value: 'location', child: Text('Create a Location (area page)')),
              PopupMenuDivider(),
              PopupMenuItem(
                  value: 'refresh',
                  child: Text('Refresh Regions and Locations from Webflow')),
            ],
          ),
        ],
      ),
      body: inbox == null && _error == null
          ? const Center(child: CircularProgressIndicator(color: Brand.red))
          : _error != null
              ? _errorView()
              : SelectionArea(child: _wrap()),
    );
  }

  /// Where a space sits in the control centre, for "Show in list".
  String? _groupOfSpace(String id) {
    bool has(List<Map<String, dynamic>> l, [String f = 'id']) =>
        l.any((x) => '${x[f]}' == id);
    final g = _groups();
    if (has(_held, 'venue_id') || has(_paid) || has(_freeOwned)) return 'paid';
    if (has(_ownerDrafts, 'venue_id')) return 'owner';
    if (has(g.ready)) return 'ready';
    if (has(g.needsRegion)) return 'region';
    if (has(g.preparing)) return 'preparing';
    if (has(g.fresh)) return 'fresh';
    if (has(_drafts) || has(_approvedTonight)) return 'drafts';
    if (has(_closed)) return 'closed';
    if (has(_hidden)) return 'hidden';
    if (has(_sitemap)) return 'sitemap';
    if (has(_sitemapHomes)) return 'col_sitemap';
    if (has(_released)) return 'released';
    return null;
  }

  static const _groupNames = {
    'paid': 'Owners',
    'enquiries': 'Enquiries',
    'owner': 'Owner changes',
    'candidates': 'Candidates',
    'coliving': 'Coliving',
    'fresh': 'New spaces',
    'preparing': 'Queued',
    'region': 'Blocked',
    'ready': 'Ready to approve',
    'drafts': 'In Webflow',
    'sitemap': 'Sitemap',
    'col_sitemap': 'Sitemap',
    'closed': 'Closed',
    'hidden': 'Not for the site',
    'released': 'Released',
  };

  static String _pageWords(String? status) => switch (status) {
        'released' => 'Page live',
        'published_hidden' => 'Page not in the sitemap yet',
        'queued' => 'Queued for a page',
        'removed' => 'Removed from the site',
        _ => 'No page yet',
      };

  /// The search box at the top of the menu down the left: always in
  /// view, whichever tool is open (Jonathan, 12 Oct 2026: "i don't have
  /// an easy search bar where I can search and access info about a
  /// listing").
  /// The search across the top of every screen beside the menu: wide,
  /// in the middle, saying what it finds.
  Widget _topSearch() => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Material(
          color: Brand.field,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _openSearch,
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Brand.border)),
              child: Row(children: [
                const Icon(Icons.search, size: 20, color: Brand.inkSecondary),
                const SizedBox(width: 10),
                const Expanded(
                    child: Text(
                        'Search any space, city, owner, email or claim',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14.5, color: Brand.inkSecondary))),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                      color: Brand.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: Brand.border)),
                  child: Text(
                      Theme.of(context).platform == TargetPlatform.macOS
                          ? '⌘K'
                          : 'Ctrl K',
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Brand.inkMuted)),
                ),
              ]),
            ),
          ),
        ),
      );

  /// Search across everything: spaces by name, city, page address or
  /// owner email, and claims by space, owner name or email. On a
  /// computer it opens as a panel in the middle of the screen, on a
  /// phone from the bottom. Each space shows how to reach it and a
  /// "Write to them" button, which opens Outreach on that space.
  bool _searchOpen = false;
  void _openSearch() {
    if (_searchOpen || !mounted) return;
    _searchOpen = true;
    final ctl = TextEditingController();
    Timer? debounce;
    var busy = false;
    var spaces = <Map<String, dynamic>>[];
    var claims = <Map<String, dynamic>>[];
    var searched = '';
    final wide = MediaQuery.sizeOf(context).width >= _menuFrom;

    final content = StatefulBuilder(builder: (ctx, setSheet) {
      Future<void> run(String q) async {
        if (q.trim().length < 2) {
          setSheet(() {
            spaces = [];
            claims = [];
            searched = '';
          });
          return;
        }
        setSheet(() => busy = true);
        final r = await _supabase.controlSearch(q);
        if (!ctx.mounted) return;
        setSheet(() {
          spaces = r.spaces;
          claims = r.claims;
          searched = q.trim();
          busy = false;
        });
      }

      void go(VoidCallback f) {
        Navigator.pop(ctx);
        f();
      }

      Widget pill(String text, Color fg, Color bg) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
                color: bg, borderRadius: BorderRadius.circular(8)),
            child: Text(text,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
          );

      Widget contactLine(IconData icon, String text, {String? url}) => Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(children: [
              Icon(icon, size: 14, color: Brand.inkMuted),
              const SizedBox(width: 6),
              Flexible(
                child: url == null
                    ? SelectableText(text,
                        style: const TextStyle(
                            fontSize: 12.5, color: Brand.ink))
                    : InkWell(
                        onTap: () => launchUrl(Uri.parse(url),
                            mode: LaunchMode.externalApplication),
                        child: Text(text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.5, color: Brand.ink))),
              ),
            ]),
          );

      Widget spaceTile(Map<String, dynamic> v) {
        final id = '${v['id']}';
        final where = _groupOfSpace(id);
        final owner = (v['listing_owner_email'] ?? '').toString();
        final tier = (v['listing_tier'] ?? 'free').toString();
        final live = v['website_status'] == 'released' &&
            (v['webflow_slug'] ?? '').toString().isNotEmpty;
        final cowork = v['type'] == 'coworking';
        final emails = [
          for (final e in (v['contact_emails'] as List? ?? const []))
            if ('$e'.contains('@')) '$e'
        ];
        final site = (v['website'] ?? '').toString().trim();
        final insta = (v['instagram'] ?? '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'^@'), '');
        final place = [v['neighbourhood'], v['city'], v['country']]
            .where((x) => x != null && '$x'.isNotEmpty)
            .join(', ');
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Brand.hairline))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: cowork ? Brand.logoTealTint : Brand.goldTint,
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(
                  cowork
                      ? Icons.business_center_outlined
                      : Icons.local_cafe_outlined,
                  size: 17,
                  color: cowork ? Brand.logoNavy : Brand.goldTextDark),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('${v['name']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5)),
                          pill(
                              _pageWords(v['website_status']?.toString()),
                              live ? Brand.success : Brand.inkSecondary,
                              live ? Brand.successTint : Brand.field),
                          if (tier != 'free')
                            pill('Premium', Brand.logoNavy,
                                Brand.logoTealTint),
                          if (owner.isNotEmpty)
                            pill('Claimed', Brand.goldTextDark, Brand.goldTint),
                        ]),
                    const SizedBox(height: 2),
                    Text(
                        [
                          cowork ? 'Coworking space' : 'Cafe',
                          if (place.isNotEmpty) place,
                          if (where != null) 'in ${_groupNames[where]}',
                        ].join('  ·  '),
                        style: const TextStyle(
                            fontSize: 12, color: Brand.inkMuted)),
                    const SizedBox(height: 4),
                    if (owner.isNotEmpty)
                      contactLine(Icons.person_outline, 'Owner: $owner'),
                    for (final e in emails.take(2))
                      contactLine(Icons.mail_outline, e),
                    if (site.isNotEmpty)
                      contactLine(Icons.language,
                          site.replaceAll(RegExp(r'^https?://(www\.)?'), ''),
                          url: site.startsWith('http') ? site : 'https://$site'),
                    if (insta.isNotEmpty)
                      contactLine(Icons.camera_alt_outlined, '@$insta',
                          url: 'https://www.instagram.com/$insta'),
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      FilledButton.icon(
                          onPressed: () => go(() => _showTool('outreach',
                              query: '${v['name']}')),
                          icon: const Icon(Icons.send_rounded),
                          label: const Text('Write to them')),
                      OutlinedButton.icon(
                          onPressed: () => go(() => _openTeamEdit(id)),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit details')),
                      if (owner.isNotEmpty)
                        OutlinedButton(
                            onPressed: () => go(() => _openOwnerPreview(id)),
                            child: const Text('Their Owner account')),
                      if (live)
                        OutlinedButton.icon(
                            onPressed: () => launchUrl(
                                Uri.parse('https://www.nomadwise.io'
                                    '${sitePath(v['webflow_slug'])}'),
                                mode: LaunchMode.externalApplication),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Open page')),
                      TextButton(
                          onPressed: () => go(() => _openVenue(v)),
                          child: const Text('Open the space')),
                      // Photos straight from search (Jonathan, 11 Dec
                      // 2026: "Show in list" did not lead to a card
                      // with Edit photos for a claimed space).
                      if (live)
                        TextButton(
                            onPressed: () => go(() async {
                                  final full = await _supabase.venueFull(id);
                                  if (full != null && mounted) {
                                    await _editLivePhotos(full);
                                  }
                                }),
                            child: const Text('Edit photos')),
                      // Edit page (migration 416): an owner's page only.
                      if (live && owner.isNotEmpty)
                        TextButton(
                            onPressed: () => go(() async {
                                  final full = await _supabase.venueFull(id);
                                  if (full != null && mounted) {
                                    await _editOwnerPage(full);
                                  }
                                }),
                            child: const Text('Edit page')),
                      if (where != null)
                        TextButton(
                            onPressed: () => go(() => _goToGroup(where)),
                            child: const Text('Show in list')),
                      // Jonathan, 22 Dec 2026: "i should have a way of
                      // marking a space as temp or perm closed". Gecko
                      // had closed, but Google matched it to an ATM, so
                      // it never reached Quality > Closed.
                      if (live)
                        TextButton(
                            onPressed: () => go(() => _markClosed(v)),
                            style: TextButton.styleFrom(
                                foregroundColor: Brand.red),
                            child: const Text('Open or closed?')),
                      TextButton(
                          onPressed: () => go(() => _editPlan(v)),
                          child: const Text('Listing plan')),
                      TextButton(
                          onPressed: () =>
                              go(() => _openTrail(id, '${v['name']}')),
                          child: const Text('History')),
                    ]),
                  ]),
            ),
          ]),
        );
      }

      Widget claimTile(Map<String, dynamic> c) {
        final vid = (c['venue_id'] ?? '').toString();
        final t = DateTime.tryParse('${c['created_at']}');
        final status = switch ('${c['status']}') {
          'started' => 'started, not finished',
          'awaiting_approval' => 'paid, waiting for a decision',
          'free_pending' => 'free, waiting for a decision',
          'paid' => 'Premium, approved',
          'free' => 'free, approved',
          'rejected' => 'turned down',
          'abandoned' => 'abandoned',
          final x => x,
        };
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Brand.hairline))),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c['space_name'] ?? 'A space'}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5)),
                Text(
                    [
                      'Claim by ${c['owner_name'] ?? '?'} '
                          '(${c['owner_email'] ?? ''})',
                      status,
                      if (t != null)
                        DateFormat('d MMM yyyy').format(t.toLocal()),
                    ].join('  ·  '),
                    style: const TextStyle(
                        fontSize: 12, color: Brand.inkSecondary)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  TextButton(
                      onPressed: () => go(() => _goToGroup('paid')),
                      child: const Text('Show in Owners')),
                  if (vid.isNotEmpty) ...[
                    TextButton(
                        onPressed: () => go(() => _openTeamEdit(vid)),
                        child: const Text('Edit details')),
                    TextButton(
                        onPressed: () => go(() => _openOwnerPreview(vid)),
                        child: const Text('Their Owner account')),
                    TextButton(
                        onPressed: () => go(() => _openTrail(
                            vid, '${c['space_name'] ?? 'this space'}')),
                        child: const Text('History')),
                  ],
                ]),
              ]),
        );
      }

      Widget label(String t) => Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text(t,
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .6,
                    color: Brand.inkMuted)),
          );

      final height = MediaQuery.of(ctx).size.height * (wide ? .72 : .85);
      return Theme(
        data: controlCentreButtons(Theme.of(ctx)),
        child: Padding(
          padding: EdgeInsets.only(
              bottom: wide ? 0 : MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(
            height: height,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: ctl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Space, city, page address or owner email',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: busy
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Brand.accent)))
                        : null,
                  ),
                  onChanged: (q) {
                    debounce?.cancel();
                    debounce = Timer(
                        const Duration(milliseconds: 350), () => run(q));
                  },
                  onSubmitted: run,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    if (searched.isEmpty && !busy)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                            'Type a space\'s name, a city, or an owner\'s '
                            'email.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Brand.inkMuted)),
                      ),
                    if (searched.isNotEmpty &&
                        spaces.isEmpty &&
                        claims.isEmpty &&
                        !busy)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text('Nothing matches "$searched".',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Brand.inkMuted)),
                      ),
                    if (spaces.isNotEmpty) ...[
                      label('SPACES (${spaces.length})'),
                      ...spaces.map(spaceTile),
                    ],
                    if (claims.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      label('CLAIMS (${claims.length})'),
                      ...claims.map(claimTile),
                    ],
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
    });

    final shown = wide
        ? showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              alignment: const Alignment(0, -0.6),
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              backgroundColor: Brand.surface,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: content),
            ),
          )
        : showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Brand.surface,
            shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
            builder: (_) => content,
          );
    shown.whenComplete(() {
      debounce?.cancel();
      _searchOpen = false;
    });
  }

  /// From the team link's tools menu: the other team screens.
  void _openTool(String k) {
    if (k == 'today' || k == 'home' || k == 'centre') {
      _showTool(k == 'centre' ? null : 'home');
      return;
    }
    if (k == 'map') {
      launchUrl(Uri.parse('/'), webOnlyWindowName: '_self');
      return;
    }
    if (k == 'upgrades' || k == 'prices') {
      _showUpgrades(k == 'prices' ? 'prices' : null);
      return;
    }
    _markAddress(k);
    Navigator.push(
            context, MaterialPageRoute(builder: (_) => _toolScreen(k)))
        // back from a tool: what is waiting may have changed
        .then((_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        _markAddress(_upgradesOpen
            ? (_upgradesPart == 'prices' ? 'prices' : 'upgrades')
            : null);
      }
      _loadNextUp();
      // back on Home: its numbers may have moved
      if (_homeOpen) _loadHome();
    });
  }

  /// With this much room beside the menu (the list's 760, a gap and
  /// the card's 300), the "Next up" card stands to the right of the
  /// list and the list starts at the top (Jonathan, 7 Oct 2026,
  /// pointing at the empty space on the right).
  static const double _nextUpBesideFrom = 1066;

  /// Phone: full width. Laptop: a comfortable reading column, and on a
  /// wide screen the "Next up" card beside it. One shape of tree for
  /// both, so widening the window does not start the list afresh.
  Widget _wrap() => RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(builder: (context, c) {
          // Review one by one takes the whole width, with no "Next up"
          // beside it (Jonathan, 11 Dec 2026).
          final belt = _beltOn;
          final beside = !belt && c.maxWidth >= _nextUpBesideFrom;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: belt ? 1500 : (beside ? 1066 : 760)),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: _pipeline(nextUpBeside: beside || belt)),
                    if (beside) ...[
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 300,
                        child: SingleChildScrollView(
                            primary: false,
                            child: _nextUpCard(_groups(), beside: true)),
                      ),
                    ],
                  ]),
            ),
          );
        }),
      );

  bool get _busyError =>
      '$_error'.contains('57014') || '$_error'.contains('statement timeout');

  Widget _errorView() => ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 30),
        const Icon(Icons.cloud_off_outlined, size: 40, color: Brand.inkMuted),
        const SizedBox(height: 12),
        Text(
            _busyError
                ? 'The database is busy right now'
                : 'Could not load the control centre',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 6),
        Text(
            _busyError
                ? 'It did not answer in time, three tries in a row. Nothing '
                    'is wrong with your spaces or pages. Try again in a minute.'
                : 'If this is the first visit after an update, the database '
                    'migration may still be applying. Try again in a minute.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5, color: Brand.inkMuted)),
        const SizedBox(height: 10),
        Text('$_error',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Brand.inkMuted)),
        const SizedBox(height: 16),
        Center(
            child: OutlinedButton(
                onPressed: _load, child: const Text('Try again'))),
      ]);

  // ------------------------------------------------------- page upgrades

  /// Quality (Jonathan and Leonie, 20 Oct 2026: "we're trying to tidy
  /// up the control centre, so its less overwhelming"; called Page
  /// upgrades until 21 Oct, when Price check moved in): everything that
  /// improves pages that are already live, in one place beside the
  /// menu. Four parts: suggestions from visitors (tags to add, things
  /// that changed), Clean-up (Closed, Not for the site, No Location),
  /// Upgrades (titles and text, photos) and Prices (Price check). While
  /// it is open it takes the control centre's place, so its lists stay
  /// up to date.
  bool _upgradesOpen = false;

  /// 'suggest', 'cleanup', 'upgrades' or 'prices'.
  String _upgradesPart = 'suggest';

  /// The Clean-up group showing: 'closed', 'hidden' or 'nolocation'.
  String _cleanKey = 'closed';

  int get _draftsWaiting {
    final p = _nextUp?['drafts'];
    return p is Map ? ((p['n'] as num?)?.toInt() ?? 0) : 0;
  }

  /// Price changes waiting for a Go (or needing a look).
  int get _pricesWaiting {
    final p = _nextUp?['prices'];
    return p is Map ? ((p['n'] as num?)?.toInt() ?? 0) : 0;
  }

  /// Open Quality at [part] (and, in Clean-up, at [group]). With
  /// no part: the first with something waiting.
  void _showUpgrades([String? part, String? group]) {
    if (!mounted) return;
    final nav = Navigator.of(context);
    final home = ModalRoute.of(context);
    if (home != null) nav.popUntil((r) => r == home || r.isFirst);
    setState(() {
      _upgradesOpen = true;
      _upgradesPart = part ??
          (_updates.isNotEmpty
              ? 'suggest'
              : _closed.isNotEmpty
                  ? 'cleanup'
                  : _draftsWaiting > 0
                      ? 'upgrades'
                      : _pricesWaiting > 0
                          ? 'prices'
                          : 'suggest');
      if (group != null) _cleanKey = group;
    });
    _markAddress(_upgradesPart == 'prices' ? 'prices' : 'upgrades');
    _loadNextUp();
  }

  /// Back to the control centre.
  void _leaveUpgrades() {
    if (!mounted || !_upgradesOpen) return;
    setState(() => _upgradesOpen = false);
    _markAddress(null);
    _loadNextUp();
  }

  Widget _upgradesHub(bool wide) {
    final body = switch (_upgradesPart) {
      'cleanup' => SelectionArea(child: _pipeline(cleanup: true)),
      'upgrades' => const AdminUpgradesScreen(
          key: ValueKey('upgrades-part'), embedded: true),
      'prices' => const AdminPricesScreen(
          key: ValueKey('prices-part'), embedded: true),
      _ => ListingUpdatesScreen(
          key: const ValueKey('suggest-part'),
          embedded: true,
          onChanged: _load),
    };
    return PopScope(
      // Back (a phone's back gesture too) leads to the control centre.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveUpgrades();
      },
      child: Scaffold(
        backgroundColor: Brand.bg,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          // On a laptop the menu down the left leads back.
          leading: wide
              ? null
              : IconButton(
                  tooltip: 'Control centre',
                  onPressed: _leaveUpgrades,
                  icon: const Icon(Icons.arrow_back)),
          title: const Text('Quality'),
          actions: [
            IconButton(
                tooltip: 'Search spaces, owners and claims',
                onPressed: _openSearch,
                icon: const Icon(Icons.search)),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              _upgradesSwitch(),
              Expanded(child: body),
            ]),
          ),
        ),
      ),
    );
  }

  /// Suggestions · Clean-up · Upgrades · Prices, each with what is waiting in
  /// it, in the same look as the control centre's Owners · Pages.
  Widget _upgradesSwitch() {
    final parts = <(String, String, int)>[
      ('suggest', 'Suggestions', _updates.length),
      ('cleanup', 'Clean-up', _closed.length),
      ('upgrades', 'Upgrades', _draftsWaiting),
      ('prices', 'Prices', _pricesWaiting),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: Brand.field, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          for (final (key, label, count) in parts)
            Expanded(
              child: _tapArea(GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (key != _upgradesPart) {
                    setState(() => _upgradesPart = key);
                    _markAddress(key == 'prices' ? 'prices' : 'upgrades');
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(
                    color: key == _upgradesPart
                        ? Brand.surface
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: key == _upgradesPart
                        ? [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: .06),
                                blurRadius: 4,
                                offset: const Offset(0, 1))
                          ]
                        : null,
                  ),
                  // A phone's third of the width is narrow: the label
                  // and its number shrink to fit rather than wrap.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: key == _upgradesPart
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: key == _upgradesPart
                                  ? Brand.ink
                                  : Brand.inkSecondary)),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                              color: Brand.accent,
                              borderRadius: BorderRadius.circular(9)),
                          child: Text(count > 999 ? '999+' : '$count',
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                        ),
                      ],
                    ]),
                  ),
                ),
              )),
            ),
        ]),
      ),
    );
  }

  // --------------------------------------------------------------- inbox

  /// Which inbox group is showing. null = the first one with work in it.
  String? _groupKey;

  /// From a phone notice (migration 356): &show=<list> opens that list
  /// and &space=<id> puts that space's card first in Owner changes.
  String? _linkSpace;

  void _readLink() {
    try {
      final q = Uri.base.queryParameters;
      final show = (q['show'] ?? '').trim();
      if (show == 'visitors') {
        _groupKey = _colKey('visitors');
        return;
      }
      const lists = {'paid', 'enquiries', 'owner'};
      if (!lists.contains(show)) return;
      _groupKey = show;
      final space = (q['space'] ?? '').trim();
      if (RegExp(r'^[0-9a-f-]{36}$').hasMatch(space)) _linkSpace = space;
    } catch (_) {}
  }

  /// Owner changes, with the one a notice was about first.
  List<Map<String, dynamic>> get _ownerDraftsInOrder {
    final want = _linkSpace;
    if (want == null) return _ownerDrafts;
    return [
      ..._ownerDrafts.where((d) => '${d['venue_id']}' == want),
      ..._ownerDrafts.where((d) => '${d['venue_id']}' != want),
    ];
  }

  // Three sections instead of eleven tabs in a row (30 Sep 2026):
  // the people, the pages, and the tidying up. Since 20 Oct 2026 the
  // tidying up (Clean-up) lives in Page upgrades, so the control
  // centre shows Owners and Pages only.
  static const _sections = [
    ('owners', 'Owners', ['paid', 'enquiries', 'owner']),
    ('pages', 'Pages',
        ['fresh', 'preparing', 'region', 'ready', 'drafts', 'sitemap', 'released',
          'candidates', 'col_found', 'col_checked', 'col_ready',
          'col_approved', 'col_live', 'col_owners', 'col_turned_down',
          'col_sitemap', 'col_market', 'col_visitors']),
    ('cleanup', 'Clean-up', ['closed', 'hidden', 'nolocation']),
  ];

  static String _sectionOf(String groupKey) => _sections
      .firstWhere((s) => s.$3.contains(groupKey),
          orElse: () => _sections[1])
      .$1;

  int get _sitemapCount =>
      _sitemap.length +
      _sitemapRegions.length +
      _sitemapLocations.length +
      _sitemapCountries.length;

  int get _homeSitemapCount => _sitemapHomes.length + _sitemapPlaces.length;

  /// What is waiting in each section (not the archive lists).
  int _sectionTodo(String section,
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g) =>
      switch (section) {
        'owners' => _passOn.length +
            _held.length +
            _orders.length +
            _ownerDrafts.length,
        'pages' => g.fresh.length +
            g.preparing.length +
            g.needsRegion.length +
            g.ready.length +
            _drafts.length +
            _approvedTonight.length +
            _sitemapCount +
            _homeSitemapCount,
        _ => _closed.length,
      };

  /// Whether everything waiting in a step is a coliving home.
  bool _onlyHomesIn(String key) {
    final g = _groups();
    final list = switch (key) {
      'fresh' => g.fresh,
      'preparing' => g.preparing,
      'region' => g.needsRegion,
      'ready' => g.ready,
      'drafts' => [..._drafts, ..._approvedTonight],
      _ => const <Map<String, dynamic>>[],
    };
    return list.isNotEmpty && list.every((v) => v['type'] == 'coliving');
  }

  void _goToGroup(String key) {
    // Closed, Not for the site and No Location are in Page upgrades.
    if (_sectionOf(key) == 'cleanup') {
      _showUpgrades('cleanup', key);
      return;
    }
    setState(() {
      _groupKey = key;
      // A step from the Today line or Next up: the side whose work it
      // is. One both sides have opens cafes and coworking, unless only
      // coliving homes wait there.
      _kind = key.startsWith('col_') || _onlyHomesIn(key)
          ? 'coliving'
          : 'work';
    });
    if (_tabScroll.hasClients) _tabScroll.jumpTo(0);
  }

  // ------------------------------------------------------------ next up

  /// What waits outside the control centre's own lists (drafts and
  /// price changes waiting for a Go, the best candidate, the next page
  /// short of photos, the next page to work on): admin_next_up(),
  /// migration 145. Null until read, or when it cannot be.
  Map<String, dynamic>? _nextUp;

  /// New pages whose space has not heard from us yet (Next up's
  /// "new_page" part, migration 221).
  int get _makeContactCount {
    final p = _nextUp?['new_page'];
    return p is Map ? ((p['n'] as num?)?.toInt() ?? 0) : 0;
  }

  /// Jobs put aside with "Skip for now", until they are shown again
  /// from the card or the control centre is opened afresh.
  final Set<String> _skipped = {};

  /// False until admin_next_up() has answered (or failed): the card
  /// waits for it, so it does not show one job and then swap to
  /// another under the pointer.
  bool _nextUpRead = false;
  int _nextUpReq = 0;

  /// True after a job that lives in this page was opened from the
  /// card: the card folds to one line, out of the way of the list
  /// below, until something is decided.
  bool _nextUpFolded = false;
  // Next up, not beside the list: one line until opened (Jonathan,
  // 8 Nov 2026: "Reduce tidy up height, have as expandable").
  bool _nextUpExpanded = false;

  /// On a small screen the "Next up" card and the To do line step
  /// aside as soon as the list below is scrolled, and come back at
  /// the top of the list or on "Show" (Jonathan, 6 Oct 2026, on his
  /// phone: the card "prevents me from being able to do anything on
  /// the bottom side").
  bool _topAway = false;

  /// The group the list was showing when it was last scrolled away: a
  /// different group starts at its top, with the card back.
  String? _topAwayKey;

  /// A phone, or a window as narrow as one.
  bool get _smallScreen => MediaQuery.sizeOf(context).width < 700;

  /// True while the list is being moved by a finger (and through the
  /// glide that follows). A mouse wheel never folds the card: it has
  /// no way to pull it back down.
  bool _fingerScroll = false;

  bool _onListScroll(ScrollNotification n) {
    // The list itself, not a row of chips inside it.
    if (n.depth != 0 || n.metrics.axis != Axis.vertical || !_smallScreen) {
      return false;
    }
    if (n is ScrollStartNotification) _fingerScroll = n.dragDetails != null;
    if (!_topAway) {
      // Scrolled down, for real: not the stretch past the end of a
      // list too short to scroll.
      if (n is ScrollUpdateNotification &&
          _fingerScroll &&
          (n.scrollDelta ?? 0) > 0 &&
          n.metrics.pixels > 6 &&
          !n.metrics.outOfRange) {
        setState(() => _topAway = true);
      }
    } else if ((n is OverscrollNotification && n.overscroll < 0) ||
        (n is ScrollUpdateNotification &&
            (n.metrics.pixels < -24 ||
                (n.dragDetails != null &&
                    (n.scrollDelta ?? 0) < 0 &&
                    n.metrics.pixels <= 0)))) {
      // Dragged back to the top of the list, or pulled down past it:
      // the card comes back. (A list that merely settles at its top,
      // because it became short enough to fit, does not ask for it.)
      setState(() => _topAway = false);
    }
    return false;
  }

  /// The jobs that take turns once nobody is waiting on us, in the
  /// order of their turns, and whose turn it is.
  static const _turns = [
    'fresh', 'candidates', 'photos', 'page', 'webflow', 'closed', 'region',
    'sitemap',
  ];
  static int _turn = 0;

  /// The turn-taking job last opened from the card, in this page:
  /// when the page next reloads (something was decided) the turn
  /// moves on.
  String? _openedTurn;

  Future<void> _loadNextUp() async {
    final n = ++_nextUpReq;
    _supabase.adminChatsUnread().then((c) {
      if (!mounted || c == _chatsUnread) return;
      setState(() => _chatsUnread = c);
      _todayCheckDone();
      _ringMenu();
    });
    _supabase.adminOwnerWishesNew().then((c) {
      if (mounted && c != _wishesNew) setState(() => _wishesNew = c);
    });
    _supabase.adminOutreachMenuParts().then((p) {
      if (mounted && p != null) setState(() => _outreachParts = p);
    });
    final r = await _supabase.adminNextUp();
    // a later reading is on its way: this one is out of date
    if (!mounted || n != _nextUpReq) return;
    setState(() {
      if (r != null) _nextUp = r;
      _nextUpRead = true;
    });
    _todayCheckDone();
    _ringMenu();
  }

  void _nextUpSay(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 2),
        backgroundColor: bad ? Brand.red : null));
  }

  /// A job of the card that lives in this page: go to its group.
  void _nextUpHere(String kind, String groupKey) {
    if (_turns.contains(kind)) _openedTurn = kind;
    _nextUpFolded = true;
    // A job of Today that lives in the control centre's lists: the
    // control centre, on that list.
    if (_homeOpen) {
      setState(() => _homeOpen = false);
      _markAddress(null);
    }
    _goToGroup(groupKey);
  }

  /// A job of the card that lives in Page upgrades: open that part.
  void _nextUpUpgrades(String kind, String part) {
    if (_turns.contains(kind)) _openedTurn = kind;
    _showUpgrades(part, part == 'cleanup' ? 'closed' : null);
  }

  /// A job of the card with a screen of its own: open it, and when
  /// you come back show what is next.
  Future<void> _nextUpOpen(String kind, Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    if (_turns.contains(kind)) {
      setState(() => _turn = _turns.indexOf(kind) + 1);
    }
    await _loadNextUp();
  }

  /// Everything there is to do, the next thing first: people waiting
  /// on us, then what waits for a Go, then the other jobs in turn.
  List<_NextJob> _nextJobs(
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g) {
    String n(int x, String one, String many) => '$x ${x == 1 ? one : many}';
    Map<String, dynamic> part(String k) {
      final p = _nextUp?[k];
      return p is Map ? Map<String, dynamic>.from(p) : const {};
    }

    int count(Map<String, dynamic> p, [String k = 'n']) =>
        (p[k] as num?)?.toInt() ?? 0;
    String name(Map<String, dynamic> p) {
      final s = '${p['name'] ?? ''}'.trim();
      return s.isEmpty ? 'the next one' : s;
    }

    final drafts = part('drafts');
    final prices = part('prices');
    final candidate = part('candidate');
    final photos = part('photos');
    final page = part('page');
    final look = part('claim_look');
    // Roughly where the visitor was, against the space (migration 154).
    final lookWhere = '${look['where'] ?? ''}'.trim();
    final lookLocal = count(look, 'local');
    final signup = part('signup');
    final newPage = part('new_page');
    final waitReply = part('replied_wait');
    final followUp = part('follow_up');
    final webflow = _drafts.length + _approvedTonight.length;

    final first = <_NextJob>[
      // People waiting on us.
      if (_passOn.isNotEmpty)
        _NextJob(
            'enquiries',
            'Pass on an enquiry',
            '${n(_passOn.length, 'nomad has', 'nomads have')} asked a space '
                'something and nobody has passed it on yet.',
            'Open enquiries',
            () => _nextUpHere('enquiries', 'enquiries')),
      if (_held.isNotEmpty)
        _NextJob(
            'claims',
            'Decide a claim',
            '${n(_held.length, 'owner is', 'owners are')} waiting to hear '
                'whether the page is theirs.',
            'Open claims',
            () => _nextUpHere('claims', 'paid')),
      if (_orders.isNotEmpty)
        _NextJob(
            'payments',
            'Match a payment',
            '${n(_orders.length, 'payment has', 'payments have')} come in '
                'and we could not tell which space it is for.',
            'Open payments',
            () => _nextUpHere('payments', 'paid')),
      // Owners who wrote in their Owner account and nobody has read it
      // (migration 161): Chats.
      if (_chatsUnread > 0)
        _NextJob(
            'chats',
            'Answer an owner in Chats',
            '${n(_chatsUnread, 'message from an owner has', 'messages from owners have')} '
                'not been read yet.',
            'Open Chats',
            () => _showTool('chats')),
      // A space that wrote back two days ago or more and has not had
      // our answer (migration 234): the one waiting longest.
      // ...and when the one waiting longest wrote over a month ago, the
      // first job is to settle the old ones (3 Nov 2026).
      if (count(waitReply) > 0 &&
          (DateTime.tryParse('${waitReply['at'] ?? ''}')?.isBefore(
                  DateTime.now().subtract(const Duration(days: 30))) ??
              false))
        _NextJob(
            'tidyreplies',
            'Tidy old "they replied" boxes',
            'Some boxes say a space replied, but the message is over a month '
                'old. Settle each with one tap: still talking, done with '
                'them, or not now.',
            'Tidy them',
            () => _nextUpOpen(
                'tidyreplies', const AdminOutreachScreen(tidy: true)))
      else if (count(waitReply) > 0)
        _NextJob(
            'replied',
            'Answer ${name(waitReply)}',
            '${count(waitReply) == 1 ? 'This space wrote back' : '${count(waitReply)} spaces wrote back'} '
                'two or more days ago and ${count(waitReply) == 1 ? 'is' : 'are'} '
                'still waiting for our answer. Reply from Outreach, or if you '
                'answered by email, press "I sent it" on the box so it moves on.',
            'Open in Outreach',
            () => _nextUpOpen(
                'replied', const AdminOutreachScreen(initialStep: 'replied'))),
      // A follow-up date set on a box has come (migration 239).
      if (count(followUp) > 0)
        _NextJob(
            'followup',
            'Follow up: ${name(followUp)}',
            '${count(followUp) == 1 ? 'The follow-up date you set has come' : 'The follow-up dates you set have come for ${count(followUp)} spaces'}, '
                'and nothing has gone to them since.',
            'Open in Outreach',
            () => _nextUpOpen('followup',
                const AdminOutreachScreen(initialStep: 'follow_up'))),
      // A space whose claim page was opened and that did not claim
      // (migration 153): somebody there is interested now.
      if (count(look) > 0)
        _NextJob(
            'claimlook',
            'Follow up: ${name(look)} looked at claiming',
            '${count(look) == 1 ? 'Someone opened the claim page for this space' : 'Someone opened the claim page for ${count(look)} spaces'} '
                'in the last two weeks and did not claim.'
                '${lookWhere.isEmpty ? '' : count(look) == 1 ? ' $lookWhere' : ' ${name(look)}: $lookWhere'}'
                '${count(look) > 1 && lookLocal > 0 ? ' $lookLocal of the ${count(look)} ${lookLocal == 1 ? 'was' : 'were'} seen from the space\'s own area or country.' : ''}'
                ' Ask whether they had a question, by email or WhatsApp.',
            'Open in Outreach',
            () => _nextUpOpen('claimlook',
                const AdminOutreachScreen(initialStep: 'claim_looked'))),
      // An account made on the map that is plainly a listed space's
      // (migration 154).
      if (count(signup) > 0)
        _NextJob(
            'signup',
            'Follow up: ${name(signup)} made an account',
            '${count(signup) == 1 ? 'An account was made on the map that matches this space' : 'Accounts were made on the map that match ${count(signup)} spaces'}, '
                'without claiming. Tell them the page is theirs to claim.',
            'Open in Outreach',
            () => _nextUpOpen('signup',
                const AdminOutreachScreen(initialStep: 'signed_up'))),
      // Pages we put live whose space has not heard from us yet
      // (migrations 221, 222): make contact, by email, or WhatsApp when
      // there is no address. Nothing goes by itself.
      if (count(newPage) > 0)
        _NextJob(
            'newpage',
            'Make contact: ${name(newPage)}',
            '${count(newPage) == 1 ? 'A page we put on nomadwise.io is live and the space has not heard from us yet' : '${count(newPage)} pages we put on nomadwise.io are live and their spaces have not heard from us yet'}. '
                'Let them know it is there and that claiming it is free: '
                '${count(newPage, 'with_email') == count(newPage) ? 'by email' : count(newPage, 'with_email') == 0 ? 'by WhatsApp, Instagram or Facebook, as there is no email yet' : 'by email, or WhatsApp where there is no email'}.',
            'Open in Outreach',
            () => _nextUpOpen('newpage', const AdminOutreachScreen())),
      // Spaces that asked to be listed through our old forms and are
      // not on the site yet (migration 188): they come before the
      // places the nightly job found.
      if (_signups.isNotEmpty)
        _NextJob(
            'signups',
            _signups.first['form'] == 'Suggested by a visitor'
                ? 'Decide a suggestion: ${_signups.first['name'] ?? 'a place'}'
                : 'Decide a sign-up: ${_signups.first['name'] ?? 'a space'}',
            '${n(_signups.length, 'place', 'places')} asked to be listed or '
                '${_signups.length == 1 ? 'was' : 'were'} suggested by a '
                'traveller, and ${_signups.length == 1 ? 'is' : 'are'} not on '
                'the site yet: find each on Google and queue it, or say why '
                'not.',
            'Open the list',
            () => _nextUpHere('signups', 'candidates')),
      if (_updates.isNotEmpty)
        _NextJob(
            'updates',
            'Look at a suggestion from a visitor',
            '${n(_updates.length, 'visitor has', 'visitors have')} said '
                'something on a page needs updating, or suggested a tag.',
            'Open suggestions',
            () => _nextUpUpgrades('updates', 'suggest')),
      if (_ownerDrafts.isNotEmpty)
        _NextJob(
            'ownerchanges',
            'Look at an owner\'s change',
            '${n(_ownerDrafts.length, 'owner has', 'owners have')} sent a '
                'change to their page that waits for you.',
            'Open owner changes',
            () => _nextUpHere('ownerchanges', 'owner')),
      // Waiting for your Go.
      if (g.ready.isNotEmpty)
        _NextJob(
            'ready',
            'Approve a page',
            '${n(g.ready.length, 'new page is', 'new pages are')} prepared '
                'and waiting for your approval.',
            'Open pages to approve',
            () => _nextUpHere('ready', 'ready')),
      if (count(drafts) > 0 && drafts['venue_id'] != null)
        _NextJob(
            'drafts',
            'Give your Go: ${name(drafts)}',
            '${n(count(drafts, 'waiting'), 'draft is', 'drafts are')} waiting '
                'for this page'
                '${count(drafts, 'pages') > 1 ? ' (${count(drafts)} drafts across ${count(drafts, 'pages')} pages in all)' : ''}'
                '. You see what the page says now beside the upgrade.',
            'Review the drafts',
            () => _nextUpOpen(
                'drafts',
                UpgradePageReviewScreen(
                    venueId: '${drafts['venue_id']}', name: name(drafts)))),
      if (count(prices) > 0 && prices['venue_id'] != null)
        _NextJob(
            'prices',
            'Decide price changes: ${name(prices)}',
            '${n(count(prices, 'waiting'), 'price change is', 'price changes are')} '
                'waiting for your Go on this space'
                '${count(prices, 'spaces') > 1 ? ' (${count(prices)} across ${count(prices, 'spaces')} spaces in all)' : ''}'
                '.',
            'Review the changes',
            () => _nextUpOpen(
                'prices',
                PriceSpaceScreen(
                    venueId: '${prices['venue_id']}', name: name(prices)))),
    ];

    // The jobs that take turns, by kind.
    final turn = <String, _NextJob>{
      if (g.fresh.isNotEmpty)
        'fresh': _NextJob(
            'fresh',
            'Decide a new space',
            '${n(g.fresh.length, 'space was', 'spaces were')} added on the '
                'map: for the site, or not?',
            'Open new spaces',
            () => _nextUpHere('fresh', 'fresh')),
      if (count(candidate) > 0 || _candidateCount > 0)
        'candidates': _NextJob(
            'candidates',
            candidate['name'] == null
                ? 'Decide whether to list a place'
                : 'Decide whether to list it: ${name(candidate)}',
            [
              if ('${candidate['area'] ?? ''}'.trim().isNotEmpty)
                '${candidate['area']}'.trim(),
              if (candidate['name'] != null)
                candidate['coworking'] == true ? 'coworking space' : 'cafe',
              if (count(candidate, 'mentions') > 0)
                'named by ${n(count(candidate, 'mentions'), 'other site', 'other sites')}',
              '${n(count(candidate) > 0 ? count(candidate) : _candidateCount, 'place waits', 'places wait')} '
                  'on the list, the best bet on top',
            ].join(' · '),
            'Open the list',
            () => _nextUpHere('candidates', 'candidates')),
      if (count(photos) > 0)
        'photos': _NextJob(
            'photos',
            'Add photos: ${name(photos)}',
            'It shows ${count(photos, 'photos')} of 5 photos. '
                '${n(count(photos), 'live page is', 'live pages are')} short '
                'of photos; it is near the top of the list.',
            'Add photos',
            () => _nextUpOpen('photos', const UpgradePhotoGapsScreen())),
      if (count(page) > 0 && page['venue_id'] != null)
        'page': _NextJob(
            'page',
            'Look at a page: ${name(page)}',
            [
              if ('${page['reason'] ?? ''}'.trim().isNotEmpty)
                '${page['reason']}'.trim(),
              'Change it, request an upgrade, or say there is nothing to '
                  'change.',
            ].join('. '),
            'Open the page',
            () => _nextUpOpen(
                'page',
                UpgradePageReviewScreen(
                    venueId: '${page['venue_id']}', name: name(page))),
            second: 'Nothing to change',
            onSecond: () async {
              try {
                await _supabase.upgradePageDone('${page['venue_id']}',
                    done: true);
                if (!mounted) return;
                setState(() => _turn = _turns.indexOf('page') + 1);
                _nextUpSay('${name(page)}: done for now.');
                await _loadNextUp();
              } catch (e) {
                _nextUpSay('That did not save: $e', bad: true);
              }
            }),
      if (webflow > 0)
        'webflow': _NextJob(
            'webflow',
            'Finish a page in Webflow',
            '${n(webflow, 'approved page is', 'approved pages are')} in '
                'Webflow as a draft, waiting for words and Publish.',
            'Open pages in Webflow',
            () => _nextUpHere('webflow', 'drafts')),
      if (_closed.isNotEmpty)
        'closed': _NextJob(
            'closed',
            'Check a closed place',
            'Google says ${n(_closed.length, 'place has', 'places have')} '
                'closed: retire the page, or say it is still open.',
            'Open closed places',
            () => _nextUpUpgrades('closed', 'cleanup')),
      if (g.needsRegion.isNotEmpty)
        'region': _NextJob(
            'region',
            'Unblock a page',
            '${n(g.needsRegion.length, 'page cannot', 'pages cannot')} be '
                'prepared until something is fixed (usually the city page).',
            'Open blocked pages',
            () => _nextUpHere('region', 'region')),
      if (_sitemapCount + _homeSitemapCount > 0)
        'sitemap': _NextJob(
            'sitemap',
            _sitemapCount > 0
                ? 'Add sitemap entries'
                : 'Add coliving sitemap entries',
            '${n(_sitemapCount > 0 ? _sitemapCount : _homeSitemapCount, 'entry is', 'entries are')} waiting to be '
                'added to the sitemap.',
            'Open the sitemap list',
            () => _nextUpHere(
                'sitemap', _sitemapCount > 0 ? 'sitemap' : 'col_sitemap')),
    };
    final start = _turn % _turns.length;
    return [
      ...first,
      for (var i = 0; i < _turns.length; i++)
        if (turn[_turns[(start + i) % _turns.length]] != null)
          turn[_turns[(start + i) % _turns.length]]!,
    ];
  }

  // -------------------------------------------------------------- home

  /// Home's numbers (admin_home, migration 288), and why they could
  /// not be read.
  Map<String, dynamic>? _home;
  String? _homeError;

  Future<void> _loadHome() async {
    // A slow first read is tried again quietly, the grey shapes staying
    // up, before Home says anything (Jonathan, 9 Nov 2026: it said "Try
    // again" while it was only still loading). A refresh that fails
    // keeps the numbers already shown.
    if (_homeError != null && mounted) setState(() => _homeError = null);
    for (var go = 0; go < 3; go++) {
      try {
        final r = await _supabase.adminHome();
        if (!mounted) return;
        setState(() {
          _home = r;
          _homeError = null;
        });
        return;
      } catch (e) {
        if (!mounted) return;
        if (go == 2) {
          if (_home == null) setState(() => _homeError = '$e');
          return;
        }
        await Future.delayed(Duration(seconds: go == 0 ? 1 : 3));
        if (!mounted) return;
      }
    }
  }

  /// A part of "Next up" (admin_next_up): its count, or a field.
  int _nx(String k, [String f = 'n']) {
    final p = _nextUp?[k];
    return p is Map ? ((p[f] as num?)?.toInt() ?? 0) : 0;
  }

  String _nxName(String k) {
    final p = _nextUp?[k];
    final s = p is Map ? '${p['name'] ?? ''}'.trim() : '';
    return s;
  }

  /// The Claim plan's count for one step (Home's numbers).
  int _planCount(String action) {
    final p = _home?['plan'];
    final c = p is Map ? p['counts'] : null;
    return c is Map ? ((c[action] as num?)?.toInt() ?? 0) : 0;
  }

  /// What you could do, in four cards (Jonathan, 9 Nov 2026). Each
  /// line opens the place where it is done; a line with nothing behind
  /// it is left out. The jobs are Next up's, so a line and the job it
  /// opens never disagree.
  List<HomeGroup> _homeGroups() {
    final jobs = {for (final j in _nextJobs(_groups())) j.kind: j};
    final g = _groups();
    void open(String kind) => jobs[kind]?.open();
    String nm(String k, String fallback) {
      final s = _nxName(k);
      return s.isEmpty ? fallback : s;
    }

    final feedback = _nx('menu', 'feedback');
    final waitReply = _nx('replied_wait');
    final looked = _nx('claim_look');
    final signupAcc = _nx('signup');

    final waiting = <HomeRow>[
      if (waitReply > 0 && jobs['replied'] != null)
        HomeRow('A space wrote back: answer them', () => open('replied'),
            count: waitReply, waiting: true),
      if (_chatsUnread > 0)
        HomeRow('An owner wrote to us in Chats', () => _showTool('chats'),
            count: _chatsUnread, waiting: true),
      if (feedback > 0)
        HomeRow('A nomad wrote to us', () => _showTool('feedback'),
            count: feedback, waiting: true),
      if (_passOn.isNotEmpty)
        HomeRow('Pass on a request a nomad sent', () => open('enquiries'),
            count: _passOn.length, waiting: true),
      if (_held.isNotEmpty)
        HomeRow('Decide a claim', () => open('claims'),
            count: _held.length, waiting: true),
      if (_orders.isNotEmpty)
        HomeRow('Match a payment to its space', () => open('payments'),
            count: _orders.length, waiting: true),
      if (_ownerDrafts.isNotEmpty)
        HomeRow('An owner sent a change to their page', () => open('ownerchanges'),
            count: _ownerDrafts.length, waiting: true),
      if (looked > 0)
        HomeRow(
            looked == 1
                ? '${nm('claim_look', 'A space')} opened their claim page: ask if they have questions'
                : 'Spaces opened their claim page: ask if they have questions',
            () => open('claimlook'),
            count: looked > 1 ? looked : null,
            waiting: true),
      if (signupAcc > 0)
        HomeRow(
            signupAcc == 1
                ? '${nm('signup', 'A space')} made an account: tell them the page is theirs'
                : 'Spaces made an account: tell them the page is theirs',
            () => open('signup'),
            count: signupAcc > 1 ? signupAcc : null,
            waiting: true),
      if (_signups.isNotEmpty)
        HomeRow(
            _signups.length == 1
                ? 'Decide a sign-up: ${_signups.first['name'] ?? 'a space'}'
                : 'Decide sign-ups and suggestions',
            () => open('signups'),
            count: _signups.length > 1 ? _signups.length : null,
            waiting: true),
      if (_closed.isNotEmpty)
        HomeRow('Remove spaces that have closed for good', () => open('closed'),
            count: _closed.length),
    ];

    final r1 = _home?['plan'] is Map ? Map<String, dynamic>.from(_home!['plan'] as Map) : null;
    final round1Left = r1 == null
        ? 0
        : ((r1['round1'] as num?)?.toInt() ?? 0) - ((r1['round1_sent'] as num?)?.toInt() ?? 0);
    final otherWays = _planCount('whatsapp') + _planCount('facebook') + _planCount('form');
    final claim = <HomeRow>[
      if (round1Left > 0)
        HomeRow('Round 1 emails to send', () => _showTool('claimplan'), count: round1Left)
      else if (_planCount('email') > 0)
        HomeRow('Spaces to email', () => _showTool('claimplan'), count: _planCount('email')),
      if (_planCount('instagram') > 0)
        HomeRow('Message on Instagram', () => _showTool('claimplan'),
            count: _planCount('instagram')),
      if (otherWays > 0)
        HomeRow('Message on WhatsApp, Facebook or their form', () => _showTool('claimplan'),
            count: otherWays),
      if (_nx('follow_up') > 0 && jobs['followup'] != null)
        HomeRow('Follow-ups that have come due', () => open('followup'),
            count: _nx('follow_up')),
      if (_nx('new_page') > 0 && jobs['newpage'] != null)
        HomeRow('Say hello to spaces with a new page', () => open('newpage'),
            count: _nx('new_page')),
      if (jobs['tidyreplies'] != null)
        HomeRow('Tidy old "they wrote back" cards', () => open('tidyreplies')),
    ];

    final webflow = _drafts.length + _approvedTonight.length;
    final candidates = _nx('candidate') > 0 ? _nx('candidate') : _candidateCount;
    final pages = <HomeRow>[
      if (webflow > 0)
        HomeRow('Release a page that is ready in Webflow', () => open('webflow'),
            count: webflow),
      if (g.ready.isNotEmpty)
        HomeRow('Approve a new page', () => open('ready'), count: g.ready.length),
      if (g.needsRegion.isNotEmpty)
        HomeRow('Unblock a page', () => open('region'), count: g.needsRegion.length),
      if (_nx('photos') > 0 && jobs['photos'] != null)
        HomeRow('Pages short of photos', () => open('photos'), count: _nx('photos')),
      if (jobs['page'] != null)
        HomeRow('Look over a page: ${nm('page', 'the next one')}', () => open('page')),
      if (g.fresh.isNotEmpty)
        HomeRow('Decide a space added on the map', () => open('fresh'),
            count: g.fresh.length),
      if (candidates > 0 && jobs['candidates'] != null)
        HomeRow('New candidates to say yes or no to', () => open('candidates'),
            count: candidates),
      if (_sitemapCount > 0)
        HomeRow('Add sitemap entries', () => open('sitemap'), count: _sitemapCount),
    ];

    final right = <HomeRow>[
      if (_nx('prices') > 0)
        HomeRow('Price changes waiting for your Go', () => _showTool('prices'),
            count: _nx('prices')),
      if (_nx('drafts') > 0 && jobs['drafts'] != null)
        HomeRow('Page upgrades waiting for your Go', () => open('drafts'),
            count: _nx('drafts')),
      if (_updates.isNotEmpty)
        HomeRow('Clean-up: visitors\' suggestions', () => open('updates'),
            count: _updates.length),
      if (_wishesNew > 0)
        HomeRow('Owners asked for something new', () => _showTool('owneractivity'),
            count: _wishesNew),
    ];

    return [
      HomeGroup('To handle', waiting,
          urgent: true,
          info: 'Things where someone is waiting on us, or a quick decision is '
              'due: a space or a nomad who wrote, owners who looked at '
              'claiming, sign-ups to decide, and closed places to take off the '
              'site. A red dot means a person is waiting for an answer, so '
              'those are best done first. The number beside Home in the menu '
              'adds up the red-dot lines, and while there are any this card '
              'sits at the top of Home.'),
      HomeGroup('Get spaces to claim', claim,
          info: 'Writing to spaces that have a page on nomadwise.io but have '
              'not claimed it yet. Each line is one way to reach them (email, '
              'Instagram, WhatsApp, Facebook, their contact form), taken from '
              'the Claim plan in Outreach. Every claim is an owner who keeps '
              'their page up to date, and who may later go Premium.'),
      HomeGroup('Pages', pages,
          info: 'Getting pages onto nomadwise.io and in good shape: pages ready '
              'to release in Webflow, new pages to approve, pages short of '
              'photos, a page to look over, and places found online '
              '(candidates) to say yes or no to.'),
      HomeGroup('Keep pages right', right,
          info: 'Keeping what the live pages say correct: price changes and '
              'page upgrades waiting for your Go, suggestions from visitors, '
              'and things owners have asked us for.'),
    ];
  }

  /// The number beside Home: how many things someone is waiting on us
  /// for, the red-dot lines added up (4 sign-ups to decide is 4, not
  /// 1 line; Jonathan, 9 Nov 2026: "i dont know what the 1 against home
  /// relates to").
  int _homeWaiting() => _homeGroups()
      .expand((g) => g.rows)
      .where((r) => r.waiting)
      .fold(0, (n, r) => n + (r.count ?? 1));

  Widget _homeScreen(bool wide) {
    final ready = _inbox != null && _nextUpRead;
    return HomeView(
      data: _home,
      error: _homeError,
      listings: _listingsGoal,
      groups: ready
          ? _homeGroups()
          : const [HomeGroup('Reading what there is to do…', [])],
      onRefresh: () async {
        await Future.wait([_loadHome(), _loadNextUp(), _load()]);
      },
      onPagesDay: (day) => showPagesDay(context,
          day: day,
          load: () => _supabase.adminPagesLiveOn(day),
          openSpace: (id, name) => openSpaceProfile(context, id, name)),
      onOutreachWeek: (week, who) => showOutreachWeek(context,
          week: week,
          who: who,
          load: () => _supabase.adminOutreachWeek(week),
          openSpace: (id, name) => openSpaceProfile(context, id, name)),
      actions: [
        if (!wide)
          IconButton(
              tooltip: 'Search spaces, owners and claims',
              onPressed: _openSearch,
              icon: const Icon(Icons.search)),
        const HealthButton(),
        const SizedBox(width: 4),
      ],
    );
  }

  // ------------------------------------------------------------- today

  /// Today (Jonathan, 3 Nov 2026: "more intuitive ... very simple
  /// parts, step by step. Do this next, then this, and then this"):
  /// the team lands here. Every job from Next up, one at a time: what
  /// it is, why, the steps it takes, one button that opens where it is
  /// done, Skip for today, and the ones after it. The control centre
  /// is one tap away (the menu, or ?admin=centre).
  bool _homeOpen = true;

  /// A job from the list "Then this", brought to the top by a tap.
  String? _todayPick;

  /// Skipped for the rest of the day, and how many were done today,
  /// kept on this device by date.
  Set<String> _todaySkip = {};
  int _todayDone = 0;
  String _todayDate = '';

  /// The job last opened from Today (its kind and title): when it has
  /// gone from the list, or moved on to another space, it was done.
  (String, String)? _homeOpened;

  static String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadToday() async {
    final today = _dateKey(DateTime.now());
    try {
      final p = await SharedPreferences.getInstance();
      final same = p.getString('today_date') == today;
      if (!mounted) return;
      setState(() {
        _todayDate = today;
        _todaySkip =
            same ? (p.getStringList('today_skip') ?? const []).toSet() : <String>{};
        _todayDone = same ? (p.getInt('today_done') ?? 0) : 0;
      });
      if (!same) {
        await p.setString('today_date', today);
        await p.setStringList('today_skip', const []);
        await p.setInt('today_done', 0);
      }
    } catch (_) {
      _todayDate = today;
    }
  }

  void _saveToday() {
    final date = _todayDate;
    final skip = _todaySkip.toList();
    final done = _todayDone;
    SharedPreferences.getInstance().then((p) async {
      await p.setString('today_date', date);
      await p.setStringList('today_skip', skip);
      await p.setInt('today_done', done);
    }).catchError((_) {});
  }

  /// A new day since the screen was opened: start the day afresh.
  void _todayRollOver() {
    final today = _dateKey(DateTime.now());
    if (_todayDate.isEmpty || _todayDate == today) return;
    _todayDate = today;
    _todaySkip = <String>{};
    _todayDone = 0;
    _saveToday();
  }

  /// Every job there is now, in order, without the ones skipped today;
  /// the one picked from "Then this" first.
  List<_NextJob> _todayJobs() {
    final all = _nextJobs(_groups())
        .where((j) => !_todaySkip.contains(j.kind))
        .toList();
    final i = all.indexWhere((j) => j.kind == _todayPick);
    if (i > 0) all.insert(0, all.removeAt(i));
    return all;
  }

  void _todayCheckDone() {
    final opened = _homeOpened;
    if (opened == null || !mounted) return;
    final still = _nextJobs(_groups())
        .any((j) => j.kind == opened.$1 && j.title == opened.$2);
    if (still) return;
    setState(() {
      _todayRollOver();
      _homeOpened = null;
      _todayDone++;
      if (_todayPick == opened.$1) _todayPick = null;
    });
    _saveToday();
  }

  void _todayStart(_NextJob job) {
    _homeOpened = (job.kind, job.title);
    job.open();
  }

  void _todaySkipJob(_NextJob job) {
    setState(() {
      _todayRollOver();
      _todaySkip.add(job.kind);
      if (_todayPick == job.kind) _todayPick = null;
    });
    _saveToday();
  }

  /// What a job is, in a word or two, above its title.
  static String _todayCategory(String kind) => switch (kind) {
        'enquiries' || 'claims' || 'payments' || 'chats' || 'replied' =>
          'Someone is waiting on us',
        'claimlook' || 'signup' || 'newpage' || 'followup' ||
        'tidyreplies' =>
          'Outreach',
        'ready' || 'drafts' || 'prices' || 'ownerchanges' || 'updates' ||
        'signups' =>
          'Waiting for your Go',
        _ => 'Pages',
      };

  /// The steps a job takes, the same for every job of its kind.
  static List<String> _todaySteps(String kind) => switch (kind) {
        'enquiries' => const [
            'Read the enquiry',
            'Choose who it goes to',
            'Check the emails and send them'
          ],
        'claims' => const [
            'See who is claiming and for which space',
            'Approve it, or turn it down',
            'The owner hears from us by email'
          ],
        'payments' => const [
            'Look at the payment',
            'Match it to its space'
          ],
        'chats' => const [
            'Open the chat and read their message',
            'Write your answer and send it'
          ],
        'replied' => const [
            'Read what they wrote',
            'Write your answer',
            'Send it, or press "I sent it" if you answered by email'
          ],
        'tidyreplies' => const [
            'Read each old reply',
            'Tap Still talking, Done with them, or Not now'
          ],
        'claimlook' => const [
            'See when they looked, and from where',
            'Write a short note: by email, or WhatsApp',
            'Check it and send it'
          ],
        'signup' => const [
            'See the account and the space it matches',
            'Tell them the page is theirs to claim',
            'Check it and send it'
          ],
        'newpage' => const [
            'Check their new page',
            'Write hello: by email, or WhatsApp when there is no address',
            'Check it and send it'
          ],
        'followup' => const [
            'See what we sent them, and when',
            'Write the follow-up',
            'Check it and send it'
          ],
        'signups' => const [
            'Find the place on Google',
            'Queue it for the site, or say why not'
          ],
        'updates' => const [
            'Read the visitor\'s suggestion',
            'Change the page, or turn it down'
          ],
        'ownerchanges' => const [
            'Compare their change with the page',
            'Approve it, or send it back with a note'
          ],
        'ready' => const [
            'Read the page we prepared',
            'Approve it'
          ],
        'drafts' => const [
            'Read the page now beside the upgrade',
            'Give your Go, or change the words first'
          ],
        'prices' => const [
            'Compare the old prices with the new',
            'Give your Go'
          ],
        'fresh' => const [
            'Look at the space on the map',
            'For the site, or not'
          ],
        'candidates' => const [
            'Look at the best bet on the list',
            'List it, or say why not'
          ],
        'photos' => const [
            'Find better photos of the space',
            'Add them'
          ],
        'page' => const [
            'Read the page',
            'Change it, ask for an upgrade, or say there is nothing to change'
          ],
        'webflow' => const [
            'Open the draft in Webflow',
            'Add the words',
            'Publish'
          ],
        'closed' => const [
            'Check the place on Google',
            'Retire the page, or say it is still open'
          ],
        'region' => const [
            'See what is blocking the page',
            'Fix it (usually the city page)'
          ],
        'sitemap' => const [
            'Add the entries in Webflow',
            'Mark them as added'
          ],
        _ => const ['Open it', 'Do the job'],
      };

  Widget _todayScreen(bool wide) {
    final ready = _inbox != null && _nextUpRead;
    final jobs = ready ? _todayJobs() : const <_NextJob>[];
    final skipped = ready
        ? _nextJobs(_groups()).where((j) => _todaySkip.contains(j.kind)).length
        : 0;
    final total = _todayDone + jobs.length;
    final side = MediaQuery.sizeOf(context).width >= 1180;
    Widget waitingCard() {
      final w = _nextUp?['waiting'];
      final m = w is Map ? Map<String, dynamic>.from(w) : const {};
      int k(String f) => (m[f] as num?)?.toInt() ?? 0;
      Widget line(String a, int n) => Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(
                  child: Text(a,
                      style: const TextStyle(
                          fontSize: 13.5, color: Brand.ink))),
              Text('$n',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800)),
            ]),
          );
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Brand.surface,
            border: Border.all(color: Brand.border),
            borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('WAITING ON OTHERS, NOTHING TO DO',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: Brand.inkSecondary)),
          line('Spaces we wrote to, no answer yet', k('n')),
          line('Follow-ups planned for later', k('later')),
          const SizedBox(height: 8),
          const Text(
              'When one of them answers, or a follow-up date comes, it '
              'moves into Today by itself.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
        ]),
      );
    }

    Widget thenThis(List<_NextJob> rest) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Brand.surface,
              border: Border.all(color: Brand.border),
              borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('THEN THIS',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .6,
                    color: Brand.inkSecondary)),
            const SizedBox(height: 8),
            for (var i = 0; i < rest.length && i < 8; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _todayPick = rest[i].kind),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 9),
                      decoration: BoxDecoration(
                          border: Border.all(color: Brand.hairline),
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        _todayNumber('${i + 2}', on: false),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(rest[i].title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700)),
                                Text(_todayCategory(rest[i].kind),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: Brand.inkSecondary)),
                              ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            if (rest.length > 8)
              Text('and ${rest.length - 8} more',
                  style: const TextStyle(
                      fontSize: 12.5, color: Brand.inkSecondary)),
            if (rest.isEmpty)
              const Text('Nothing after this one.',
                  style: TextStyle(fontSize: 13, color: Brand.inkSecondary)),
          ]),
        );

    Widget doneCard() => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
          decoration: BoxDecoration(
              color: Brand.surface,
              border: Border.all(color: Brand.border),
              borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                  color: Brand.successTint, shape: BoxShape.circle),
              child: const Icon(Icons.check, size: 30, color: Brand.success),
            ),
            const SizedBox(height: 12),
            const Text('All done for today',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
                skipped > 0
                    ? 'Nothing else needs you. $skipped skipped for today.'
                    : 'Nothing else needs you.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14, color: Brand.inkSecondary)),
            if (skipped > 0) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                  onPressed: () {
                    setState(() => _todaySkip.clear());
                    _saveToday();
                  },
                  child: const Text('Show the skipped ones again')),
            ],
          ]),
        );

    Widget jobCard(_NextJob job) {
      final steps = _todaySteps(job.kind);
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        decoration: BoxDecoration(
            color: Brand.surface,
            border: Border.all(color: Brand.border),
            borderRadius: BorderRadius.circular(16),
            boxShadow: Brand.shadowResting),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('DO THIS NEXT',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .6,
                        color: Brand.accent)),
                Text(_todayCategory(job.kind),
                    style: const TextStyle(
                        fontSize: 12.5, color: Brand.inkSecondary)),
              ]),
          const SizedBox(height: 8),
          Text(job.title,
              style: const TextStyle(
                  fontSize: 21, fontWeight: FontWeight.w800, height: 1.25)),
          const SizedBox(height: 6),
          Text(job.detail,
              style: const TextStyle(
                  fontSize: 14, height: 1.5, color: Brand.inkSecondary)),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Brand.field, borderRadius: BorderRadius.circular(12)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('HOW IT GOES, ${steps.length} STEPS',
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6,
                          color: Brand.inkSecondary)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        _todayNumber('${i + 1}', on: i == 0),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(steps[i],
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: i == 0
                                        ? FontWeight.w700
                                        : FontWeight.w500))),
                      ]),
                    ),
                ]),
          ),
          const SizedBox(height: 16),
          Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                    onPressed: () => _todayStart(job),
                    child: Text(job.button)),
                if (job.second != null && job.onSecond != null)
                  OutlinedButton(
                      onPressed: () {
                        _homeOpened = (job.kind, job.title);
                        job.onSecond!();
                      },
                      child: Text(job.second!)),
                TextButton(
                    onPressed: () => _todaySkipJob(job),
                    style: TextButton.styleFrom(
                        foregroundColor: Brand.inkSecondary),
                    child: const Text('Skip for today')),
              ]),
          const SizedBox(height: 8),
          const Text(
              'The button opens the screen where you do it. Nothing is sent until '
              'you press Send there. Come back to Today when it is done: the '
              'next one is waiting.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
        ]),
      );
    }

    final first = jobs.isEmpty ? null : jobs.first;
    final rest = jobs.length > 1 ? jobs.sublist(1) : const <_NextJob>[];
    final main = first == null ? doneCard() : jobCard(first);
    final right = Column(children: [
      if (first != null) ...[thenThis(rest), const SizedBox(height: 14)],
      waitingCard(),
    ]);
    final pct = total == 0 ? 1.0 : _todayDone / total;

    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(
        title: const Text('Today'),
        actions: [
          IconButton(
              tooltip: 'Search spaces, owners and claims',
              onPressed: _openSearch,
              icon: const Icon(Icons.search)),
          if (!wide)
            TextButton(
                onPressed: () => _showTool(null),
                child: const Text('Control centre')),
          const SizedBox(width: 6),
        ],
      ),
      body: !ready
          ? const Center(child: CircularProgressIndicator(color: Brand.red))
          : RefreshIndicator(
              onRefresh: () async {
                await _loadNextUp();
              },
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                    wide ? 32 : 14, 18, wide ? 32 : 14, 40),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!wide) ...[
                              _topSearch(),
                              const SizedBox(height: 14),
                            ],
                            Text(
                                jobs.isEmpty
                                    ? 'Nothing left for today.'
                                    : '${jobs.length} ${jobs.length == 1 ? 'thing' : 'things'} to do. '
                                        'Work from the top; whatever is left waits for tomorrow.',
                                style: const TextStyle(
                                    fontSize: 14,
                                    color: Brand.inkSecondary)),
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                      value: pct,
                                      minHeight: 8,
                                      color: Brand.success,
                                      backgroundColor: Brand.field),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text('$_todayDone of $total done today',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Brand.success)),
                            ]),
                            const SizedBox(height: 16),
                            if (side)
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: main),
                                    const SizedBox(width: 20),
                                    SizedBox(width: 330, child: right),
                                  ])
                            else ...[
                              main,
                              const SizedBox(height: 14),
                              right,
                            ],
                            if (skipped > 0 && first != null) ...[
                              const SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                    onPressed: () {
                                      setState(() => _todaySkip.clear());
                                      _saveToday();
                                    },
                                    child: Text(
                                        '$skipped skipped for today: show them again')),
                              ),
                            ],
                          ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  static Widget _todayNumber(String n, {required bool on}) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: on ? Brand.accent : Brand.surface,
            border: Border.all(color: on ? Brand.accent : Brand.border),
            shape: BoxShape.circle),
        child: Text(n,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: on ? Colors.white : Brand.inkSecondary)),
      );

  /// One thing at a time (Jonathan, 5 Oct 2026): the next job, why,
  /// and one button that goes straight to it. "Skip for now" shows
  /// the one after.
  Widget _nextUpCard(
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g,
      {bool beside = false}) {
    // Typing (a search, a note): the list below needs the room.
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    final all = _nextJobs(g);
    final jobs = all.where((j) => !_skipped.contains(j.kind)).toList();
    final hidden = all.length - jobs.length;
    // [beside]: in its own column to the right of the list (a wide
    // screen). On a phone the card is a smaller one: the same job and
    // buttons, less around them (Jonathan, 7 Oct 2026).
    final small = _smallScreen && !beside;
    Widget shell(List<Widget> children) => Container(
          width: double.infinity,
          margin: beside
              ? const EdgeInsets.fromLTRB(0, 12, 14, 4)
              : small
                  ? const EdgeInsets.fromLTRB(12, 8, 12, 2)
                  : const EdgeInsets.fromLTRB(14, 12, 14, 4),
          padding: small
              ? const EdgeInsets.fromLTRB(12, 9, 10, 6)
              : const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Brand.accent, width: 1.5),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children),
        );
    const label = Text('NEXT UP',
        style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: .6,
            color: Brand.accent));
    // One line, out of the way of the list below: tap it to open.
    Widget oneLine(String text, {int more = 0}) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          child: Material(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                _nextUpFolded = false;
                _topAway = false;
                _nextUpExpanded = true;
              }),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Brand.accent),
                ),
                child: Row(children: [
                  label,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                  ),
                  if (more > 0)
                    Text('+$more',
                        style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
                  const Icon(Icons.expand_more, size: 20, color: Brand.inkSecondary),
                ]),
              ),
            ),
          ),
        );
    final away = _topAway && _smallScreen;
    if (!_nextUpRead) {
      if (away) return oneLine('Finding the next thing...');
      return shell([
        label,
        const SizedBox(height: 6),
        const Text('Finding the next thing...',
            style: TextStyle(fontSize: 14, color: Brand.inkSecondary)),
      ]);
    }
    if (jobs.isEmpty) {
      if (away) {
        return oneLine(all.isEmpty
            ? 'Nothing is waiting. All clear.'
            : 'You have skipped everything that is waiting.');
      }
      return shell([
        label,
        const SizedBox(height: 6),
        Text(
            all.isEmpty
                ? 'Nothing is waiting. All clear.'
                : 'You have skipped everything that is waiting.',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        if (all.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () => setState(_skipped.clear),
              child: const Text('Start again')),
        ],
      ]);
    }
    final job = jobs.first;
    if ((_nextUpFolded && !beside) || away || (!beside && !_nextUpExpanded)) {
      // You are in the job, in the list below: it opens again when
      // something is decided, or on "Show". Or, on a phone, you have
      // scrolled the list: it opens again at the top of the list, or
      // on "Show". Beside the list it is in nobody's way and stays.
      return oneLine(job.title, more: jobs.length - 1);
    }
    final after = jobs.skip(1).take(3).map((j) => j.title).toList();
    // On a phone the buttons are a size smaller.
    final tight = small
        ? const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap)
        : null;
    return shell([
      Row(children: [
        label,
        const Spacer(),
        if (jobs.length > 1)
          Text('${jobs.length - 1} more after this',
              style: const TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
        if (!beside)
          IconButton(
            tooltip: 'Fold away',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _nextUpExpanded = false),
            icon: const Icon(Icons.expand_less, size: 20, color: Brand.inkSecondary),
          ),
      ]),
      SizedBox(height: small ? 3 : 6),
      Text(job.title,
          style: TextStyle(
              fontSize: small ? 15 : 17, fontWeight: FontWeight.w800)),
      SizedBox(height: small ? 2 : 4),
      Text(job.detail,
          maxLines: small ? 2 : null,
          overflow: small ? TextOverflow.ellipsis : null,
          style: TextStyle(
              fontSize: small ? 12.5 : 13,
              height: small ? 1.35 : 1.45,
              color: Brand.inkSecondary)),
      SizedBox(height: small ? 6 : 10),
      Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton(
                onPressed: job.open, style: tight, child: Text(job.button)),
            if (job.second != null && job.onSecond != null)
              OutlinedButton(
                  onPressed: job.onSecond,
                  style: tight,
                  child: Text(job.second!)),
            TextButton(
                onPressed: () => setState(() => _skipped.add(job.kind)),
                style: TextButton.styleFrom(
                    foregroundColor: Brand.inkSecondary,
                    visualDensity: small ? VisualDensity.compact : null,
                    tapTargetSize:
                        small ? MaterialTapTargetSize.shrinkWrap : null),
                child: Text(small ? 'Skip' : 'Skip for now')),
          ]),
      // What comes after: a list beside the list, one line under the
      // card on a laptop, left out on a phone.
      if (after.isNotEmpty && beside) ...[
        const SizedBox(height: 12),
        const Text('THEN',
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: .6,
                color: Brand.inkMuted)),
        for (final t in after)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(t,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, height: 1.35, color: Brand.inkSecondary)),
          ),
      ] else if (after.isNotEmpty && !small) ...[
        const SizedBox(height: 8),
        Text('Then: ${after.join('  ·  ')}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
      ],
      if (hidden > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              onPressed: () => setState(_skipped.clear),
              style: TextButton.styleFrom(
                  foregroundColor: Brand.inkMuted,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: Text(hidden == 1
                  ? 'Show the 1 you skipped'
                  : 'Show the $hidden you skipped')),
        ),
    ]);
  }

  /// Everything waiting on us, in one line: tap an item to go there.
  Widget _todayStrip(
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g) {
    String n(int x, String one, String many) => '$x ${x == 1 ? one : many}';
    final items = <(String, String, Color)>[
      if (_passOn.isNotEmpty)
        (n(_passOn.length, 'enquiry to pass on', 'enquiries to pass on'),
            'enquiries', Brand.red),
      if (_held.isNotEmpty)
        (n(_held.length, 'claim to decide', 'claims to decide'), 'paid',
            Brand.success),
      if (_orders.isNotEmpty)
        (n(_orders.length, 'payment to match', 'payments to match'), 'paid',
            Brand.success),
      if (_ownerDrafts.isNotEmpty)
        (n(_ownerDrafts.length, 'owner change', 'owner changes'), 'owner',
            Brand.goldTextDark),
      if (g.ready.isNotEmpty)
        (n(g.ready.length, 'page to approve', 'pages to approve'), 'ready',
            Brand.accent),
      if (g.needsRegion.isNotEmpty)
        (n(g.needsRegion.length, 'blocked', 'blocked'), 'region',
            Brand.goldTextDark),
      if (g.fresh.isNotEmpty)
        (n(g.fresh.length, 'new space', 'new spaces'), 'fresh', Brand.violet),
      if (_drafts.length + _approvedTonight.length > 0)
        (
          n(_drafts.length + _approvedTonight.length, 'page in Webflow',
              'pages in Webflow'),
          'drafts',
          Brand.inkSecondary
        ),
      if (_sitemapCount > 0)
        (n(_sitemapCount, 'sitemap entry', 'sitemap entries'), 'sitemap',
            Brand.goldTextDark),
      if (_homeSitemapCount > 0)
        (
          n(_homeSitemapCount, 'coliving sitemap entry',
              'coliving sitemap entries'),
          'col_sitemap',
          Brand.goldTextDark
        ),
      // The last step of adding a space we found ourselves: make
      // contact (Jonathan, 25 Oct 2026: "so it gets done").
      if (_makeContactCount > 0)
        (n(_makeContactCount, 'space to make contact with',
                'spaces to make contact with'),
            '_contact', Brand.logoNavy),
    ];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
          color: Brand.surface,
          border: Border(bottom: BorderSide(color: Brand.hairline))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(children: [
          const Text('TO DO',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: Brand.inkMuted)),
          const SizedBox(width: 10),
          if (items.isEmpty)
            const Text('Nothing waiting. All clear.',
                style: TextStyle(fontSize: 13, color: Brand.success))
          else
            for (final (label, key, color) in items)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: color.withValues(alpha: .10),
                  side: BorderSide.none,
                  label: Text(label,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: color)),
                  onPressed: () => key == '_contact'
                      ? _nextUpOpen('newpage', const AdminOutreachScreen())
                      : _goToGroup(key),
                ),
              ),
        ]),
      ),
    );
  }

  /// Owners · Pages, each with what is waiting in it (Clean-up is in
  /// Page upgrades since 20 Oct 2026).
  Widget _sectionSwitch(
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g,
      String current) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: Brand.field, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          for (final (key, label, groupKeys)
              in _sections.where((s) => s.$1 != 'cleanup'))
            Expanded(
              // A pointing hand, and labels that are not picked up as
              // text: the page around them is selectable, which gave
              // these tabs a typing cursor (Jonathan, 5 Oct 2026).
              child: _tapArea(GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (key == current) return;
                  // The first group in it with work, else its first.
                  final todo = <String, int>{
                    'paid': _held.length + _orders.length,
                    'owner': _ownerDrafts.length,
                    'fresh': g.fresh.length,
                    'preparing': g.preparing.length,
                    'region': g.needsRegion.length,
                    'ready': g.ready.length,
                    'drafts': _drafts.length + _approvedTonight.length,
                    'sitemap': _sitemapCount,
                  };
                  _goToGroup(groupKeys.firstWhere(
                      (k) => (todo[k] ?? 0) > 0,
                      orElse: () => groupKeys.first));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: key == current ? Brand.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: key == current
                        ? [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: .06),
                                blurRadius: 4,
                                offset: const Offset(0, 1))
                          ]
                        : null,
                  ),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(label,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: key == current
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: key == current
                                    ? Brand.ink
                                    : Brand.inkSecondary)),
                        if (_sectionTodo(key, g) > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                                color: Brand.accent,
                                borderRadius: BorderRadius.circular(9)),
                            child: Text('${_sectionTodo(key, g)}',
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white)),
                          ),
                        ],
                      ]),
                ),
              )),
            ),
        ]),
      ),
    );
  }


  /// How many coliving homes are at each step, for the Coliving switch
  /// before its list has been opened.
  Future<void> _loadColCounts() async {
    try {
      final r = await _supabase.colivingBoard();
      final homes = r['homes'] is List ? r['homes'] as List : const [];
      final c = <String, int>{for (final s in ColivingTab.stages) s.$1: 0};
      for (final h in homes) {
        if (h is Map && c.containsKey('${h['stage']}')) {
          c['${h['stage']}'] = c['${h['stage']}']! + 1;
        }
      }
      try {
        c['owners'] = await _supabase.colivingOwnersWaiting();
      } catch (_) {}
      try {
        // Decisions waiting for a founder on the Market page.
        final m = await _supabase.market();
        c['market'] = (m['asks'] as List? ?? const [])
            .where((a) => a is Map && a['chosen'] == null)
            .length;
      } catch (_) {}
      if (mounted && '$c' != '$_colCounts') setState(() => _colCounts = c);
    } catch (_) {}
  }

  /// Under Owners · Pages: Coworking & cafes or Coliving (Jonathan,
  /// 23 Dec 2026, from the mock-up he approved). Each with what waits
  /// there; on the Coliving side, + Add a home.
  Widget _kindSwitch(
      String kind,
      ({
        List<Map<String, dynamic>> ready,
        List<Map<String, dynamic>> needsRegion,
        List<Map<String, dynamic>> preparing,
        List<Map<String, dynamic>> fresh
      }) g) {
    bool col(Map<String, dynamic> v) => v['type'] == 'coliving';
    int n(List<Map<String, dynamic>> l, bool want) =>
        l.where((v) => col(v) == want).length;
    final work = n(g.fresh, false) + n(g.needsRegion, false) +
        n(g.ready, false) + n([..._drafts, ..._approvedTonight], false);
    final homes = (_colCounts['ready'] ?? 0) + (_colCounts['checked'] ?? 0) +
        n(g.fresh, true) + n(g.needsRegion, true) + n(g.ready, true) +
        n([..._drafts, ..._approvedTonight], true) + _homeSitemapCount;
    Widget pill(String k, IconData icon, String label, int count) {
      final on = k == kind;
      return _tapArea(GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (on) return;
          setState(() {
            _kind = k;
            if (k == 'coliving') {
              final first = ['ready', 'checked', 'approved', 'found']
                  .firstWhere((s) => (_colCounts[s] ?? 0) > 0,
                      orElse: () => 'found');
              _groupKey = n(g.ready, true) > 0 ? 'ready' : _colKey(first);
            } else {
              const steps = ['fresh', 'preparing', 'region', 'ready', 'drafts'];
              final have = <String, int>{
                'fresh': n(g.fresh, false),
                'preparing': n(g.preparing, false),
                'region': n(g.needsRegion, false),
                'ready': n(g.ready, false),
                'drafts': n([..._drafts, ..._approvedTonight], false),
              };
              _groupKey = steps.firstWhere((s) => (have[s] ?? 0) > 0,
                  orElse: () => 'fresh');
            }
          });
          if (_tabScroll.hasClients) _tabScroll.jumpTo(0);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? Brand.ink : Brand.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? Brand.ink : Brand.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: on ? Colors.white : Brand.inkSecondary),
            const SizedBox(width: 7),
            Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : Brand.inkSecondary)),
            if (count > 0) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                    color: on ? Colors.white.withValues(alpha: .22) : Brand.field,
                    borderRadius: BorderRadius.circular(9)),
                child: Text('$count',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: on ? Colors.white : Brand.inkSecondary)),
              ),
            ],
          ]),
        ),
      ));
    }

    // The full width, so it starts at the left like the steps below.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          pill('work', Icons.work_outline, 'Coworking & cafes', work),
          pill('coliving', Icons.home_outlined, 'Coliving', homes),
          if (kind == 'coliving')
            OutlinedButton.icon(
              onPressed: _addColivingHome,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add a home'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Brand.accent,
                side: const BorderSide(color: Brand.accent),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                textStyle:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  /// + Add a home: a coliving home seen somewhere, into Found for
  /// Claude to check like the others (migration 432).
  Future<void> _addColivingHome() async {
    final name = TextEditingController();
    final town = TextEditingController();
    final country = TextEditingController();
    final web = TextEditingController();
    String? err;
    var busy = false;
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> save() async {
            if (name.text.trim().isEmpty) {
              set(() => err = 'Add the name of the home.');
              return;
            }
            set(() {
              busy = true;
              err = null;
            });
            try {
              await _supabase.colivingAdd(
                  name: name.text.trim(),
                  town: town.text.trim().isEmpty ? null : town.text.trim(),
                  country:
                      country.text.trim().isEmpty ? null : country.text.trim(),
                  website: web.text.trim().isEmpty ? null : web.text.trim());
              if (ctx.mounted) Navigator.pop(ctx, name.text.trim());
            } catch (e) {
              final s = '$e';
              final m = RegExp(r'message: (.*?)(, code: |\)$)').firstMatch(s);
              if (!ctx.mounted) return;
              set(() {
                busy = false;
                err = m?.group(1) ?? 'That did not save: $s';
              });
            }
          }

          InputDecoration box(String label, [String? hint]) => InputDecoration(
                labelText: label,
                hintText: hint,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8)),
                isDense: true,
              );
          return AlertDialog(
            title: const Text('Add a coliving home'),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                    'It goes into Found. Tick it there and Claude reads its '
                    'website against our criteria, like the others.',
                    style: TextStyle(
                        fontSize: 13, height: 1.4, color: Brand.inkSecondary)),
                const SizedBox(height: 14),
                TextField(
                    controller: name,
                    autofocus: true,
                    decoration: box('Name')),
                const SizedBox(height: 10),
                TextField(controller: town, decoration: box('Town or city')),
                const SizedBox(height: 10),
                TextField(controller: country, decoration: box('Country')),
                const SizedBox(height: 10),
                TextField(
                    controller: web,
                    keyboardType: TextInputType.url,
                    decoration: box('Website', 'Its own website, if you have it'),
                    onSubmitted: (_) => busy ? null : save()),
                if (err != null) ...[
                  const SizedBox(height: 10),
                  Text(err!,
                      style: const TextStyle(fontSize: 13, color: Brand.red)),
                ],
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? 'Adding…' : 'Add to Found')),
            ],
          );
        },
      ),
    );
    if (added == null || !mounted) return;
    setState(() {
      _kind = 'coliving';
      _groupKey = _colKey('found');
      _colivingRev++;
    });
    _loadColCounts();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$added is in Found. Tick it there to have Claude '
            'check it.')));
  }

  /// Something to press that is not a Material button: a pointing
  /// hand over all of it, and its words left out of text selection.
  Widget _tapArea(Widget child) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SelectionContainer.disabled(child: child),
      );

  /// The control centre's lists. [cleanup]: the Clean-up part of Page
  /// upgrades instead (Closed, No Location, Not for the site), on its
  /// own: no "Next up", To do line or Owners · Pages switch.
  Widget _pipeline({bool nextUpBeside = false, bool cleanup = false}) {
    final gAll = _groups();
    // Cafes and coworking spaces, or coliving homes (the switch under
    // Owners · Pages, 23 Dec 2026). A coliving step shows the coliving
    // side; Sitemap, Released and Candidates are the other side's.
    final asked = cleanup ? _cleanKey : _groupKey;
    final kind = cleanup
        ? 'work'
        : asked != null && asked.startsWith('col_')
            ? 'coliving'
            : asked != null && _workOnly.contains(asked)
                ? 'work'
                : _kind;
    bool ok(Map<String, dynamic> v) =>
        cleanup || (kind == 'coliving' ? v['type'] == 'coliving' : v['type'] != 'coliving');
    final g = (
      ready: gAll.ready.where(ok).toList(),
      needsRegion: gAll.needsRegion.where(ok).toList(),
      preparing: gAll.preparing.where(ok).toList(),
      fresh: gAll.fresh.where(ok).toList(),
    );
    final inWebflow = _drafts.where(ok).length + _approvedTonight.where(ok).length;
    final groups = <({String key, String label, int count, Color color,
        String hint, String empty})>[
      // Owners first: the people waiting on us (Jonathan, 29 Sep).
      (
        key: 'paid',
        label: 'Owners',
        count: _held.length + _paid.length + _orders.length + _started.length,
        color: Brand.success,
        hint: 'Everyone who has claimed a page, free or Premium. Claims '
            'waiting for a decision first, then payments needing a match, '
            'then forms started but not finished (last 30 days), then the '
            'Premium listings (paid, or made Premium by us) and the free '
            'pages with an owner on record.',
        empty: 'No claims or owners yet. Open a released page and tap '
            'Listing plan to mark the first one Verified.'
      ),
      (
        key: 'enquiries',
        label: 'Enquiries',
        count: _passOn.length,
        color: Brand.red,
        hint: 'Nomads who used Send an enquiry on a page with no owner yet, '
            'or that is Claimed. Pass each one on to the space: their reply '
            'goes straight to the nomad, and the email invites them to claim '
            'their page (or, if Claimed, mentions Premium). Premium spaces get '
            'theirs directly and never show here.',
        empty: 'No enquiries waiting. Enquiries for pages without an owner, '
            'or Claimed pages, land here to pass on.'
      ),
      (
        key: 'owner',
        label: 'Owner changes',
        count: _ownerDrafts.length,
        color: Brand.goldTextDark,
        hint: 'Changes owners submitted from their Owner account that wait '
            'for you: description, amenities, photos, contact, and on '
            'Premium pages the promotion or event for the advert slot. None '
            'of that is on the page until you put it there. Send back '
            'anything that oversells; the note reaches the owner. Opening '
            'hours and prices an owner saves go on the page by themselves '
            '(your phone is told), unless something about them looks '
            'unusual: then they wait here too.',
        empty: 'No owner changes waiting.'
      ),
      // First in the row (Jonathan, 30 Nov 2026: "Sitemap is always cut
      // off the list, but this is actually the one I most like to see").
      (
        key: 'sitemap',
        label: 'Sitemap',
        count: _sitemap.length +
            _sitemapRegions.length +
            _sitemapLocations.length +
            _sitemapCountries.length,
        color: Brand.goldTextDark,
        hint: 'Released listings needing a sitemap entry, plus a log of '
            'every region, location and country page set up since the log '
            'began. The directory pages matter most: one of them carries a '
            'whole city.',
        empty: 'Sitemap is up to date.'
      ),
      // Before New spaces: places the nightly job found, not spaces yet.
      // A backlog to work through, so it is not counted in To do.
      (
        key: 'candidates',
        label: 'Candidates',
        count: _candidateCount,
        color: Brand.violet,
        hint: '',
        empty: ''
      ),
      // The coliving homes' steps (ColivingTab), shown when the switch
      // says Coliving.
      for (final s in ColivingTab.stages)
        (
          key: _colKey(s.$1),
          label: s.$2,
          count: _colCounts[s.$1] ?? 0,
          color: s.$1 == 'ready' ? Brand.accent : Brand.violet,
          hint: '',
          empty: ''
        ),
      (
        key: 'col_sitemap',
        label: 'Sitemap',
        count: _homeSitemapCount,
        color: Brand.goldTextDark,
        hint: 'Coliving homes on nomadwise.io, and the pages of their '
            'countries, regions and areas, that need a sitemap entry.',
        empty: 'Sitemap is up to date.'
      ),
      (
        key: 'fresh',
        label: 'New spaces',
        count: g.fresh.length,
        color: Brand.violet,
        hint: 'Verified in the app, not on the site. Queue the ones '
            'worth a page.',
        empty: 'No new spaces waiting. Anything nomads add and you '
            'verify lands here.'
      ),
      (
        key: 'preparing',
        label: 'Queued',
        count: g.preparing.length,
        color: Brand.inkSecondary,
        hint: 'Queued, with a Region known. Approve the slug here to create '
            'the draft within about ten minutes, or wait a few minutes for '
            'the full proposal under Ready to approve. Nothing reaches '
            'Webflow without your Approve.',
        empty: 'Nothing queued.'
      ),
      // Blocked sits right after Queued: a queued space that is missing
      // its Region is the next thing to fix, not something to find at
      // the far end of the row.
      (
        key: 'region',
        label: 'Blocked',
        count: g.needsRegion.length,
        color: Brand.goldTextDark,
        hint: 'Blocked: a page needs a Country and a Region, and a slug no '
            'other listing uses. Fix the item to unblock.',
        empty: 'Nothing is blocked.'
      ),
      (
        key: 'ready',
        label: kind == 'coliving' ? 'Page to approve' : 'Ready to approve',
        count: g.ready.length,
        color: Brand.accent,
        hint: 'Check the proposal, then Approve. Within about ten minutes '
            'it becomes a draft in Webflow.',
        empty: 'Nothing to approve. Queue a space and its full proposal '
            'appears here within a few minutes.'
      ),
      (
        key: 'drafts',
        label: 'In Webflow',
        count: inWebflow,
        color: Brand.inkSecondary,
        hint: 'Approved. The draft and its Images entry are created within '
            'minutes, then it is yours to finish in Webflow: words, publish.',
        empty: 'No drafts waiting in Webflow.'
      ),
      (
        key: 'closed',
        label: 'Closed',
        count: _closed.length,
        color: Brand.red,
        hint: 'Google reports these places as no longer operating. '
            'Temporary closures are often worth waiting out; permanently '
            'closed usually means retire. Retire the page (it comes off the '
            'site, the address redirects to the city page) or say it is '
            'still open. Checked about monthly.',
        empty: 'No closures waiting. Every page is checked against Google '
            'about once a month; anything that closes lands here.'
      ),
      (
        key: 'nolocation',
        label: 'No Location',
        count: _noLocationCount,
        color: Brand.inkSecondary,
        hint: '',
        empty: ''
      ),
      (
        key: 'hidden',
        label: 'Not for the site',
        count: _hidden.length,
        color: Brand.inkMuted,
        hint: 'On Nomad Maps but kept off nomadwise.io, each with its '
            'reason. Bring back any of them at any time.',
        empty: 'Nothing has been marked as not for the site.'
      ),
      // The archive: every live page, searchable. Last because it is
      // reference, not work.
      (
        key: 'released',
        label: 'Released',
        count: _releasedTotal ?? _released.length,
        color: Brand.success,
        hint: 'Every page live on nomadwise.io, for looking one up. '
            'Nothing here needs doing.',
        empty: 'Nothing released yet.'
      ),
    ];
    var key = cleanup ? _cleanKey : _groupKey;
    // A group stays chosen when it empties (its empty note shows); the
    // Today strip and the two sections take you to the next work. The
    // control centre never shows a Clean-up group, nor Clean-up any
    // other.
    if (key == null ||
        !groups.any((x) => x.key == key) ||
        (_sectionOf(key) == 'cleanup') != cleanup) {
      if (cleanup) {
        key = 'closed';
      } else {
        const steps = ['enquiries', 'fresh', 'preparing', 'region', 'ready'];
        key = groups
            .firstWhere((x) => steps.contains(x.key) && x.count > 0,
                orElse: () => groups.firstWhere((x) => x.key == 'fresh'))
            .key;
      }
    }
    final current = groups.firstWhere((x) => x.key == key);

    final cards = switch (key) {
      'enquiries' => [
          _importLine(),
          if (_passed30 + _direct30 > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                  'Last 30 days: $_passed30 passed on, $_direct30 sent '
                  'straight to spaces'
                  '${_booked30 > 0 ? ', $_booked30 booked (customers told us)' : ''}.',
                  style: const TextStyle(
                      fontSize: 12.5, color: Brand.inkSecondary)),
            ),
          if (_stay90 > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                  'Somewhere to stay: $_stay90 of the last $_all90 '
                  '${_all90 == 1 ? 'enquiry' : 'enquiries'} (90 days) also '
                  'asked for it.',
                  style: const TextStyle(
                      fontSize: 12.5, color: Brand.inkSecondary)),
            ),
          _followupLine(),
          if (_passOn.isEmpty) _groupEmpty(current.empty),
          // One card per customer (migration 193): several enquiries
          // from the same person are passed on together.
          for (final grp in _passOnGroups())
            if (grp.length == 1)
              PassOnCard(
                key: ValueKey('passon-${grp.first['id']}'),
                e: grp.first,
                supabase: _supabase,
                onDone: _load,
                chooseSpace: _chooseEnquirySpace,
              )
            else
              PassOnGroupCard(
                key: ValueKey('passon-group-${grp.first['id']}'),
                items: grp,
                supabase: _supabase,
                onDone: _load,
                chooseSpace: _chooseEnquirySpace,
              ),
          if (_heldEnq.isNotEmpty) _heldEnquiriesCard(),
          if (_freeUsed.isNotEmpty) _freeUsedCard(),
          if (_replies.isNotEmpty) _repliesCard(),
          if (_answers.isNotEmpty) _answersCard(),
        ],
      'ready' => [
              if (_listingsGoal != null && g.ready.isNotEmpty)
                ListingsGoalStrip(goal: _listingsGoal!),
              if (g.ready.length > 1) _reviewButtons(g.ready),
              if (g.ready.isNotEmpty) _approveGreenBar(g.ready),
              ...g.ready.map(_readyCard),
            ],
      'region' => g.needsRegion.map(_needsRegionCard).toList(),
      'fresh' => g.fresh.map(_freshCard).toList(),
      'preparing' => g.preparing.map(_preparingTile).toList(),
      'hidden' => _hiddenCards(),
      'closed' => _closedCards(),
      'owner' => [
          if (_ownerDrafts.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text('No owner changes waiting.',
                  style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            ),
          // Opened from a notice about a change that is no longer
          // waiting (already on the page, or taken back by the owner).
          if (_linkSpace != null &&
              _inbox != null &&
              !_ownerDrafts.any((d) => '${d['venue_id']}' == _linkSpace))
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                  'The change you opened from the notice is no longer '
                  'waiting: it is already on the page, or the owner took '
                  'it back.',
                  style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            ),
          ..._ownerDraftsInOrder.map(_ownerDraftCard),
        ],
      'paid' => [
          MoneyCard(verified: _paid),
          _previewCard(),
          _teamEditCard(),
          _journeysCard(),
          _insightsCard(),
          _emailsCard(),
          // Claims from a space's own email address approve themselves
          // (migration 312): the switch and the last ones, with why.
          ClaimAutoCard(
              supabase: _supabase,
              onOpenVenue: (id) => _openVenue({'id': id})),
          if (_held.isNotEmpty) ...[
            _ownersSection('Waiting for your decision', _held.length),
            ..._held.map(_heldCard),
          ],
          if (_orders.isNotEmpty) ...[
            _ownersSection('Payments to match', _orders.length),
            ..._orders.map(_orderCard),
          ],
          if (_started.isNotEmpty) ...[
            _ownersSection('Started the form, did not finish',
                _started.length),
            ..._started.map(_startedCard),
          ],
          ..._ownerListings(),
        ],
      _ => <Widget>[],
    };
    // The later stages have their own list screens.
    final Widget? whole = switch (key) {
      'ready' when _bulk.isNotEmpty && !cleanup => _bulkWhole(g.ready),
      'ready' when _oneByOne && !cleanup => _conveyorWhole(g.ready),
      'candidates' => CandidatesTab(
          key: const ValueKey('candidates-tab'),
          supabase: _supabase,
          places: _places,
          regionForCity: (city) =>
              city == null ? null : _regionFor({'city': city}),
          dismissReasons: dismissReasons,
          onQueued: _load,
          onScroll: _onListScroll,
          onCount: (n) {
            if (mounted && n != _candidateCount) {
              setState(() {
                // One was decided from "Next up" (turned down does
                // not reload the page): the next job is up.
                if (n < _candidateCount && _openedTurn == 'candidates') {
                  _turn = _turns.indexOf('candidates') + 1;
                  _openedTurn = null;
                  _nextUpFolded = false;
                }
                _candidateCount = n;
              });
              _loadNextUp();
            }
          },
        ),
      'col_sitemap' => _SitemapTab(
          key: const ValueKey('sitemap-coliving'),
          onChanged: _load,
          copy: _copy,
          kinds: [
            _SitemapKind(
              key: 'listings',
              label: 'Homes',
              path: 'coliving',
              slugField: 'webflow_slug',
              items: _sitemapHomes,
              mark: _supabase.markSitemapAdded,
              where: (v) => [v['neighbourhood'], v['city']]
                  .where((x) => x != null && '$x'.isNotEmpty)
                  .join(', '),
            ),
            _SitemapKind(
              key: 'places',
              label: 'Place pages',
              path: 'coliving',
              slugField: 'slug',
              items: _sitemapPlaces,
              mark: _supabase.markColivingPlacesSitemapAdded,
              where: (v) => '${v['where'] ?? ''}',
            ),
          ]),
      final String k when k.startsWith('col_') => ColivingTab(
          key: ValueKey('coliving-tab-$_colivingRev'),
          supabase: _supabase,
          stage: k.substring(4),
          onCounts: (c) {
            // (each list tells its own number: the rest stay)
            final all = {..._colCounts, ...c};
            if (mounted && '$all' != '$_colCounts') {
              setState(() => _colCounts = all);
            }
          },
        ),
      'drafts' => _draftsTab(),
      'released' => _releasedTab(),
      'nolocation' => NoLocationTab(
          key: const ValueKey('no-location-tab'),
          supabase: _supabase,
          locations: _locations,
          newLocation: (regionId, name, venueId) => Navigator.push<String>(
              context,
              MaterialPageRoute(
                  builder: (_) => _NewLocationPage(
                      supabase: _supabase,
                      regions: _regions,
                      locations: _locations,
                      initialRegionId: regionId,
                      initialName: name,
                      venueId: venueId))),
          startRun: () async {
            await _supabase.requestWebsitePush();
          },
          onCount: (n) {
            if (mounted && n != _noLocationCount) {
              setState(() => _noLocationCount = n);
            }
          },
        ),
      'sitemap' => _SitemapTab(
          key: const ValueKey('sitemap-work'),
          onChanged: _load,
          copy: _copy,
          kinds: [
            _SitemapKind(
              key: 'listings',
              label: 'Listings',
              path: 'coworking',
              slugField: 'webflow_slug',
              items: _sitemap,
              mark: _supabase.markSitemapAdded,
              where: (v) => [v['neighbourhood'], v['city']]
                  .where((x) => x != null && '$x'.isNotEmpty)
                  .join(', '),
            ),
            _SitemapKind(
              key: 'regions',
              label: 'Region pages',
              path: 'region',
              slugField: 'slug',
              items: _sitemapRegions,
              mark: (ids) => _supabase.markTaxonomySitemapAdded(
                  'webflow_regions', ids),
              where: (v) => _logLine(v, '${v['country'] ?? ''}'),
            ),
            _SitemapKind(
              key: 'locations',
              label: 'Location pages',
              path: 'locations',
              slugField: 'slug',
              items: _sitemapLocations,
              mark: (ids) => _supabase.markTaxonomySitemapAdded(
                  'webflow_locations', ids),
              where: (v) {
                final r = _regions.firstWhere(
                    (x) => x['id'] == v['region_id'],
                    orElse: () => const <String, dynamic>{});
                return _logLine(
                    v,
                    [r['name'], v['country']]
                        .where((x) => x != null && '$x'.isNotEmpty)
                        .join(', '));
              },
            ),
            _SitemapKind(
              key: 'countries',
              label: 'Country pages',
              path: 'country',
              slugField: 'slug',
              items: _sitemapCountries,
              mark: (ids) => _supabase.markTaxonomySitemapAdded(
                  'webflow_countries', ids),
              where: (v) => _logLine(v, ''),
            ),
          ]),
      _ => null,
    };

    WidgetsBinding.instance.addPostFrameCallback((_) => _tabScrolled());
    final section = _sectionOf(key);
    // Coliving: the home's steps, then its page's, in one row (only
    // the steps the page side has work in when they are the other
    // side's too).
    // Sitemap first here too, like the other side (Jonathan, 29 Dec 2026).
    const colOrder = ['col_sitemap', 'col_visitors', 'col_market', 'col_found', 'col_checked', 'col_ready', 'col_approved',
      'fresh', 'preparing', 'region', 'ready', 'drafts', 'col_live',
      'col_owners', 'col_turned_down'];
    final shown = kind == 'coliving' && section == 'pages'
        ? [
            for (final k in colOrder)
              ...groups.where((x) =>
                  x.key == k &&
                  (!const {'fresh', 'preparing', 'region'}.contains(k) ||
                      x.count > 0 ||
                      k == key))
          ]
        : groups
            .where((x) =>
                _sectionOf(x.key) == section && !x.key.startsWith('col_'))
            .toList();
    // Another group starts at the top of its list, so the card and the
    // To do line are back.
    if (_topAwayKey != key) {
      _topAwayKey = key;
      _topAway = false;
    }
    final away = _topAway && _smallScreen;
    // Review one by one: only the belt, the full height (Jonathan,
    // 11 Dec 2026: no scrolling on a computer).
    final belt = _beltOn && key == 'ready' && !cleanup;
    // Left the Ready to approve list another way: the belt switches off.
    if (_beltOn && !cleanup && key != 'ready') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _beltOn) {
          setState(() {
            _oneByOne = false;
            _bulk = '';
            _convOnly = null;
          });
        }
      });
    }
    return Column(children: [
      if (!cleanup) ...[
        SizedBox(
          width: double.infinity,
          child: AnimatedSize(
            duration: Motion.of(context, const Duration(milliseconds: 160)),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!nextUpBeside && !belt) _nextUpCard(gAll),
              if (!away && !belt) _todayStrip(gAll),
            ]),
          ),
        ),
        if (!belt) _sectionSwitch(gAll, section),
        if (!belt && section == 'pages') _kindSwitch(kind, gAll),
      ] else ...[
        const SizedBox(height: 4),
        // The chart of the list on show. On a phone it leaves with the
        // rest of the top once the list is scrolled.
        if (!away &&
            (key == 'closed' || key == 'nolocation') &&
            _qualityDays.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: CleanupChart(
                days: _qualityDays,
                group: key == 'closed' ? 'closed' : 'nolocation',
                now: key == 'closed' ? _closed.length : _noLocationCount),
          ),
      ],
      // The groups of the chosen section, side by side: a swipe on a
      // phone, arrows at either end on a laptop (a mouse cannot swipe),
      // which only show when there is more to see in that direction.
      if (!belt)
      SizedBox(
        height: 50,
        child: Stack(children: [
          ListView.separated(
          controller: _tabScroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          itemCount: shown.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) {
            final x = shown[i];
            final on = x.key == key;
            return ChoiceChip(
              selected: on,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                if (cleanup) {
                  _cleanKey = x.key;
                } else {
                  _groupKey = x.key;
                }
              }),
              selectedColor: x.color,
              backgroundColor: Brand.surface,
              side: BorderSide(color: on ? x.color : Brand.border),
              labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: on ? Colors.white : Brand.inkSecondary),
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(x.label),
                if (x.count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                        color: on
                            ? Colors.white.withValues(alpha: .25)
                            : Brand.field,
                        borderRadius: BorderRadius.circular(9)),
                    child: Text('${x.count}',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: on ? Colors.white : Brand.inkSecondary)),
                  ),
                ],
              ]),
            );
          },
        ),
          if (_tabCanScrollLeft) _tabArrow(left: true),
          if (_tabCanScrollRight) _tabArrow(left: false),
        ]),
      ),
      Expanded(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onListScroll,
          child: whole ??
              ListView(
                  // its own list per group: each starts at its top
                  key: ValueKey('inbox-$key'),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                      child: Text(current.hint,
                          style: const TextStyle(
                              fontSize: 12,
                              color: Brand.inkMuted,
                              height: 1.4)),
                    ),
                    if (cards.isEmpty)
                      _inboxCount == 0 && !cleanup
                          ? _inboxZero()
                          : _groupEmpty(current.empty)
                    else
                      ...cards,
                  ]),
        ),
      ),
    ]);
  }

  /// The enquiries waiting, one list per person (by email), in the
  /// order the first of each came in.
  List<List<Map<String, dynamic>>> _passOnGroups() {
    final by = <String, List<Map<String, dynamic>>>{};
    for (final e in _passOn) {
      final k = '${e['email'] ?? ''}'.trim().toLowerCase();
      by.putIfAbsent(k.isEmpty ? '${e['id']}' : k, () => []).add(e);
    }
    return by.values.toList();
  }

  Future<Map<String, dynamic>?> _chooseEnquirySpace(String initial) =>
      showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
          builder: (_) =>
              _VenueSearchSheet(supabase: _supabase, initial: initial));

  /// The "Did you find a place?" email (migration 193): a few days after
  /// an enquiry is passed on, the customer is asked once where they
  /// went. Off until Leonie has approved the wording.
  /// The words as plain text, shown if the styled preview cannot load.
  static const _followupWords =
      'Hi Ellie,\n\n'
      'A few days ago you asked Xom Space, The Sentry C and 4 other spaces '
      'on nomadwise.io about working there. Did you find a place?\n\n'
      'It takes one tap to tell us. It helps us know which spaces reply, so '
      'we can point other remote workers the right way.\n\n'
      'If you have any questions, simply reply to this email.\n\n'
      '[Tell us where you went]\n\n'
      'Kind regards,\nJonathan Heavens\nCo-founder, Nomadwise';

  Widget _followupLine() => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Icon(_followupOn ? Icons.mark_email_read_outlined : Icons.pause_circle_outline,
                  size: 16,
                  color: _followupOn ? Brand.success : Brand.inkMuted),
              Text(
                  _followupOn
                      ? '"Did you find a place?" emails are on.'
                      : '"Did you find a place?" emails are off until Leonie '
                          'has approved the wording.',
                  style: TextStyle(
                      fontSize: 12.5,
                      color: _followupOn ? Brand.success : Brand.inkSecondary)),
              TextButton(
                  onPressed: _followupDialog,
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text(_followupOn ? 'See it or turn off' : 'See the email')),
            ]),
      );

  Future<void> _followupDialog() async {
    // asked once, so redrawing the dialog does not load it again
    final preview = _supabase.followupPreview();
    final on = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('"Did you find a place?"'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Sent once, five to twelve days after an enquiry is '
                      'passed on (only those passed on from 21 Oct), to the '
                      'customer, one email per person however many spaces '
                      'they asked. Their answer shows here and on your phone, '
                      'and on each space in Outreach.',
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: Brand.inkSecondary)),
                  const SizedBox(height: 12),
                  // As the customer gets it (migration 203): the same
                  // template and words the daily send uses, with
                  // example names.
                  FutureBuilder<Map<String, dynamic>>(
                    future: preview,
                    builder: (ctx, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(30),
                          child: Center(
                              child: CircularProgressIndicator(
                                  color: Brand.red)),
                        );
                      }
                      final p = snap.data ?? const {};
                      final html = '${p['html'] ?? ''}';
                      final text = '${p['text'] ?? _followupWords}';
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(TextSpan(children: [
                              const TextSpan(
                                  text: 'Subject  ',
                                  style: TextStyle(color: Brand.inkMuted)),
                              TextSpan(
                                  text: '${p['subject'] ?? 'Did you find a place to work?'}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ]),
                                style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: html.isEmpty
                                  ? Container(
                                      width: double.infinity,
                                      color: Brand.field,
                                      padding: const EdgeInsets.all(12),
                                      child: SelectableText(text,
                                          style: const TextStyle(
                                              fontSize: 13, height: 1.5)))
                                  : EmailHtmlView(html: html, text: text),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                                'The button opens a page with the spaces they '
                                'asked, plus "Still looking" and "Somewhere '
                                'else". The names here are an example.',
                                style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: Brand.inkMuted)),
                          ]);
                    },
                  ),
                ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close')),
          if (_followupOn)
            OutlinedButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Turn off'))
          else
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Leonie approved: turn on')),
        ],
      ),
    );
    if (on == null || !mounted) return;
    try {
      final now = await _supabase.setEnquiryFollowup(on);
      if (!mounted) return;
      setState(() => _followupOn = now);
      _nextUpSay(now
          ? 'On. The first emails go out tomorrow morning, where due.'
          : 'Off. No more "Did you find a place?" emails.');
    } catch (e) {
      _nextUpSay('That did not save: $e', bad: true);
    }
  }

  /// Which spaces have used free enquiries and how many (migration 341),
  /// the fullest first. A look only: nothing here sends or changes
  /// anything. The arrow opens the space.
  Widget _freeUsedCard() => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Free enquiries used (${_freeUsed.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
                'Each free page gets $_freeLimit free enquiries, sent '
                'straight to the space. These spaces have used some, the '
                'fullest first. After the last free one, the next enquiry '
                'is held for Premium. Spaces on Premium are not listed.',
                style: const TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 10),
            for (final f in _freeUsed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${f['venue_name'] ?? 'A space'}'
                                  '${(f['city'] ?? '').toString().isEmpty ? '' : ', ${f['city']}'}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5)),
                              Text(_freeUsedLine(f),
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: _freeUsedFull(f)
                                          ? Brand.red
                                          : Brand.inkSecondary)),
                            ]),
                      ),
                      if (f['venue_id'] != null)
                        IconButton(
                            tooltip: 'Open the space',
                            onPressed: () => _openVenue({'id': f['venue_id']}),
                            icon: const Icon(Icons.chevron_right)),
                    ]),
              ),
          ]),
        ),
      );

  bool _freeUsedFull(Map<String, dynamic> f) =>
      ((f['used'] as num?)?.toInt() ?? 0) >= _freeLimit;

  /// "1 of 2 used  ·  last one yesterday, from Lucas", and how many wait.
  String _freeUsedLine(Map<String, dynamic> f) {
    final used = (f['used'] as num?)?.toInt() ?? 0;
    final held = (f['held'] as num?)?.toInt() ?? 0;
    final first = (f['last_name'] ?? '').toString().trim().split(' ').first;
    final ago = f['last_at'] == null ? '' : _ago(f['last_at'].toString());
    return [
      '${used > _freeLimit ? _freeLimit : used} of $_freeLimit used',
      if (ago.isNotEmpty)
        'last one $ago${first.isEmpty ? '' : ', from $first'}',
      if (held > 0) '$held held for Premium',
    ].join('  ·  ');
  }

  /// Enquiries held for Premium (migration 212): the space used its free
  /// ones. The owner was told one is waiting; going on Premium sends them.
  /// "Move to pass on" puts one on the list above, to send by hand.
  Widget _heldEnquiriesCard() => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Held for Premium (${_heldEnq.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
                'These spaces have used their $_freeLimit free enquiries. '
                'Each owner was emailed that one is waiting; if they go on '
                'Premium, it is sent to them and the nomad is told. Move to '
                'pass on only if you want it sent now.',
                style: const TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 10),
            for (final e in _heldEnq)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${e['venue_name'] ?? 'A space'}'
                                  '${(e['city'] ?? '').toString().isEmpty ? '' : ', ${e['city']}'}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5)),
                              Text(
                                  '${e['name'] ?? 'Someone'}: '
                                  '${(e['message'] ?? '').toString().trim().isEmpty ? '(no message)' : e['message']}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Brand.inkSecondary)),
                            ]),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                          onPressed: () => _unhold(e),
                          child: const Text('Move to pass on',
                              softWrap: false)),
                    ]),
              ),
          ]),
        ),
      );

  Future<void> _unhold(Map<String, dynamic> e) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to pass on?'),
        content: DialogBody(child: Text(
            'The enquiry from ${e['name'] ?? 'this nomad'} to '
            '${e['venue_name'] ?? 'this space'} joins the pass-on list, '
            'where you can send it to the space by hand. Nothing is sent '
            'yet.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Move to pass on')),
        ],
      ),
    );
    if (go != true) return;
    try {
      await _supabase.enquiryUnhold('${e['id']}');
      await _load();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('That did not go through: $err')));
    }
  }

  /// Copies of what spaces, homes and guests wrote to each other about a
  /// request, newest first (migration 485). Tap one to read it in full.
  Widget _repliesCard() => Card(
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Replies to requests (${_replies.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            const Text('We receive a copy, and both sides are told so.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 8),
            for (final r in _replies)
              InkWell(
                onTap: () => _openReply(r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_replyTitle(r),
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13.5)),
                        Text('${r['body'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: Brand.inkSecondary)),
                      ]),
                ),
              ),
          ]),
        ),
      );

  String _replyTitle(Map<String, dynamic> r) {
    final at = DateTime.tryParse('${r['at']}')?.toLocal();
    final guest = '${r['guest'] ?? 'the guest'}';
    final space = '${r['space'] ?? 'a space'}';
    return [
      r['side'] == 'guest'
          ? '$guest wrote about $space'
          : '$space replied to $guest',
      if ((r['ref'] ?? '').toString().isNotEmpty) '${r['ref']}',
      if (at != null) DateFormat('d MMM, HH:mm').format(at),
    ].join('  ·  ');
  }

  Future<void> _openReply(Map<String, dynamic> r) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_replyTitle(r), style: const TextStyle(fontSize: 16)),
          content: DialogBody(
            child: SelectableText([
              'From ${r['from_email'] ?? ''}',
              if (r['sure'] != true)
                'We do not know this address, so check who wrote it.',
              '',
              '${r['body'] ?? ''}',
              if (((r['files'] as num?)?.toInt() ?? 0) > 0)
                '\n${r['files']} attached. Open the email in spaces@ to see.',
            ].join('\n')),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
          ],
        ),
      );

  /// What customers told us, newest first (migration 193).
  Widget _answersCard() => Container(
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Brand.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('WHAT CUSTOMERS TOLD US',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                  color: Brand.inkMuted)),
          const SizedBox(height: 8),
          for (final a in _answers)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '${a['name'] ?? 'Someone'} ',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(
                        text: switch ('${a['outcome']}') {
                          'booked' => 'went with ${a['space'] ?? 'a space'}',
                          'looking' => 'is still looking',
                          'waiting' => 'has had no reply yet',
                          'deciding' => 'has a reply and is still deciding',
                          'not_chosen' => 'chose another space',
                          _ => 'found somewhere else',
                        },
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: a['outcome'] == 'booked'
                                ? Brand.success
                                : a['outcome'] == 'looking'
                                    ? Brand.goldTextDark
                                    : Brand.inkSecondary)),
                    TextSpan(
                        text: '  ·  asked ${a['asked'] ?? 1}'
                            '${(a['note'] ?? '').toString().isEmpty ? '' : '  ·  "${a['note']}"'}'
                            '${DateTime.tryParse('${a['at']}') == null ? '' : '  ·  ${DateFormat('d MMM').format(DateTime.parse('${a['at']}').toLocal())}'}',
                        style: const TextStyle(color: Brand.inkMuted)),
                  ]),
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ),
        ]),
      );

  /// When the nomadwise.io pop-up was last read, or what went wrong.
  Widget _importLine() {
    final n = _importNote;
    final errors = (n?['errors'] as List?) ?? const [];
    final at = DateTime.tryParse('${n?['at']}')?.toLocal();
    String text;
    Color color = Brand.inkMuted;
    if (n == null || at == null) {
      text = 'The nomadwise.io pop-up has not been read yet. It is checked '
          'with the website push, every ten minutes or so.';
    } else if (errors.isNotEmpty) {
      text = 'Last check of the pop-up had a problem: ${errors.first}';
      color = Brand.red;
    } else {
      final m = DateTime.now().difference(at).inMinutes;
      text = 'nomadwise.io pop-up last checked '
          '${m < 1 ? 'just now' : m < 60 ? '$m min ago' : m < 1440 ? '${m ~/ 60} h ago' : DateFormat('d MMM, HH:mm').format(at)}.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text,
          style: TextStyle(fontSize: 12, height: 1.4, color: color)),
    );
  }

  Widget _inboxZero() => Column(children: [
        const SizedBox(height: 40),
        Container(
          width: 76,
          height: 76,
          decoration: const BoxDecoration(
              color: Brand.successTint, shape: BoxShape.circle),
          child: const Icon(Icons.check_circle_outline,
              size: 36, color: Brand.success),
        ),
        const SizedBox(height: 16),
        const Text('Inbox zero',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w600, color: Brand.ink)),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: Text(
              'Nothing needs a decision. New spaces, proposals to '
              'approve and anything missing a Region will land here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5, color: Brand.inkMuted, height: 1.5)),
        ),
      ]);

  Widget _groupEmpty(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(30, 40, 30, 0),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 13.5, color: Brand.inkMuted, height: 1.5)),
      );

  Widget _creatingTile(Map<String, dynamic> v, String awaiting) {
    return _card(
      tint: Brand.field,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(v, badge: 'CREATING', badgeColor: Brand.inkSecondary),
        const SizedBox(height: 10),
        Text('Creating $awaiting on nomadwise.io',
            style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.ink)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: const LinearProgressIndicator(
              minHeight: 6,
              color: Brand.accent,
              backgroundColor: Brand.border),
        ),
        const SizedBox(height: 8),
        const Text(
            'Usually a minute or two. The space is linked to it and moves to '
            'Ready to approve by itself; this list updates on its own.',
            style: TextStyle(
                fontSize: 12, height: 1.4, color: Brand.inkSecondary)),
        const SizedBox(height: 4),
        Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
          TextButton(
              onPressed: () => _unqueue(v),
              style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
              child: const Text('Remove')),
          TextButton.icon(
              onPressed: () => _editVenue(v),
              icon: const Icon(Icons.place_outlined, size: 16),
              label: const Text('Change place')),
        ]),
      ]),
    );
  }

  Widget _preparingTile(Map<String, dynamic> v) {
    final awaiting = _awaiting(v);
    if (awaiting != null) return _creatingTile(v, awaiting);
    final region = _regionFor(v);
    final chosen = v['website_region_override'] != null;
    return _card(
      tint: Brand.field,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(v, badge: 'QUEUED', badgeColor: Brand.inkSecondary),
        const SizedBox(height: 8),
        _taxonomyRow(v),
        const SizedBox(height: 8),
        if (region != null) ...[
          if (!chosen)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('Region matched from the city; tap it if wrong.',
                  style: TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
            ),
          InkWell(
            onTap: () => _editSlug(v),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                  color: Brand.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Brand.border)),
              child: Row(children: [
                const Icon(Icons.link, size: 16, color: Brand.inkSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(sitePath(_slugPreview(v, region), home: v['type'] == 'coliving'),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const Icon(Icons.edit_outlined,
                    size: 16, color: Brand.inkMuted),
              ]),
            ),
          ),
          _longSlugNote(_slugPreview(v, region)),
          const SizedBox(height: 4),
          Text(
              v['website_slug_override'] != null
                  ? 'Your slug. It is used exactly as written.'
                  : 'Expected slug (country-region-name). Tap it to change. '
                      'Approving locks it; if it is taken you are asked, '
                      'never renamed.',
              style: const TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
          _photosRow(v),
        ],
        const SizedBox(height: 6),
        Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                  onPressed: () => _editVenue(v),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit')),
              TextButton.icon(
                  onPressed: () => _openRegionHelp(v),
                  icon: const Icon(Icons.place_outlined, size: 16),
                  label: const Text('Change region')),
              TextButton(
                  onPressed: () => _unqueue(v),
                  style:
                      TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                  child: const Text('Remove from queue')),
              if (region != null)
                ElevatedButton.icon(
                    onPressed:
                        _photoCount(v) >= minPhotos ? () => _approve(v) : null,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(_photoCount(v) >= minPhotos
                        ? 'Approve slug and create'
                        : (_findingPhotos(v) ? 'Finding photos…' : 'Add a photo to approve'))),
            ]),
      ]),
    );
  }

  /// A space marked "Not for the site": its reason, and a way back.
  // ------------------------------------------------------- owner changes

  /// An owner's new name (migration 411): old name struck through, the
  /// new one beside it, Reject or Approve. Approve puts it on the page
  /// (name, heading, title, description line, prices heading); the web
  /// address stays the same.
  Widget _nameChangeCard(Map<String, dynamic> d) {
    final busy = _nameBusy.contains('${d['venue_id']}');
    final when = DateTime.tryParse('${d['requested_at'] ?? ''}')?.toLocal();
    final who = '${d['owner_name'] ?? ''}'.trim();
    final place = '${d['place'] ?? ''}'.trim();
    final hasPage = d['has_page'] == true;
    return Card(
      key: ValueKey('name-${d['venue_id']}'),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: Brand.violet, borderRadius: BorderRadius.circular(6)),
              child: Text(d['type'] == 'cafe' ? 'CAFE' : d['type'] == 'coliving' ? 'COLIVING' : 'COWORKING',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${d['name'] ?? ''}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              [
                if (place.isNotEmpty) place,
                'name change from ${who.isEmpty ? 'the owner' : '$who (owner)'}',
                if (when != null) DateFormat('d MMM, HH:mm').format(when),
              ].join(' · '),
              style: const TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Brand.field, borderRadius: BorderRadius.circular(8)),
            child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text('${d['name'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 14,
                          color: Brand.inkSecondary,
                          decoration: TextDecoration.lineThrough)),
                  const Text('→', style: TextStyle(color: Brand.inkMuted)),
                  Text('${d['requested'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
          ),
          const SizedBox(height: 10),
          Text(
              hasPage
                  ? 'Approve changes the name on the page, its heading, the '
                      'title in Google and the browser tab, the short '
                      'description and the prices heading. The web address '
                      'stays the same.'
                  : 'Approve changes the name now; the page will carry it '
                      'when it is made.',
              style: const TextStyle(
                  fontSize: 12.5, height: 1.5, color: Brand.inkSecondary)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                  onPressed: busy ? null : () => _rejectName(d),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8))),
                  child: const Text('Reject')),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: FilledButton(
                  onPressed: busy ? null : () => _decideName(d, true),
                  style: FilledButton.styleFrom(
                      backgroundColor: Brand.red,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8))),
                  child: Text(busy ? 'Saving' : 'Approve')),
            ),
          ]),
        ]),
      ),
    );
  }

  final Set<String> _nameBusy = {};

  Future<void> _decideName(Map<String, dynamic> d, bool approve,
      {String? note}) async {
    final id = '${d['venue_id']}';
    setState(() => _nameBusy.add(id));
    try {
      await _supabase.ownerNameDecide(id, approve, note: note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(approve
              ? 'Approved. The page shows ${d['requested']} in a few minutes.'
              : 'Kept the old name. Your note went to the owner.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: $e'),
          backgroundColor: Brand.red));
    } finally {
      if (mounted) setState(() => _nameBusy.remove(id));
    }
  }

  Future<void> _rejectName(Map<String, dynamic> d) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keep the old name'),
        content: SizedBox(
          width: 460,
          child: TextField(
              controller: ctl,
              autofocus: true,
              minLines: 3,
              maxLines: 8,
              maxLength: 2500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Note to the owner',
                  alignLabelWithHint: true,
                  hintText: 'e.g. Could you use the name as it is on your '
                      'sign and on Google?',
                  border: OutlineInputBorder())),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () {
                if (ctl.text.trim().length < 3) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Send')),
        ],
      ),
    );
    final note = ctl.text.trim();
    Future.delayed(const Duration(milliseconds: 400), ctl.dispose);
    if (ok != true) return;
    await _decideName(d, false, note: note);
  }

  /// One submitted draft: what the owner wants on the page, next to
  /// what the page has now, field by field, with the two decisions.
  Widget _ownerDraftCard(Map<String, dynamic> d) {
    if (d['kind'] == 'name') return _nameChangeCard(d);
    final v = Map<String, dynamic>.from(d['venue'] as Map? ?? {});
    final draft = Map<String, dynamic>.from(d['draft'] as Map? ?? {});
    final oc = Map<String, dynamic>.from(v['owner_content'] as Map? ?? {});
    final verified = v['listing_tier'] == 'verified';
    // Submitted again after we sent it back: show what changed since.
    final sentBack = d['sent_back'] is Map
        ? Map<String, dynamic>.from(d['sent_back'] as Map)
        : null;
    String s(dynamic x) => (x ?? '').toString().trim();
    final rows = <(String, String, String)>[]; // label, before, after
    // Fields the Owner account wrote in its own tidy way but that say
    // the same as the page (an Instagram link that is now @name, a
    // phone number with a space added): not a change by the owner, so
    // not shown as one (Jonathan, 9 Nov 2026: "I just want to know
    // that the change being made is actually one they've done").
    final sameWords = <String>[];
    void row(String label, dynamic before, dynamic after,
        {String Function(String)? same}) {
      final b = s(before), a = s(after);
      if (a.isEmpty && b.isEmpty) return;
      if (a == b) return;
      if (same != null && a.isNotEmpty && b.isNotEmpty && same(a) == same(b)) {
        sameWords.add(label);
        return;
      }
      rows.add((label, b, a));
    }

    String handle(String x) {
      var h = x.toLowerCase().trim();
      h = h.replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'^(www\.)?instagram\.com/'), '');
      h = h.split('?').first.split('#').first;
      h = h.replaceAll('@', '').replaceAll(RegExp(r'/+$'), '');
      return h;
    }

    String digits(String x) => x.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^00'), '');
    String site(String x) => x
        .toLowerCase()
        .trim()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'^www\.'), '')
        .split('?')
        .first
        .split('#')
        .first
        .replaceAll(RegExp(r'/+$'), '');
    String price(String x) => x.toLowerCase().replaceAll(RegExp(r'[\s,]'), '');

    // Description: only the paragraphs that changed (Jonathan, 10 Dec
    // 2026: Ellipsis added one line and the card struck out the whole
    // text and showed it again, so it looked like a rewrite).
    {
      final b = s(oc['description']), a = s(draft['description']);
      List<String> paras(String x) => [
            for (final p in x.split(RegExp(r'\n\s*\n')))
              if (p.trim().isNotEmpty) p.trim()
          ];
      final bp = paras(b), ap = paras(a);
      final kept = ap.where(bp.contains).length;
      if (a == b || a.isEmpty || b.isEmpty || kept == 0) {
        row('Description', oc['description'], draft['description']);
      } else {
        final gone = [for (final p in bp) if (!ap.contains(p)) p];
        final added = [for (final p in ap) if (!bp.contains(p)) p];
        final same = '$kept paragraph${kept == 1 ? '' : 's'} unchanged';
        if (gone.isEmpty && added.isEmpty) {
          rows.add(('Description: $same, in a new order', '', a));
        } else {
          rows.add((
            'Description: ${[
              if (added.isNotEmpty) 'added ${added.length}',
              if (gone.isNotEmpty) 'removed ${gone.length}',
            ].join(', ')}; $same',
            gone.join('\n\n'),
            added.isEmpty ? '(only removed, nothing new)' : added.join('\n\n'),
          ));
        }
      }
    }
    final np = Map<String, dynamic>.from(draft['prices'] as Map? ?? {});
    final op = Map<String, dynamic>.from(oc['prices'] as Map? ?? {});
    for (final (k, label) in [
      ('day', 'Day pass'),
      ('week', 'Week pass'),
      ('month', 'Month pass'),
      ('coffee', 'Cappuccino')
    ]) {
      row(label, op[k], np[k], same: price);
    }
    final nh = Map<String, dynamic>.from(draft['hours'] as Map? ?? {});
    final oh = Map<String, dynamic>.from(v['opening_hours'] as Map? ?? {});
    for (final (k, label) in [
      ('mon', 'Monday'),
      ('tue', 'Tuesday'),
      ('wed', 'Wednesday'),
      ('thu', 'Thursday'),
      ('fri', 'Friday'),
      ('sat', 'Saturday'),
      ('sun', 'Sunday')
    ]) {
      row(label, oh[k], nh[k]);
    }
    final nf = Map<String, dynamic>.from(draft['facts'] as Map? ?? {});
    final of = Map<String, dynamic>.from(v['facts'] as Map? ?? {});
    for (final (k, label) in [
      ('laptops_allowed', 'Laptops welcome'),
      ('power_outlets', 'Plug sockets'),
      ('good_for_calls', 'Good for calls'),
      ('quiet_space', 'Quiet area'),
      ('comfortable_seating', 'Comfortable seating'),
      ('aircon', 'Aircon'),
      ('access_24h', '24 hour access'),
      ('call_room', 'Call room'),
      ('monitor', 'Monitors'),
      ('office_chairs', 'Office chairs'),
      ('cozy', 'Cozy'),
      ('swimming_pool', 'Swimming pool'),
      ('no_traffic_noise', 'No traffic noise'),
      ('low_background_music', 'Low background music'),
      ('instagramable', 'Instagramable'),
      ('vegan_friendly', 'Vegan friendly'),
      ('pass_required', 'Pass required')
    ]) {
      String yn(dynamic x) => x == null ? '' : (x == true ? 'Yes' : 'No');
      row(label, yn(of[k]), yn(nf[k]));
    }
    row('Website', v['website'], draft['website'], same: site);
    row('Instagram', v['instagram'], draft['instagram'], same: handle);
    row('WhatsApp', oc['whatsapp'], draft['whatsapp'], same: digits);
    // Against the address requests go to today: with nothing to compare
    // it was listed as a change every time (NODE Bali, 11 Dec 2026:
    // "i cant see what change they made").
    row('Requests go to', v['listing_enquiry_email'], draft['enquiry_email'],
        same: (x) => x.toLowerCase().trim());
    final photos = List<String>.from((draft['photos'] ?? const []) as List);
    final oldPhotos = List<String>.from((oc['photos'] ?? const []) as List);
    // What the page shows today, ours or the owner's, against what the
    // change would show (Jonathan, 10 Dec 2026: owners were replacing a
    // full five with fewer of their own, and the card did not say so).
    final pagePhotos = [
      for (final u in (v['page_photos'] as List? ?? const []))
        if ('$u'.startsWith('http')) '$u'
    ];
    // (the page's own list holds five; an owner's list can hold ten)
    final beforePhotos = pagePhotos.isNotEmpty && oldPhotos.length <= 5
        ? pagePhotos
        : (oldPhotos.isNotEmpty ? oldPhotos : pagePhotos);
    final beforeN = beforePhotos.length > 10 ? 10 : beforePhotos.length;
    final afterN = photos.length > 10 ? 10 : photos.length;
    final photosSame = photos.isNotEmpty &&
        afterN == beforeN &&
        [for (var i = 0; i < afterN; i++) photos[i] == beforePhotos[i]]
            .every((x) => x);
    final photosRemoved = beforePhotos.take(10).where((p) => !photos.contains(p)).length;
    final photosAdded = photos.take(10).where((p) => !beforePhotos.contains(p)).length;
    final fewPhotos = photos.isNotEmpty && !photosSame && afterN < 5;
    final photoMore = 5 - afterN;
    final m = Map<String, dynamic>.from(draft['mention'] as Map? ?? {});
    final om = Map<String, dynamic>.from(oc['mention'] as Map? ?? {});
    if (verified) {
      row('Message kind', om['kind'], m['kind']);
      row('Message headline', om['title'], m['title']);
      row('Message text', om['body'], m['body']);
      row('Message button', om['cta'], m['cta']);
      row('Message link', om['url'], m['url']);
    } else if (s(m['title']).isNotEmpty) {
      rows.add(('Message (not applied: free page)', '', s(m['title'])));
    }

    return _card(
      tint: Brand.goldTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: Brand.goldTextDark,
                borderRadius: BorderRadius.circular(8)),
            child: const Text('OWNER CHANGES',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${v['name'] ?? 'A space'}',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ),
          if (d['venue_id'] != null)
            IconButton(
                tooltip: 'Open the space',
                onPressed: () => _openVenue({'id': d['venue_id']}),
                icon: const Icon(Icons.chevron_right)),
        ]),
        Text(
            '${[v['city'], v['country']].where((x) => (x ?? '').toString().isNotEmpty).join(', ')}'
            '  ·  ${verified ? 'Premium' : 'Claimed'}  ·  ${d['owner_email'] ?? ''}'
            '  ·  submitted ${_ago(d['submitted_at'])}',
            style: const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
        ..._editedSince(d),
        const SizedBox(height: 10),
        if (sentBack != null) ...[
          ResubmitChanges(sentBack: sentBack, current: draft),
          Theme(
            data: Theme.of(context)
                .copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: const Text('Everything compared with the page today',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Brand.inkSecondary)),
              children: [
        if (rows.isEmpty && (photos.isEmpty || photosSame))
          const Text(
              'Nothing changed. The owner pressed Save again without '
              'changing anything, so the page already matches. Put it on '
              'the page to clear this card.',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Brand.goldTextDark)),
        for (final (label, before, after) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Brand.inkSecondary)),
              if (before.isNotEmpty)
                Text(before,
                    style: const TextStyle(
                        fontSize: 12.5,
                        color: Brand.inkMuted,
                        decoration: TextDecoration.lineThrough)),
              Text(after.isEmpty ? '(cleared)' : after,
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ]),
          ),
        if (sameWords.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                'Not changed, only written in a tidier way: ${sameWords.join(', ')}.',
                style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
          ),
        if (photos.isNotEmpty) ...[
          Text(
              'Photos (${photos.length})'
              '${photosSame ? ', the same as on the page' : beforeN > 0 ? ', instead of the $beforeN on the page' : ''}',
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Brand.inkSecondary)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in photos)
              InkWell(
                onTap: () => launchUrl(Uri.parse(p),
                    mode: LaunchMode.externalApplication),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(p,
                      width: 96, height: 72, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                          width: 96, height: 72, color: Brand.field)),
                ),
              ),
          ]),
          const SizedBox(height: 8),
        ],
              ],
            ),
          ),
        ] else ...[
        if (rows.isEmpty && (photos.isEmpty || photosSame))
          const Text(
              'Nothing changed. The owner pressed Save again without '
              'changing anything, so the page already matches. Put it on '
              'the page to clear this card.',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Brand.goldTextDark)),
        for (final (label, before, after) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Brand.inkSecondary)),
              if (before.isNotEmpty)
                Text(before,
                    style: const TextStyle(
                        fontSize: 12.5,
                        color: Brand.inkMuted,
                        decoration: TextDecoration.lineThrough)),
              Text(after.isEmpty ? '(cleared)' : after,
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ]),
          ),
        if (sameWords.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                'Not changed, only written in a tidier way: ${sameWords.join(', ')}.',
                style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
          ),
        if (photos.isNotEmpty) ...[
          Text(
              'Photos (${photos.length})'
              '${photosSame ? ', the same as on the page' : beforeN > 0 ? ', instead of the $beforeN on the page' : ''}',
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Brand.inkSecondary)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in photos)
              InkWell(
                onTap: () => launchUrl(Uri.parse(p),
                    mode: LaunchMode.externalApplication),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(p,
                      width: 96, height: 72, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                          width: 96, height: 72, color: Brand.field)),
                ),
              ),
          ]),
          const SizedBox(height: 8),
        ],
        ],
        if (photos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.photo_library_outlined,
                  size: 16,
                  color: fewPhotos ? Brand.red : Brand.inkSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    photosSame
                        ? 'Photos: no change, the same $afterN as on the page.'
                        : 'Photos: $beforeN → $afterN on the page.'
                            '${photosRemoved > 0 ? ' They removed $photosRemoved of the current ones' : ''}'
                            '${photosAdded > 0 ? '${photosRemoved > 0 ? ' and added' : ' They added'} $photosAdded of their own' : ''}'
                            '${photosRemoved > 0 || photosAdded > 0 ? '.' : ''}',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: fewPhotos ? FontWeight.w700 : FontWeight.w400,
                        color: fewPhotos ? Brand.red : Brand.inkSecondary)),
              ),
            ]),
          ),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: () => _applyOwnerDraft(d),
              style: FilledButton.styleFrom(backgroundColor: Brand.success),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Put it on the page')),
          if (fewPhotos)
            OutlinedButton(
                onPressed: () => _applyOwnerDraft(d, keepPhotos: true),
                child: const Text('Text only, keep photos')),
          if (fewPhotos)
            OutlinedButton(
                onPressed: () => _declineOwnerDraft(d,
                    prefill: 'Thank you for the photos. Your page has room '
                        'for five, and with this change it would show '
                        '$afterN. Could you add $photoMore more of the '
                        'workspace itself, ideally in daylight: the desks, '
                        'the seating and the coffee? New photos go to the '
                        'front of your gallery, so there is no need to '
                        'remove the ones already there.'),
                child: Text('Ask for $photoMore more')),
          TextButton(
              onPressed: () => _declineOwnerDraft(d),
              child: const Text('Send back')),
          ..._whatsappButtons(
              venueId: '${d['venue_id']}',
              space: '${v['name'] ?? 'your space'}',
              country: v['country']?.toString(),
              pagePhone: s(draft['whatsapp']).isNotEmpty
                  ? s(draft['whatsapp'])
                  : s(oc['whatsapp'])),
          TextButton.icon(
              onPressed: () => _openTrail('${d['venue_id']}',
                  '${(d['venue'] as Map?)?['name'] ?? 'this space'}'),
              style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
              icon: const Icon(Icons.history, size: 16),
              label: const Text('History')),
        ]),
      ]),
    );
  }

  Future<void> _applyOwnerDraft(Map<String, dynamic> d,
      {bool keepPhotos = false}) async {
    final name = '${(d['venue'] as Map?)?['name'] ?? 'the space'}';
    try {
      if (keepPhotos) {
        await _supabase.ownerApplyDraftKeepPhotos('${d['id']}');
      } else {
        await _supabase.ownerApplyDraft('${d['id']}');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$name: on its way to the page. The site updates '
              'within a few minutes.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not apply: $e'),
          backgroundColor: Brand.red));
    }
  }

  // Ready-made notes for Send back live in widgets/reply_suggestions.dart:
  // replies worked out from what the owner entered, then general ones,
  // so an owner never gets a bare "these changes aren't good"
  // (Jonathan, 29 Sep and 1 Oct).

  Future<void> _declineOwnerDraft(Map<String, dynamic> d,
      {String? prefill}) async {
    final name = '${(d['venue'] as Map?)?['name'] ?? 'the space'}';
    final ctl = TextEditingController(text: prefill ?? '');
    final suggested = suggestReplies(
        Map<String, dynamic>.from(d['draft'] as Map? ?? {}),
        verified: (d['venue'] as Map?)?['listing_tier'] == 'verified');
    void fill(String text) {
      final now = ctl.text.trim();
      ctl.text = now.isEmpty ? text : '$now\n\n$text';
      ctl.selection = TextSelection.collapsed(offset: ctl.text.length);
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        // A readable width on a computer, the full width on a phone,
        // and a note box tall enough to read back what you wrote.
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        title: Text('Send the changes back to $name?'),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                      'The page stays as it is. The owner is emailed your note '
                      'with a link to their Owner account, where they can '
                      'edit and submit again.',
                      style: TextStyle(fontSize: 13.5, height: 1.45)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Brand.bg,
                        borderRadius: BorderRadius.circular(10)),
                    child: const Text(
                        'The email already opens with "Thank you for updating '
                        '... Before we put your changes on the page, we have a '
                        'small suggestion." and ends with how to sign in, so '
                        'the note only needs the suggestion itself.',
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: Brand.inkSecondary)),
                  ),
                  const SizedBox(height: 14),
                  // Replies worked out from what they entered.
                  Row(children: [
                    const Icon(Icons.auto_awesome_outlined,
                        size: 16, color: Brand.goldTextDark),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                          suggested.isEmpty
                              ? 'Nothing obvious to fix in what they entered. '
                                  'Pick a reply below or write your own.'
                              : 'Suggested from what they entered. Tap one to '
                                  'put it in the reply, then check the words:',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Brand.ink)),
                    ),
                  ]),
                  if (suggested.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final r in suggested)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              side: const BorderSide(color: Brand.border),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8))),
                          onPressed: () => fill(r.text),
                          child: Row(children: [
                            const Icon(Icons.add_comment_outlined,
                                size: 16, color: Brand.inkSecondary),
                            const SizedBox(width: 8),
                            Text(r.label,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Brand.ink)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(r.why,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: Brand.inkMuted)),
                            ),
                          ]),
                        ),
                      ),
                    if (suggested.length > 1)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                            onPressed: () {
                              ctl.text = combineReplies(suggested);
                              ctl.selection = TextSelection.collapsed(
                                  offset: ctl.text.length);
                            },
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: Text(
                                'Use all ${suggested.length} as one reply')),
                      ),
                  ],
                  const SizedBox(height: 10),
                  const Text('Other replies:',
                      style: TextStyle(
                          fontSize: 12.5, color: Brand.inkSecondary)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final (label, text) in generalReplies)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(label,
                            style: const TextStyle(fontSize: 12.5)),
                        onPressed: () => fill(text),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  TextField(
                      controller: ctl,
                      autofocus: true,
                      minLines: 8,
                      maxLines: 16,
                      maxLength: 2500,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(fontSize: 14.5, height: 1.5),
                      decoration: const InputDecoration(
                          labelText: 'Note to the owner',
                          alignLabelWithHint: true,
                          hintText: 'e.g. Could you add the currency to the '
                              'cappuccino price? Everything else looks great.',
                          border: OutlineInputBorder())),
                ]),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep reviewing')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send back')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _supabase.ownerDeclineDraft('${d['id']}', ctl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sent back with your note.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not send: $e'), backgroundColor: Brand.red));
    }
  }

  // ------------------------------------------------------------ closed

  static String _statusWords(String? bs) => switch (bs) {
        'CLOSED_PERMANENTLY' => 'permanently closed',
        'CLOSED_TEMPORARILY' => 'temporarily closed',
        _ => 'not operating',
      };

  // Two kinds of closure, filtered separately: a temporary closure is
  // usually worth waiting out, a permanent one is a retire.
  static String _closedKind(String? bs) =>
      bs == 'CLOSED_TEMPORARILY' ? 'temp' : 'gone';

  /// 'all', 'temp' or 'gone'.
  String _closedFilter = 'all';

  // The Clean-up search box. It narrows the Closed and Not for the
  // site lists while typing; both lists are already on the screen, so
  // nothing is fetched and there is no wait.
  String _cleanQuery = '';
  final _cleanCtl = TextEditingController();

  /// True when every word typed is found in the space's name, place,
  /// country, page address or (for a hidden space) its reason.
  bool _cleanMatch(Map<String, dynamic> v) {
    final words = _cleanQuery
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return true;
    final text = [
      v['name'],
      v['neighbourhood'],
      v['city'],
      _countryOf(v),
      v['webflow_slug'],
      v['website_dismiss_reason'],
      v['website_dismiss_note'],
    ].where((x) => x != null).join(' ').toLowerCase();
    return words.every((w) => text.contains(w));
  }

  Widget _cleanSearch(String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _cleanCtl,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: hint,
              isDense: true,
              filled: true,
              fillColor: Brand.field,
              suffixIcon: _cleanQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _cleanCtl.clear();
                        setState(() => _cleanQuery = '');
                      }),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none)),
          onChanged: (t) => setState(() => _cleanQuery = t.trim()),
        ),
      );

  List<Widget> _hiddenCards() {
    if (_hidden.isEmpty) return const [];
    final shown = _hidden.where(_cleanMatch).toList();
    return [
      _cleanSearch('Search by name, place or reason'),
      if (shown.isEmpty)
        _groupEmpty('Nothing here matches "$_cleanQuery".')
      else
        ...shown.map(_hiddenTile),
    ];
  }

  List<Widget> _closedCards() {
    // The search narrows the list first; the three chips then count
    // and show what is left.
    final pool = _closed.where(_cleanMatch).toList();
    final temp =
        pool.where((v) => _closedKind(v['business_status']) == 'temp');
    final gone =
        pool.where((v) => _closedKind(v['business_status']) == 'gone');
    final shown = switch (_closedFilter) {
      'temp' => temp,
      'gone' => gone,
      _ => pool,
    };
    final choices = [
      ('all', 'All', pool.length, Brand.inkSecondary),
      ('temp', 'Temporarily closed', temp.length, Brand.goldTextDark),
      ('gone', 'Permanently closed', gone.length, Brand.red),
    ];
    return [
      if (_closed.isNotEmpty)
        _cleanSearch('Search by name, place or page address'),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (k, label, n, color) in choices)
              ChoiceChip(
                selected: _closedFilter == k,
                showCheckmark: false,
                onSelected: (_) => setState(() => _closedFilter = k),
                selectedColor: color,
                backgroundColor: Brand.surface,
                side: BorderSide(
                    color: _closedFilter == k ? color : Brand.border),
                labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _closedFilter == k
                        ? Colors.white
                        : Brand.inkSecondary),
                label: Text('$label  $n'),
              ),
          ],
        ),
      ),
      if (shown.isEmpty)
        _groupEmpty(_cleanQuery.isNotEmpty
            ? 'Nothing here matches "$_cleanQuery".'
            : _closedFilter == 'temp'
                ? 'Nothing is temporarily closed.'
                : 'Nothing is permanently closed.')
      else
        ...shown.map(_closedCard),
    ];
  }

  Widget _closedTag(String? bs) {
    final temp = _closedKind(bs) == 'temp';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: temp ? Brand.goldTint : Brand.accentTint,
          borderRadius: BorderRadius.circular(8)),
      child: Text(temp ? 'TEMPORARY' : 'PERMANENT',
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
              color: temp ? Brand.goldTextDark : Brand.red)),
    );
  }

  Future<void> _retire(Map<String, dynamic> v) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('Retire ${v['name']}?'),
              content: DialogBody(child: Text(
                  'The page comes off nomadwise.io within a minute or two: '
                  'the listing and its Images entry are unpublished and '
                  'archived, the slug ${sitePath(v['webflow_slug'] ?? '', home: v['type'] == 'coliving')} '
                  'is released, and Webflow is asked to add a redirect to '
                  'the city page. Webflow only accepts that on some plans: '
                  'the card says afterwards whether it was added or needs '
                  'adding by hand. A redirect goes live when you next '
                  'publish the site.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Not now')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Retire the page')),
              ],
            ));
    if (ok != true) return;
    await _update(
        v,
        {
          'website_retire_requested_at':
              DateTime.now().toUtc().toIso8601String()
        },
        'Retiring. The card updates once the page is off the site.');
  }

  /// "Open or closed?" on a space in search: not open yet (migration
  /// 475), temporarily closed until a day
  /// (the owner's own setting, migration 250: on the page at once),
  /// open again, or closed for good (the page is retired, as from
  /// Quality > Closed, and the space leaves the map).
  Future<void> _markClosed(Map<String, dynamic> v) async {
    final id = '${v['id']}';
    final name = '${v['name'] ?? 'This space'}';
    final full = await _supabase.venueFull(id);
    if (!mounted) return;
    final reopens = DateTime.tryParse('${full?['owner_reopens_on'] ?? ''}');
    final tempNow = reopens != null && reopens.isAfter(DateTime.now());
    // Not open yet (migration 475). Coliving homes have no such notice.
    final opensOn = DateTime.tryParse('${full?['opens_on'] ?? ''}');
    final soonNow = full?['opening_soon'] == true &&
        (opensOn == null || opensOn.isAfter(DateTime.now()));
    final canSoon = v['type'] != 'coliving' && full?['type'] != 'coliving';
    final choice = await showDialog<String>(
        context: context,
        builder: (_) => SimpleDialog(
              title: Text('Is $name open?'),
              children: [
                if (soonNow)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                        opensOn == null
                            ? 'Marked as opening soon, with no opening day yet.'
                            : 'Marked as opening soon. Opens on '
                                '${DateFormat('d MMM y').format(opensOn)}.',
                        style: const TextStyle(
                            fontSize: 13, color: Brand.inkSecondary)),
                  ),
                if (soonNow)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'opened'),
                      child: const Text('It is open now')),
                if (canSoon)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'soonday'),
                      child: Text(soonNow
                          ? 'Set or change the opening day'
                          : 'Not open yet: pick the opening day')),
                if (canSoon && !(soonNow && opensOn == null))
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'soon'),
                      child:
                          const Text('Not open yet: opening day not known')),
                if (tempNow)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                        'Marked temporarily closed. Opens again on '
                        '${DateFormat('d MMM y').format(reopens!)}.',
                        style: const TextStyle(
                            fontSize: 13, color: Brand.inkSecondary)),
                  ),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'temp'),
                    child: Text(tempNow
                        ? 'Change the day it opens again'
                        : 'Temporarily closed (pick the day it opens again)')),
                if (tempNow)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'open'),
                      child: const Text('It is open again now')),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, 'gone'),
                    child: const Text('Closed for good (take the page off)',
                        style: TextStyle(
                            color: Brand.red, fontWeight: FontWeight.w600))),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, null),
                    child: const Text('Cancel')),
              ],
            ));
    if (!mounted || choice == null) return;
    if (choice == 'opened' || choice == 'soon' || choice == 'soonday') {
      DateTime? day;
      if (choice == 'soonday') {
        final now = DateTime.now();
        day = await showDatePicker(
            context: context,
            helpText: 'Opens on',
            initialDate: soonNow && opensOn != null
                ? opensOn
                : now.add(const Duration(days: 14)),
            firstDate: now.add(const Duration(days: 1)),
            lastDate: now.add(const Duration(days: 730)));
        if (day == null || !mounted) return;
      }
      try {
        await _supabase.ownerSetOpening(id,
            on: choice != 'opened', opensOn: day);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(choice == 'opened'
                ? '$name is shown as open.'
                : day == null
                    ? '$name shows as opening soon until one of us, the '
                        'owner or Google says it is open.'
                    : '$name shows as opening soon until '
                        '${DateFormat('d MMM').format(day)}, then goes to '
                        'normal by itself.')));
        await _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: $e'),
            backgroundColor: Brand.red));
      }
      return;
    }
    if (choice == 'temp' || choice == 'open') {
      DateTime? day;
      if (choice == 'temp') {
        final now = DateTime.now();
        day = await showDatePicker(
            context: context,
            helpText: 'Opens again on',
            initialDate: tempNow ? reopens! : now.add(const Duration(days: 14)),
            firstDate: now.add(const Duration(days: 1)),
            lastDate: now.add(const Duration(days: 365)));
        if (day == null || !mounted) return;
      }
      try {
        await _supabase.ownerSetClosed(id, day);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(day == null
                ? '$name is shown as open again.'
                : '$name shows as temporarily closed until '
                    '${DateFormat('d MMM').format(day)}, then goes back to '
                    'normal by itself.')));
        await _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: $e'),
            backgroundColor: Brand.red));
      }
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('$name has closed for good?'),
              content: DialogBody(child: Text(
                  'It is marked permanently closed and leaves the map. The '
                  'page ${sitePath(v['webflow_slug'] ?? '', home: v['type'] == 'coliving')} comes off '
                  'nomadwise.io within a few minutes, the same as Retire in '
                  'Quality > Closed. It then waits there for the redirect '
                  'and sitemap steps. Nothing is deleted.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Not now')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Closed for good')),
              ],
            ));
    if (ok != true) return;
    const days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    await _update(
        v,
        {
          'business_status': 'CLOSED_PERMANENTLY',
          'opening_hours': {for (final d in days) d: 'Permanently Closed'},
          'website_retire_requested_at':
              DateTime.now().toUtc().toIso8601String(),
        },
        'Retiring $name. It is in Quality > Closed for the last steps.');
  }

  Future<void> _stillOpen(Map<String, dynamic> v) => _update(
      v,
      {'closed_dismissed_at': DateTime.now().toUtc().toIso8601String()},
      'Kept. It stays on the map and the site; Google is checked again '
      'next month.');

  Future<void> _retireDone(Map<String, dynamic> v) => _update(
      v,
      {'website_retire_done_at': DateTime.now().toUtc().toIso8601String()},
      'Done. ${v['name']} is fully retired.');

  /// Ticks or unticks one of the founder's own steps on a retired
  /// card. The ticks live in the retire note, so they are still there
  /// after a reload or on another device. Shown at once; put back if
  /// the save fails.
  Future<void> _retireTick(
      Map<String, dynamic> v, String key, bool on) async {
    final before = v['website_retire_note'];
    final note = <String, dynamic>{
      if (before is Map)
        for (final e in before.entries) '${e.key}': e.value,
      key: on,
    };
    setState(() => v['website_retire_note'] = note);
    try {
      await _supabase.updateVenueFields(
          '${v['id']}', {'website_retire_note': note});
    } catch (e) {
      if (!mounted) return;
      setState(() => v['website_retire_note'] = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That tick did not save: $e'),
          backgroundColor: Brand.red));
    }
  }

  /// One step on a retired card: a tick, what it is, and anything
  /// worth copying for it.
  /// One step on a retired card: what it is, what to copy, and a
  /// button to confirm it is done, like "Mark as added to the sitemap"
  /// for a new page (Jonathan, 22 Oct 2026: "a button ... where I have
  /// to physically click to confirm that I've removed it from the
  /// sitemap"). Once confirmed: a green tick, with Undo.
  Widget _retireStep(Map<String, dynamic> v, String key,
      {required String title,
      required String detail,
      required String confirmLabel,
      List<Widget> actions = const []}) {
    final note = (v['website_retire_note'] as Map?) ?? const {};
    final on = note[key] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
          color: on ? Brand.successTint : Brand.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? Brand.successTint : Brand.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(on ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20, color: on ? Brand.success : Brand.inkMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: on ? Brand.success : Brand.ink)),
                const SizedBox(height: 2),
                Text(detail,
                    style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: Brand.inkSecondary)),
                const SizedBox(height: 8),
                Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: on
                        ? [
                            const Text('Confirmed',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Brand.success)),
                            TextButton(
                                onPressed: () => _retireTick(v, key, false),
                                child: const Text('Undo')),
                          ]
                        : [
                            ...actions,
                            ElevatedButton.icon(
                                onPressed: () => _retireTick(v, key, true),
                                icon: const Icon(Icons.check, size: 18),
                                label: Text(confirmLabel)),
                          ]),
              ]),
        ),
      ]),
    );
  }

  Widget _closedCard(Map<String, dynamic> v) {
    final note = (v['website_retire_note'] as Map?) ?? const {};
    final retired = v['website_retired_at'] != null;
    final asked = v['website_retire_requested_at'] != null && !retired;
    final err = note['error'];
    final url = v['webflow_slug'] == null
        ? null
        : 'https://www.nomadwise.io${sitePath(v['webflow_slug'])}';
    final country = _countryOf(v);
    // For a retired card: the two addresses of the redirect, whether
    // Webflow took it from the sync, and the founder's two ticks.
    // While the page is still coming down, the same two addresses as
    // the sync will use: the page's own, and its city page.
    final from = note['from'] != null
        ? '${note['from']}'
        : '${sitePath(v['webflow_slug'] ?? '', home: v['type'] == 'coliving')}';
    final to = note['to'] != null ? '${note['to']}' : _retireTo(v);
    final redirectAdded = '${note['redirect'] ?? ''}'.startsWith('added');
    final stepsDone =
        note['redirect_done'] == true && note['sitemap_done'] == true;
    return _card(
      tint: retired ? Brand.field : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(v['name'] ?? '',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    if (!retired) ...[
                      const SizedBox(width: 8),
                      _closedTag(v['business_status']),
                    ],
                  ]),
                  const SizedBox(height: 2),
                  Text(
                      [
                        if (_where(v).isNotEmpty) _where(v),
                        if (country != null) country,
                      ].join(', '),
                      style: const TextStyle(
                          fontSize: 12, color: Brand.inkSecondary)),
                ]),
          ),
          IconButton(
              tooltip: 'Open the space',
              onPressed: () => _openVenue(v),
              icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 8),
        if (!retired) ...[
          Text(
              'Google says ${_statusWords(v['business_status'])}, first '
              'seen ${_ago(v['closed_seen_at'])}. The page is '
              '${v['website_status'] == 'released' ? 'live and in the sitemap' : 'a draft on the site'}.',
              style: const TextStyle(fontSize: 13, height: 1.4)),
          if (v['closed_asked_at'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'Asked if they are opening again ${_ago(v['closed_asked_at'])}, '
                  'by ${v['closed_asked_via'] ?? 'message'}.',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: Brand.goldTextDark)),
            ),
          if (url != null)
            InkWell(
              onTap: () => launchUrl(Uri.parse(url),
                  mode: LaunchMode.externalApplication),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(url,
                    style: const TextStyle(
                        fontSize: 12,
                        color: Brand.accent,
                        decoration: TextDecoration.underline)),
              ),
            ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'Last attempt failed: $err. Tap Retire to try again.',
                  style: const TextStyle(fontSize: 12.5, color: Brand.red)),
            ),
          const SizedBox(height: 10),
          if (asked && err == null) ...[
            // The two steps that are yours, straight away (Jonathan,
            // 9 Nov 2026: "i want to instantly get what I need to do re
            // remove from sitemap, and redirect"). Your ticks are kept
            // when the sync finishes.
            const Text(
                'Retiring: the page comes off the site at the next sync, '
                'within about 10 minutes. Your two steps can be done now:',
                style: TextStyle(fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
            const SizedBox(height: 10),
            ..._retireSteps(v, from: from, to: to, redirectAdded: false),
          ] else
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                  onPressed: () => _retire(v),
                  style: FilledButton.styleFrom(backgroundColor: Brand.red),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Retire the page')),
              OutlinedButton.icon(
                  onPressed: () => _stillOpen(v),
                  icon: const Icon(Icons.storefront_outlined, size: 18),
                  label: const Text('Still open')),
              // Jonathan, 4 Dec 2026: ask a temporarily closed space if
              // and when it opens again (migration 385).
              if (v['business_status'] == 'CLOSED_TEMPORARILY')
                OutlinedButton.icon(
                    onPressed: () async {
                      final sent = await showReopenAsk(context, _supabase,
                          venueId: '${v['id']}', name: '${v['name'] ?? ''}');
                      if (sent && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('Done. The card now says when they were asked.')));
                        _load();
                      }
                    },
                    icon: const Icon(Icons.mark_email_unread_outlined, size: 18),
                    label: Text(v['closed_asked_at'] == null
                        ? 'Ask if reopening'
                        : 'Ask again')),
            ]),
        ] else ...[
          Text(
              'Retired ${_ago(v['website_retired_at'])}. Off the site and '
              'archived; the slug is released.',
              style: const TextStyle(fontSize: 13, height: 1.4)),
          const SizedBox(height: 4),
          const Text(
              'Two steps are left for you. Confirm each one when it is '
              'done, then mark the card as complete and it leaves this list.',
              style: TextStyle(fontSize: 12.5, height: 1.4)),
          const SizedBox(height: 10),
          ..._retireSteps(v, from: from, to: to, redirectAdded: redirectAdded),
          Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                    onPressed: stepsDone ? () => _retireDone(v) : null,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Mark as complete')),
                if (!stepsDone)
                  const Text('Confirm both steps first.',
                      style: TextStyle(
                          fontSize: 12.5, color: Brand.inkMuted)),
              ]),
        ],
      ]),
    );
  }

  /// Where a retired page's address will send people, as the sync
  /// works it out: the page of its region (Jonathan, 24 Nov 2026: "the
  /// new redirect should be the region page ideally"). The region is
  /// the page's own, then its location's, then a match on the name;
  /// with none, the country page; only with nothing, the coworking page.
  String _retireTo(Map<String, dynamic> v) {
    Map<String, dynamic>? byId(List<Map<String, dynamic>> rows, dynamic id) {
      if (id == null) return null;
      for (final x in rows) {
        if (x['id'] == id) return x;
      }
      return null;
    }

    var r = byId(_regions, v['webflow_region_id']);
    r ??= byId(_regions,
        byId(_locations, v['webflow_location_id'])?['region_id']);
    r ??= _regionFor(v);
    final slug = '${r?['slug'] ?? ''}'.trim();
    if (slug.isNotEmpty) return '/region/$slug';
    final country = _norm(_countryOf(v));
    if (country.isNotEmpty) {
      for (final c in _countries) {
        final cs = '${c['slug'] ?? ''}'.trim();
        if (cs.isNotEmpty && _norm(c['name']) == country) return '/country/$cs';
      }
    }
    return '/coworking';
  }

  /// The founder's two steps for a page being retired: the redirect,
  /// and the custom sitemap.
  List<Widget> _retireSteps(Map<String, dynamic> v,
      {required String from, required String to, required bool redirectAdded}) {
    return [
          _retireStep(v, 'redirect_done',
              confirmLabel: redirectAdded
                  ? 'Mark as published'
                  : 'Mark as redirected and published',
              title: redirectAdded
                  ? 'Site published, so the redirect is live'
                  : 'Redirect added in Webflow and the site published',
              detail: redirectAdded
                  ? 'Webflow accepted the redirect from $from to $to. It '
                      'goes live when the site is next published.'
                  : 'Add it by hand (Webflow only lets apps add redirects '
                      'on Enterprise plans): Site settings, Publishing, 301 '
                      'redirects. Old path $from, redirect to $to. Then '
                      'publish the site.',
              actions: [
                if (!redirectAdded) ...[
                  OutlinedButton.icon(
                      onPressed: () => _copy(from, 'Old path copied'),
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy old path')),
                  OutlinedButton.icon(
                      onPressed: () => _copy(to, 'New path copied'),
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy new path')),
                ],
              ]),
          _retireStep(v, 'sitemap_done',
              confirmLabel: 'Mark as removed from the sitemap',
              title: 'Removed from the custom sitemap',
              detail: 'https://www.nomadwise.io$from',
              actions: [
                OutlinedButton.icon(
                    onPressed: () => _copy(
                        'https://www.nomadwise.io$from',
                        'Old address copied'),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy old address')),
              ]),
    ];
  }

  // ------------------------------------------------------------ paid listings

  static DateTime? _day(String? s) => s == null ? null : DateTime.tryParse(s);

  /// Days until the plan renews; negative once it has lapsed.
  static int? _daysToRenewal(Map<String, dynamic> v) {
    final r = _day(v['listing_renews_at']);
    if (r == null) return null;
    return r.difference(DateTime.now()).inDays;
  }

  Future<void> _editPlan(Map<String, dynamic> v) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _ListingPlanPage(supabase: _supabase, venue: v)));
    if (saved == true) await _load();
  }

  List<Map<String, dynamic>> _enquiriesFor(Map<String, dynamic> v) =>
      _enquiries.where((e) => e['venue_id'] == v['id']).toList();

  static String _wantWords(String? w) => switch (w) {
        'day_pass' => 'day pass',
        'desk_month' => 'desk for a month or longer',
        'event' => 'meeting or event',
        _ => 'something else',
      };

  /// The booking requests one listing has had, newest first, with a
  /// re-send for any that did not go out (no Resend key yet, say).
  Future<void> _showEnquiries(Map<String, dynamic> v) async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (ctx) {
          final rows = _enquiriesFor(v);
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * .75,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Text('Enquiries for ${v['name']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                    'Sent to ${(v['listing_enquiry_email'] ?? '').toString().isEmpty ? 'spaces@nomadwise.io' : v['listing_enquiry_email']}, '
                    'with a copy to spaces@nomadwise.io.',
                    style: const TextStyle(
                        fontSize: 12.5, color: Brand.inkMuted)),
                const SizedBox(height: 10),
                ...rows.map((e) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 0,
                      color: e['status'] == 'failed'
                          ? Brand.accentTint
                          : Brand.field,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${e['name']}  ·  ${e['email']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(
                                  [
                                    _wantWords(e['want']),
                                    if ((e['dates'] ?? '').toString().isNotEmpty)
                                      e['dates'],
                                    if (e['people'] != null)
                                      '${e['people']} people',
                                    _ago(e['created_at']),
                                  ].join('  ·  '),
                                  style: const TextStyle(
                                      fontSize: 12, color: Brand.inkSecondary)),
                              if ((e['message'] ?? '').toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text('${e['message']}',
                                      style: const TextStyle(
                                          fontSize: 12.5, height: 1.4)),
                                ),
                              if (e['status'] == 'failed') ...[
                                const SizedBox(height: 6),
                                Text('Not delivered: ${e['send_error'] ?? ''}',
                                    style: const TextStyle(
                                        fontSize: 12, color: Brand.red)),
                                TextButton.icon(
                                    onPressed: () async {
                                      try {
                                        await _supabase.resendEnquiry(e['id']);
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        await _load();
                                      } catch (err) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(SnackBar(
                                                  content: Text(
                                                      'Re-send failed: $err')));
                                        }
                                      }
                                    },
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('Re-send now')),
                              ] else if (e['status'] == 'sent')
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('Sent to ${e['to_email'] ?? ''}',
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Brand.inkMuted)),
                                ),
                            ]),
                      ),
                    )),
              ]),
            ),
          );
        });
  }

  Widget _paidCard(Map<String, dynamic> v) {
    final verified = v['listing_tier'] == 'verified';
    final onSite = v['webflow_verified'] == true;
    final days = _daysToRenewal(v);
    final renews = _day(v['listing_renews_at']);
    final pageState = switch (v['website_status']) {
      'released' => 'live and in the sitemap',
      'published_hidden' => 'live, not in the sitemap yet',
      'retired' => 'retired',
      'removed' => 'removed from the site',
      _ => 'not on the site yet',
    };
    final waiting = v['listing_sync_requested_at'] != null &&
        v['listing_synced_at'] == null;
    final country = _countryOf(v);
    final lines = <Widget>[];
    if (!verified && onSite) {
      lines.add(const Text(
          'Verified switch is on in Webflow but there is no plan here '
          '(a legacy premium page). Set a plan, or save it without '
          'Verified to switch the badge off.',
          style: TextStyle(fontSize: 12.5, color: Brand.goldTextDark)));
    }
    final who = [
      if ((v['listing_owner_name'] ?? '').toString().isNotEmpty)
        v['listing_owner_name'],
      if ((v['listing_owner_email'] ?? '').toString().isNotEmpty)
        v['listing_owner_email'],
    ].join('  ·  ');
    if (who.isNotEmpty) {
      final email = (v['listing_owner_email'] ?? '').toString().trim();
      // The owner's email one click away (Jonathan, 23 Oct 2026: the
      // card's words could not be highlighted to copy them).
      lines.add(Row(children: [
        Flexible(
            child: Text('Owner: $who',
                style: const TextStyle(fontSize: 12.5))),
        if (email.isNotEmpty)
          IconButton(
              tooltip: 'Copy $email',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () => _copy(email, 'Copied $email'),
              icon: const Icon(Icons.copy_outlined)),
      ]));
    }
    final latest = _ownerDate(v);
    if (latest != null) {
      lines.add(Text(
          '${latest.$1} ${DateFormat('d MMM yyyy').format(latest.$2.toLocal())}',
          style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)));
    }
    if (verified) {
      lines.add(Text(
          'Enquiries to ${(v['listing_enquiry_email'] ?? '').toString().isEmpty ? 'spaces@nomadwise.io (none set)' : v['listing_enquiry_email']}',
          style: const TextStyle(fontSize: 12.5)));
      if (renews != null) {
        final when = DateFormat('d MMM yyyy').format(renews);
        final note = days == null
            ? ''
            : days < 0
                ? '  ·  lapsed ${-days} days ago'
                : days <= 30
                    ? '  ·  in $days days'
                    : '';
        lines.add(Text('Renews $when$note',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: days != null && days <= 30
                    ? FontWeight.w700
                    : FontWeight.w400,
                color: days != null && days < 0
                    ? Brand.red
                    : days != null && days <= 30
                        ? Brand.goldTextDark
                        : Brand.ink)));
      }
    }
    lines.add(Text(
        'Page: $pageState'
        '${verified && !onSite && !waiting ? '  ·  badge not on the page yet' : ''}'
        '${waiting ? '  ·  updating Webflow now' : ''}',
        style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)));
    if (v['listing_sync_error'] != null) {
      lines.add(Text('Webflow update failed: ${v['listing_sync_error']}',
          style: const TextStyle(fontSize: 12.5, color: Brand.red)));
    }
    final reqs = _enquiriesFor(v);
    final failed = reqs.where((e) => e['status'] == 'failed').length;
    if (reqs.isNotEmpty) {
      lines.add(Text(
          '${reqs.length} enquir${reqs.length == 1 ? 'y' : 'ies'}, '
          'last one ${_ago(reqs.first['created_at'])}'
          '${failed > 0 ? '  ·  $failed not delivered' : ''}',
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: failed > 0 ? Brand.red : Brand.ink)));
    }
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: verified ? Brand.success : Brand.field,
                borderRadius: BorderRadius.circular(8)),
            child: Text(verified ? 'PREMIUM' : 'FREE',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    color: verified ? Colors.white : Brand.inkSecondary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v['name'] ?? '',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(
                      [
                        if (_where(v).isNotEmpty) _where(v),
                        if (country != null) country,
                      ].join(', '),
                      style: const TextStyle(
                          fontSize: 12, color: Brand.inkSecondary)),
                ]),
          ),
          IconButton(
              tooltip: 'Open the space',
              onPressed: () => _openVenue(v),
              icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 8),
        ...lines.map((w) =>
            Padding(padding: const EdgeInsets.only(bottom: 3), child: w)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: () => _editPlan(v),
              icon: const Icon(Icons.workspace_premium_outlined, size: 18),
              label: const Text('Listing plan')),
          if (reqs.isNotEmpty)
            OutlinedButton.icon(
                onPressed: () => _showEnquiries(v),
                icon: const Icon(Icons.mail_outline, size: 18),
                label: Text('Requests (${reqs.length})')),
          if (v['webflow_slug'] != null)
            TextButton.icon(
                onPressed: () => launchUrl(
                    Uri.parse(
                        'https://www.nomadwise.io${sitePath(v['webflow_slug'])}'),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Open page')),
          ..._whatsappButtons(
              venueId: '${v['id']}',
              space: '${v['name'] ?? 'your space'}',
              country: _countryOf(v) ?? v['country']?.toString(),
              pagePhone: (v['owner_whatsapp'] ?? '').toString()),
          TextButton.icon(
              onPressed: () => _openTeamEdit('${v['id']}'),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit details')),
          TextButton.icon(
              onPressed: () => _openOwnerPreview('${v['id']}'),
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: const Text('Their Owner account')),
          TextButton.icon(
              onPressed: () => _openTrail('${v['id']}', '${v['name'] ?? 'this space'}'),
              icon: const Icon(Icons.history, size: 16),
              label: const Text('History')),
        ]),
      ]),
    );
  }

  /// Verified and Free listings with an owner in one list, newest
  /// claimed or Verified first (Jonathan, 19 Oct 2026: not Verified
  /// first). All, Verified and Free narrow it down.
  List<Widget> _ownerListings() {
    final paidIds = {for (final v in _paid) '${v['id']}'};
    final all = _newestFirst([
      ..._paid,
      ..._freeOwned.where((v) => !paidIds.contains('${v['id']}')),
    ]);
    // Same as the badge on the card. A legacy page with the Verified
    // switch on in Webflow but no plan here shows as Free, with its
    // warning on the card.
    bool isPaid(Map<String, dynamic> v) => v['listing_tier'] == 'verified';
    final nPaid = all.where(isPaid).length;
    final choices = [
      ('all', 'All', all.length, Brand.ink),
      ('verified', 'Premium', nPaid, Brand.success),
      ('free', 'Claimed', all.length - nPaid, Brand.inkSecondary),
    ];
    final shown = switch (_ownerFilter) {
      'verified' => all.where(isPaid).toList(),
      'free' => all.where((v) => !isPaid(v)).toList(),
      _ => all,
    };
    return [
      _ownersSection('Listings with an owner', all.length),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (k, label, n, color) in choices)
            ChoiceChip(
              selected: _ownerFilter == k,
              showCheckmark: false,
              onSelected: (_) => setState(() => _ownerFilter = k),
              selectedColor: color,
              backgroundColor: Brand.surface,
              side: BorderSide(
                  color: _ownerFilter == k ? color : Brand.border),
              labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _ownerFilter == k
                      ? Colors.white
                      : Brand.inkSecondary),
              label: Text('$label  $n'),
            ),
        ]),
      ),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
              _ownerFilter == 'free'
                  ? 'None yet. An approved claim lands here.'
                  : _ownerFilter == 'verified'
                      ? 'No Premium listings yet.'
                      : 'None yet.',
              style: const TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
        ),
      ...shown.map(_paidCard),
    ];
  }

  // ------------------------------------------------------------ stripe orders

  /// A paid checkout the sync could not match to a space. One tap
  /// attaches it (search by name) and the plan follows.
  // A paid claim on a page that is already on the site. Nothing on the
  // page has changed yet: Approve makes it Verified, Reject leaves the
  // page alone and points at the Stripe refund.
  Widget _ownersSection(String title, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text('${title.toUpperCase()}  ·  $count',
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
                color: Brand.inkMuted)),
      );

  /// Does the claimant look like the owner? Compares what they typed
  /// with what Google lists for the place: the phone number and the
  /// website. A phone match is strong (only the business changes the
  /// number on its Google listing); a website domain match likewise;
  /// nothing to compare means "ring the number Google lists and ask".
  Widget _ownerCheck(Map<String, dynamic> c, String placeId,
      {String facebook = ''}) {
    final givenPhone = _digits((c['owner_phone'] ?? '').toString());
    final email = (c['owner_email'] ?? '').toString().toLowerCase();
    final domain = email.contains('@') ? email.split('@').last : '';
    final givenSite = (c['space_website'] ?? '').toString();
    String host(String u) => u
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'^www\.'), '')
        .split('/')
        .first
        .toLowerCase();
    return FutureBuilder<PlaceLive?>(
      future: _places.details(placeId),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Checking against the Google listing...',
                style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
          );
        }
        final g = snap.data!;
        final gPhone = _digits(g.phone ?? '');
        final gRaw = (g.website ?? '').isEmpty ? '' : host(g.website!);
        // Google's "website" can be the Facebook page: nothing to match
        // an email against, but a page to message.
        final gHostFb = _isFacebook(_hostOf(g.website ?? ''));
        final gHost = _isSocial(_hostOf(g.website ?? '')) ? '' : gRaw;
        final fbPage = facebook.isNotEmpty
            ? facebook
            : gHostFb
                ? g.website!
                : '';
        final phoneMatch = givenPhone.length >= 7 &&
            gPhone.length >= 7 &&
            (givenPhone.endsWith(gPhone.substring(gPhone.length - 7)) ||
                gPhone.endsWith(givenPhone.substring(givenPhone.length - 7)));
        final siteMatch = gHost.isNotEmpty &&
            ((domain.isNotEmpty && gHost == domain) ||
                (givenSite.isNotEmpty && host(givenSite) == gHost));
        final rows = <(IconData, Color, String)>[
          if (gPhone.isEmpty)
            (Icons.phone_disabled_outlined, Brand.inkMuted,
                'Google lists no phone number for this place.')
          else if (givenPhone.isEmpty)
            (Icons.phone_outlined, Brand.goldTextDark,
                'They gave no phone. Google lists ${g.phone}: message it on WhatsApp and ask for ${c['owner_name']}.')
          else if (phoneMatch)
            (Icons.check_circle_outline, Brand.success,
                'Phone matches the Google listing (${g.phone}).')
          else
            (Icons.error_outline, Brand.goldTextDark,
                'Phone differs from the Google listing (${g.phone}). Message that one on WhatsApp and ask for ${c['owner_name']}.'),
          if (gHost.isEmpty && gHostFb)
            (Icons.facebook, Brand.goldTextDark,
                'Google lists their Facebook page as the website. Message it '
                'and ask for ${c['owner_name']}: only the business answers from it.')
          else if (gHost.isEmpty && fbPage.isNotEmpty)
            (Icons.facebook, Brand.goldTextDark,
                'No website on Google, but they have a Facebook page: message '
                'it and ask for ${c['owner_name']}.')
          else if (gHost.isEmpty)
            (Icons.language, Brand.inkMuted,
                'Google lists no website for this place.')
          else if (siteMatch)
            (Icons.check_circle_outline, Brand.success,
                'Website matches the Google listing ($gHost).')
          else
            (Icons.language, Brand.goldTextDark,
                'Google lists $gHost; the claim came from $domain. Common with Gmail; '
                '${gPhone.isNotEmpty ? "a WhatsApp to Google's number settles it." : 'a message to their Instagram, or to the email on $gHost, settles it.'}'),
        ];
        final strong = phoneMatch || siteMatch;
        // The check-in message, to the number Google lists (the one
        // only the business could have put there). Calls do not
        // always reach these countries; WhatsApp does.
        final space = (c['space_name'] ??
                (c['venues'] is Map ? c['venues']['name'] : null) ??
                'your space')
            .toString();
        // Warm and clear: who we are, who claimed, one easy question.
        // The role reads "(Manager)" etc.; "Other staff" adds nothing.
        var role = (c['owner_role'] ?? '').toString().trim();
        if (role.startsWith('Other: ')) role = role.substring(7);
        if (role == 'Other staff') role = '';
        final who = role.isEmpty
            ? '${c['owner_name']}'
            : '${c['owner_name']} (${role.toLowerCase()})';
        final ask = "Hi, I hope you're well! I'm Jonathan, co-founder of "
            'Nomadwise (nomadwise.io), where remote workers find great '
            'places to work.\n\n'
            '$who has just claimed the $space page on Nomadwise, so they '
            'can keep it up to date. To keep your page safe, we always '
            "check with the space first: could you confirm they're part "
            'of your team? A quick yes is all we need.\n\n'
            'Thank you, and have a lovely day!';
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    strong
                        ? 'Ownership: strong, the claim matches what Google lists.'
                        : gPhone.isNotEmpty
                            ? fbPage.isNotEmpty
                                ? 'Ownership: not proven yet, one WhatsApp or '
                                    'Facebook message away.'
                                : 'Ownership: not proven yet, one WhatsApp message away.'
                            : fbPage.isNotEmpty
                                ? 'Ownership: not proven yet. Google has no phone '
                                    'for this place: message their Facebook page '
                                    'and ask for ${c['owner_name']}.'
                                : 'Ownership: not proven yet. Google has no phone for '
                                    'this place: message their Instagram, or the email '
                                    'on their website, and ask for ${c['owner_name']}.',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: strong ? Brand.success : Brand.goldTextDark)),
                if (gPhone.isNotEmpty && !strong)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: OutlinedButton.icon(
                        onPressed: () => launchUrl(
                            Uri.parse('https://wa.me/$gPhone?text='
                                '${Uri.encodeComponent(ask)}'),
                            mode: LaunchMode.platformDefault,
                            webOnlyWindowName: '_blank'),
                        icon: const Icon(Icons.chat_outlined, size: 16),
                        label: Text("WhatsApp Google's number (${g.phone})"),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Brand.goldTextDark,
                            textStyle: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600))),
                  ),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(r.$1, size: 15, color: r.$2),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Text(r.$3,
                                  style: TextStyle(
                                      fontSize: 12, color: r.$2))),
                        ]),
                  ),
              ]),
        );
      },
    );
  }

  static String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  // A space whose "website" is its Facebook page (Jonathan, 26 Oct
  // 2026, a cafe in Bangkok: "Need to factor in Facebook"). A social
  // page has no email domain to compare, but only the business can
  // answer from its own page, so a message there settles a claim.
  static String _hostOf(String u) => u
      .trim()
      .replaceFirst(RegExp(r'^https?://'), '')
      .replaceFirst(RegExp(r'^(www|web|m|mobile|business)\.'), '')
      .split('/')
      .first
      .split('?')
      .first
      .toLowerCase();

  static bool _isFacebook(String host) =>
      host == 'facebook.com' ||
      host.endsWith('.facebook.com') ||
      host == 'fb.com' ||
      host == 'fb.me' ||
      host == 'm.me';

  static bool _isSocial(String host) =>
      _isFacebook(host) ||
      host == 'instagram.com' ||
      host.endsWith('.instagram.com') ||
      host == 'linktr.ee' ||
      host == 'tiktok.com' ||
      host.endsWith('.tiktok.com') ||
      host == 'line.me' ||
      host == 'wa.me';

  /// Messenger for a Facebook page link (m.me/<page>), or the page
  /// itself when its name cannot be read from the link.
  static String _messengerUrl(String url) {
    final u = Uri.tryParse(_withScheme(url.trim()));
    if (u == null) return _withScheme(url.trim());
    final segs = u.pathSegments.where((x) => x.isNotEmpty).toList();
    const skip = {'pages', 'pg', 'people', 'p'};
    var i = 0;
    while (i < segs.length && skip.contains(segs[i])) {
      i++;
    }
    // /pages/<name>/<id>: the id is what Messenger knows the page by.
    if (i > 0 && segs.first == 'pages' && segs.length > i + 1) {
      return 'https://m.me/${segs[i + 1]}';
    }
    // /p/<name>-<id>: the id at the end.
    if (i > 0 && segs.first == 'p' && i < segs.length) {
      final id = RegExp(r'(\d{6,})$').firstMatch(segs[i])?.group(1);
      if (id != null) return 'https://m.me/$id';
    }
    if (i < segs.length && segs[i] != 'profile.php' && segs[i] != 'share') {
      return 'https://m.me/${segs[i]}';
    }
    final id = u.queryParameters['id'];
    if (id != null && id.isNotEmpty) return 'https://m.me/$id';
    return _withScheme(url.trim());
  }

  /// " EUR 99" or " EUR 0 (code TESTVERIFIED)", from the Stripe order
  /// kept on the claim; empty when it is not known.
  static String _paidAmount(Map<String, dynamic> c) {
    final o = c['order_json'];
    if (o is! Map || o['amount'] == null) return '';
    final amt = (o['amount'] as num?)?.toDouble() ?? 0;
    final cur = '${o['currency'] ?? 'EUR'}';
    final shown = amt == amt.roundToDouble()
        ? amt.toStringAsFixed(0)
        : amt.toStringAsFixed(2);
    final code = (o['promo_code'] ?? '').toString();
    final disc = (o['amount_discount'] as num?)?.toDouble() ?? 0;
    return ' $cur $shown${code.isNotEmpty ? ' (code $code)' : disc > 0 ? ' (with a discount)' : ''}';
  }

  Widget _heldCard(Map<String, dynamic> c) {
    final v = (c['venues'] is Map)
        ? Map<String, dynamic>.from(c['venues'] as Map)
        : <String, dynamic>{};
    final free = c['status'] == 'free_pending';
    final newSpace = c['is_new_space'] == true && v.isEmpty;
    final spaceName = (v['name'] ?? c['space_name'] ?? 'A space').toString();
    final where = [
      v['city'] ?? c['space_city'],
      v['country'] ?? c['space_country']
    ].where((x) => (x ?? '').toString().isNotEmpty).join(', ');
    final who = [
      c['owner_name'],
      if ((c['owner_role'] ?? '').toString().isNotEmpty) c['owner_role'],
      c['owner_email'],
      if ((c['owner_phone'] ?? '').toString().isNotEmpty) c['owner_phone'],
    ].where((x) => (x ?? '').toString().isNotEmpty).join('  ·  ');
    final email = (c['owner_email'] ?? '').toString().toLowerCase();
    final site = (v['website'] ?? c['space_website'] ?? '').toString();
    // The phone from the claim form, as WhatsApp wants it.
    final claimWa = _waNumber((c['owner_phone'] ?? '').toString(),
        (v['country'] ?? c['space_country'] ?? '').toString());
    // A cheap sanity check: does the claimant's email domain match the
    // space's own website? A match is reassuring; a miss is not proof
    // of anything (many owners use Gmail), just a reason to look.
    String host(String u) => u
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'^www\.'), '')
        .split('/')
        .first
        .toLowerCase();
    final domain = email.contains('@') ? email.split('@').last : '';
    final siteHost = site.isEmpty ? '' : _hostOf(site);
    final siteFb = _isFacebook(siteHost);
    final siteSocial = _isSocial(siteHost);
    final match = site.isNotEmpty &&
        !siteSocial &&
        domain.isNotEmpty &&
        host(site) == domain;
    final previous = (v['listing_owner_email'] ?? '').toString();
    final address = (c['space_address'] ?? '').toString();
    // The claim's own place id (a new space) or the listing's.
    final placeId = (c['space_place_id'] ?? '').toString().isNotEmpty
        ? c['space_place_id'].toString()
        : (v['google_place_id'] ?? '').toString();
    final insta = (c['space_instagram'] ?? '').toString().isNotEmpty
        ? c['space_instagram'].toString()
        : (v['instagram'] ?? '').toString();
    final lines = <String>[
      if (who.isNotEmpty) who,
      if (address.isNotEmpty) 'Address: $address',
      if ((c['enquiry_email'] ?? '').toString().isNotEmpty)
        'Enquiries to ${c['enquiry_email']}',
      if ((c['space_website'] ?? '').toString().isNotEmpty)
        'Website given: ${c['space_website']}',
      if ((c['space_instagram'] ?? '').toString().isNotEmpty)
        'Instagram given: ${c['space_instagram']}',
      if ((c['note'] ?? '').toString().isNotEmpty) 'Note: ${c['note']}',
    ];
    return _card(
      tint: free ? Brand.successTint : Brand.goldTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: free ? Brand.success : Brand.goldTextDark,
                borderRadius: BorderRadius.circular(8)),
            child: Text(free ? 'CLAIMED (FREE), APPROVE?' : 'PAID, APPROVE?',
                style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(spaceName,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ]),
        if (where.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(where,
                style: const TextStyle(
                    fontSize: 12.5, color: Brand.inkSecondary)),
          ),
        const SizedBox(height: 8),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(l, style: const TextStyle(fontSize: 12.5)),
          ),
        const SizedBox(height: 6),
        Row(children: [
          Icon(match ? Icons.verified_user_outlined : Icons.help_outline,
              size: 16, color: match ? Brand.success : Brand.goldTextDark),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                match
                    ? 'Email domain matches the space\'s website.'
                    : site.isEmpty
                        ? 'No website on file to check the email against.'
                        : siteFb
                            ? 'Their website is a Facebook page, so there is no '
                                'email domain to compare. A message to the page '
                                'settles it: only the business answers from it.'
                            : siteSocial
                                ? 'Their website is a social page ($siteHost), so '
                                    'there is no email domain to compare.'
                                : 'Email domain does not match the website (${host(site)}). '
                                    'Common with Gmail; worth a look.',
                style: TextStyle(
                    fontSize: 12,
                    color: match ? Brand.success : Brand.goldTextDark)),
          ),
        ]),
        if (placeId.isNotEmpty)
          _ownerCheck(c, placeId, facebook: siteFb ? site : ''),
        if (previous.isNotEmpty && previous != email)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Careful: this page already has an owner on file '
                '($previous).',
                style: const TextStyle(fontSize: 12, color: Brand.red)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              free
                  ? 'Claimed (free) ${_ago(c['created_at'])} through the claim '
                      'form. Approving records them as the owner of the page; '
                      'the plan stays free and nothing visible changes.'
                      '${newSpace ? ' A space not on the map yet: approving creates it in the publishing queue.' : ''}'
                  : 'Paid${_paidAmount(c)} ${_ago(c['paid_at'] ?? c['created_at'])} '
                      'through the claim form. Nothing on the page has changed yet.',
              style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: () => _approveClaim(c, spaceName),
              style: FilledButton.styleFrom(backgroundColor: Brand.success),
              icon: const Icon(Icons.check, size: 18),
              label: Text(free
                  ? 'Approve, they own the page'
                  : 'Approve, make it Premium')),
          TextButton(
              onPressed: () => _rejectClaim(c, spaceName),
              child: const Text('Reject')),
          if ((v['name'] ?? '').toString().isNotEmpty)
            TextButton(
                onPressed: () => _openVenue({'id': c['venue_id']}),
                child: const Text('Open the space')),
        ]),
        const SizedBox(height: 4),
        // Look them up before deciding: their Google listing (the
        // search result with the business panel, not the map), their
        // Instagram, and a way to write back.
        Wrap(spacing: 4, runSpacing: 0, children: [
          _lookupButton(Icons.search, 'Google',
              'https://www.google.com/search?q='
              '${Uri.encodeQueryComponent('$spaceName ${where.isNotEmpty ? where : ''}'.trim())}'),
          if (placeId.isNotEmpty)
            _lookupButton(Icons.map_outlined, 'Map',
                'https://www.google.com/maps/place/?q=place_id:$placeId'),
          if (insta.isNotEmpty)
            _lookupButton(Icons.camera_alt_outlined, 'Instagram',
                _instagramUrl(insta)),
          if (site.isNotEmpty && siteFb) ...[
            _lookupButton(Icons.facebook, 'Facebook', _withScheme(site)),
            // The question, copied, then their page's Messenger: paste
            // and send.
            TextButton.icon(
              onPressed: () async {
                await _copy(_claimHello(c, spaceName),
                    'Message copied: paste it in Messenger.');
                await launchUrl(Uri.parse(_messengerUrl(site)),
                    mode: LaunchMode.platformDefault,
                    webOnlyWindowName: '_blank');
              },
              icon: const Icon(Icons.chat_bubble_outline, size: 16),
              label: const Text('Message on Facebook'),
              style: TextButton.styleFrom(
                  foregroundColor: Brand.inkSecondary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  textStyle: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ] else if (site.isNotEmpty)
            _lookupButton(Icons.language, 'Website', _withScheme(site)),
          if (email.isNotEmpty)
            _lookupButton(Icons.mail_outline, 'Email',
                'mailto:$email?subject=${Uri.encodeComponent('Your $spaceName listing on nomadwise.io')}'),
          // Opens the chat with the question already typed, to edit
          // or send (Jonathan's wording, 5 Oct 2026). The number is
          // the one given on the claim form.
          if (claimWa != null)
            _lookupButton(Icons.chat_outlined, 'WhatsApp',
                'https://wa.me/$claimWa?text=${Uri.encodeComponent(_claimHello(c, spaceName))}'),
          // The same question, ready to paste anywhere: Instagram, LINE,
          // a contact form (Jonathan, 26 Oct 2026: "I just needed to
          // manually write this message").
          TextButton.icon(
            onPressed: () => _copy(_claimHello(c, spaceName),
                'Message copied: paste it wherever you reach them.'),
            icon: const Icon(Icons.copy_outlined, size: 16),
            label: const Text('Copy message'),
            style: TextButton.styleFrom(
                foregroundColor: Brand.inkSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                textStyle:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ]),
      ]),
    );
  }

  /// The first message to someone who has claimed a page: who we are,
  /// who claimed which page, and one easy question.
  static String _claimHello(Map<String, dynamic> c, String spaceName) {
    final name = (c['owner_name'] ?? '').toString().trim();
    return 'Hi, this is Jonathan from nomadwise.io. '
        '${name.isEmpty ? 'Someone' : 'Someone called $name'} has just '
        'claimed the $spaceName page on our directory. Is that you, or '
        'someone from your team? A quick yes is all we need before we '
        'hand over the page. Thanks!';
  }

  Widget _lookupButton(IconData icon, String label, String url) =>
      TextButton.icon(
        onPressed: () => launchUrl(Uri.parse(url),
            mode: LaunchMode.platformDefault, webOnlyWindowName: '_blank'),
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: TextButton.styleFrom(
            foregroundColor: Brand.inkSecondary,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            textStyle:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      );

  static String _withScheme(String u) =>
      u.startsWith('http') ? u : 'https://$u';

  /// A number WhatsApp can open (digits with the country code), or
  /// null. Numbers typed without a country code get the space's one.
  static String? _waNumber(String? raw, String? country) {
    final t = (raw ?? '').trim();
    if (t.isEmpty) return null;
    final link = RegExp(r'wa\.me/\+?(\d+)').firstMatch(t);
    if (link != null) return link.group(1);
    final digits = t.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) return null;
    if (t.startsWith('+')) return digits;
    if (digits.startsWith('00')) return digits.substring(2);
    final iso = PhoneField.isoFor(country);
    final code = PhoneField.dialFor(iso);
    if (code == null) return digits;
    if (digits.startsWith('$code') && !digits.startsWith('0') &&
        digits.length >= 10) {
      return digits; // already has the country code, just no "+"
    }
    return PhoneField.compose(iso, digits).replaceAll(RegExp(r'\D'), '');
  }

  /// WhatsApp buttons for a space: the person who claimed it (their
  /// phone from the claim form) and, when it is a different number,
  /// the WhatsApp on the page. Each opens a chat with a short hello
  /// already typed, to edit or send.
  List<Widget> _whatsappButtons({
    required String venueId,
    required String space,
    String? country,
    String? pagePhone,
  }) {
    final (name, phone) = _ownerContact[venueId] ?? ('', '');
    final person = _waNumber(phone, country);
    final page = _waNumber(pagePhone, country);
    final first = name.split(RegExp(r'\s+')).first;
    Widget button(String label, String number, String hello) =>
        OutlinedButton.icon(
          onPressed: () => launchUrl(
              Uri.parse('https://wa.me/$number?text='
                  '${Uri.encodeQueryComponent(hello)}'),
              mode: LaunchMode.platformDefault,
              webOnlyWindowName: '_blank'),
          style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF128C7E),
              side: const BorderSide(color: Color(0xFF25D366))),
          icon: const Icon(Icons.chat_outlined, size: 17),
          label: Text(label),
        );
    return [
      if (person != null)
        button(first.isEmpty ? 'WhatsApp the owner' : 'WhatsApp $first',
            person,
            "Hi${first.isEmpty ? '' : ' $first'}, it's Jonathan from "
                'Nomadwise, about the $space page. '),
      if (page != null && page != person)
        button('WhatsApp the space', page,
            "Hi, it's Jonathan from Nomadwise, about the $space page. "),
    ];
  }

  /// "@kopi_club" or a full link, either way a link.
  static String _instagramUrl(String raw) {
    final t = raw.trim();
    if (t.startsWith('http')) return t;
    return 'https://www.instagram.com/${t.replaceFirst('@', '')}';
  }

  Future<void> _approveClaim(Map<String, dynamic> c, String spaceName) async {
    try {
      await _supabase.approveClaim(c['id']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(c['status'] == 'free_pending'
              ? '$spaceName: owner recorded. The plan stays free.'
              : '$spaceName is now Premium. The page updates at '
                  'the next push.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not approve: $e'),
          backgroundColor: Brand.red));
    }
  }

  Future<void> _rejectClaim(Map<String, dynamic> c, String spaceName) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reject the claim on $spaceName?'),
        content: DialogBody(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
              c['status'] == 'free_pending'
                  ? 'The page stays exactly as it is. Nothing to refund. '
                      'The reason is kept with the claim so a repeat is '
                      'recognised.'
                  : 'The page stays exactly as it is. Refund the payment in the '
                      'Stripe dashboard (Customers, then the subscription, then '
                      'Cancel and refund). The reason is kept with the claim so a '
                      'repeat is recognised.',
              style: const TextStyle(fontSize: 13.5, height: 1.4)),
          const SizedBox(height: 14),
          TextField(
              controller: ctl,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: 'Reason',
                  hintText: 'Wrong space, not the owner, does not fit...',
                  border: OutlineInputBorder())),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              child: const Text('Reject')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _supabase.rejectClaim(c['id'], ctl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(c['status'] == 'free_pending'
              ? 'Rejected.'
              : 'Rejected. Remember the refund in Stripe.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not reject: $e'),
          backgroundColor: Brand.red));
    }
  }

  /// A claim form that was filled in but not paid (yet). The owner
  /// told us who they are and which space; worth a nudge by hand.
  /// The way into the email log: what went to owners, and what
  /// Postmark said about each.
  Widget _emailsCard() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.border),
        ),
        child: ListTile(
          leading: const Icon(Icons.mail_outline, color: Brand.accent),
          title: const Text('Emails to owners',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: const Text(
              'Every email the system sent an owner, and whether Postmark '
              'accepted it. Send yourself a test.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
          trailing: const Icon(Icons.chevron_right, color: Brand.inkMuted),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const EmailLogScreen())),
        ),
      );

  /// The way into What owners tell us: answers to the quick questions
  /// in the Owner account.
  Widget _insightsCard() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.border),
        ),
        child: ListTile(
          leading: const Icon(Icons.insights_outlined, color: Brand.accent),
          title: const Text('What owners tell us',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: const Text(
              'What owners voted for us to build next, their own ideas, and '
              'their answers to the quick questions: how people find them, '
              'what they would pay for, monthly or yearly.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
          trailing: const Icon(Icons.chevron_right, color: Brand.inkMuted),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const OwnerInsightsScreen())),
        ),
      );

  /// Any listing's Owner account, as its owner would see it, in a
  /// preview that saves nothing: to judge and improve the member area.
  /// Everything between us and this space's owner, newest first.
  void _openTrail(String venueId, String name) => Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => SpaceTrailScreen(venueId: venueId, name: name)));

  void _openOwnerPreview(String key) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => OwnerScreen(previewKey: key)));

  /// Team edit (migration 240): a space's details in the Owner
  /// account's editor, saved straight onto the page.
  void _openTeamEdit(String key) => Navigator.of(context)
      .push(MaterialPageRoute(
          builder: (_) => OwnerScreen(previewKey: key, team: true)))
      .then((_) {
        if (mounted) _load();
      });

  Widget _previewCard() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.border),
        ),
        child: ListTile(
          leading: const Icon(Icons.visibility_outlined, color: Brand.accent),
          title: const Text('See any Owner account',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: const Text(
              'Open the member area for any listing, claimed or not, as '
              'its owner would see it: waiting for the check, free or '
              'Premium. A preview; nothing is saved. To change a space, '
              'use Edit any space\'s details below.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
          trailing: const Icon(Icons.chevron_right, color: Brand.inkMuted),
          onTap: _pickOwnerPreview,
        ),
      );

  /// The way into Team edit for any space (migration 240).
  Widget _teamEditCard() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.border),
        ),
        child: ListTile(
          leading: const Icon(Icons.edit_outlined, color: Brand.accent),
          title: const Text('Edit any space\'s details',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: const Text(
              'Description, prices, opening hours, facts and links, for '
              'any listing, claimed or not. Saving puts it on the page; '
              'it shows on nomadwise.io within about 10 minutes. No email '
              'goes to the owner.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
          trailing: const Icon(Icons.chevron_right, color: Brand.inkMuted),
          onTap: () async {
            final picked = await showDialog<String>(
                context: context,
                builder: (_) => _PreviewPicker(
                    supabase: _supabase, title: 'Which space to edit?'));
            if (picked != null && mounted) _openTeamEdit(picked);
          },
        ),
      );

  Future<void> _pickOwnerPreview() async {
    final picked = await showDialog<String>(
        context: context, builder: (_) => _PreviewPicker(supabase: _supabase));
    if (picked != null && mounted) _openOwnerPreview(picked);
  }

  /// The way into Claim journeys: every visit to the claim page, step
  /// by step, and where it stopped.
  Widget _journeysCard() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.border),
        ),
        child: ListTile(
          leading: const Icon(Icons.route_outlined, color: Brand.accent),
          title: const Text('Claim journeys',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: const Text(
              'Every visit to the claim page: what they did, how far they '
              'got, where they stopped.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
          trailing: const Icon(Icons.chevron_right, color: Brand.inkMuted),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ClaimJourneysScreen())),
        ),
      );

  Widget _startedCard(Map<String, dynamic> c) {
    final space = (c['space_name'] ?? '').toString().isNotEmpty
        ? c['space_name']
        : 'Space not named';
    final where = [
      if ((c['space_city'] ?? '').toString().isNotEmpty) c['space_city'],
      if ((c['space_country'] ?? '').toString().isNotEmpty)
        c['space_country'],
    ].join(', ');
    final who = [
      if ((c['owner_name'] ?? '').toString().isNotEmpty) c['owner_name'],
      if ((c['owner_role'] ?? '').toString().isNotEmpty) c['owner_role'],
      if ((c['owner_email'] ?? '').toString().isNotEmpty) c['owner_email'],
      if ((c['owner_phone'] ?? '').toString().isNotEmpty) c['owner_phone'],
    ].join('  ·  ');
    final extra = [
      if ((c['enquiry_email'] ?? '').toString().isNotEmpty)
        'Enquiries to: ${c['enquiry_email']}',
      if ((c['space_website'] ?? '').toString().isNotEmpty)
        'Website: ${c['space_website']}',
      if ((c['space_instagram'] ?? '').toString().isNotEmpty)
        'Instagram: ${c['space_instagram']}',
      if ((c['note'] ?? '').toString().isNotEmpty) 'Note: ${c['note']}',
    ];
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: Brand.inkSecondary,
                borderRadius: BorderRadius.circular(8)),
            child: const Text('STARTED, NOT PAID',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(space,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ]),
        if (where.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(where,
                style: const TextStyle(
                    fontSize: 12, color: Brand.inkSecondary)),
          ),
        const SizedBox(height: 8),
        if (who.isNotEmpty)
          Text(who, style: const TextStyle(fontSize: 12.5)),
        for (final line in extra)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(line, style: const TextStyle(fontSize: 12.5)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              'Filled in the claim form ${_ago(c['created_at'])} and stopped '
              'at payment. '
              '${c['is_new_space'] == true ? 'A space not on the map yet. ' : ''}'
              'Nothing on the site changes until they pay.',
              style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if ((c['owner_email'] ?? '').toString().isNotEmpty)
            OutlinedButton.icon(
                onPressed: () => launchUrl(
                    Uri.parse('mailto:${c['owner_email']}'
                        '?subject=${Uri.encodeComponent('Your $space listing on nomadwise.io')}'),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.mail_outline, size: 18),
                label: const Text('Email them')),
          if (c['venue_id'] != null)
            OutlinedButton.icon(
                onPressed: () => _openVenue({'id': c['venue_id']}),
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('Open the space')),
          TextButton(
              onPressed: () async {
                await _supabase.abandonClaim('${c['id']}');
                _load();
              },
              child: const Text('Dismiss')),
        ]),
        if (space != 'Space not named') ...[
          const SizedBox(height: 4),
          Wrap(spacing: 4, children: [
            _lookupButton(Icons.search, 'Google',
                'https://www.google.com/search?q='
                '${Uri.encodeQueryComponent('$space $where'.trim())}'),
            if ((c['space_instagram'] ?? '').toString().isNotEmpty)
              _lookupButton(Icons.camera_alt_outlined, 'Instagram',
                  _instagramUrl(c['space_instagram'].toString())),
          ]),
        ],
      ]),
    );
  }

  Widget _orderCard(Map<String, dynamic> o) {
    final who = [
      if ((o['name'] ?? '').toString().isNotEmpty) o['name'],
      if ((o['email'] ?? '').toString().isNotEmpty) o['email'],
    ].join('  ·  ');
    return _card(
      tint: Brand.goldTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: Brand.goldTextDark,
                borderRadius: BorderRadius.circular(8)),
            child: const Text('PAID, NEEDS MATCHING',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(o['space_name'] ?? 'Space not named',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ]),
        const SizedBox(height: 8),
        if (who.isNotEmpty)
          Text(who, style: const TextStyle(fontSize: 12.5)),
        if ((o['space_link'] ?? '').toString().isNotEmpty)
          InkWell(
            onTap: () => launchUrl(Uri.parse('${o['space_link']}'),
                mode: LaunchMode.externalApplication),
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('${o['space_link']}',
                  style: const TextStyle(
                      fontSize: 12,
                      color: Brand.accent,
                      decoration: TextDecoration.underline)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
              '${o['currency'] ?? ''} ${(o['amount'] ?? 0).toString()} paid '
              '${_ago(o['created_at'])}. Not matched to a space yet: search '
              'for it below, or add it as a new space first and then attach.',
              style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: () => _attachOrder(o),
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Attach to a space')),
          TextButton(
              onPressed: () async {
                await _supabase.ignoreStripeOrder(o['id']);
                await _load();
              },
              child: const Text('Ignore')),
        ]),
      ]),
    );
  }

  Future<void> _attachOrder(Map<String, dynamic> o) async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _VenueSearchSheet(
            supabase: _supabase, initial: o['space_name'] ?? ''));
    if (picked == null) return;
    try {
      await _supabase.attachStripeOrder(o['id'], picked['id']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${picked['name']} is now Premium. The page '
              'updates within a minute or two.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not attach: $e'),
          backgroundColor: Brand.red));
    }
  }

  Widget _hiddenTile(Map<String, dynamic> v) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        elevation: 0,
        color: Brand.field,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.visibility_off_outlined,
              color: Brand.inkMuted),
          title: Text(v['name'] ?? '',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
              [
                v['website_dismiss_reason'] ?? 'No reason recorded',
                if (v['website_dismiss_note'] != null)
                  v['website_dismiss_note'],
                if (_where(v).isNotEmpty) _where(v),
                'hidden ${_ago(v['website_dismissed_at'])}',
              ].join('  ·  '),
              style: const TextStyle(fontSize: 12, height: 1.4)),
          isThreeLine: true,
          trailing: TextButton(
              onPressed: () => _restore(v), child: const Text('Bring back')),
          onTap: () => _openVenue(v),
        ),
      );

  Widget _section(String title, int count, String hint) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionLabel('$title  ·  $count'),
          const SizedBox(height: 4),
          Text(hint,
              style: const TextStyle(
                  fontSize: 12, color: Brand.inkMuted, height: 1.4)),
        ]),
      );

  static String _where(Map<String, dynamic> v) => [
        v['neighbourhood'],
        v['city']
      ].where((x) => x != null && '$x'.isNotEmpty).join(', ');

  /// The country, from Google's address parts (cached on the venue),
  /// else from the Region the space matched. Never left to guesswork
  /// on the card: a founder should not have to open a space to learn
  /// which country it is in.
  String? _countryOf(Map<String, dynamic> v) {
    final typed = v['country'];
    if (typed != null && '$typed'.trim().isNotEmpty) return '$typed'.trim();
    // The site's own Country for the matched Region comes before
    // Google's: Google says "United Kingdom", the site files London
    // under England (england-london-...).
    final region = _regionFor(v);
    final siteCountry = region?['country'] as String?;
    if (siteCountry != null && siteCountry.isNotEmpty) return siteCountry;
    final comps = v['address_components'];
    if (comps is List) {
      for (final c in comps) {
        if (c is Map && (c['types'] as List?)?.contains('country') == true) {
          final name = c['longText'] ?? c['shortText'];
          if (name != null) return '$name';
        }
      }
    }
    return null;
  }

  // One photo is enough to approve by hand (Jonathan, 30 Nov 2026: "it
  // should be possible for me to list this space with less than 5
  // photos. some spaces dont happen to have that many"); the listing
  // page lays out one, two or three photos on its own. Five fill the
  // page, and only a page with five can go with Approve all green
  // (28 Nov 2026: "minimise the risk that ... a space doesn't have
  // enough photos").
  static const minPhotos = 1;
  static const fullPhotos = 5;

  /// Links the founder pasted for the page.
  static List<String> _pasted(Map<String, dynamic> v) =>
      ((v['website_photos'] as List?) ?? const [])
          .map((u) => '$u'.trim())
          .where((u) => u.startsWith('http'))
          .toList();

  /// Pictures the page would get: pasted links plus approved community
  /// photos the sync counted. At least [minPhotos] before Approve.
  int _photoCount(Map<String, dynamic> v) {
    final p = _prepared(v);
    final counted = (p['photos'] as num?)?.toInt() ?? 0;
    final pasted = _pasted(v).length;
    return pasted > counted ? pasted : counted;
  }

  /// The scored photos the sync found for this space (Google and
  /// community), best first. Empty until the sync has looked.
  List<Map<String, dynamic>> _candidates(Map<String, dynamic> v) =>
      ((v['website_photo_candidates'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();

  /// At Approve: which candidates the founder kept (and in what
  /// order) and which were skipped. Best-effort; never blocks.
  Future<void> _recordPicks(Map<String, dynamic> v) async {
    final cands = _candidates(v);
    if (cands.isEmpty) return;
    final kept = _pasted(v);
    final rows = cands
        .map((c) => {
              'venue_id': v['id'],
              'uri': c['uri'],
              'source': c['source'],
              'picked': kept.contains(c['uri']),
              'position': kept.contains(c['uri']) ? kept.indexOf(c['uri']) : null,
              'score': c['score'],
            })
        .toList();
    try {
      await _supabase.recordPhotoPicks(rows);
    } catch (_) {}
  }

  /// Paste up to ten image links; saved on the venue, used by the
  /// sync for the Images entry when the draft is created.
  /// Photos for a page that is already live: saving goes through the
  /// page-upgrade queue (admin_upgrade_photos), which writes them to
  /// the website within minutes. Setting website_photos alone does not
  /// reach a live page (found 11 Dec 2026 on Living On Air).
  Future<void> _editLivePhotos(Map<String, dynamic> v) async {
    final current = _pasted(v);
    final saved = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
            builder: (_) => _PhotosPage(
                name: v['name'] ?? '',
                searchText: [v['name'], _where(v), _countryOf(v)]
                    .where((x) => x != null && '$x'.isNotEmpty)
                    .join(' '),
                placeId: v['google_place_id'],
                candidates: _candidates(v),
                initial: current)));
    if (saved == null || !mounted) return;
    try {
      // A coliving home's page is written from its own list, no queue.
      if (v['type'] != 'coliving') {
        await _supabase.upgradePhotos('${v['id']}', saved);
      }
      await _supabase.updateVenueFields(v['id'], {
        'website_photos': saved,
        'website_photos_auto': false,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${saved.length} photo${saved.length == 1 ? '' : 's'} '
              'saved. The page shows them within a few minutes.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('That did not save: $e'), backgroundColor: Brand.red));
    }
  }

  /// Edit page (Jonathan, 18 Dec 2026; migration 416): the description,
  /// contact details and, on a Premium page, the message on the page,
  /// written where the owner's own edits go. The owner sees them in
  /// their account and is not emailed. Prices stay in Price check.
  Future<void> _editOwnerPage(Map<String, dynamic> v) async {
    final oc = Map<String, dynamic>.from(v['owner_content'] as Map? ?? {});
    final m = Map<String, dynamic>.from(oc['mention'] as Map? ?? {});
    final verified = v['listing_tier'] == 'verified';
    String s(dynamic x) => (x ?? '').toString();
    final desc = TextEditingController(
        text: s(oc['description']).isNotEmpty
            ? s(oc['description'])
            : s(v['page_description']));
    final web = TextEditingController(text: s(v['website']));
    final ig = TextEditingController(text: s(v['instagram']));
    final wa = TextEditingController(text: s(oc['whatsapp']));
    final em = TextEditingController(text: s(v['listing_enquiry_email']));
    var kind = ['Event', 'Offer', 'Announcement'].contains(m['kind'])
        ? '${m['kind']}'
        : 'Event';
    final mt = TextEditingController(text: s(m['title']));
    final mb = TextEditingController(text: s(m['body']));
    final mc = TextEditingController(text: s(m['cta']));
    final mu = TextEditingController(text: s(m['url']));
    String? error;
    var saving = false;
    InputDecoration dec(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder());
    Widget gap() => const SizedBox(height: 10);
    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(t,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Brand.inkSecondary)),
        );
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          scrollable: true,
          title: Text("Edit ${v['name'] ?? 'this space'}'s page"),
          content: SizedBox(
            width: 560,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  head('Description'),
                  TextField(
                      controller: desc,
                      minLines: 5,
                      maxLines: 14,
                      maxLength: 8000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                          border: OutlineInputBorder())),
                  head('Contact'),
                  TextField(controller: web, decoration: dec('Website')),
                  gap(),
                  TextField(controller: ig, decoration: dec('Instagram')),
                  gap(),
                  TextField(controller: wa, decoration: dec('WhatsApp')),
                  gap(),
                  TextField(
                      controller: em, decoration: dec('Requests go to')),
                  if (verified) ...[
                    head('Message on the page'),
                    DropdownButtonFormField<String>(
                      value: kind,
                      decoration: dec('Kind'),
                      items: [
                        for (final k in ['Event', 'Offer', 'Announcement'])
                          DropdownMenuItem(value: k, child: Text(k))
                      ],
                      onChanged: (x) => setD(() => kind = x ?? kind),
                    ),
                    gap(),
                    TextField(
                        controller: mt,
                        maxLength: 90,
                        decoration: dec('Headline')),
                    TextField(
                        controller: mb,
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        decoration: dec('Text')),
                    TextField(
                        controller: mc,
                        maxLength: 40,
                        decoration: dec('Button')),
                    TextField(controller: mu, decoration: dec('Button link')),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Brand.field,
                        borderRadius: BorderRadius.circular(8)),
                    child: const Text(
                        'Prices stay in Price check. The owner sees your '
                        'changes in their Owner account the next time they '
                        'open it. They are not emailed.',
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: Brand.inkSecondary)),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!,
                          style: const TextStyle(color: Brand.red)),
                    ),
                ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              onPressed: saving
                  ? null
                  : () async {
                      setD(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await _supabase.ownerPageSet('${v['id']}', {
                          'description': desc.text.trim(),
                          'website': web.text.trim(),
                          'instagram': ig.text.trim(),
                          'whatsapp': wa.text.trim(),
                          'enquiry_email': em.text.trim(),
                          if (verified)
                            'mention': {
                              'kind': kind,
                              'title': mt.text.trim(),
                              'body': mb.text.trim(),
                              'cta': mc.text.trim(),
                              'url': mu.text.trim(),
                            },
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setD(() {
                          saving = false;
                          error = '$e'.replaceFirst('PostgrestException(message: ', '');
                        });
                      }
                    },
              child: Text(saving ? 'Saving' : 'Save to the page'),
            ),
          ],
        ),
      ),
    );
    for (final c in [desc, web, ig, wa, em, mt, mb, mc, mu]) {
      Future.delayed(const Duration(milliseconds: 400), c.dispose);
    }
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved. The page shows it within a few minutes.')));
    }
  }

  Future<void> _editPhotos(Map<String, dynamic> v) async {
    final saved = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
            builder: (_) => _PhotosPage(
                name: v['name'] ?? '',
                searchText: [v['name'], _where(v), _countryOf(v)]
                    .where((x) => x != null && '$x'.isNotEmpty)
                    .join(' '),
                placeId: v['google_place_id'],
                candidates: _candidates(v),
                initial: _pasted(v))));
    if (saved == null) return;
    final p = _prepared(v);
    final next = Map<String, dynamic>.from(p);
    if (p.isNotEmpty) {
      final counted = (p['photos'] as num?)?.toInt() ?? 0;
      next['photos'] = saved.length > counted ? saved.length : counted;
      if (p['error'] == 'needs_photos' && saved.length >= minPhotos) {
        next.remove('error');
        next.remove('why');
      }
    }
    await _update(
        v,
        {
          'website_photos': saved,
          'website_photos_auto': false,
          if (p.isNotEmpty) 'website_prepared': next,
        },
        '${saved.length} photo${saved.length == 1 ? '' : 's'} saved.');
  }

  /// The photos row on a card: thumbnails, the count, and the button.
  /// [fresh]: a New spaces card, before it is queued. Photos can be
  /// chosen already (they are kept); suggestions only come once queued.
  Widget _photosRow(Map<String, dynamic> v, {bool fresh = false}) {
    final urls = _pasted(v);
    final count = _photoCount(v);
    final enough = count >= fullPhotos;
    final auto = !fresh && v['website_photos_auto'] == true;
    if (!fresh && _findingPhotos(v)) {
      // keep reloading until the suggestions are in
      if (_photoWait == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _waitForPhotos();
        });
      }
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Row(children: [
          const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Brand.goldTextDark)),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
                'Finding up to 10 photos for you. They appear here by themselves '
                'in a minute or two.',
                style: TextStyle(
                    fontSize: 12.5, color: Brand.goldTextDark, fontWeight: FontWeight.w600)),
          ),
          TextButton(onPressed: () => _editPhotos(v), child: const Text('Add my own')),
        ]),
      );
    }
    final coming = fresh ? 0 : _photosComing(v);
    // Suggested photos the brief was not sure about (filled in to reach
    // five when the place had too few clear shots).
    final weak = auto
        ? _candidates(v)
            .where((c) => c['suggested'] == true && c['weak'] == true)
            .length
        : 0;
    final text = Text(
        fresh
            ? (urls.isEmpty
                ? 'Photos: none chosen yet. Add your own now, or queue it '
                    'and suggested photos appear on its card.'
                : enough
                    ? '${urls.length} photos chosen for the page'
                    : '${urls.length} of $fullPhotos photos chosen. One is '
                        'enough to approve; five fill the page')
            : auto
            ? (weak > 0
                ? '$count suggested, $weak weak (few clear shots on '
                    'Google). Check them'
                : '$count of ${_candidates(v).length} photos found are picked. '
                    'Swap any, or Approve to keep them')
            : coming > 0
            ? (coming >= urls.length
                ? 'The photos are being copied from the home\'s website. '
                    'They show here in about 10 minutes'
                : '$coming of ${urls.length} photos still being copied '
                    'from the home\'s website')
            : enough
                ? '$count photo${count == 1 ? '' : 's'} ready for the page'
                : count == 0
                    ? (_candidates(v).isEmpty
                        ? 'No photos found yet. Find photos looks on Google '
                            'again, or add your own'
                        : 'No photos yet. Add at least one to approve')
                    : '$count photo${count == 1 ? '' : 's'}. Enough to approve: '
                        'the page shows a smaller gallery. Add more if you find them',
        style: TextStyle(
            fontSize: 12.5,
            color: fresh && urls.isEmpty
                ? Brand.inkSecondary
                : auto
                    ? Brand.goldTextDark
                    : (enough && coming == 0
                        ? Brand.success
                        : Brand.goldTextDark),
            fontWeight: FontWeight.w600));
    final button = TextButton.icon(
        onPressed: () => _editPhotos(v),
        icon: Icon(
            auto
                ? Icons.auto_awesome_outlined
                : Icons.add_photo_alternate_outlined,
            size: 16),
        // Says how many were found to choose from (Jonathan, 8 Nov 2026:
        // "find up to 10 photos, and then where I can select the 5").
        label: Text(auto
            ? (_candidates(v).length > count
                ? 'Choose from ${_candidates(v).length}'
                : 'Review')
            : urls.isEmpty
                ? (_candidates(v).isEmpty ? 'Add photos' : 'Pick photos')
                : 'Edit photos'));
    // On a New spaces card the button stands out (outlined), so it reads
    // as something to do, not a footnote.
    final freshButton = OutlinedButton.icon(
        onPressed: () => _editPhotos(v),
        icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
        label: Text(urls.isEmpty ? 'Add photos' : 'Edit photos'));
    // Thumbnails on their own line (they scroll sideways on a phone),
    // then the words and the button; a Row with the strip inside left
    // the text one letter per line on mobile.
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (urls.isNotEmpty) ...[
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: urls.length,
              separatorBuilder: (_, __) => const SizedBox(width: 4),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(urls[i],
                    width: 58,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: 58,
                        height: 44,
                        color: Brand.field,
                        child: const Icon(Icons.broken_image_outlined,
                            size: 18, color: Brand.inkMuted))),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (urls.isEmpty) ...[
            const Icon(Icons.photo_library_outlined,
                size: 18, color: Brand.inkMuted),
            const SizedBox(width: 8),
          ],
          Expanded(child: text),
          const SizedBox(width: 6),
          if (!fresh &&
              count == 0 &&
              _candidates(v).isEmpty &&
              v['website_status'] == 'queued')
            TextButton.icon(
                onPressed: () => _findPhotosAgain(v),
                icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                label: const Text('Find photos')),
          fresh ? freshButton : button,
        ]),
      ]),
    );
  }

  /// "Anjos, Lisbon, Portugal" for the card header. The city is
  /// spelled the site's way once a Region matches (Lisbon, not Lisboa).
  String _placeLine(Map<String, dynamic> v) {
    final region = _regionFor(v);
    final where = region != null
        ? [v['neighbourhood'], region['name']]
            .where((x) => x != null && '$x'.isNotEmpty)
            .join(', ')
        : _where(v);
    final country = _countryOf(v);
    if (country == null) return where;
    if (where.toLowerCase().contains(country.toLowerCase())) return where;
    return where.isEmpty ? country : '$where, $country';
  }

  Widget _card({required Widget child, Color? tint}) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        elevation: 1.5,
        color: tint,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      );

  /// Card header. Tapping it opens the full space page.
  Widget _title(Map<String, dynamic> v, {String? badge, Color? badgeColor}) =>
      InkWell(
        onTap: () => _openVenue(v),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            if (badge != null) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                    color: badgeColor ?? Brand.accent,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(badge,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v['name'] ?? 'Unnamed',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(
                        '${v['type'] == 'coworking' ? 'Coworking space' : v['type'] == 'coliving' ? 'Coliving' : 'Cafe'}'
                        '${_placeLine(v).isNotEmpty ? ' · ${_placeLine(v)}' : ''}'
                        '  ·  tap to open',
                        style: const TextStyle(
                            fontSize: 12, color: Brand.inkMuted)),
                  ]),
            ),
            // Jonathan, 30 Nov: "i want to be able to copy the name of
            // the space so i can google it". Copy puts the name on the
            // clipboard; the search button opens Google with the name
            // and place already typed.
            IconButton(
              tooltip: 'Copy name',
              icon: const Icon(Icons.copy, size: 18, color: Brand.inkMuted),
              onPressed: () => _copy('${v['name'] ?? ''}', 'Name copied'),
            ),
            IconButton(
              tooltip: 'Search Google',
              icon: const Icon(Icons.search, size: 20, color: Brand.inkMuted),
              onPressed: () => launchUrl(
                  Uri.https('www.google.com', '/search', {
                    'q': [
                      '${v['name'] ?? ''}',
                      _placeLine(v),
                    ].where((s) => s.trim().isNotEmpty).join(' '),
                  }),
                  mode: LaunchMode.externalApplication),
            ),
            const Icon(Icons.chevron_right, color: Brand.inkMuted),
          ]),
        ),
      );

  /// On a page with an owner on record: who they are and what they
  /// told us on the claim form (hours, rooms, sockets...), so the
  /// person publishing the page can put it on without asking twice.
  Widget _ownerNote(Map<String, dynamic> v) {
    final owner = (v['listing_owner_name'] ?? '').toString();
    final email = (v['listing_owner_email'] ?? '').toString();
    final notes = (v['listing_notes'] ?? '').toString().trim();
    if (owner.isEmpty && email.isEmpty && notes.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
          color: Brand.successTint, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'OWNER ON RECORD'
            '${v['listing_tier'] == 'verified' ? '  ·  VERIFIED' : '  ·  FREE'}',
            style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: .5,
                color: Brand.success)),
        if (owner.isNotEmpty || email.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text([owner, email].where((x) => x.isNotEmpty).join('  ·  '),
                style: const TextStyle(fontSize: 12.5)),
          ),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(notes,
                style: const TextStyle(
                    fontSize: 12.5, color: Brand.inkSecondary, height: 1.4)),
          ),
      ]),
    );
  }

  Widget _freshCard(Map<String, dynamic> v) {
    final hasPlace = v['google_place_id'] != null;
    final rating = v['google_rating_snapshot'];
    final reviews = v['google_reviews_snapshot'];
    final wifi = v['wifi_speed_mbps'];
    // Nomads answered "no" to laptops: almost always not for the site,
    // so the card says so and the one-tap route is the main button.
    final noLaptops = v['laptops_allowed'] == false;
    return _card(
      tint: noLaptops ? Brand.field : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(v, badge: 'NEW', badgeColor: Brand.violet),
        const SizedBox(height: 8),
        _taxonomyRow(v),
        // Photos can be chosen here already, before queueing (Jonathan,
        // 9 Oct 2026: the card did not show that photos can be updated).
        if (!noLaptops) _photosRow(v, fresh: true),
        _ownerNote(v),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (noLaptops) const StatusChip('No laptops', dotColor: Brand.red),
          if (rating != null)
            StatusChip('★ $rating${reviews != null ? ' ($reviews)' : ''}',
                dotColor: Brand.gold),
          if (wifi != null)
            StatusChip('${(wifi as num).round()} Mbps', dotColor: Brand.success),
          StatusChip(hasPlace ? 'Google matched' : 'No Google match',
              dotColor: hasPlace ? Brand.success : Brand.red),
        ]),
        if (noLaptops) ...[
          const SizedBox(height: 8),
          const Text(
              'Nomads say laptops are not welcome here, so it is probably '
              'not a place to work from. Open it if you want to check.',
              style: TextStyle(fontSize: 12.5, color: Brand.inkSecondary, height: 1.4)),
        ],
        const SizedBox(height: 10),
        Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.end,
            children: [
          TextButton.icon(
              onPressed: () => _editVenue(v),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit')),
          if (noLaptops) ...[
            TextButton(
                onPressed: hasPlace ? () => _queue(v) : null,
                style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                child: Text(hasPlace ? 'Queue anyway' : 'Needs a Google match')),
            // Navy, not the red used for "Queue for the site", so the
            // two opposite actions never look alike.
            ElevatedButton.icon(
                onPressed: () => _dismissAs(v, dismissReasons.first),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Brand.ink, foregroundColor: Colors.white),
                icon: const Icon(Icons.laptop_outlined, size: 18),
                label: const Text('Not a place to work')),
          ] else ...[
            TextButton(
                onPressed: () => _dismiss(v),
                style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                child: const Text('Not for the site')),
            // A space that asked to be listed: the plan page holds the
            // owner's details and the ready-made Verified offer.
            TextButton(
                onPressed: () => _editPlan(v),
                style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                child: const Text('Plan')),
            ElevatedButton.icon(
                onPressed: hasPlace ? () => _queue(v) : null,
                icon: const Icon(Icons.add_to_queue_outlined, size: 18),
                label: Text(hasPlace
                    ? 'Queue for the site'
                    : 'Needs a Google match first')),
          ],
        ]),
      ]),
    );
  }

  Widget _needsRegionCard(Map<String, dynamic> v) {
    final p = _prepared(v);
    final names = (p['google_names'] as List?)?.cast<String>() ?? const [];
    final error = p['error'];
    final awaiting = _awaiting(v);
    // Is the space's country on the site at all? A Region sits inside a
    // Country, so when both are missing the Country comes first; say so
    // rather than only "no Region".
    final country = (v['country'] ?? '').toString().trim();
    final countryMissing = country.isNotEmpty &&
        _countries.isNotEmpty &&
        !_countries.any((c) =>
            '${c['name']}'.trim().toLowerCase() == country.toLowerCase());
    final place = (v['city'] ?? v['neighbourhood'] ?? 'this city').toString();
    final why = awaiting != null
        ? 'Waiting for $awaiting to be created in Webflow. Once it exists '
            'with that exact name, the space is linked to it automatically '
            'and moves on. Or pick an existing one instead.'
        : countryMissing
        ? 'Neither $country nor a Region for "$place" is on nomadwise.io '
            'yet. Create the Country first, then the $place Region inside '
            'it; the space moves on once it has both.'
        : p['why'] ??
            'No Region on nomadwise.io matches "${v['city'] ?? v['neighbourhood'] ?? 'this city'}". '
                'A page needs a Country and a Region, and the slug is built '
                'from the Region, so nothing can be prepared or created until '
                'you pick one.';
    return _card(
      tint: Brand.goldTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(v,
            badge: countryMissing && awaiting == null
                ? 'COUNTRY + REGION'
                : 'REGION',
            badgeColor: Brand.goldTextDark),
        _ownerNote(v),
        const SizedBox(height: 8),
        Text(why, style: const TextStyle(fontSize: 13, height: 1.4)),
        if (names.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Google calls the area: ${names.join(' · ')}',
              style: const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
        ],
        const SizedBox(height: 10),
        Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.end,
            children: [
          TextButton.icon(
              onPressed: () => _editVenue(v),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit')),
          TextButton(
              onPressed: () => _unqueue(v),
              style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
              child: const Text('Remove')),
          if (awaiting != null)
            ElevatedButton.icon(
                onPressed: () => _editVenue(v),
                icon: const Icon(Icons.place_outlined, size: 18),
                label: const Text('Change place'))
          else if (countryMissing) ...[
            OutlinedButton.icon(
                onPressed: _newRegion,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text('2. New Region: $place')),
            ElevatedButton.icon(
                onPressed: _newCountry,
                icon: const Icon(Icons.public, size: 18),
                label: Text('1. Create $country')),
          ]
          else if (error == 'no_place_id')
            const Text('Add a Google match in the space first',
                style: TextStyle(fontSize: 12, color: Brand.inkMuted))
          else if (error == 'slug_taken')
            ElevatedButton.icon(
                onPressed: () => _editSlug(v),
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Change the slug'))
          else if (error == 'needs_photos')
            ElevatedButton.icon(
                onPressed: () => _editPhotos(v),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Add photos'))
          else
            // The same help as the REGION box on a queued space: the
            // nearest Regions, a first verdict and Ask Claude, with
            // the full list one tap away (Jonathan, 24 Nov 2026: "we
            // do have an ask claude for locations, but not for
            // regions". There was one, but not on this card).
            ElevatedButton.icon(
                onPressed: () => _openRegionHelp(v),
                icon: const Icon(Icons.place_outlined, size: 18),
                label: const Text('Pick a Region')),
        ]),
      ]),
    );
  }

  /// A coliving home's own check (Coliving, Found), on its card: fine,
  /// on hold and why, or what is still to confirm (migration 445).
  List<Widget> _homeCheckBox(Map<String, dynamic> c) {
    final verdict = '${c['verdict'] ?? ''}';
    final good = verdict == 'home';
    final hold = verdict == 'home_hold';
    final why = '${c['reason'] ?? ''}'.trim();
    String list(String k) => [
          for (final x in (c[k] as List? ?? const [])) '$x',
        ].join(', ');
    final fails = list('fails');
    final unsure = list('unsure');
    final site = '${c['website'] ?? ''}'.trim();
    final ink = good ? const Color(0xFF1E6B35) : Brand.goldTextDark;
    const body = TextStyle(fontSize: 12.5, height: 1.4, color: Brand.ink);
    Widget row(String t) => Padding(
        padding: const EdgeInsets.only(top: 2), child: Text(t, style: body));
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
            color: good ? Brand.successTint : Brand.goldTint,
            borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              good
                  ? 'Coliving check: a home you can list'
                  : hold
                      ? 'Coliving check: on hold'
                      : 'Coliving check: worth a look yourself',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: ink)),
          if (why.isNotEmpty) row(why),
          if (fails.isNotEmpty) row('Does not meet: $fails.'),
          if (unsure.isNotEmpty) row('Its website does not say: $unsure.'),
          if (site.startsWith('http'))
            TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(site),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new, size: 14),
                label: Text(Uri.tryParse(site)?.host.replaceFirst('www.', '') ??
                    'Their website')),
        ]),
      ),
    ];
  }

  /// Claude's reading of the space's own website (migration 363), so
  /// Jonathan need not open it himself (25 Nov 2026: "is there a way to
  /// not have to look at their website, if you can do this for me").
  List<Widget> _siteCheckBox(Map<String, dynamic> v) {
    final id = '${v['id']}';
    final c = _siteCheck[id];
    if (c == null) {
      if (!_siteCheckWaiting.contains(id)) return const [];
      return const [
        Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Claude is reading their website...',
              style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
        ),
      ];
    }
    if (v['type'] == 'coliving') return _homeCheckBox(c);
    final verdict = '${c['verdict'] ?? ''}';
    final conf = '${c['confidence'] ?? ''}';
    // Cafes are asked one thing only (migration 399): does it say no
    // laptops? Jonathan, 9 Dec 2026.
    final cafe = '${v['type'] ?? ''}' == 'cafe';
    final good = verdict == 'list';
    final bad = (verdict == 'not_coworking' && !cafe) ||
        verdict == 'no_laptops' ||
        verdict == 'closed';
    final tint = good
        ? Brand.successTint
        : bad
            ? Brand.accentTint
            : Brand.goldTint;
    final ink = good
        ? const Color(0xFF1E6B35)
        : bad
            ? const Color(0xFFD42F3A)
            : Brand.goldTextDark;
    final title = switch (verdict) {
      'list' => cafe
          ? 'Laptop check: nothing says no laptops'
          : 'Website check: coworking you can list',
      'no_laptops' => 'Laptop check: says no laptops',
      'not_coworking' => cafe
          ? 'Old check: asked the coworking question, ignore it'
          : 'Website check: not coworking for our visitors',
      'closed' => 'Website check: looks closed',
      _ => cafe
          ? 'Laptop check: worth a look yourself'
          : 'Website check: worth a look yourself',
    };
    final buy = [
      for (final b in (c['can_buy'] as List? ?? const []))
        if ('$b'.trim().isNotEmpty) '$b'.trim(),
    ];
    final site = '${c['website'] ?? ''}'.trim();
    final hasSite = site.startsWith('http');
    String line(String k) => '${c[k] ?? ''}'.trim();
    const body = TextStyle(fontSize: 12.5, height: 1.4, color: Brand.ink);
    final feedback = line('feedback');
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 2),
        decoration: BoxDecoration(
            color: tint, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 1, right: 6),
              child: Icon(
                  good
                      ? Icons.verified_outlined
                      : bad
                          ? Icons.block
                          : Icons.help_outline,
                  size: 15,
                  color: ink),
            ),
            Expanded(
              child: Text(
                  '$title${conf.isNotEmpty ? ' · $conf confidence' : ''}',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: ink)),
            ),
          ]),
          if (line('what_it_is').isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(line('what_it_is'), style: body)),
          if (buy.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Can buy: ${buy.join(', ')}', style: body)),
          if (line('prices').isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Prices on their site: ${line('prices')}',
                    style: body)),
          if (line('reason').isNotEmpty && !good)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(line('reason'), style: body)),
          if (line('same_place') == 'no' || line('same_place') == 'unclear')
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                    line('same_place') == 'no'
                        ? 'The address on the website is not this place.'
                        : 'Not sure the website is for this exact place.',
                    style: body.copyWith(fontWeight: FontWeight.w700))),
          if (line('watch_out').isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Watch out: ${line('watch_out')}',
                    style: body.copyWith(fontWeight: FontWeight.w700))),
          if (feedback.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Your correction: $feedback',
                    style: const TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: Brand.inkSecondary))),
          Wrap(spacing: 2, children: [
            if (hasSite)
              TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(site),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: Text(Uri.tryParse(site)?.host.replaceFirst('www.', '') ??
                      'Their website')),
            if (bad)
              TextButton(
                  onPressed: () => _dismiss(v,
                      suggested: verdict == 'closed'
                          ? 'Closed, closing or unreliable'
                          : dismissReasons.first,
                      extra: const {
                        'website_status': 'not_on_site',
                        'website_prepared': null,
                        'website_approved_at': null,
                      }),
                  child: const Text('Not for the site')),
            if (feedback.isEmpty && c['check'] is num)
              TextButton(
                  onPressed: () => _siteCheckWrong(v, c),
                  style: TextButton.styleFrom(
                      foregroundColor: Brand.inkSecondary),
                  child: const Text('Claude got this wrong')),
          ]),
        ]),
      ),
    ];
  }

  Future<void> _siteCheckWrong(
      Map<String, dynamic> v, Map<String, dynamic> c) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, setLocal) => AlertDialog(
                title: Text('What did Claude get wrong about ${v['name']}?'),
                content: DialogBody(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      const Text(
                          'In a few words. Every check from now on reads '
                          'your corrections first, so it learns your '
                          'judgement.',
                          style: TextStyle(fontSize: 12.5, height: 1.4)),
                      const SizedBox(height: 8),
                      TextField(
                          controller: note,
                          autofocus: true,
                          minLines: 2,
                          maxLines: 4,
                          onChanged: (_) => setLocal(() {}),
                          decoration: const InputDecoration(
                              hintText:
                                  'e.g. Members only, no day passes: not for us')),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  ElevatedButton(
                      onPressed: note.text.trim().isEmpty
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: const Text('Save the lesson')),
                ],
              ),
            ));
    if (ok != true) return;
    try {
      await _supabase.listingCheckWrong(
          (c['check'] as num).toInt(), note.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Kept. The next checks will follow it.')));
      _loadSiteChecks();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Not saved: $e')));
    }
  }

  // ------------------------------------------------ the checklist
  //
  // Jonathan, 28 Nov 2026: "I want to minimise the risk that a space is
  // allocated to the wrong location, or a new location is created that
  // is the incorrect name, or a space doesn't have enough photos, or a
  // space has duplicates of photos within the selected 5", then "If
  // you're confident that approve all green works, then go ahead".
  // Four lines on every card, green or amber (red when the website
  // check says no). Only a card with all four green can be approved
  // with the others in one go.

  static String _low(Object? x) => '${x ?? ''}'.trim().toLowerCase();

  /// Claude's first Location option for this space, with a "new" one
  /// that has since been created read as the existing one.
  Map<String, dynamic>? _claudeTop(Map<String, dynamic> v, Map<String, dynamic> p) {
    final a = _claudeFor(v, p);
    if (a == null) return null;
    final opts = (a['options'] as List? ?? const []);
    if (opts.isEmpty || opts.first is! Map) return {'kind': 'none'};
    final o = Map<String, dynamic>.from(opts.first as Map);
    if (o['kind'] == 'new') {
      final rid = '${p['region_id'] ?? a['region_id'] ?? ''}';
      final hit = _locations
          .where((l) => '${l['region_id']}' == rid && _low(l['name']) == _low(o['name']))
          .firstOrNull;
      if (hit != null) return {...o, 'kind': 'existing', 'location_id': hit['id'], 'name': hit['name']};
    }
    return o;
  }

  /// (state, words): state 'ok', 'warn' or 'bad'.
  (String, String) _checkWebsite(Map<String, dynamic> v) {
    final c = _siteCheck['${v['id']}'];
    // A coliving home is judged as a home (migration 445), never by the
    // coworking question. Jonathan, 24 Dec 2026: "for coliving why is
    // this showing red?"
    if (v['type'] == 'coliving') {
      if (c == null) return ('warn', 'Home: not checked yet');
      return switch ('${c['verdict'] ?? ''}') {
        'home' => ('ok', 'Home: passes our coliving check'),
        'home_hold' => ('warn', 'Home: on hold, see why below'),
        _ => ('warn', 'Home: something to look at below'),
      };
    }
    if (c == null) {
      return ('warn', _siteCheckWaiting.contains('${v['id']}')
          ? 'Website: being checked'
          : 'Website: not checked yet');
    }
    final verdict = '${c['verdict'] ?? ''}';
    if ('${v['type'] ?? ''}' == 'cafe') {
      if (verdict == 'no_laptops') return ('bad', 'Laptops: the cafe says no laptops');
      if (verdict == 'closed') return ('bad', 'Laptops: looks closed');
      if (verdict == 'list') return ('ok', 'Laptops: nothing says no laptops');
      if (verdict == 'not_coworking') {
        return ('warn', 'Laptops: being checked again');
      }
      return ('warn', 'Laptops: worth a look yourself');
    }
    if (verdict == 'not_coworking') return ('bad', 'Website: not coworking for our visitors');
    if (verdict == 'closed') return ('bad', 'Website: looks closed');
    if (verdict != 'list') return ('warn', 'Website: worth a look yourself');
    if ('${c['same_place'] ?? ''}' != 'yes') {
      return ('warn', 'Website: coworking, but not sure it is this exact place');
    }
    return ('ok', 'Website: coworking you can list');
  }

  (String, String) _checkLocation(Map<String, dynamic> v) {
    final p = _prepared(v);
    final current = '${p['location'] ?? ''}'.trim();
    if (p['location_chosen'] == true) {
      return ('ok', current.isEmpty
          ? (v['type'] == 'coliving'
              ? 'Location: on the ${p['region'] ?? 'city'} page'
              : 'Location: Region page only, your choice')
          : 'Location: $current, your choice');
    }
    final top = _claudeTop(v, p);
    if (top == null) {
      return ('warn', _claudeWaiting.contains('${v['id']}')
          ? 'Location: asking Claude'
          : 'Location: no answer from Claude yet');
    }
    final name = '${top['name'] ?? ''}'.trim();
    if (top['kind'] == 'none' || name.isEmpty) {
      return ('warn', 'Location: Claude says none fits; choose the Region page or one');
    }
    if (top['kind'] == 'new') return ('warn', 'Location: Claude suggests a new one, $name');
    if (current.isEmpty) return ('warn', 'Location: none set; Claude says $name');
    if (_low(name) != _low(current)) {
      return ('warn', 'Location: the page has $current, Claude says $name');
    }
    if ('${top['confidence'] ?? ''}' != 'high') {
      return ('warn', 'Location: $current, but Claude is not sure');
    }
    final note = p['location_note'];
    final nearby = note is Map ? '${note['location'] ?? ''}'.trim() : '';
    final google = _googleAreas(v).map(_low).toList();
    final byNearby = nearby.isNotEmpty && _low(nearby) == _low(current);
    final byGoogle = google.any((g) => g == _low(current) || g.contains(_low(current)));
    if (byNearby && byGoogle) {
      return ('ok', 'Location: $current (Claude, nearby places and Google agree)');
    }
    if (byNearby) return ('ok', 'Location: $current (Claude and nearby places agree)');
    if (byGoogle) return ('ok', 'Location: $current (Claude and Google agree)');
    return ('warn', nearby.isNotEmpty
        ? 'Location: Claude says $current, the nearby places say $nearby'
        : 'Location: only Claude says $current; check the map');
  }

  (String, String) _checkPhotos(Map<String, dynamic> v) {
    final n = _photoCount(v);
    if (n < fullPhotos) {
      return ('warn', n == 0
          ? 'Photos: none yet'
          : 'Photos: only $n, fine to approve by hand');
    }
    final c = _photoChecks['${v['id']}'];
    final dups = (c?['dups'] as List?) ?? const [];
    if (dups.isNotEmpty) {
      final d = dups.first is Map ? dups.first as Map : const {};
      return ('warn', dups.length == 1
          ? 'Photos: ${d['a']} and ${d['b']} look like the same photo'
          : 'Photos: ${dups.length} pairs look like the same photo');
    }
    if (c == null) return ('warn', 'Photos: $n, not yet checked for repeats');
    final unchecked = (c['unchecked'] as num?)?.toInt() ?? 0;
    return ('ok', unchecked > 0
        ? 'Photos: $n, no repeats among the ${n - unchecked} that could be compared'
        : 'Photos: $n, all different');
  }

  (String, String) _checkName(Map<String, dynamic> v) {
    final name = '${v['name'] ?? ''}'.trim();
    if (name.contains(';') || name.contains('|')) {
      return ('warn', 'Name: looks like Google added words after the name');
    }
    if (name.length > 50) return ('warn', 'Name: long (${name.length} letters); shorten it?');
    final letters = name.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.length > 8 && letters == letters.toUpperCase()) {
      return ('warn', 'Name: all in capitals');
    }
    return ('ok', 'Name: $name');
  }

  // ---- a name that is a street address (10 Dec 2026)
  //
  // Jonathan, on "WeWork Cra 11B #99-25": "if i dont know about the
  // name ... how can i change it and make sure the slug isn't shit",
  // then "can this be considered for next time". Rule: brand plus the
  // area people know it by; the street when that brand already has a
  // space in the area, or no area is picked yet.

  static const _streetWords = {
    'cra': 'Carrera', 'cr': 'Carrera', 'kra': 'Carrera', 'kr': 'Carrera',
    'carrera': 'Carrera', 'cl': 'Calle', 'cll': 'Calle', 'calle': 'Calle',
    'ac': 'Avenida Calle', 'ak': 'Avenida Carrera', 'av': 'Avenida',
    'avenida': 'Avenida', 'dg': 'Diagonal', 'diagonal': 'Diagonal',
    'tv': 'Transversal', 'transversal': 'Transversal', 'jl': 'Jalan',
    'jalan': 'Jalan', 'rua': 'Rua',
  };

  /// (brand, street) when [name] is a brand followed by a street
  /// address ("WeWork Cra 11B #99-25" -> WeWork, Carrera 11B); null for
  /// an ordinary name.
  static (String, String)? _addressName(String name) {
    final m = RegExp(
            r'^(.+?)\s+(cra|cr|kra|kr|carrera|cl|cll|calle|ac|ak|av|avenida|dg|diagonal|tv|transversal|jl|jalan|rua)\.?\s+(\d+\s?[a-z]?)\b(.*)$',
            caseSensitive: false)
        .firstMatch(name.trim());
    if (m == null) return null;
    final rest = m.group(4) ?? '';
    // An address has a house number after the street ("#99-25",
    // "No. 10", "99-25"); "Cafe Calle 8" alone is a name.
    if (!RegExp(r'(#|no\.?\s*\d|\d+\s*-\s*\d+)', caseSensitive: false)
        .hasMatch(rest)) {
      return null;
    }
    final brand = m.group(1)!.trim();
    if (brand.isEmpty || RegExp(r'^\d').hasMatch(brand)) return null;
    final word = _streetWords[m.group(2)!.toLowerCase()]!;
    final num = m.group(3)!.replaceAll(' ', '').toUpperCase();
    return (brand, '$word $num');
  }

  /// The suggested name and why, or null when the name is fine.
  (String, String?)? _suggestName(Map<String, dynamic> v, Map<String, dynamic> p) {
    final parts = _addressName('${v['name'] ?? ''}');
    if (parts == null) return null;
    final (brand, street) = parts;
    final area = '${p['location'] ?? ''}'.trim();
    if (area.isEmpty) {
      return ('$brand $street',
          'Uses the street until you pick the area. Pick the area first if '
          "you'd rather name it after that.");
    }
    // Another space of the same brand already in this area: the area
    // alone would not tell them apart.
    final b = brand.toLowerCase();
    for (final x in [...?_inbox, ..._drafts, ..._released]) {
      if ('${x['id']}' == '${v['id']}') continue;
      final n = '${x['name'] ?? ''}'.toLowerCase();
      if (!n.startsWith('$b ')) continue;
      final xa = '${_prepared(x)['location'] ?? ''}'.trim().toLowerCase();
      if (xa == area.toLowerCase() || n == '$b ${area.toLowerCase()}') {
        return ('$brand $street',
            'Not "$brand $area": ${x['name']} is already in $area.');
      }
    }
    return ('$brand $area', null);
  }

  String _slugForName(Map<String, dynamic> v, Map<String, dynamic> p, String name) {
    final region = _regionFor(v);
    final country = '${p['country'] ?? ''}'.trim().isNotEmpty
        ? '${p['country']}'
        : (_countryOf(v) ?? region?['country'] ?? '');
    final regionName = '${p['region'] ?? ''}'.trim().isNotEmpty
        ? '${p['region']}'
        : '${region?['name'] ?? ''}';
    return _pageSlug('$country', regionName, name);
  }

  List<Widget> _nameSuggestion(Map<String, dynamic> v, Map<String, dynamic> p) {
    if (v['website_status'] != 'queued' ||
        v['website_approved_at'] != null ||
        v['website_name_ok'] == true) {
      return const [];
    }
    final s = _suggestName(v, p);
    if (s == null) return const [];
    final (name, why) = s;
    final slug = _slugForName(v, p, name);
    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
            color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.edit_note, size: 16, color: Brand.goldTextDark),
            SizedBox(width: 6),
            Flexible(
              child: Text('This name looks like a street address',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Brand.goldTextDark)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(name,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(sitePath(slug, home: v['type'] == 'coliving'),
              style: const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
          if (why != null) ...[
            const SizedBox(height: 4),
            Text(why,
                style: const TextStyle(fontSize: 12, color: Brand.inkSecondary)),
          ],
          Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ElevatedButton(
                onPressed: () => _useSuggestedName(v, p, name, slug),
                child: const Text('Use this')),
            TextButton(
                onPressed: () => _editVenue(v), child: const Text('Edit name')),
            TextButton(
                onPressed: () => _update(v, {'website_name_ok': true},
                    'Name kept. The suggestion will not show again.'),
                style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
                child: const Text('Keep as it is')),
          ]),
        ]),
      ),
    ];
  }

  Future<void> _useSuggestedName(Map<String, dynamic> v, Map<String, dynamic> p,
      String name, String slug) async {
    final next = Map<String, dynamic>.from(p)
      ..['slug'] = slug
      ..['url'] = 'https://www.nomadwise.io${sitePath(slug, home: v['type'] == 'coliving')}';
    await _update(
        v,
        {
          'name': name,
          'website_slug_override': slug,
          if (p.isNotEmpty) 'website_prepared': next,
        },
        'Renamed to $name: ${sitePath(slug, home: v['type'] == 'coliving')}');
  }

  List<(String, String)> _checks(Map<String, dynamic> v) =>
      [_checkWebsite(v), _checkLocation(v), _checkPhotos(v), _checkName(v)];

  bool _allGreen(Map<String, dynamic> v) =>
      _checks(v).every((c) => c.$1 == 'ok');

  /// Website checks opened from the checklist (a fine one is folded).
  final Set<String> _siteOpen = {};

  bool _siteCheckFine(Map<String, dynamic> v) =>
      _checkWebsite(v).$1 == 'ok';

  /// Where the page will sit on nomadwise.io, large: Country, Region,
  /// and the Location in big type with whether it is settled, the map
  /// of the spaces around it beside that, and the address underneath.
  Widget _wherePanel(Map<String, dynamic> v, Map<String, dynamic> p,
      {bool side = false}) {
    final loc = '${p['location'] ?? ''}'.trim();
    final region = '${p['region'] ?? ''}'.trim();
    final country = '${p['country'] ?? ''}'.trim();
    final chosen = p['location_chosen'] == true;
    final check = _checkLocation(v);
    final ok = check.$1 == 'ok';
    final ink = ok ? const Color(0xFF1E6B35) : Brand.goldTextDark;
    final why = check.$2.startsWith('Location: ')
        ? check.$2.substring('Location: '.length)
        : check.$2;
    final crumbs = [country, region].where((x) => x.isNotEmpty).join('  ›  ');

    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('WHERE IT GOES',
          style: TextStyle(
              fontSize: 11,
              letterSpacing: .8,
              fontWeight: FontWeight.w800,
              color: Brand.inkMuted)),
      const SizedBox(height: 6),
      if (crumbs.isNotEmpty)
        Text(crumbs,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: Brand.inkSecondary)),
      const SizedBox(height: 2),
      InkWell(
        onTap: () => _pickLocation(v),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Flexible(
              child: Text(
                  loc.isNotEmpty
                      ? loc
                      : (chosen
                          ? (v['type'] == 'coliving'
                              ? '${p['region'] ?? 'City'} page'
                              : 'Region page only')
                          : 'No Location yet'),
                  style: TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: loc.isEmpty && !chosen ? Brand.goldTextDark : Brand.ink)),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_outlined, size: 18, color: Brand.inkMuted),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
        decoration: BoxDecoration(
            color: ok ? Brand.successTint : Brand.goldTint,
            borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? Icons.check_circle : Icons.error_outline, size: 16, color: ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(why,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.3, color: ink)),
          ),
        ]),
      ),
      ..._locationHint(v, p),
      ..._nameSuggestion(v, p),
      const SizedBox(height: 4),
      // The address it will get. Editable until approval.
      InkWell(
        onTap: () => _editSlug(v),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            const Icon(Icons.link, size: 15, color: Brand.inkMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(sitePath(p['slug'] ?? '', home: v['type'] == 'coliving'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.edit_outlined, size: 14, color: Brand.inkMuted),
          ]),
        ),
      ),
      _longSlugNote('${p['slug'] ?? ''}'),
    ]);

    // The nearby map on the card itself, so the Location can be judged
    // without opening it (Jonathan, 28 Nov 2026).
    final map = NearbyMiniMap(
        key: ValueKey('minimap-${v['id']}'),
        venueId: '${v['id']}',
        regionId: _regionFor(v)?['id'] as String?,
        areaNames: _googleAreas(v),
        onOpen: () => _openNearby(v));

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: ok ? Brand.success.withValues(alpha: .45) : Brand.gold,
              width: 1.5)),
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 700 && !(side && box.maxWidth >= 480)) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            info,
            const SizedBox(height: 10),
            map,
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: info),
          const SizedBox(width: 16),
          Expanded(flex: 6, child: map),
        ]);
      }),
    );
  }

  Widget _checklist(Map<String, dynamic> v) {
    final checks = _checks(v);
    final green = checks.every((c) => c.$1 == 'ok');
    final toLook = checks.where((c) => c.$1 != 'ok').length;
    Color color(String s) => s == 'ok'
        ? Brand.success
        : s == 'bad'
            ? const Color(0xFFD42F3A)
            : Brand.goldTextDark;
    IconData icon(String s) => s == 'ok'
        ? Icons.check_circle
        : s == 'bad'
            ? Icons.cancel
            : Icons.error_outline;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
          color: green ? Brand.successTint : Brand.field,
          borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
              green
                  ? 'All four checks pass. Ready to go live.'
                  : '$toLook of 4 check${toLook == 1 ? '' : 's'} to look at',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: green ? const Color(0xFF1E6B35) : Brand.goldTextDark)),
        ),
        for (final (i, c) in checks.indexed)
          InkWell(
            // The website line opens the full website check.
            onTap: i == 0
                ? () => setState(() {
                      final id = '${v['id']}';
                      if (!_siteOpen.remove(id)) _siteOpen.add(id);
                    })
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon(c.$1), size: 16, color: color(c.$1)),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(c.$2,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: c.$1 == 'ok' ? FontWeight.w500 : FontWeight.w700,
                            color: c.$1 == 'ok' ? Brand.ink : color(c.$1)))),
                if (i == 0 && _siteCheck['${v['id']}'] != null && _siteCheckFine(v))
                  Icon(
                      _siteOpen.contains('${v['id']}')
                          ? Icons.expand_less
                          : Icons.expand_more,
                      size: 18,
                      color: Brand.inkMuted),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _approveGreenBar(List<Map<String, dynamic>> ready) {
    final green = ready.where(_allGreen).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Brand.border)),
      child: Row(children: [
        Expanded(
          child: Text(
              green.isEmpty
                  ? 'No page has all four checks green yet.'
                  : '${green.length} of ${ready.length} have all four checks green.',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.ink)),
        ),
        if (green.isNotEmpty)
          ElevatedButton.icon(
              onPressed: _approvingGreen ? null : () => _approveAllGreen(green),
              style: ElevatedButton.styleFrom(backgroundColor: Brand.success),
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(_approvingGreen ? 'Approving…' : 'Approve all green')),
      ]),
    );
  }

  bool _approvingGreen = false;

  /// Approves every all-green page, as Approve on each would (built,
  /// checked and put live by the run), after one confirmation that
  /// names them.
  Future<void> _approveAllGreen(List<Map<String, dynamic>> green) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('Approve ${green.length} pages?'),
              content: DialogBody(
                  child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                          'Each has all four checks green. Each page is built in '
                          'Webflow with its photos and goes live by itself once '
                          'it passes the usual check; one that does not waits '
                          'under In Webflow.',
                          style: TextStyle(fontSize: 13, height: 1.4)),
                      const SizedBox(height: 10),
                      for (final v in green)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text('${v['name']} · ${_prepared(v)['location'] ?? _prepared(v)['region'] ?? ''}',
                              style: const TextStyle(fontSize: 13)),
                        ),
                    ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Not yet')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('Approve ${green.length}')),
              ],
            ));
    if (ok != true || !mounted) return;
    setState(() => _approvingGreen = true);
    var done = 0;
    final failed = <String>[];
    for (final v in green) {
      final fields = _approveFields(v);
      if (fields == null) {
        failed.add('${v['name']}');
        continue;
      }
      try {
        await _supabase.updateVenueFields(v['id'], fields);
        _recordPicks(v);
        done++;
      } catch (_) {
        failed.add('${v['name']}');
      }
    }
    if (!mounted) return;
    setState(() => _approvingGreen = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$done approved. They are built, checked and go live by '
            'themselves; Pages shows how far each is.'
            '${failed.isEmpty ? '' : ' Not approved: ${failed.join(', ')}.'}'),
        duration: const Duration(seconds: 6)));
    await _load();
  }

  /// What Approve writes for a page, or null when it cannot be
  /// approved as it is (no slug or Region, too few photos).
  Map<String, dynamic>? _approveFields(Map<String, dynamic> v) {
    final p = _prepared(v);
    final region = _regionFor(v);
    final slug = p['slug'] ?? (region != null ? _slugPreview(v, region) : null);
    final regionName = p['region'] ?? region?['name'];
    if (slug == null || regionName == null) return null;
    if (_photoCount(v) < minPhotos) return null;
    final at = DateTime.now().toUtc().toIso8601String();
    return {
      'website_approved_at': at,
      'website_publish_requested_at': at,
      'website_slug_override': slug,
      if (region != null) 'website_region_override': region['id'],
      'website_photos_auto': false,
    };
  }

  Widget _readyCard(Map<String, dynamic> v) {
    final p = _prepared(v);
    final facts = Map<String, dynamic>.from(p['facts'] as Map? ?? {});
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(v, badge: 'REVIEW'),
        _ownerNote(v),
        _pairNote(v),
        // Jonathan, 1 Dec 2026: "all im doing is looking to see whether a
        // location has been assigned, but this location part is too
        // small. can you make this whole area easier to visualise ...
        // simpler, but still giving me confidence". So: where the page
        // goes, large, with its map beside it, then the four checks.
        _wherePanel(v, p),
        _checklist(v),
        if (_siteOpen.contains('${v['id']}') || !_siteCheckFine(v))
          ..._siteCheckBox(v),
        const SizedBox(height: 4),
        _kv(Icons.title, p['h1'] ?? ''),
        // No opening-hours line (change request 6): the hours fill
        // themselves in from Google, so it only added noise here.
        _photosRow(v),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: facts.entries
                .map((e) => StatusChip('${e.key}: ${e.value}',
                    dotColor: e.value == 'Yes' ? Brand.success : Brand.inkFaint))
                .toList(),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (p['rating'] != null)
            StatusChip('★ ${p['rating']} (${p['reviews'] ?? 0})',
                dotColor: Brand.gold),
          if (p['wifi_mbps'] != null)
            StatusChip('${p['wifi_mbps']} Mbps', dotColor: Brand.success),
          StatusChip(p['kind'] ?? '', dotColor: Brand.inkMuted),
        ]),
        if (p['edited_at'] != null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
                'Edited since this proposal was prepared. The page is built '
                'from the latest details, so approving is safe; the summary '
                'above refreshes in a few minutes.',
                style: TextStyle(
                    fontSize: 11.5, color: Brand.goldTextDark, height: 1.4)),
          ),
        const SizedBox(height: 10),
        Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.end,
            children: [
          TextButton.icon(
              onPressed: () => _editVenue(v),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit')),
          TextButton(
              onPressed: () => _unqueue(v),
              style: TextButton.styleFrom(foregroundColor: Brand.inkSecondary),
              child: const Text('Remove from queue')),
          ElevatedButton.icon(
              onPressed:
                  _photoCount(v) >= minPhotos ? () => _approve(v) : null,
              icon: const Icon(Icons.check, size: 18),
              label: Text(_photoCount(v) >= minPhotos
                  ? 'Approve'
                  : (_findingPhotos(v) ? 'Finding photos…' : 'Add a photo to approve'))),
        ]),
      ]),
    );
  }

  /// Country, Region and Location as the site will file the space,
  /// spelled out under the title so nothing has to be guessed from
  /// the address line. All three are tappable pickers.
  Widget _taxonomyRow(Map<String, dynamic> v) {
    final region = _regionFor(v);
    final newRegion = v['website_new_region'] as String?;
    final newLocation = v['website_new_location'] as String?;
    final country = _countryOf(v);

    // Location: the founder's choice, else the proposal, else a guess.
    String locText;
    Color locColor = Brand.ink;
    final locOverride = v['website_location_override'] as String?;
    final p = _prepared(v);
    if (newLocation != null && newLocation.isNotEmpty) {
      locText = '$newLocation (new, requested)';
      locColor = Brand.goldTextDark;
    } else if (locOverride == 'none') {
      locText = 'None (your choice)';
      locColor = Brand.inkSecondary;
    } else if (locOverride != null) {
      final l = _locations.where((l) => l['id'] == locOverride).firstOrNull;
      locText = l != null ? '${l['name']}' : 'Chosen';
    } else if (p['location'] != null) {
      locText = '${p['location']}${p['location_chosen'] == true ? '' : ' (guess)'}';
      if (p['location_chosen'] != true) locColor = Brand.goldTextDark;
    } else {
      final g = region == null ? null : _locationGuess(v, region['id']);
      if (g != null) {
        locText = '${g['name']} (guess)';
        locColor = Brand.goldTextDark;
      } else {
        locText = region == null ? 'Pick a Region first' : 'None';
        locColor = Brand.inkMuted;
      }
    }

    Widget cell(String label, String value, Color color,
            {VoidCallback? onTap, IconData icon = Icons.expand_more}) =>
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minWidth: 96),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
                color: Brand.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Brand.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .6,
                      color: Brand.inkMuted)),
              const SizedBox(height: 1),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(value,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(icon, size: 14, color: Brand.inkMuted),
                ],
              ]),
            ]),
          ),
        );

    return Wrap(spacing: 6, runSpacing: 6, children: [
      cell('COUNTRY', country ?? 'Unknown',
          country == null ? Brand.red : Brand.ink,
          onTap: () => _pickCountry(v)),
      cell(
          'REGION',
          newRegion != null && newRegion.isNotEmpty
              ? '$newRegion (new, requested)'
              : region?['name'] ?? 'Not matched',
          newRegion != null && newRegion.isNotEmpty
              ? Brand.goldTextDark
              : (region == null ? Brand.red : Brand.ink),
          onTap: () => _openRegionHelp(v)),
      cell('LOCATION', locText, locColor,
          onTap: region == null ? null : () => _pickLocation(v)),
      // The listed places around it, coloured by Location (migration
      // 155): the quickest way to see where it belongs.
      cell('NEARBY', 'On a map', Brand.logoNavy,
          onTap: () => _openNearby(v), icon: Icons.map_outlined),
    ]);
  }

  Widget _kv(IconData icon, String text, {bool muted = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 15, color: Brand.inkMuted),
          const SizedBox(width: 7),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: muted ? Brand.inkMuted : Brand.ink))),
        ]),
      );

  /// An approved page: the bar while it is being built, or, when it
  /// cannot be built yet, the reason and the button that settles it
  /// (Jonathan, 12 Nov 2026, on SwissOffices Yapı Kredi Plaza: "This is
  /// still like this". The card had said "Building the page in
  /// Webflow: 417 min so far ... Nothing for you to do" all night,
  /// while the page was waiting for a third photo).
  Widget _approvedState(Map<String, dynamic> v) {
    final p = _prepared(v);
    final error = p['error'];
    if (error == null) return _onTheWay(v, building: true);
    final why = '${p['why'] ?? ''}'.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          error == 'needs_photos'
              ? 'Waiting for you: this page needs one more photo.'
              : error == 'slug_taken'
                  ? 'Waiting for you: its address is already used.'
                  : 'Not built yet: something is in the way.',
          style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Brand.goldTextDark)),
      if (why.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(why,
            style: const TextStyle(
                fontSize: 12.5, height: 1.4, color: Brand.inkSecondary)),
      ],
      const SizedBox(height: 8),
      if (error == 'needs_photos')
        ElevatedButton.icon(
            onPressed: () => _editPhotos(v),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: const Text('Add photos'))
      else if (error == 'slug_taken')
        ElevatedButton.icon(
            onPressed: () => _editSlug(v),
            icon: const Icon(Icons.link, size: 18),
            label: const Text('Change the slug')),
      const SizedBox(height: 6),
      const Text(
          'Once that is done it is built, checked and goes live by '
          'itself, within about ten minutes.',
          style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
    ]);
  }

  // -------------------------------------------------------------- drafts

  Widget _draftsTab() {
    // Only the kind the switch shows (cafes and coworking, or coliving).
    final approved = _approvedTonight.where(_kindOk).toList();
    final drafts = _drafts.where(_kindOk).toList();
    if (drafts.isEmpty && approved.isEmpty) {
      return _empty(Icons.edit_note_outlined, 'No drafts waiting',
          'Approved spaces appear here until you publish their page in '
              'Webflow.');
    }
    return ListView(padding: const EdgeInsets.all(14), children: [
      if (approved.isNotEmpty) ...[
        // No "Start the run now" button any more (change request 7):
        // approving already starts the run, and it has never stuck.
        _section('APPROVED, BEING BUILT', approved.length,
            'Each page is being built in Webflow, with its Images entry, '
            'then checked, then it goes live by itself. This list updates '
            'by itself: nothing to refresh. A page that cannot be built '
            'yet says here what it needs from you. One that is built but '
            'fails its check stops below, under "In Webflow". A bar still '
            'running after ten minutes? On GitHub: Actions, "Website push '
            '(queued spaces)", Run workflow.'),
        ...approved.map((v) => _card(
              tint: Brand.successTint,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(v['name'] ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(sitePath(_prepared(v)['slug'] ?? '', home: v['type'] == 'coliving'),
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Brand.inkSecondary)),
                          ])),
                      TextButton(
                          onPressed: () => _update(
                              v,
                              {
                                'website_approved_at': null,
                                'website_publish_requested_at': null,
                              },
                              'Approval withdrawn; back in the inbox.'),
                          child: const Text('Undo')),
                    ]),
                    const SizedBox(height: 8),
                    _approvedState(v),
                  ]),
            )),
      ],
      if (drafts.isNotEmpty) ...[
        _section('IN WEBFLOW, NOT RELEASED', drafts.length,
            'A page is here for a moment on its way live, or because its '
            'check found something to fix (it says what). Publish puts the '
            'listing and its Images entry live, checking first. It then '
            'moves to Released, its entry appears under Sitemap, and it '
            'gets a line in Outreach, under New pages, ready to make '
            'contact.'),
        ...drafts.map((v) => _card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(v['name'] ?? '',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(sitePath(v['webflow_slug'] ?? '', home: v['type'] == 'coliving'),
                            style: const TextStyle(
                                fontSize: 12, color: Brand.inkSecondary)),
                        Text(
                            'Draft since ${_ago(v['website_synced_at'])}',
                            style: const TextStyle(
                                fontSize: 11.5, color: Brand.inkMuted)),
                      ])),
                  IconButton(
                      tooltip: 'Copy the name (to find it in Webflow)',
                      onPressed: () => _copy(v['name'] ?? '', 'Name copied'),
                      icon: const Icon(Icons.copy_outlined, size: 18)),
                ]),
                const SizedBox(height: 6),
                _draftCheck(v),
                const SizedBox(height: 6),
                Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Published by hand in Webflow: say so and carry on
                      // to the sitemap. The nightly read corrects a
                      // still-draft page.
                      TextButton(
                          onPressed: () => _publishedNow(v),
                          style: TextButton.styleFrom(
                              foregroundColor: Brand.inkSecondary),
                          child: const Text('I published it in Webflow')),
                      // Fixed in Webflow: nothing in the app changes, so
                      // this starts the run that checks again.
                      if (_publishWaits(v))
                        TextButton(
                            onPressed: () => _checkAgain(v),
                            child: const Text('Check again')),
                      if (v['website_publish_requested_at'] != null &&
                          _publishWaits(v))
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('Publishes once the above is fixed',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Brand.goldTextDark)),
                        )
                      else if (v['website_publish_requested_at'] != null)
                        // going live: the bar is under the buttons
                        const SizedBox.shrink()
                      else
                        // Jonathan, 25 Oct 2026: "this takes too long to
                        // make it so I can publish a new space". Publish
                        // no longer waits for the check to show: the run
                        // checks first and only puts a clean draft live.
                        // It stays off only when a check found a problem.
                        ElevatedButton.icon(
                            onPressed: _checkOf(v).isEmpty ||
                                    _checkOf(v)['ok'] == true
                                ? () => _requestPublish(v)
                                : null,
                            icon: const Icon(Icons.publish_outlined, size: 18),
                            label: const Text('Publish on nomadwise.io')),
                    ]),
                if (v['website_publish_requested_at'] != null &&
                    !_publishWaits(v))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _onTheWay(v, building: false),
                  ),
                if (v['website_publish_requested_at'] == null &&
                    _checkOf(v).isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                          'Checked first. It only goes live if the check passes.',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 12, color: Brand.inkMuted)),
                    ),
                  ),
              ]),
            )),
      ],
      const SizedBox(height: 30),
    ]);
  }

  /// The sync's read-back of the draft: listing and Images entry
  /// linked, slug as approved, Region, Country, enough photos.
  Map<String, dynamic> _checkOf(Map<String, dynamic> v) {
    final c = _prepared(v)['webflow_check'];
    return c is Map ? Map<String, dynamic>.from(c) : const {};
  }

  /// Publish was asked for, and the latest check (made after that)
  /// found something to fix in Webflow: it waits for the fix.
  bool _publishWaits(Map<String, dynamic> v) {
    final c = _checkOf(v);
    if (c.isEmpty || c['ok'] == true) return false;
    final asked = DateTime.tryParse('${v['website_publish_requested_at'] ?? ''}');
    final at = DateTime.tryParse('${c['checked_at'] ?? ''}');
    return asked != null && at != null && !at.isBefore(asked);
  }

  Widget _draftCheck(Map<String, dynamic> v) {
    final c = _checkOf(v);
    if (c.isEmpty) {
      return const Text('Not checked yet.',
          style: TextStyle(fontSize: 12.5, color: Brand.inkMuted));
    }
    final issues = (c['issues'] as List?)?.cast<String>() ?? const [];
    final err = c['publish_error'];
    if (c['ok'] == true && err == null) {
      return Row(children: [
        const Icon(Icons.verified_outlined, size: 16, color: Brand.success),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
              'Checked: listing and Images entry linked, '
              '${c['photos']} photo${c['photos'] == 1 ? '' : 's'}, slug as '
              'approved, Region and Country set.',
              style: const TextStyle(fontSize: 12.5, color: Brand.success)),
        ),
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.error_outline, size: 16, color: Brand.red),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
            err != null
                ? 'Publishing failed: $err. Fix it in Webflow, or publish '
                    'there by hand.'
                : 'Needs attention in Webflow: ${issues.join('; ')}.',
            style: const TextStyle(fontSize: 12.5, color: Brand.red)),
      ),
    ]);
  }

  /// Founder asks the sync to stage and publish both items via the
  /// API. The run re-checks first; a failure shows on the card.
  Future<void> _requestPublish(Map<String, dynamic> v) => _update(
      v,
      {
        'website_publish_requested_at':
            DateTime.now().toUtc().toIso8601String(),
      },
      '${v['name']} will be published within a minute or two.');

  /// After fixing a draft in Webflow: starts the run now, which checks
  /// it again and publishes it if it passes.
  Future<void> _checkAgain(Map<String, dynamic> v) async {
    try {
      final r = await _supabase.requestWebsitePush();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(r == 'requested'
              ? 'Checking ${v['name']} again. It publishes if it passes.'
              : 'Could not start the check. Try again in a minute.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not start the check: $e'),
          backgroundColor: Brand.red));
    }
  }

  /// Founder says the page is live: released now, so its sitemap
  /// entry is ready under Sitemap straight away.
  Future<void> _publishedNow(Map<String, dynamic> v) async {
    await _update(
        v,
        {
          'website_status': 'released',
          'website_synced_at': DateTime.now().toUtc().toIso8601String(),
        },
        '${v['name']} released. Its sitemap entry is under Sitemap.');
    if (mounted) {
      setState(() => _groupKey =
          v['type'] == 'coliving' ? 'col_sitemap' : 'sitemap');
    }
  }

  /// The owner went on editing after submitting (migration 334): the
  /// listing stays in this list with those edits in it. Said here, with
  /// when, in case they are still typing.
  static List<Widget> _editedSince(Map<String, dynamic> d) {
    // Sent by the clock, not by the owner (migration 335): they typed
    // it, left without Save change, and it did not look unfinished.
    final auto = d['auto_sent'] == true
        ? <Widget>[
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(8)),
              child: const Text(
                  'Sent automatically: the owner left without pressing '
                  'Save change. Look a little closer, and send it back if '
                  'it reads as unfinished.',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Brand.goldTextDark)),
            ),
          ]
        : const <Widget>[];
    final sub = DateTime.tryParse('${d['submitted_at'] ?? ''}');
    final upd = DateTime.tryParse('${d['updated_at'] ?? ''}');
    if (sub == null || upd == null || upd.difference(sub).inSeconds < 60) {
      return auto;
    }
    final mins = DateTime.now().toUtc().difference(upd.toUtc()).inMinutes;
    final when = mins < 1
        ? 'just now'
        : mins < 60
            ? '$mins min ago'
            : mins < 1440
                ? '${mins ~/ 60} h ago'
                : DateFormat('d MMM, HH:mm').format(upd.toLocal());
    return [
      ...auto,
      Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        // (white: the card itself is gold)
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Text(
            mins < 10
                ? 'Edited since submitting, $when. They may still be at '
                    'it, so give it a few minutes.'
                : 'Edited since submitting, $when. What you see includes '
                    'those edits.',
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Brand.goldTextDark)),
      ),
    ];
  }

  static String _ago(String? ts) {
    final t = ts != null ? DateTime.tryParse(ts) : null;
    if (t == null) return 'a while';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inHours < 24) return 'today';
    if (d.inDays == 1) return 'yesterday';
    if (d.inDays < 30) return '${d.inDays} days ago';
    return DateFormat('d MMM').format(t.toLocal());
  }

  // ------------------------------------------------------------ released

  String _search = '';
  final _searchCtl = TextEditingController();

  /// Search runs against the whole database, not the newest 300 the
  /// screen holds, so any page can be found however long the list gets.
  Timer? _searchTimer;
  List<Map<String, dynamic>>? _searchHits;
  bool _searching = false;

  void _releasedSearch(String text) {
    setState(() => _search = text);
    _searchTimer?.cancel();
    final q = text.trim();
    if (q.length < 2) {
      setState(() {
        _searchHits = null;
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchTimer = Timer(const Duration(milliseconds: 400), () async {
      final hits = await _supabase.websiteReleasedSearch(q);
      if (!mounted || _search.trim() != q) return;
      setState(() {
        _searchHits = hits;
        _searching = false;
      });
    });
  }

  Widget _releasedTab() {
    final q = _search.trim();
    // Live coliving homes are under Coliving, Live.
    final rows = (q.length < 2
            ? _released
            : (_searchHits ?? const <Map<String, dynamic>>[]))
        .where((v) => v['type'] != 'coliving')
        .toList();
    return ListView(padding: const EdgeInsets.all(14), children: [
      TextField(
        controller: _searchCtl,
        decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search every released page',
            filled: true,
            fillColor: Brand.field,
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _searchCtl.clear();
                      _releasedSearch('');
                    }),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none)),
        onChanged: _releasedSearch,
      ),
      const SizedBox(height: 6),
      Text(
          q.length < 2
              ? (_releasedTotal ?? 0) > _released.length
                  ? '$_releasedTotal pages live. The newest '
                      '${_released.length} are listed; search to find any '
                      'of the others.'
                  : '${_released.length} page'
                      '${_released.length == 1 ? '' : 's'} live.'
              : _searching
                  ? 'Searching every released page...'
                  : '${rows.length} match${rows.length == 1 ? '' : 'es'}'
                      '${rows.length >= 100 ? ' (first 100)' : ''}',
          style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
      const SizedBox(height: 8),
      ...rows.map((v) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            dense: true,
            title: Text(v['name'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${sitePath(v['webflow_slug'])}'
                '${v['sitemap_added_at'] == null ? '  ·  not in sitemap yet' : ''}',
                style: TextStyle(
                    fontSize: 12,
                    color: v['sitemap_added_at'] == null
                        ? Brand.goldTextDark
                        : Brand.inkSecondary)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              TextButton(
                  onPressed: () => _editPlan(v),
                  child: Text(
                      v['listing_tier'] == 'verified' ? 'Premium' : 'Plan',
                      style: TextStyle(
                          fontSize: 12,
                          color: v['listing_tier'] == 'verified'
                              ? Brand.success
                              : Brand.inkSecondary))),
              const Icon(Icons.open_in_new, size: 16),
            ]),
            onTap: () => launchUrl(
                Uri.parse(
                    'https://www.nomadwise.io${sitePath(v['webflow_slug'])}'),
                mode: LaunchMode.externalApplication),
          )),
      if (rows.isEmpty && !_searching)
        Padding(
          padding: const EdgeInsets.all(30),
          child: Text(
              q.length < 2 ? 'Nothing released yet.' : 'Nothing matches.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.inkMuted)),
        ),
      const SizedBox(height: 30),
    ]);
  }

  Widget _empty(IconData icon, String title, String body) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          Icon(icon, size: 40, color: Brand.inkMuted),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          Text(body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 13.5, color: Brand.inkMuted, height: 1.5)),
        ],
      );
}

// --------------------------------------------------------------- edit page

/// Everything the app knows about a space, editable in one place.
/// Saves straight to the venue; the nightly sync carries changes to
/// nomadwise.io for queued spaces.
class _EditVenuePage extends StatefulWidget {
  final Venue venue;
  final SupabaseService supabase;
  final String? countryGuess;
  final List<Map<String, dynamic>> regions;
  final List<Map<String, dynamic>> locations;
  final List<Map<String, dynamic>> countries;
  final Map<String, dynamic>? regionGuess;
  final Map<String, dynamic>? locationGuess;
  final List<String> googleAreas;
  final Map<String, dynamic> row;
  const _EditVenuePage(
      {required this.venue,
      required this.supabase,
      required this.regions,
      required this.locations,
      this.countries = const [],
      required this.googleAreas,
      required this.row,
      this.countryGuess,
      this.regionGuess,
      this.locationGuess});
  @override
  State<_EditVenuePage> createState() => _EditVenuePageState();
}

class _EditVenuePageState extends State<_EditVenuePage> {
  late final _name = TextEditingController(text: widget.venue.name);
  late final _hood =
      TextEditingController(text: widget.venue.neighbourhood ?? '');
  late final _city = TextEditingController(text: widget.venue.city ?? '');
  late final _country = TextEditingController(
      text: (widget.venue.raw['country'] as String?) ??
          widget.countryGuess ??
          '');
  late final _website = TextEditingController(text: widget.venue.website ?? '');
  late final _instagram =
      TextEditingController(text: widget.venue.instagram ?? '');
  late final _wifi = TextEditingController(
      text: widget.venue.wifiSpeedMbps?.toString() ?? '');
  late String _type = widget.venue.type;

  // The site's taxonomy. Only existing Regions and Locations can be
  // chosen; "needs a new one" records a request, never creates.
  late String? _regionId = (widget.row['website_region_override'] as String?)
      ?? widget.regionGuess?['id'] as String?;
  late String? _locationId =
      widget.row['website_location_override'] as String? ??
          (widget.locationGuess?['id'] as String?);
  late String? _newRegion = widget.row['website_new_region'] as String?;
  late String? _newLocation = widget.row['website_new_location'] as String?;

  Map<String, dynamic>? get _region =>
      widget.regions.where((r) => r['id'] == _regionId).firstOrNull;
  Map<String, dynamic>? get _location => _locationId == null ||
          _locationId == 'none'
      ? null
      : widget.locations.where((l) => l['id'] == _locationId).firstOrNull;

  Future<void> _pickRegion() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: [
              {'id': 'new', 'name': 'Needs a new Region (not on the site yet)',
                'country': null},
              ...widget.regions,
            ],
            forName: widget.venue.name));
    if (picked == null) return;
    if (picked['id'] == 'new') {
      // The creator form: the sync builds and publishes the Region and
      // links this space to it by name within a minute or two.
      final name = await Navigator.push<String>(
          context,
          MaterialPageRoute(
              builder: (_) => _NewRegionPage(
                  supabase: widget.supabase,
                  countries: widget.countries,
                  regions: widget.regions,
                  initialName: _city.text.trim(),
                  initialCountry: _country.text.trim(),
                  state: _stateOf(widget.row),
                  lat: widget.venue.lat,
                  lng: widget.venue.lng,
                  venueId: widget.venue.id)));
      if (name == null) return;
      setState(() {
        _newRegion = name;
        _regionId = null;
        _locationId = null;
        _newLocation = null;
      });
      return;
    }
    setState(() {
      _regionId = picked['id'];
      _newRegion = null;
      if (_location != null && _location!['region_id'] != _regionId) {
        _locationId = null;
      }
      // The slug's country follows the Region's Country on the site.
      final c = picked['country'] as String?;
      if (c != null && c.isNotEmpty) _country.text = c;
    });
  }

  /// Google's state or province (administrative_area_level_1), for
  /// the country-state-city slugs the site uses in the US and India.
  static String? _stateOf(Map<String, dynamic> row) {
    final comps = row['address_components'];
    if (comps is! List) return null;
    for (final c in comps) {
      if (c is Map &&
          (c['types'] as List?)?.contains('administrative_area_level_1') == true) {
        final n = c['longText'] ?? c['shortText'];
        if (n != null) return '$n';
      }
    }
    return null;
  }

  /// The site's Country for the chosen Region when it differs from
  /// what is typed (United Kingdom typed, England on the site).
  String? get _countryMismatch {
    final c = _region?['country'] as String?;
    if (c == null || c.isEmpty) return null;
    return c.trim().toLowerCase() == _country.text.trim().toLowerCase()
        ? null
        : c;
  }

  Future<void> _pickLocation() async {
    final inRegion = _withRegion(
        widget.locations.where((l) => l['region_id'] == _regionId),
        '${_region?['name'] ?? ''}'.trim());
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: [
              {'id': 'none', 'name': 'No Location (Region page only)',
                'country': null},
              {'id': 'new',
                'name': 'Needs a new Location (not on the site yet)',
                'country': null},
              ...inRegion,
            ],
            forName: widget.venue.name,
            hint: 'Search Locations',
            title: 'Which Location is ${widget.venue.name} in?',
            subtitle: inRegion.isEmpty
                ? 'This Region has no Locations on the site yet.'
                : 'The neighbourhood pages inside ${_region?['name'] ?? 'the Region'}. '
                    'Only pick one you are sure of.'));
    if (picked == null) return;
    if (picked['id'] == 'new') {
      final name = await Navigator.push<String>(
          context,
          MaterialPageRoute(
              builder: (_) => _NewLocationPage(
                  supabase: widget.supabase,
                  regions: widget.regions,
                  locations: widget.locations,
                  initialRegionId: _regionId,
                  initialName: _hood.text.trim(),
                  venueId: widget.venue.id)));
      if (name == null) return;
      setState(() {
        _newLocation = name;
        _locationId = null;
      });
      return;
    }
    setState(() {
      _locationId = picked['id'];
      _newLocation = null;
    });
  }

  Widget _taxonomyRow(
      {required String label,
      required String value,
      required String hint,
      required bool warn,
      required VoidCallback onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                color: warn ? Brand.goldTint : Brand.field,
                borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: const TextStyle(
                              fontSize: 11.5, color: Brand.inkSecondary)),
                      const SizedBox(height: 2),
                      Text(value,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      if (hint.isNotEmpty)
                        Text(hint,
                            style: const TextStyle(
                                fontSize: 11.5, color: Brand.inkMuted,
                                height: 1.35)),
                    ]),
              ),
              const Icon(Icons.expand_more, color: Brand.inkMuted),
            ]),
          ),
        ),
      );

  late final Map<String, bool?> _facts = {
    'laptops_allowed': widget.venue.laptopsAllowed,
    'power_outlets': widget.venue.powerOutlets,
    'aircon': widget.venue.aircon,
    'comfortable_seating': widget.venue.comfortableSeating,
    'cozy': widget.venue.cozy,
    'quiet_space': widget.venue.quietSpace,
    'good_for_calls': widget.venue.goodForCalls,
    'call_room': widget.venue.callRoom,
    'monitor': widget.venue.monitorAvailable,
    'office_chairs': widget.venue.officeChairs,
    'access_24h': widget.venue.access24h,
    'serves_food': widget.venue.servesFood,
  };
  static const _factLabels = {
    'laptops_allowed': 'Laptops welcome',
    'power_outlets': 'Plug sockets',
    'aircon': 'Aircon',
    'comfortable_seating': 'Comfortable seating',
    'cozy': 'Cozy',
    'quiet_space': 'Quiet space',
    'good_for_calls': 'Good for calls',
    'call_room': 'Call room',
    'monitor': 'Monitor available',
    'office_chairs': 'Office chairs',
    'access_24h': '24 hour access',
    'serves_food': 'Serves food',
  };
  static const _days = [
    ('mon', 'Monday'), ('tue', 'Tuesday'), ('wed', 'Wednesday'),
    ('thu', 'Thursday'), ('fri', 'Friday'), ('sat', 'Saturday'),
    ('sun', 'Sunday'),
  ];
  late final Map<String, TextEditingController> _hours = {
    for (final d in _days)
      d.$1: TextEditingController(
          text: (widget.venue.fallbackHours?[d.$1] ?? '').toString())
  };
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _hood, _city, _country, _website, _instagram, _wifi]) {
      c.dispose();
    }
    for (final c in _hours.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// House style for hours: "8:00 AM - 6:00 PM" with a plain hyphen.
  static String _plainHours(String t) {
    var x = t.replaceAll(
        RegExp('[\\u2010\\u2011\\u2012\\u2013\\u2014\\u2015\\u2212]'), '-');
    x = x.replaceAll(RegExp('[\\u00a0\\u2009\\u202f\\u2007]'), ' ');
    x = x.replaceAll(RegExp(r'\s*-\s*'), ' - ');
    return x.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  }

  String? _nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final hours = <String, String>{};
      for (final d in _days) {
        final t = _plainHours(_hours[d.$1]!.text);
        if (t.isNotEmpty) hours[d.$1] = t;
      }
      // Google's live hours are the source when the app has none; an
      // empty form means "leave it to Google", not "closed all week".
      await widget.supabase.updateVenueFields(widget.venue.id, {
        'name': _name.text.trim(),
        'type': _type,
        'neighbourhood': _nullIfEmpty(_hood.text),
        'city': _nullIfEmpty(_city.text),
        'country': _nullIfEmpty(_country.text),
        'website_region_override': _regionId,
        'website_location_override': _locationId,
        'website_new_region': _newRegion,
        'website_new_location': _newLocation,
        // A different place means a different slug and page: the
        // proposal is rebuilt from scratch (within minutes).
        if (_regionId != widget.row['website_region_override'] ||
            _locationId != widget.row['website_location_override'] ||
            _newRegion != widget.row['website_new_region'] ||
            _newLocation != widget.row['website_new_location'])
          'website_prepared': null,
        'website': _nullIfEmpty(_website.text),
        'instagram': _nullIfEmpty(_instagram.text),
        'wifi_speed_mbps': num.tryParse(_wifi.text.trim()),
        'opening_hours': hours.isEmpty ? null : hours,
        ..._facts,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: $e'),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label,
          {String? hint,
          TextInputType? keyboard,
          ValueChanged<String>? onChanged}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            keyboardType: keyboard,
            onChanged: onChanged,
            decoration: InputDecoration(
                labelText: label,
                hintText: hint,
                filled: true,
                fillColor: Brand.field,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none))),
      );

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
        child: SectionLabel(t),
      );

  @override
  Widget build(BuildContext context) {
    final v = widget.venue;
    return Scaffold(
      appBar: AppBar(
        title: Text(v.name, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
              onPressed: _busy ? null : _save,
              child: const Text('Save',
                  style: TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(14), children: [
            // What Google says, for reference while editing.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Brand.field, borderRadius: BorderRadius.circular(12)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('From Google',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .8,
                            color: Brand.inkSecondary)),
                    const SizedBox(height: 4),
                    Text(
                        v.googlePlaceId == null
                            ? 'No Google match yet.'
                            : [
                                if (v.live?.displayName != null)
                                  v.live!.displayName!,
                                if (v.live?.address != null) v.live!.address!,
                                if (v.live?.rating != null)
                                  '★ ${v.live!.rating} (${v.live!.userRatingCount ?? 0} reviews)',
                                if (v.live?.primaryType != null)
                                  v.live!.primaryType!,
                              ].join('  ·  '),
                        style: const TextStyle(fontSize: 12.5, height: 1.4)),
                    if ((v.live?.weekdayDescriptions ?? []).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(v.live!.weekdayDescriptions!.join('\n'),
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: Brand.inkSecondary,
                              height: 1.4)),
                    ],
                  ]),
            ),
            _heading('THE SPACE'),
            _field(_name, 'Name'),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'cafe', label: Text('Cafe')),
                  ButtonSegment(
                      value: 'coworking', label: Text('Coworking space')),
                  ButtonSegment(value: 'coliving', label: Text('Coliving')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
            ),
            _heading('ON NOMADWISE.IO'),
            _taxonomyRow(
              label: 'Region (city page)',
              value: _newRegion != null
                  ? 'Needs a new Region: $_newRegion'
                  : _region?['name'] ?? 'Not chosen',
              hint: [
                if (_region != null && widget.row['website_region_override'] == null)
                  'Matched from the city; change it if wrong.',
                if ((widget.venue.city ?? '').isNotEmpty)
                  'Nomad wrote: ${widget.venue.city}',
                if (widget.googleAreas.isNotEmpty)
                  'Google says: ${widget.googleAreas.join(', ')}',
              ].join('  ·  '),
              warn: _region == null,
              onTap: _pickRegion,
            ),
            _taxonomyRow(
              label: 'Location (neighbourhood page, optional)',
              value: _newLocation != null
                  ? 'Needs a new Location: $_newLocation'
                  : _location?['name'] ??
                      (_locationId == 'none' ? 'None (Region page only)'
                          : 'None yet'),
              hint: [
                if (_location != null &&
                    widget.row['website_location_override'] == null)
                  'A guess from the words below; confirm or change it.',
                if ((widget.venue.neighbourhood ?? '').isNotEmpty)
                  'Nomad wrote: ${widget.venue.neighbourhood}',
                if (widget.googleAreas.isNotEmpty)
                  'Google says: ${widget.googleAreas.take(2).join(', ')}',
              ].join('  ·  '),
              warn: false,
              onTap: _region == null && _newRegion == null
                  ? () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Pick the Region first.')))
                  : _pickLocation,
            ),
            _field(_country, 'Country',
                hint: 'First part of the slug: country-region-name',
                onChanged: (_) => setState(() {})),
            if (_countryMismatch != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Expanded(
                    child: Text(
                        'nomadwise.io files ${_region?['name']} under '
                        '${_countryMismatch!}.',
                        style: const TextStyle(
                            fontSize: 12, color: Brand.inkMuted)),
                  ),
                  TextButton(
                    onPressed: () =>
                        setState(() => _country.text = _countryMismatch!),
                    child: Text('Use ${_countryMismatch!}'),
                  ),
                ]),
              ),
            _heading('AS SHOWN IN THE APP'),
            _field(_hood, 'Neighbourhood',
                hint: 'Free text nomads see on the map'),
            _field(_city, 'City', hint: 'Free text nomads see on the map'),
            _heading('LINKS AND WIFI'),
            _field(_website, 'Website', keyboard: TextInputType.url),
            _field(_instagram, 'Instagram', hint: 'Full link or @handle'),
            _field(_wifi, 'WiFi speed (Mbps)',
                hint: 'Leave empty if untested',
                keyboard: TextInputType.number),
            _heading('AMENITIES'),
            const Text('Tap to cycle: unknown, yes, no.',
                style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _facts.keys.map((k) {
                final val = _facts[k];
                final (color, icon) = switch (val) {
                  true => (Brand.success, Icons.check),
                  false => (Brand.red, Icons.close),
                  null => (Brand.inkFaint, Icons.help_outline),
                };
                return ActionChip(
                  onPressed: () => setState(() => _facts[k] =
                      val == null ? true : (val == true ? false : null)),
                  avatar: Icon(icon, size: 15, color: color),
                  label: Text(_factLabels[k]!,
                      style: const TextStyle(fontSize: 12)),
                  side: BorderSide(color: color.withValues(alpha: .5)),
                  backgroundColor: color.withValues(alpha: .07),
                );
              }).toList(),
            ),
            _heading('OPENING HOURS'),
            const Text(
                'Optional. Leave empty and the site uses Google\'s hours. '
                'Write times like 8:00 AM - 6:00 PM, or Closed.',
                style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
            const SizedBox(height: 8),
            for (final d in _days) _field(_hours[d.$1]!, d.$2),
            const SizedBox(height: 8),
            ElevatedButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Save changes')),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- photos page

/// Up to ten image links for the page. The usual way: open the place
/// on Google, right-click a photo, copy the image address, paste.
class _PhotosPage extends StatefulWidget {
  final String name;
  final String searchText;
  final String? placeId;
  final List<String> initial;
  final List<Map<String, dynamic>> candidates;
  // For a page that is already live (Page upgrades): its photos sit
  // in the slots, the aim is five, and saving sends them to the page.
  final bool livePage;
  const _PhotosPage(
      {required this.name,
      required this.searchText,
      required this.initial,
      this.candidates = const [],
      this.placeId,
      this.livePage = false});
  @override
  State<_PhotosPage> createState() => _PhotosPageState();
}

/// The photos page for a listing that is already on nomadwise.io
/// (Page upgrades): [current] are the photos on it now, in page order.
/// Returns the links to put on the page, or null when it was closed
/// without saving.
Future<List<String>?> openLivePagePhotos(BuildContext context,
        {required String name,
        required String searchText,
        String? placeId,
        List<String> current = const []}) =>
    Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
            builder: (_) => _PhotosPage(
                name: name,
                searchText: searchText,
                placeId: placeId,
                initial: current,
                livePage: true)));

class _PhotosPageState extends State<_PhotosPage> {
  /// A page holds up to ten (Jonathan, 24 Dec 2026; migration 439).
  /// The first five are Webflow's, the rest open in the page's viewer.
  static const _max = 10;

  late final List<TextEditingController> _ctl = List.generate(
      _max,
      (i) => TextEditingController(
          text: i < widget.initial.length ? widget.initial[i] : ''));

  @override
  void dispose() {
    for (final c in _ctl) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _urls => _ctl
      .map((c) => c.text.trim())
      .where((u) => u.startsWith('http'))
      .toList();

  /// Slots on the screen: five, then one free one after the last photo.
  int get _shown {
    var last = -1;
    for (var i = 0; i < _ctl.length; i++) {
      if (_ctl[i].text.trim().isNotEmpty) last = i;
    }
    return (last + 2).clamp(5, _max).toInt();
  }

  bool _uploading = false;

  /// From the phone or laptop: pick photos (on a phone, open a photo
  /// on Google full screen, long-press, "Save to Photos", then pick it
  /// here). Each one is stored with us and its link goes into a free
  /// slot, or into slot [slot] when one was tapped. A photo narrower
  /// than [_minPhotoWidth] is left out: that is a saved preview, not
  /// the photo, and it would look blurry across a phone screen on the
  /// site (seen 25 Oct 2026: Terra's uploads were 166 to 214 pixels).
  Future<void> _upload({int? slot}) async {
    final free = [
      for (var i = 0; i < _ctl.length; i++)
        if (_ctl[i].text.trim().isEmpty) i
    ];
    if (slot == null && free.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Ten already. Remove one first.')));
      return;
    }
    try {
      final List<XFile> picked;
      if (slot != null) {
        final one = await ImagePicker().pickImage(
            source: ImageSource.gallery,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 85);
        picked = one == null ? [] : [one];
      } else {
        picked = await ImagePicker().pickMultiImage(
            maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      }
      if (picked.isEmpty) return;
      setState(() => _uploading = true);
      final targets = slot != null ? [slot] : free;
      var added = 0, extra = 0;
      final small = <int>[];
      for (final x in picked) {
        final bytes = await x.readAsBytes();
        final wide = await _widthOf(bytes);
        if (wide != null && wide < _minPhotoWidth) {
          small.add(wide);
          continue;
        }
        if (added >= targets.length) {
          extra++;
          continue;
        }
        final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
        final link = await SupabaseService().ownerUploadPhoto(bytes, ext);
        _ctl[targets[added]].text = link;
        added++;
        if (mounted) setState(() {});
      }
      final notes = <String>[
        if (small.isNotEmpty)
          '${small.length == 1 ? 'One photo was' : '${small.length} photos were'} '
              'left out: ${small.length == 1 ? 'it is' : 'they are'} a small '
              'preview (${small.join(', ')} pixels wide) and would look '
              'blurry on the site. On Google, tap the photo to open it full '
              'screen, wait a moment for it to sharpen, then save it.',
        if (extra > 0) 'Added $added. Only ten fit; the rest were left out.',
      ];
      if (notes.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 10),
            content: Text(notes.join('\n\n'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not add the photo: $e')));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Narrowest photo worth putting on a page. The site's photos fill a
  /// phone screen (about 1,170 real pixels) and are sent to the site at
  /// 800 to 1,280 pixels wide, so anything under 800 shows as blurry.
  static const _minPhotoWidth = 800;

  /// The picture's width in pixels, or null when it cannot be read
  /// (then it is not held back).
  Future<int?> _widthOf(Uint8List bytes) async {
    try {
      final img = await decodeImageFromList(bytes);
      final w = img.width;
      img.dispose();
      return w;
    } catch (_) {
      return null;
    }
  }

  /// Tap a suggested photo: into the first free slot, or out again.
  void _toggle(String uri) {
    setState(() {
      for (final c in _ctl) {
        if (c.text.trim() == uri) {
          c.clear();
          return;
        }
      }
      for (final c in _ctl) {
        if (c.text.trim().isEmpty) {
          c.text = uri;
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Ten already. Remove one first.')));
    });
  }

  int _slotOf(String uri) {
    for (var i = 0; i < _ctl.length; i++) {
      if (_ctl[i].text.trim() == uri) return i;
    }
    return -1;
  }

  /// Moves the photo in slot [from] to slot [to]; the photos in
  /// between shift one place. The links themselves are not touched,
  /// only their order (change request 8: no more copying links out
  /// to a notepad to swap two photos).
  void _move(int from, int to) {
    if (from == to || to < 0 || to >= _ctl.length) return;
    setState(() {
      final c = _ctl.removeAt(from);
      _ctl.insert(to, c);
    });
  }

  bool _showLinks = false;

  /// One photo full size, on a dark background; tap anywhere to close.
  void _showFull(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => GestureDetector(
        onTap: () => Navigator.of(ctx).pop(),
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: InteractiveViewer(
            child: Image.network(url,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white70,
                    size: 48)),
          ),
        ),
      ),
    );
  }

  /// The slots as the page shows them, large (Jonathan, 12 Dec
  /// 2026: "this isn't the ideal view for me, i cant really see the
  /// images"): photo 1 large with 2 and 3 beside it, then 4 and 5. A
  /// photo is dragged onto another place, or moved with the arrows and
  /// "Make photo 1"; a free slot takes a pasted link or an upload. The
  /// links themselves are behind "Show the photo links".
  Widget _bigSlots() {
    Widget chip(String label, VoidCallback onTap) => Material(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Brand.ink)),
            ),
          ),
        );

    Widget tile(int i) {
      final u = _ctl[i].text.trim();
      final filled = u.startsWith('http');
      Widget body;
      if (!filled) {
        body = Container(
          decoration: BoxDecoration(
              color: Brand.field,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Brand.border, width: 1.5)),
          padding: const EdgeInsets.all(10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(i == 0 ? 'Main photo' : 'Photo ${i + 1}',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Brand.inkSecondary)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: TextField(
                controller: _ctl[i],
                style: const TextStyle(fontSize: 12.5),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Paste an image address',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Brand.border))),
              ),
            ),
            TextButton(
                onPressed: _uploading ? null : () => _upload(slot: i),
                child: const Text('or upload a photo')),
          ]),
        );
      } else {
        body = ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(fit: StackFit.expand, children: [
            InkWell(
              onTap: () => _showFull(u),
              child: Image.network(u,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      color: Brand.field,
                      child: const Icon(Icons.broken_image_outlined,
                          color: Brand.inkMuted))),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Row(children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                      color: const Color(0xD92C2C2C),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text('${i + 1}',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
                if (i == 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                        color: Brand.red,
                        borderRadius: BorderRadius.circular(8)),
                    child: const Text('Main photo',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ],
              ]),
            ),
            Positioned(
                right: 10,
                top: 10,
                child: chip('Remove', () => setState(() => _ctl[i].clear()))),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                if (i > 0) chip('←', () => _move(i, i - 1)),
                if (i < _shown - 1) chip('→', () => _move(i, i + 1)),
                if (i > 0) chip('Make photo 1', () => _move(i, 0)),
              ]),
            ),
          ]),
        );
      }
      return DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != i,
        onAcceptWithDetails: (d) => _move(d.data, i),
        builder: (context, cand, _) {
          final shown = cand.isEmpty
              ? body
              : Container(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Brand.red, width: 3)),
                  child: body);
          if (!filled) return shown;
          return Draggable<int>(
            data: i,
            feedback: SizedBox(
              width: 180,
              height: 135,
              child: Opacity(
                opacity: 0.85,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(u, fit: BoxFit.cover),
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: body),
            child: shown,
          );
        },
      );
    }

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      if (w < 560) {
        final half = (w - 8) / 2;
        return Column(children: [
          SizedBox(height: w * 0.66, child: tile(0)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 1; i < _shown; i++)
              SizedBox(width: half, height: half * 0.8, child: tile(i)),
          ]),
        ]);
      }
      return Column(children: [
        SizedBox(
          height: w * 0.44,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 2, child: tile(0)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(children: [
              Expanded(child: tile(1)),
              const SizedBox(height: 10),
              Expanded(child: tile(2)),
            ])),
          ]),
        ),
        for (var r = 3; r < _shown; r += 3) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: w * 0.22,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = r; i < r + 3; i++) ...[
                if (i > r) const SizedBox(width: 10),
                Expanded(
                    child: i < _shown ? tile(i) : const SizedBox.shrink()),
              ],
            ]),
          ),
        ],
      ]);
    });
  }

  /// The slots, in page order. Each can be dragged by its handle
  /// (mouse or finger) or moved one place with its arrows.
  Widget _slots() {
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      // The lifted row: a white card, without the gap under it.
      proxyDecorator: (child, _, __) => Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(blurRadius: 12, color: Color(0x33000000))
                  ]),
              child: child,
            ),
          )),
      // onReorder still works on every Flutter we build with; its
      // newer replacement (onReorderItem) does not exist on older ones.
      // Flutter gives the slot index as if the dragged one were still
      // in the list, so a move down lands one further than meant.
      onReorder: (from, to) => _move(from, to > from ? to - 1 : to),
      children: [
        for (var i = 0; i < _shown; i++)
          Padding(
            key: ObjectKey(_ctl[i]),
            padding: const EdgeInsets.only(bottom: 10),
            child: _slot(i),
          ),
      ],
    );
  }

  Widget _slot(int i) {
    final arrow = BoxConstraints.tight(const Size(30, 27));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ReorderableDragStartListener(
        index: i,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Tooltip(
            message: 'Drag to change the order',
            child: Container(
                width: 26,
                height: 54,
                alignment: Alignment.center,
                child: const Icon(Icons.drag_indicator,
                    size: 20, color: Brand.inkMuted)),
          ),
        ),
      ),
      const SizedBox(width: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: _ctl[i].text.trim().startsWith('http')
            ? Image.network(_ctl[i].text.trim(),
                width: 72,
                height: 54,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    width: 72,
                    height: 54,
                    color: Brand.field,
                    child: const Icon(Icons.broken_image_outlined,
                        color: Brand.inkMuted)))
            : InkWell(
                onTap: _uploading ? null : () => _upload(slot: i),
                child: Container(
                    width: 72,
                    height: 54,
                    color: Brand.field,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('${i + 1}',
                              style: const TextStyle(
                                  color: Brand.inkMuted,
                                  fontWeight: FontWeight.w700)),
                          const Icon(Icons.add_photo_alternate_outlined,
                              size: 16, color: Brand.inkMuted),
                        ]))),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: TextField(
          controller: _ctl[i],
          maxLines: 2,
          minLines: 1,
          style: const TextStyle(fontSize: 12),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              labelText: i == 0 ? 'Main photo link' : 'Photo ${i + 1} link',
              hintText: 'Paste a link, or tap the box to upload',
              filled: true,
              fillColor: Brand.field,
              suffixIcon: _ctl[i].text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _ctl[i].clear())),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none)),
        ),
      ),
      const SizedBox(width: 4),
      Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: i == 1 ? 'Make this the main photo' : 'Move up',
            padding: EdgeInsets.zero,
            constraints: arrow,
            style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            iconSize: 18,
            onPressed: i == 0 ? null : () => _move(i, i - 1),
            icon: const Icon(Icons.keyboard_arrow_up)),
        IconButton(
            tooltip: 'Move down',
            padding: EdgeInsets.zero,
            constraints: arrow,
            style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            iconSize: 18,
            onPressed: i == _shown - 1 ? null : () => _move(i, i + 1),
            icon: const Icon(Icons.keyboard_arrow_down)),
      ]),
    ]);
  }

  /// Short, human label from the brief sentence the photo matched.
  static String _short(String? label) {
    if (label == null) return '';
    final l = label.toLowerCase();
    if (l.contains('food')) return 'Food close-up';
    if (l.contains('cup of coffee') || l.contains('drink')) return 'Drink close-up';
    if (l.contains('pastries')) return 'Pastry display';
    if (l.contains('menu')) return 'Menu';
    if (l.contains('selfie')) return 'Person';
    if (l.contains('logo')) return 'Logo or sign';
    if (l.contains('blurry')) return 'Dark or blurry';
    if (l.contains('coworking')) return 'Coworking interior';
    if (l.contains('laptops')) return 'People working';
    if (l.contains('front entrance')) return 'Front';
    if (l.contains('terrace')) return 'Terrace';
    if (l.contains('coffee on a table')) return 'Coffee and room';
    if (l.contains('coliving')) return 'Common area';
    if (l.contains('interior')) return 'Interior';
    return '';
  }

  Widget _grid() {
    final cands = widget.candidates;
    final width = MediaQuery.of(context).size.width;
    final cols = width > 600 ? 4 : 3;
    final tile = ((width > 760 ? 760 : width) - 28 - (cols - 1) * 6) / cols;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: cands.map((c) {
        final uri = '${c['uri']}';
        final slot = _slotOf(uri);
        final good = c['good'] != false;
        final label = _short(c['label'] as String?);
        return InkWell(
          onTap: () => _toggle(uri),
          borderRadius: BorderRadius.circular(10),
          child: Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Opacity(
                opacity: good ? 1 : .55,
                child: Image.network('${c['thumb'] ?? uri}',
                    width: tile,
                    height: tile * .75,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: tile,
                        height: tile * .75,
                        color: Brand.field,
                        child: const Icon(Icons.broken_image_outlined,
                            color: Brand.inkMuted))),
              ),
            ),
            if (slot >= 0)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Brand.accent, width: 3)),
                ),
              ),
            if (slot >= 0)
              Positioned(
                top: 6,
                left: 6,
                child: CircleAvatar(
                    radius: 12,
                    backgroundColor: Brand.accent,
                    child: Text('${slot + 1}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800))),
              ),
            if (label.isNotEmpty)
              Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(6)),
                  child: Text(
                      '$label${c['weak'] == true ? ' · weak' : ''}'
                      '${c['source'] == 'community' ? ' · nomad' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10.5)),
                ),
              ),
          ]),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = _urls.length;
    return Scaffold(
      appBar: AppBar(
        title: Text('Photos: ${widget.name}', overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, _urls),
              child: const Text('Save',
                  style: TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(padding: const EdgeInsets.all(14), children: [
            if (widget.candidates.isNotEmpty) ...[
              const Text('SUGGESTED',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: Brand.inkMuted)),
              const SizedBox(height: 4),
              const Text(
                  'The place\'s Google photos and nomads\' photos, best first: '
                  'the ones that show the space, not the food. The numbered '
                  'ones are in. Tap to add or remove; the order is the order '
                  'on the page, the first is the main picture.',
                  style: TextStyle(fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
              const SizedBox(height: 8),
              _grid(),
              const SizedBox(height: 14),
              const Text('OR ADD YOUR OWN',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: Brand.inkMuted)),
              const SizedBox(height: 6),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Brand.field, borderRadius: BorderRadius.circular(12)),
              child: Text(
                  widget.livePage
                      ? 'The photos on the page now are in the slots. Open '
                          'the place on Google and save a photo to your phone, '
                          'then Upload photos; on a laptop, right-click it, '
                          '"Copy image address", and paste it into a free '
                          'slot. A page holds up to ten; the first one is the '
                          'main picture.'
                      : widget.candidates.isEmpty
                          ? 'Suggestions arrive a minute or two after queueing. '
                              'Or open the place on Google and save a photo to '
                              'your phone, then Upload photos; on a laptop, '
                              'right-click it, "Copy image address", and paste '
                              'it below. At least three; the first one is the '
                              'main picture.'
                          : 'Any photo not in the grid. On a phone: long-press it '
                              'on Google, "Save to Photos", then Upload photos below. '
                              'On a laptop: right-click it, "Copy image address", '
                              'and paste it into a free slot.',
                  style: const TextStyle(fontSize: 12.5, height: 1.45)),
            ),
            const SizedBox(height: 10),
            // Straight to the place on Google (its panel with the
            // photos), not the directions page.
            Wrap(spacing: 8, runSpacing: 8, children: [
              ElevatedButton.icon(
                  onPressed: _uploading ? null : () => _upload(),
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.upload, size: 18),
                  label: Text(_uploading ? 'Uploading…' : 'Upload photos')),
              OutlinedButton.icon(
                  onPressed: () => launchUrl(
                      Uri.https('www.google.com', '/search',
                          {'q': widget.searchText}),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.travel_explore, size: 18),
                  label: const Text('Open on Google')),
              if (widget.placeId != null)
                OutlinedButton.icon(
                    onPressed: () => launchUrl(
                        Uri.https('www.google.com', '/maps/place/',
                            {'q': 'place_id:${widget.placeId}'}),
                        mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.photo_outlined, size: 18),
                    label: const Text('Photos on Google Maps')),
            ]),
            const SizedBox(height: 12),
            const Text(
                'The photos as the page shows them: photo 1 large, 2 and 3 '
                'beside it, the rest in the viewer. Tap a photo to see it full '
                'size. To change the order, drag a photo onto another place, or '
                'use the arrows and "Make photo 1".',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 8),
            _bigSlots(),
            const SizedBox(height: 10),
            Text(
                widget.livePage
                    ? (n >= 5
                        ? (n >= 10
                            ? 'Ten photos. The page is full.'
                            : '$n photos. Up to ten fit, if they are good.')
                        : '$n of 5. You can save now and add the rest later.')
                    : n >= _WebsiteScreenState.fullPhotos
                        ? (n >= 10
                            ? 'Ten photos. The page is full.'
                            : '$n photos. Enough to approve; up to ten fit, if they are good.')
                        : n >= _WebsiteScreenState.minPhotos
                            ? '$n of 5. Enough to approve; five fill the page.'
                            : 'Add at least one photo.',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: n >= (widget.livePage ? 5 : _WebsiteScreenState.fullPhotos)
                        ? Brand.success
                        : Brand.goldTextDark)),
            const SizedBox(height: 10),
            ElevatedButton.icon(
                onPressed: () => Navigator.pop(context, _urls),
                icon: const Icon(Icons.check, size: 18),
                label: Text(widget.livePage
                    ? 'Save and send to the page'
                    : 'Save photos')),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: () => setState(() => _showLinks = !_showLinks),
                  child: Text(_showLinks
                      ? 'Hide the photo links'
                      : 'Show the photo links')),
            ),
            if (_showLinks) ...[
              const SizedBox(height: 6),
              _slots(),
            ],
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}


// ------------------------------------------------------------ listing plan

/// Free or Verified, the owner, where enquiries go, and the dates.
/// Saving asks the sync to write the page's fields within minutes;
/// nothing else about the page changes.
class _ListingPlanPage extends StatefulWidget {
  final SupabaseService supabase;
  final Map<String, dynamic> venue;
  const _ListingPlanPage({required this.supabase, required this.venue});
  @override
  State<_ListingPlanPage> createState() => _ListingPlanPageState();
}

class _ListingPlanPageState extends State<_ListingPlanPage> {
  late String _tier = widget.venue['listing_tier'] ?? 'free';
  late final _ownerName =
      TextEditingController(text: widget.venue['listing_owner_name'] ?? '');
  late final _ownerEmail =
      TextEditingController(text: widget.venue['listing_owner_email'] ?? '');
  late final _enquiryEmail = TextEditingController(
      text: widget.venue['listing_enquiry_email'] ?? '');
  late final _notes =
      TextEditingController(text: widget.venue['listing_notes'] ?? '');
  late DateTime? _paid = _parse(widget.venue['listing_paid_at']);
  late DateTime? _renews = _parse(widget.venue['listing_renews_at']);
  bool _busy = false;

  static DateTime? _parse(String? s) => s == null ? null : DateTime.tryParse(s);
  static String _fmt(DateTime? d) =>
      d == null ? 'Not set' : DateFormat('d MMM yyyy').format(d);
  static String? _iso(DateTime? d) =>
      d == null ? null : DateFormat('yyyy-MM-dd').format(d);

  Future<void> _pickDate(bool paid) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
        context: context,
        initialDate: (paid ? _paid : _renews) ?? now,
        firstDate: DateTime(2024),
        lastDate: DateTime(now.year + 3));
    if (picked == null) return;
    setState(() {
      if (paid) {
        _paid = picked;
        // A year from payment unless the renewal was set by hand.
        _renews ??= DateTime(picked.year + 1, picked.month, picked.day);
      } else {
        _renews = picked;
      }
    });
  }

  Future<void> _save() async {
    final enquiry = _enquiryEmail.text.trim();
    if (_tier == 'verified' && enquiry.isNotEmpty && !enquiry.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The enquiry address does not look like an email.')));
      return;
    }
    if (_tier == 'verified' && _paid == null) {
      // Paid today unless told otherwise; the renewal follows.
      final now = DateTime.now();
      _paid = DateTime(now.year, now.month, now.day);
      _renews ??= DateTime(now.year + 1, now.month, now.day);
    }
    setState(() => _busy = true);
    try {
      await widget.supabase.updateVenueFields(widget.venue['id'], {
        'listing_tier': _tier,
        'listing_owner_name':
            _ownerName.text.trim().isEmpty ? null : _ownerName.text.trim(),
        'listing_owner_email':
            _ownerEmail.text.trim().isEmpty ? null : _ownerEmail.text.trim(),
        'listing_enquiry_email': enquiry.isEmpty ? null : enquiry,
        'listing_notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        'listing_paid_at': _tier == 'verified' ? _iso(_paid) : null,
        'listing_renews_at': _tier == 'verified' ? _iso(_renews) : null,
        // Asks the sync to write the page's fields; cleared once done.
        'listing_sync_requested_at': DateTime.now().toUtc().toIso8601String(),
        'listing_synced_at': null,
        'listing_sync_error': null,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: $e'),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Takes the owner off this space: Free plan, no owner, claim closed,
  /// waiting changes dropped. The page itself is left as it is.
  Future<void> _removeOwner() async {
    final v = widget.venue;
    final who = (v['listing_owner_email'] ?? '').toString().trim();
    final hasSub = (v['stripe_subscription_id'] ?? '').toString().isNotEmpty;
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove the owner?'),
        content: DialogBody(child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${who.isEmpty ? 'The owner' : who} will no longer run '
                    '${v['name'] ?? 'this space'}. The page goes back to '
                    'Listed (no owner), their claim is closed and any changes waiting '
                    'for review are dropped. No email is sent.',
                    style: const TextStyle(fontSize: 13.5, height: 1.45)),
                const SizedBox(height: 8),
                const Text(
                    'The page stays as it is: a live page stays live, a '
                    'draft stays a draft.',
                    style: TextStyle(
                        fontSize: 13, height: 1.45, color: Brand.inkSecondary)),
                if (hasSub) ...[
                  const SizedBox(height: 8),
                  const Text(
                      'They have a Stripe subscription. It keeps running '
                      'until you cancel it in Stripe.',
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: Brand.goldTextDark)),
                ],
                const SizedBox(height: 12),
                TextField(
                    controller: note,
                    decoration: const InputDecoration(
                        labelText: 'Why (optional, kept in the notes)')),
              ]),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove owner')),
        ],
      ),
    );
    final why = note.text.trim();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.supabase.removeOwner(widget.venue['id'],
          note: why.isEmpty ? null : why);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Owner removed. The page is Listed again, with no owner.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not work: $e'),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.venue;
    final onSite = v['webflow_cms_id'] != null;
    final hasOwner =
        (v['listing_owner_email'] ?? '').toString().trim().isNotEmpty ||
            v['listing_tier'] == 'verified';
    return Scaffold(
      appBar: AppBar(title: Text(v['name'] ?? 'Listing plan')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'Premium is the paid plan: the Verified by Nomadwise badge on '
                'the page and the '
                'map pin, a place above every free listing in its city and '
                'area, and the '
                'Send an enquiry button sending enquiries to the address '
                'below. Saving updates the page within a minute or two.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            if (!onSite)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    'This space has no page on nomadwise.io yet. The plan is '
                    'kept and written to the page once it exists.',
                    style: TextStyle(fontSize: 12.5, color: Brand.goldTextDark)),
              ),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              // Listed (no owner) or Claimed (an owner, free), and
              // Verified (Jonathan, 21 Oct 2026: the free plan is
              // called Claimed).
              segments: [
                ButtonSegment(
                    value: 'free',
                    label: Text(hasOwner ? 'Claimed' : 'Listed')),
                const ButtonSegment(
                    value: 'verified',
                    label: Text('Premium'),
                    icon: Icon(Icons.verified, size: 16)),
              ],
              selected: {_tier},
              onSelectionChanged: (s) => setState(() => _tier = s.first),
            ),
            const SizedBox(height: 16),
            TextField(
                controller: _ownerName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    labelText: 'Owner or contact name (optional)')),
            const SizedBox(height: 12),
            TextField(
                controller: _ownerEmail,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Owner email (billing, reports)')),
            const SizedBox(height: 12),
            TextField(
                controller: _enquiryEmail,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Enquiry email (enquiries go here)',
                    helperText:
                        'Leave empty to send them to spaces@nomadwise.io.',
                    helperMaxLines: 2)),
            if (_tier == 'verified') ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(true),
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                        decoration: const InputDecoration(
                            labelText: 'Paid on',
                            suffixIcon: Icon(Icons.event, size: 18)),
                        child: Text(_fmt(_paid))),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(false),
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                        decoration: const InputDecoration(
                            labelText: 'Renews on',
                            suffixIcon: Icon(Icons.event, size: 18)),
                        child: Text(_fmt(_renews))),
                  ),
                ),
              ]),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                    'Renewal is a year after payment unless you set it. '
                    'Once Stripe is connected these fill in on their own.',
                    style: TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    hintText: 'How they came in, what was agreed, invoice number.',
                    alignLabelWithHint: true)),
            const SizedBox(height: 20),
            FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.check, size: 18),
                label: Text(_busy ? 'Saving' : 'Save plan')),
            if (hasOwner) ...[
              const SizedBox(height: 28),
              const SectionLabel('Remove owner'),
              const SizedBox(height: 6),
              const Text(
                  'For a test account, a space that changed hands, or a '
                  'claim by the wrong person. The page stays; the owner, '
                  'their claim and their waiting changes go.',
                  style: TextStyle(
                      fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Brand.red,
                        side: BorderSide(color: Brand.red.withValues(alpha: .5))),
                    onPressed: _busy ? null : _removeOwner,
                    icon: const Icon(Icons.person_remove_outlined, size: 16),
                    label: const Text('Remove owner')),
              ),
            ],
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}


// ------------------------------------------------------------ venue search

/// Any space by name, from the whole database (not only the lists the
/// control centre has loaded), for attaching a payment.
class _VenueSearchSheet extends StatefulWidget {
  final SupabaseService supabase;
  final String initial;
  const _VenueSearchSheet({required this.supabase, required this.initial});
  @override
  State<_VenueSearchSheet> createState() => _VenueSearchSheetState();
}

class _VenueSearchSheetState extends State<_VenueSearchSheet> {
  late final _q = TextEditingController(text: widget.initial);
  List<Map<String, dynamic>> _rows = [];
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.length < 2) {
      setState(() => _rows = []);
      return;
    }
    setState(() => _busy = true);
    final rows = await widget.supabase.searchVenues(q);
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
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
            const Text('Which space paid?',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            const Text(
                'Search every space in Nomad Maps. If it is not here yet, '
                'add it from the map first, then attach.',
                style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            const SizedBox(height: 10),
            TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => _schedule(),
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Space name',
                  filled: true,
                  fillColor: Brand.field,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 6),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView.builder(
                itemCount: _rows.length,
                itemBuilder: (_, i) {
                  final r = _rows[i];
                  final where = [r['neighbourhood'], r['city']]
                      .where((x) => x != null && '$x'.isNotEmpty)
                      .join(', ');
                  return ListTile(
                    dense: true,
                    title: Text(r['name'] ?? ''),
                    subtitle: Text(
                        [
                          if (where.isNotEmpty) where,
                          r['webflow_slug'] != null
                              ? 'on the site'
                              : 'not on the site yet',
                        ].join('  ·  '),
                        style: const TextStyle(fontSize: 12)),
                    onTap: () => Navigator.pop(context, r),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Locations for a picker, each with its city under it ("Melbourne,
/// Australia" rather than "Australia": Jonathan, 27 Nov 2026, "CBD,
/// Australia is super generic").
List<Map<String, dynamic>> _withRegion(
    Iterable<Map<String, dynamic>> locations, String region) {
  String? under(Map<String, dynamic> l) {
    final s = [
      if (region.isNotEmpty) region,
      if ('${l['country'] ?? ''}'.trim().isNotEmpty) '${l['country']}'.trim(),
    ].join(', ');
    return s.isEmpty ? null : s;
  }
  return [
    for (final l in locations) {...l, 'country': under(l)},
  ];
}

// ------------------------------------------------------------ region picker

class _RegionPicker extends StatefulWidget {
  final List<Map<String, dynamic>> regions;
  final String? forName;
  final String? title;
  final String? subtitle;
  /// Offered when nothing matches: pull the site's current items into
  /// the app (for something made in Webflow by hand).
  final Future<void> Function()? onRefresh;
  /// The search box's hint; 'Search regions' when not given.
  final String? hint;
  const _RegionPicker(
      {required this.regions,
      this.forName,
      this.title,
      this.subtitle,
      this.onRefresh,
      this.hint});
  @override
  State<_RegionPicker> createState() => _RegionPickerState();
}

class _RegionPickerState extends State<_RegionPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = q.isEmpty
        ? widget.regions
        : widget.regions
            .where((r) =>
                // "Needs a new one" stays while searching: a city not
                // on the site is exactly when it is needed.
                r['id'] == 'new' ||
                '${r['name']} ${r['country']}'.toLowerCase().contains(q))
            .toList();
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
            Text(
                widget.title ??
                    'Which Region is ${widget.forName ?? 'this space'} in?',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
                widget.subtitle ??
                    'Regions are the city pages on nomadwise.io. A city '
                        'without one can be created from the pin menu.',
                style: const TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: widget.hint ?? 'Search regions',
                  filled: true,
                  fillColor: Brand.field,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none)),
              onChanged: (s) => setState(() => _q = s),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                q.isEmpty
                                    ? 'Nothing here yet.'
                                    : 'Nothing matches "${_q.trim()}".',
                                style: const TextStyle(
                                    fontSize: 13, color: Brand.inkSecondary)),
                            if (widget.onRefresh != null) ...[
                              const SizedBox(height: 6),
                              const Text(
                                  'Made in Webflow recently? The app keeps a '
                                  'copy of the site\'s list; refresh it and '
                                  'reload in a minute or two.',
                                  style: TextStyle(
                                      fontSize: 12.5, color: Brand.inkMuted)),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                  onPressed: () async {
                                    await widget.onRefresh!();
                                    if (context.mounted) Navigator.pop(context);
                                  },
                                  icon: const Icon(Icons.sync, size: 16),
                                  label: const Text('Refresh from Webflow')),
                            ],
                          ]))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) => ListTile(
                        dense: true,
                        title: Text(rows[i]['name'] ?? ''),
                        subtitle: rows[i]['country'] != null
                            ? Text(rows[i]['country'],
                                style: const TextStyle(fontSize: 12))
                            : null,
                        onTap: () => Navigator.pop(context, rows[i]),
                      ),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sitemap

/// One kind of page in the custom sitemap: the listings, the region
/// pages, the location pages. Each knows its URL prefix and which
/// table ticks off.
class _SitemapKind {
  final String key;
  final String label;
  final String path; // 'coworking', 'region', 'locations'
  final String slugField;
  final List<Map<String, dynamic>> items;
  final Future<void> Function(List<String> ids) mark;
  final String Function(Map<String, dynamic> row) where;
  const _SitemapKind({
    required this.key,
    required this.label,
    required this.path,
    required this.slugField,
    required this.items,
    required this.mark,
    required this.where,
  });
}

/// Pages that are live on nomadwise.io but missing from the custom
/// sitemap, turned into the exact <url> blocks Jonathan pastes into
/// it: priority 0.80, lastmod dated yesterday with a randomised time
/// of day, earliest first.
///
/// Three kinds sit here. The listings are the volume; the region and
/// location pages are the directory URLs that rank for "coworking in
/// <city>", so one of those left out of the sitemap costs more than a
/// missing listing does.
class _SitemapTab extends StatefulWidget {
  final List<_SitemapKind> kinds;
  final Future<void> Function() onChanged;
  final Future<void> Function(String text, String toast) copy;
  const _SitemapTab(
      {super.key, required this.kinds, required this.onChanged, required this.copy});
  @override
  State<_SitemapTab> createState() => _SitemapTabState();
}

class _SitemapTabState extends State<_SitemapTab> {
  final Set<String> _excluded = {};
  String? _kindKey;
  String? _xml;
  bool _busy = false;

  /// The chosen kind, or the first one with anything waiting.
  _SitemapKind get _kind => widget.kinds.firstWhere(
      (x) => x.key == _kindKey,
      orElse: () => widget.kinds.firstWhere((x) => x.items.isNotEmpty,
          orElse: () => widget.kinds.first));

  List<Map<String, dynamic>> get _chosen =>
      _kind.items.where((v) => !_excluded.contains(v['id'])).toList();

  int get _total => widget.kinds.fold(0, (n, k) => n + k.items.length);

  String _generate() {
    // Always yesterday's date; only the time of day is randomised.
    final rnd = Random();
    final y = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final dayStart = DateTime.utc(y.year, y.month, y.day);
    final path = _kind.path;
    final field = _kind.slugField;
    final stamps = _chosen
        .map((v) => (
              slug: '${v[field]}',
              at: dayStart.add(Duration(seconds: rnd.nextInt(86400)))
            ))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    final fmt = DateFormat("yyyy-MM-dd'T'HH:mm:ss");
    return stamps
        .map((s) => '<url>\n'
            '<loc>https://www.nomadwise.io/$path/${s.slug}</loc>\n'
            '<lastmod>${fmt.format(s.at)}+00:00</lastmod>\n'
            '<priority>0.80</priority>\n'
            '</url>')
        .join('\n');
  }

  Future<void> _alreadyAdded(Map<String, dynamic> v) async {
    setState(() => _busy = true);
    try {
      await _kind.mark([v['id'] as String]);
      await widget.onChanged();
      if (mounted) {
        setState(() {
          _excluded.remove(v['id']);
          _xml = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${v['name']} removed. If it is not in the live '
                'sitemap it will be back after tonight\'s check.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_total == 0) {
      return ListView(padding: const EdgeInsets.all(24), children: const [
        SizedBox(height: 48),
        Icon(Icons.account_tree_outlined, size: 40, color: Brand.inkMuted),
        SizedBox(height: 12),
        Text('Sitemap is up to date',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        SizedBox(height: 6),
        Text(
            'Every live page of this kind has its '
            'entry. Anything new appears here with a ready-to-paste block.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13.5, color: Brand.inkMuted, height: 1.5)),
      ]);
    }

    final kind = _kind;
    final items = kind.items;
    return ListView(padding: const EdgeInsets.all(14), children: [
      // Which kind of page. The region and location pages are the
      // directory URLs, so they get their own tabs rather than being
      // mixed in with several hundred listings.
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
            children: widget.kinds
                .map((k) => Padding(
                      padding: const EdgeInsets.only(right: 8, bottom: 4),
                      child: ChoiceChip(
                        label: Text('${k.label}  ${k.items.length}'),
                        selected: k.key == kind.key,
                        showCheckmark: false,
                        selectedColor: Brand.ink,
                        labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: k.key == kind.key
                                ? Colors.white
                                : k.items.isEmpty
                                    ? Brand.inkMuted
                                    : Brand.ink),
                        onSelected: (_) => setState(() {
                          _kindKey = k.key;
                          _excluded.clear();
                          _xml = null;
                        }),
                      ),
                    ))
                .toList()),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 10),
        child: Text(
            kind.key == 'listings'
                ? 'Released pages missing from the custom sitemap, checked '
                    'against the live sitemap every night. Untick any you '
                    'want to leave out, generate, copy, paste into the '
                    'sitemap in Webflow, then mark them as added. The tick '
                    'on the right removes a page you know is already there.'
                : '${kind.label} created in Webflow whose page is not in the '
                    'custom sitemap. These are the directory URLs that rank '
                    'for a whole city or area, so they are worth adding '
                    'promptly. Same routine: generate, copy, paste into the '
                    'sitemap, mark as added.',
            style: const TextStyle(
                fontSize: 12.5, color: Brand.inkMuted, height: 1.4)),
      ),
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Text('No ${kind.label.toLowerCase()} waiting.',
              style: const TextStyle(color: Brand.inkMuted, fontSize: 13)),
        ),
      ...items.map((v) => CheckboxListTile(
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            value: !_excluded.contains(v['id']),
            title: Text(v['name'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '/${kind.path}/${v[kind.slugField]}'
                '${kind.where(v).isEmpty ? '' : '  ·  ${kind.where(v)}'}',
                style: const TextStyle(fontSize: 12)),
            // "Already in the sitemap": drops the page from this list
            // without generating anything. Safe to get wrong: the
            // nightly check reads the live sitemap and brings back any
            // page that is not really there.
            secondary: IconButton(
              tooltip: 'Already in the sitemap',
              icon: const Icon(Icons.playlist_add_check, size: 22),
              onPressed: _busy ? null : () => _alreadyAdded(v),
            ),
            onChanged: (on) => setState(() {
              if (on == true) {
                _excluded.remove(v['id']);
              } else {
                _excluded.add(v['id']);
              }
              _xml = null;
            }),
          )),
      const SizedBox(height: 10),
      Row(children: [
        ElevatedButton.icon(
            onPressed: _chosen.isEmpty
                ? null
                : () => setState(() => _xml = _generate()),
            icon: const Icon(Icons.code, size: 18),
            label: Text('Generate ${_chosen.length} '
                'entr${_chosen.length == 1 ? 'y' : 'ies'}')),
      ]),
      if (_xml != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Brand.field, borderRadius: BorderRadius.circular(12)),
          child: SelectableText(_xml!,
              style: const TextStyle(
                  fontFamily: 'monospace', fontSize: 11.5, height: 1.4)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: () => widget.copy(_xml!, 'Sitemap entries copied'),
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Copy')),
          ElevatedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await kind.mark(
                            _chosen.map((v) => v['id'] as String).toList());
                        await widget.onChanged();
                        if (mounted) setState(() => _xml = null);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Mark as added to the sitemap')),
        ]),
        const SizedBox(height: 6),
        const Text(
            'Every entry is dated yesterday with a randomised time of '
            'day, earliest first.',
            style: TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
      ],
      const SizedBox(height: 30),
    ]);
  }
}

// ------------------------------------------------- Region and Location creators

/// Google's state or province for a space (administrative_area_level_1),
/// from the cached address parts: "Florida".
String? _adminArea(Map<String, dynamic> row) {
  final comps = row['address_components'];
  if (comps is! List) return null;
  for (final c in comps) {
    if (c is Map &&
        (c['types'] as List?)?.contains('administrative_area_level_1') ==
            true) {
      final n = c['longText'] ?? c['shortText'];
      if (n != null && '$n'.trim().isNotEmpty) return '$n'.trim();
    }
  }
  return null;
}

/// US states and their two-letter codes, so a US city page is named
/// the site's way ("Duluth, MN") and "FL" can be typed for Florida.
const Map<String, String> _usStates = {
  'Alabama': 'AL',
  'Alaska': 'AK',
  'Arizona': 'AZ',
  'Arkansas': 'AR',
  'California': 'CA',
  'Colorado': 'CO',
  'Connecticut': 'CT',
  'Delaware': 'DE',
  'District of Columbia': 'DC',
  'Florida': 'FL',
  'Georgia': 'GA',
  'Hawaii': 'HI',
  'Idaho': 'ID',
  'Illinois': 'IL',
  'Indiana': 'IN',
  'Iowa': 'IA',
  'Kansas': 'KS',
  'Kentucky': 'KY',
  'Louisiana': 'LA',
  'Maine': 'ME',
  'Maryland': 'MD',
  'Massachusetts': 'MA',
  'Michigan': 'MI',
  'Minnesota': 'MN',
  'Mississippi': 'MS',
  'Missouri': 'MO',
  'Montana': 'MT',
  'Nebraska': 'NE',
  'Nevada': 'NV',
  'New Hampshire': 'NH',
  'New Jersey': 'NJ',
  'New Mexico': 'NM',
  'New York': 'NY',
  'North Carolina': 'NC',
  'North Dakota': 'ND',
  'Ohio': 'OH',
  'Oklahoma': 'OK',
  'Oregon': 'OR',
  'Pennsylvania': 'PA',
  'Rhode Island': 'RI',
  'South Carolina': 'SC',
  'South Dakota': 'SD',
  'Tennessee': 'TN',
  'Texas': 'TX',
  'Utah': 'UT',
  'Vermont': 'VT',
  'Virginia': 'VA',
  'Washington': 'WA',
  'West Virginia': 'WV',
  'Wisconsin': 'WI',
  'Wyoming': 'WY',
  'Puerto Rico': 'PR',
};

/// A new city page on nomadwise.io. The sync builds it the way the
/// existing ones are (name, label, slug, category label, H2, map
/// centre, Country link), publishes it and puts it in the pickers.
class _NewRegionPage extends StatefulWidget {
  final SupabaseService supabase;
  final List<Map<String, dynamic>> countries;
  final List<Map<String, dynamic>> regions;
  final String? initialName;
  final String? initialCountry;
  final double? lat;
  final double? lng;
  final String? venueId;
  final String? state;

  /// True: the same page makes a Country (country page) instead: no
  /// Country picker, slug is the country's name, zoom suits a country.
  final bool country;
  const _NewRegionPage(
      {required this.supabase,
      required this.countries,
      required this.regions,
      this.initialName,
      this.initialCountry,
      this.state,
      this.lat,
      this.lng,
      this.venueId,
      this.country = false});
  @override
  State<_NewRegionPage> createState() => _NewRegionPageState();
}

class _NewRegionPageState extends State<_NewRegionPage> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  late final _lat =
      TextEditingController(text: widget.lat?.toStringAsFixed(4) ?? '');
  late final _lng =
      TextEditingController(text: widget.lng?.toStringAsFixed(4) ?? '');
  late final _zoom =
      TextEditingController(text: widget.country ? '6' : '12');
  final _desc = TextEditingController();
  Map<String, dynamic>? _country;
  bool get _isCountry => widget.country;
  bool _busy = false;

  // City centre lookup: "Name, Country" -> coordinates, the same thing
  // the founder used to do by hand on a geocoding website. The country
  // is always part of the query so Lancaster, England is not Lancaster,
  // Pennsylvania.
  final _places = PlacesService();
  CityCentre? _found;
  bool _locating = false;
  bool _coordsTouched = false;
  Timer? _lookupTimer;

  // Live preview of the city page's map: the same centre and zoom the
  // page will use, so a wrong Lancaster or a zoom that shows half of
  // Europe is caught here rather than on the live site. Panning the
  // preview and tapping "Use this view" writes the map back into the
  // fields, the other direction.
  GoogleMapController? _map;
  CameraPosition? _camera;

  LatLng? get _point {
    final la = double.tryParse(_lat.text.trim());
    final ln = double.tryParse(_lng.text.trim());
    if (la == null || ln == null || la.abs() > 90 || ln.abs() > 180) {
      return null;
    }
    return LatLng(la, ln);
  }

  double get _zoomValue =>
      (double.tryParse(_zoom.text.trim()) ?? 12).clamp(2, 20).toDouble();

  /// Fields changed (typed, found, or zoom edited): move the preview.
  void _moveMap() {
    final p = _point;
    if (p == null) {
      setState(() {});
      return;
    }
    _map?.animateCamera(
        CameraUpdate.newCameraPosition(CameraPosition(target: p, zoom: _zoomValue)));
    setState(() {});
  }

  /// The preview's current centre and zoom become the page's.
  void _useMapView() {
    final c = _camera;
    if (c == null) return;
    setState(() {
      _lat.text = c.target.latitude.toStringAsFixed(6);
      _lng.text = c.target.longitude.toStringAsFixed(6);
      _zoom.text = c.zoom.round().toString();
      _coordsTouched = true;
    });
  }

  Widget _mapPreview() {
    final p = _point;
    final border = BorderRadius.circular(12);
    if (p == null) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: Brand.field, borderRadius: border),
        child: const Text('The map preview appears once there are coordinates.',
            style: TextStyle(fontSize: 12.5, color: Brand.inkMuted)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: border,
        child: SizedBox(
          height: 260,
          child: Stack(children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(target: p, zoom: _zoomValue),
            markers: {
              Marker(markerId: const MarkerId('centre'), position: p),
            },
            onMapCreated: (c) => _map = c,
            onCameraMove: (c) => _camera = c,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: true,
            mapToolbarEnabled: false,
            style: '''[
              {"featureType": "poi.business",
               "stylers": [{"visibility": "off"}]}
            ]''',
          ),
          // While a dialog or menu is open over this page, clicks on it
          // must not reach the map underneath (on the web the map is a
          // page element of its own; 1 Dec 2026).
          if (!(ModalRoute.of(context)?.isCurrent ?? true))
            Positioned.fill(
                child: PointerInterceptor(child: const SizedBox.expand())),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Text(
              'This is the city page map at zoom ${_zoomValue.round()} (the '
              'full-page map opens two levels closer). Drag or zoom to '
              'adjust, then use that view.',
              style: const TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
            onPressed: _useMapView,
            icon: const Icon(Icons.center_focus_strong, size: 15),
            label: const Text('Use this view')),
      ]),
    ]);
  }

  @override
  void initState() {
    super.initState();
    final want = (widget.initialCountry ?? '').trim().toLowerCase();
    if (want.isNotEmpty) {
      _country = widget.countries
          .where((c) => '${c['name']}'.toLowerCase() == want)
          .firstOrNull;
    }
    // A US city page is named the site's way, "Duluth, MN".
    final abbr = _usStates[(widget.state ?? '').trim()];
    final n = _name.text.trim();
    if (_isUs && abbr != null && n.isNotEmpty && !n.contains(',')) {
      _name.text = '$n, $abbr';
    }
    _slugCtl.text = _slugSuggestion;
    _scheduleLookup();
  }

  @override
  void dispose() {
    _lookupTimer?.cancel();
    _stateCtl.dispose();
    super.dispose();
  }

  String get _lookupQuery {
    final n = _name.text.trim();
    if (_isCountry) return n;
    final c = '${_country?['name'] ?? ''}'.trim();
    if (n.isEmpty || c.isEmpty) return '';
    return '$n, $c';
  }

  /// Runs shortly after typing stops, so the API is asked once per
  /// name rather than once per letter. Hand-typed coordinates are never
  /// overwritten; the Find button does that on purpose.
  void _scheduleLookup() {
    _lookupTimer?.cancel();
    if (_coordsTouched || _lookupQuery.isEmpty) return;
    _lookupTimer = Timer(const Duration(milliseconds: 800), _lookup);
  }

  Future<void> _lookup({bool force = false}) async {
    final q = _lookupQuery;
    if (q.isEmpty) {
      if (force) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Type the city name and pick the Country first.')));
      }
      return;
    }
    if (_found != null && _found!.query == q && !force) return;
    setState(() => _locating = true);
    final hit = await _places.cityCentre(q);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (hit == null) {
        _found = null;
        return;
      }
      _found = CityCentre(
          name: hit.name, address: hit.address, lat: hit.lat, lng: hit.lng,
          query: q);
      if (force || !_coordsTouched) {
        _lat.text = hit.lat.toStringAsFixed(6);
        _lng.text = hit.lng.toStringAsFixed(6);
        _coordsTouched = false;
      }
    });
    _moveMap();
  }

  static String _slug(String x) => _WebsiteScreenState._slugify(x);

  final _slugCtl = TextEditingController();
  bool _slugTouched = false;

  /// The site's convention: country-city, and country-state-city
  /// where the site already does that (United States, India).
  String get _slugSuggestion {
    if (_isCountry) return _slug(_name.text);
    final c = _country == null ? '' : _slug('${_country!['name']}');
    // "Daytona Beach, FL": the city part only, the state is its own
    // piece of the address.
    final n = _slug(_layered ? _name.text.split(',').first : _name.text);
    final st = _slug(_stateFull(_stateCtl.text));
    return [c, if (_layered && st.isNotEmpty) st, n]
        .where((x) => x.isNotEmpty)
        .join('-');
  }

  /// Countries whose city pages carry the state in the address
  /// (united-states-florida-orlando).
  bool get _layered {
    final c = _country == null ? '' : _slug('${_country!['name']}');
    return c == 'united-states' || c == 'india';
  }

  bool get _isUs =>
      _country != null && _slug('${_country!['name']}') == 'united-states';

  /// The state as it goes in the address: "FL" becomes "Florida".
  static String _stateFull(String s) {
    final t = s.trim();
    if (t.length == 2) {
      final up = t.toUpperCase();
      for (final e in _usStates.entries) {
        if (e.value == up) return e.key;
      }
    }
    return t;
  }

  late final _stateCtl = TextEditingController(text: widget.state ?? '');

  /// Existing Regions in the same country, as examples of the pattern.
  List<String> get _siblings {
    if (_isCountry) {
      return widget.countries
          .where((c) => c['slug'] != null)
          .map((c) => '${c['slug']}')
          .take(3)
          .toList();
    }
    final c = _country?['name'];
    if (c == null) return const [];
    return widget.regions
        .where((r) => r['country'] == c && r['slug'] != null)
        .map((r) => '${r['slug']}')
        .where((x) => x.contains('-'))
        .take(3)
        .toList();
  }

  void _refreshSlug() {
    if (!_slugTouched) _slugCtl.text = _slugSuggestion;
    setState(() {});
  }

  String get _slugPreview => _slug(_slugCtl.text);

  /// A Region with this label already exists: no duplicates.
  Map<String, dynamic>? get _existing {
    final n = _name.text.trim().toLowerCase();
    if (n.isEmpty) return null;
    return (_isCountry ? widget.countries : widget.regions)
        .where((r) => '${r['name']}'.trim().toLowerCase() == n)
        .firstOrNull;
  }

  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: widget.countries,
            title: 'Which Country?',
            subtitle: 'The Countries nomadwise.io already has. A new one '
                'is made from the menu: Create a Country.'));
    if (picked != null) {
      _country = picked;
      _refreshSlug();
      _scheduleLookup();
    }
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty || (!_isCountry && _country == null)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_isCountry
              ? 'A country name is needed.'
              : 'A name and a Country are needed.')));
      return;
    }
    if (_slugPreview.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The slug cannot be empty.')));
      return;
    }
    if (_isUs && _stateCtl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Add the state: it is part of the page address '
              'for a US city.')));
      return;
    }
    if ((_isCountry ? widget.countries : widget.regions)
        .any((r) => r['slug'] == _slugPreview)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${_isCountry ? 'A Country' : 'A Region'} already '
              'uses /${_slugPreview}.')));
      return;
    }
    if (_existing != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$name already exists on the site. Pick it instead.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.supabase.createTaxonomyRequest({
        'kind': _isCountry ? 'country' : 'region',
        'name': name,
        if (!_isCountry) 'country_id': _country!['id'],
        'lat': double.tryParse(_lat.text.trim()),
        'lng': double.tryParse(_lng.text.trim()),
        'zoom': int.tryParse(_zoom.text.trim()),
        'slug': _slugPreview,
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'venue_id': widget.venueId,
      });
      if (mounted) Navigator.pop(context, name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('That did not save: $e'),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dup = _existing;
    final nameText = _name.text.trim().isEmpty ? '...' : _name.text.trim();
    return Scaffold(
      appBar: AppBar(
          title: Text(_isCountry
              ? 'New Country (country page)'
              : 'New Region (city page)')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(
                _isCountry
                    ? 'A Country is a country page on nomadwise.io, the '
                        'level above the city pages. The sync creates it '
                        'like the existing ones and publishes it within a '
                        'minute or two; then Regions can be made under it.'
                    : 'A Region is a city page on nomadwise.io. The sync creates '
                        'it exactly like the existing ones and publishes it within a '
                        'minute or two; description and photos can be polished in '
                        'Webflow later.',
                style: const TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 14),
            TextField(
                controller: _name,
                onChanged: (_) {
                  _refreshSlug();
                  _scheduleLookup();
                },
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                    labelText: _isCountry
                        ? 'Country name as shown on the site'
                        : 'City name as shown on the site',
                    hintText: _isCountry
                        ? 'e.g. Sri Lanka'
                        : _isUs
                            ? 'e.g. Daytona Beach, FL'
                            : 'e.g. Porto')),
            if (dup != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${dup['name']} already exists on the site.',
                    style: const TextStyle(fontSize: 12.5, color: Brand.red)),
              ),
            const SizedBox(height: 12),
            if (!_isCountry) ...[
              InkWell(
                onTap: _pickCountry,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(
                      labelText: 'Country',
                      suffixIcon: Icon(Icons.arrow_drop_down)),
                  child: Text(_country?['name'] ?? 'Choose',
                      style: TextStyle(
                          color: _country == null ? Brand.inkMuted : null)),
                ),
              ),
              const SizedBox(height: 12),
              if (_layered) ...[
                TextField(
                    controller: _stateCtl,
                    onChanged: (_) => _refreshSlug(),
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                        labelText: 'State',
                        hintText: _isUs ? 'e.g. Florida or FL' : 'e.g. Goa',
                        helperText: 'Goes in the page address only, '
                            'not a page of its own.')),
                const SizedBox(height: 12),
              ],
              if (_isUs)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: Brand.field,
                      borderRadius: BorderRadius.circular(10)),
                  child: const Text(
                      'In the United States a Region is one city or metro '
                      'area, written City, ST: Duluth, MN. The state is not '
                      'a Region; it goes in the page address '
                      '(united-states-minnesota-duluth). Neighbourhoods '
                      'inside the city are Locations, like Lincoln Park in '
                      'Duluth, and are optional. A suburb goes under its '
                      "big city's Region.",
                      style: TextStyle(
                          fontSize: 12, height: 1.45, color: Brand.inkSecondary)),
                ),
            ],
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: _lat,
                      onChanged: (_) {
                        _coordsTouched = true;
                        _moveMap();
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration:
                          const InputDecoration(labelText: 'Latitude'))),
              const SizedBox(width: 10),
              Expanded(
                  child: TextField(
                      controller: _lng,
                      onChanged: (_) {
                        _coordsTouched = true;
                        _moveMap();
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration:
                          const InputDecoration(labelText: 'Longitude'))),
              const SizedBox(width: 10),
              SizedBox(
                  width: 80,
                  child: TextField(
                      controller: _zoom,
                      onChanged: (_) => _moveMap(),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Zoom'))),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              OutlinedButton.icon(
                  onPressed: _locating ? null : () => _lookup(force: true),
                  icon: _locating
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location, size: 16),
                  label: Text(_locating
                      ? 'Finding'
                      : _isCountry ? 'Find country centre' : 'Find city centre')),
              // The by-hand route, for checking the found point or when
              // the lookup draws a blank: opens the site the founder used
              // before, in the browser; paste the numbers back here.
              TextButton.icon(
                  onPressed: () => launchUrl(
                      Uri.https('www.gps-coordinates.net', '/'),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: const Text('Look up on gps-coordinates.net')),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: _found == null
                    ? Text(
                        _lookupQuery.isEmpty
                            ? (_isCountry
                                ? 'Type the country and its centre is looked '
                                    'up for you.'
                                : 'Type the city and pick the Country and the '
                                    'centre is looked up for you.')
                            : _locating
                                ? 'Looking up $_lookupQuery'
                                : 'Nothing found for $_lookupQuery. Check '
                                    'the spelling or type the coordinates.',
                        style: const TextStyle(
                            fontSize: 11.5, color: Brand.inkMuted))
                    : Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'Found '),
                          TextSpan(
                              text: _found!.address.isEmpty
                                  ? _found!.name
                                  : _found!.address,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                          // "Pyrenees" for France landed in Spain
                          // (Jonathan, 29 Dec 2026): a place Google gives
                          // no country for can lie across a border.
                          if (!_isCountry &&
                              !_found!.address.contains(',') &&
                              _found!.address != '${_country?['name']}')
                            TextSpan(
                                text: '. Google names no country for it, so '
                                    'it may reach over a border: check that '
                                    'the pin is in ${_country?['name'] ?? 'the right country'}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Brand.accent)),
                          if (_coordsTouched)
                            const TextSpan(
                                text: ' (coordinates edited by hand, tap '
                                    'Find to use the found ones)'),
                        ]),
                        style: const TextStyle(
                            fontSize: 11.5, color: Brand.inkSecondary)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  _isCountry
                      ? 'Map centre of the country page. Zoom 6 suits most '
                          'countries, 5 a large one, 7 a small one.'
                      : 'Map centre of the city page, found from the city name '
                          'and Country (the Country keeps same-named cities apart). '
                          'Zoom 12 suits a city, 10 a large one.',
                  style: const TextStyle(fontSize: 11.5, color: Brand.inkMuted)),
            ),
            const SizedBox(height: 10),
            _mapPreview(),
            const SizedBox(height: 12),
            TextField(
                controller: _desc,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(
                    labelText: _isCountry
                        ? 'About the country (optional)'
                        : 'About the city (optional)',
                    hintText:
                        'A paragraph or two. Blank line between paragraphs.',
                    alignLabelWithHint: true)),
            const SizedBox(height: 12),
            // The slug is the page address for ever (a rename needs a
            // redirect), so it is shown and editable before creating.
            TextField(
                controller: _slugCtl,
                onChanged: (_) => setState(() => _slugTouched = true),
                decoration: InputDecoration(
                    labelText: 'Slug (page address)',
                    prefixText: _isCountry ? '/country/' : '/region/',
                    helperText: _isCountry
                        ? 'Site convention: the country name'
                        : _layered
                        ? 'Site convention: country-state-city'
                        : 'Site convention: country-city'
                        '${_siblings.isEmpty ? '' : ', like ${_siblings.join(', ')}'}',
                    helperMaxLines: 3,
                    suffixIcon: _slugTouched
                        ? IconButton(
                            tooltip: 'Back to the convention',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () {
                              _slugTouched = false;
                              _refreshSlug();
                            })
                        : null)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Brand.field, borderRadius: BorderRadius.circular(12)),
              child: Text(
                  'Page: /${_isCountry ? 'country' : 'region'}/${_slugPreview.isEmpty ? '...' : _slugPreview}\n'
                  'Name: $nameText${_country == null ? '' : ', ${_country!['name']}'}\n'
                  'Label: Cafes & Coworking Spaces in $nameText'
                  '${_country == null ? '' : ', ${_country!['name']}'}',
                  style: const TextStyle(fontSize: 12.5, height: 1.5)),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create on nomadwise.io')),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

/// A new neighbourhood page inside a Region. Built, published and
/// wired into the Region's Locations list by the sync.
class _NewLocationPage extends StatefulWidget {
  final SupabaseService supabase;
  final List<Map<String, dynamic>> regions;
  final List<Map<String, dynamic>> locations;
  final String? initialRegionId;
  final String? initialName;
  final String? venueId;

  /// Google's own names for the area at the space, most specific
  /// first, shown beside the name about to be created.
  final List<String> googleNames;
  const _NewLocationPage(
      {required this.supabase,
      required this.regions,
      this.locations = const [],
      this.initialRegionId,
      this.initialName,
      this.venueId,
      this.googleNames = const []});
  @override
  State<_NewLocationPage> createState() => _NewLocationPageState();
}

class _NewLocationPageState extends State<_NewLocationPage> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  final _desc = TextEditingController();
  final _slugCtl = TextEditingController();
  bool _slugTouched = false;
  // The name on the site and the label follow the area name and Region
  // until written over (Jonathan, 1 Dec 2026: "it should be possible to
  // update the label and name on the site, in addition to the slug").
  final _siteNameCtl = TextEditingController();
  final _labelCtl = TextEditingController();
  bool _siteNameTouched = false;
  bool _labelTouched = false;
  Map<String, dynamic>? _region;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _region = widget.regions
        .where((r) => r['id'] == widget.initialRegionId)
        .firstOrNull;
    _slugCtl.text = _slugSuggestion;
    _siteNameCtl.text = _siteNameSuggestion;
    _labelCtl.text = _labelSuggestion;
  }

  String get _areaAndCity {
    final n = _name.text.trim();
    final r = _region;
    if (n.isEmpty) return '';
    return r == null ? n : '$n, ${r['name']}';
  }

  String get _siteNameSuggestion => _areaAndCity;

  String get _labelSuggestion =>
      _areaAndCity.isEmpty ? '' : 'Cafes & Coworking Spaces in $_areaAndCity';

  static String _slug(String x) => _WebsiteScreenState._slugify(x);

  /// The site's convention for areas: country-city-area, whatever the
  /// Region's own (possibly older) slug looks like.
  String get _slugSuggestion {
    final r = _region;
    if (r == null) return _slug(_name.text);
    return [
      _slug('${r['country'] ?? ''}'),
      _slug('${r['name'] ?? ''}'),
      _slug(_name.text),
    ].where((x) => x.isNotEmpty).join('-');
  }

  List<String> get _siblings => _region == null
      ? const []
      : widget.locations
          .where((l) => l['region_id'] == _region!['id'] && l['slug'] != null)
          .map((l) => '${l['slug']}')
          .where((x) => x.contains('-'))
          .take(3)
          .toList();

  void _refreshSlug() {
    if (!_slugTouched) _slugCtl.text = _slugSuggestion;
    if (!_siteNameTouched) _siteNameCtl.text = _siteNameSuggestion;
    if (!_labelTouched) _labelCtl.text = _labelSuggestion;
    setState(() {});
  }

  String get _slugPreview => _slug(_slugCtl.text);

  Future<void> _pickRegion() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => _RegionPicker(
            regions: widget.regions,
            title: 'Inside which Region?',
            subtitle: 'The city page this area belongs to.'));
    if (picked != null) {
      _region = picked;
      _refreshSlug();
    }
  }

  static String _plain(String x) =>
      x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int _distance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = <int>[i];
      for (var j = 1; j <= b.length; j++) {
        cur.add([
          prev[j] + 1,
          cur[j - 1] + 1,
          prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        ].reduce((x, y) => x < y ? x : y));
      }
      prev = cur;
    }
    return prev[b.length];
  }

  /// What to look at before this name is created (Jonathan, 28 Nov
  /// 2026: "minimise the risk that ... a new location is created that
  /// is the incorrect name"): a Location in the city with a close name,
  /// the city's name repeated, a number, a street word, or a name Google
  /// does not use for the spot.
  List<String> get _warnings {
    final name = _name.text.trim();
    if (name.isEmpty) return const [];
    final out = <String>[];
    final mine = _plain(name);
    final r = _region;
    if (r != null) {
      final same = widget.locations
          .where((l) => l['region_id'] == r['id'])
          .map((l) => '${l['name'] ?? ''}'.trim())
          .where((n) => n.isNotEmpty)
          .where((n) {
            final o = _plain(n);
            if (o.isEmpty) return false;
            if (o == mine) return true;
            if (o.length >= 3 && mine.length >= 3 &&
                (o.contains(mine) || mine.contains(o))) {
              return true;
            }
            return _distance(o, mine) <= 2;
          })
          .toList();
      if (same.isNotEmpty) {
        out.add('${r['name']} already has a Location with a close name: '
            '${same.take(4).join(', ')}. Use that one instead?');
      }
      final city = '${r['name'] ?? ''}'.trim();
      if (city.isNotEmpty &&
          RegExp(r'\b' + RegExp.escape(city) + r'\b', caseSensitive: false)
              .hasMatch(name)) {
        out.add('The name repeats the city ($city). The page already says '
            'it is in $city.');
      }
    }
    if (RegExp(r'\d').hasMatch(name)) {
      out.add('The name has a number in it. Is it a street address rather '
          'than an area?');
    }
    if (RegExp(r'\b(street|road|rd|avenue|ave|lane|ln|boulevard|blvd)\b',
            caseSensitive: false)
        .hasMatch(name)) {
      out.add('The name is a street. Fine where people call the area that '
          '(St Kilda Road), but check it is not just the address.');
    }
    final g = widget.googleNames
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    if (g.isNotEmpty && !g.any((x) => _plain(x) == mine)) {
      out.add('Google calls this spot ${g.take(3).join(', ')}, not $name.');
    }
    return out;
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final warnings = _warnings;
    if (warnings.isNotEmpty && name.isNotEmpty && _region != null) {
      final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text('Create $name?'),
                content: DialogBody(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      for (final w in warnings)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(w, style: const TextStyle(fontSize: 13, height: 1.4)),
                        ),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Change the name')),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Create anyway')),
                ],
              ));
      if (go != true) return;
    }
    if (name.isEmpty || _region == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('A name and a Region are needed.')));
      return;
    }
    if (_slugPreview.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The slug cannot be empty.')));
      return;
    }
    if (widget.locations.any((l) => l['slug'] == _slugPreview)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('A Location already uses /${_slugPreview}.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.supabase.createTaxonomyRequest({
        'kind': 'location',
        'name': name,
        'region_id': _region!['id'],
        'slug': _slugPreview,
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'venue_id': widget.venueId,
        // Only when written over; otherwise the sync's usual pattern.
        if (_siteNameTouched && _siteNameCtl.text.trim().isNotEmpty)
          'site_name': _siteNameCtl.text.trim(),
        if (_labelTouched && _labelCtl.text.trim().isNotEmpty)
          'label': _labelCtl.text.trim(),
      });
      if (mounted) Navigator.pop(context, name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(areaRefusal(e)),
            backgroundColor: Brand.red));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _region;
    final nameText = _name.text.trim().isEmpty ? '...' : _name.text.trim();
    final regionText = r == null ? '' : ', ${r['name']}';
    return Scaffold(
      appBar: AppBar(title: const Text('New Location (area page)')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'A Location is a neighbourhood page inside a Region. The sync '
                'creates it like the existing ones, links it both ways with '
                'the Region, publishes it and puts it in the pickers within a '
                'minute or two.',
                style: TextStyle(
                    fontSize: 12.5, height: 1.45, color: Brand.inkSecondary)),
            const SizedBox(height: 14),
            InkWell(
              onTap: _pickRegion,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                    labelText: 'Region (city page)',
                    suffixIcon: Icon(Icons.arrow_drop_down)),
                child: Text(
                    r == null
                        ? 'Choose'
                        : '${r['name']}${r['country'] != null ? ', ${r['country']}' : ''}',
                    style:
                        TextStyle(color: r == null ? Brand.inkMuted : null)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: _name,
                onChanged: (_) => _refreshSlug(),
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    labelText: 'Area name as shown on the site',
                    hintText: 'e.g. Anjos')),
            const SizedBox(height: 12),
            TextField(
                controller: _slugCtl,
                onChanged: (_) => setState(() => _slugTouched = true),
                decoration: InputDecoration(
                    labelText: 'Slug (page address)',
                    prefixText: '/locations/',
                    helperText: 'Site convention: country-city-area'
                        '${_siblings.isEmpty ? '' : ', like ${_siblings.join(', ')}'}',
                    helperMaxLines: 3,
                    suffixIcon: _slugTouched
                        ? IconButton(
                            tooltip: 'Back to the convention',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () {
                              _slugTouched = false;
                              _refreshSlug();
                            })
                        : null)),
            const SizedBox(height: 12),
            TextField(
                controller: _siteNameCtl,
                onChanged: (_) => setState(() => _siteNameTouched = true),
                decoration: InputDecoration(
                    labelText: 'Name on the site',
                    helperText: 'Usually "Area, City"',
                    suffixIcon: _siteNameTouched
                        ? IconButton(
                            tooltip: 'Back to the usual',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () {
                              _siteNameTouched = false;
                              _refreshSlug();
                            })
                        : null)),
            const SizedBox(height: 12),
            TextField(
                controller: _labelCtl,
                onChanged: (_) => setState(() => _labelTouched = true),
                decoration: InputDecoration(
                    labelText: 'Label (the heading on the page)',
                    helperText: 'Usually "Cafes & Coworking Spaces in Area, City"',
                    suffixIcon: _labelTouched
                        ? IconButton(
                            tooltip: 'Back to the usual',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () {
                              _labelTouched = false;
                              _refreshSlug();
                            })
                        : null)),
            const SizedBox(height: 12),
            TextField(
                controller: _desc,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                    labelText: 'About the area (optional)',
                    alignLabelWithHint: true)),
            if (widget.googleNames.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Google calls this spot: ${widget.googleNames.take(4).join(' · ')}',
                  style: const TextStyle(fontSize: 12.5, color: Brand.inkSecondary)),
            ],
            for (final w in _warnings)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                    color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.error_outline, size: 16, color: Brand.goldTextDark),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text(w,
                          style: const TextStyle(
                              fontSize: 12.5, height: 1.4, color: Brand.goldTextDark))),
                ]),
              ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Brand.field, borderRadius: BorderRadius.circular(12)),
              child: Text(
                  'Page: /locations/${_slugPreview.isEmpty ? '...' : _slugPreview}\n'
                  'Name on the site: ${_siteNameCtl.text.trim().isEmpty ? '$nameText$regionText' : _siteNameCtl.text.trim()}\n'
                  'Label: ${_labelCtl.text.trim().isEmpty ? 'Cafes & Coworking Spaces in $nameText$regionText' : _labelCtl.text.trim()}',
                  style: const TextStyle(fontSize: 12.5, height: 1.5)),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create on nomadwise.io')),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}


/// Search any listing by name, for the Owner account preview.
class _PreviewPicker extends StatefulWidget {
  final SupabaseService supabase;
  final String title;
  const _PreviewPicker(
      {required this.supabase, this.title = 'Whose Owner account?'});
  @override
  State<_PreviewPicker> createState() => _PreviewPickerState();
}

class _PreviewPickerState extends State<_PreviewPicker> {
  List<Map<String, dynamic>> _rows = [];
  Timer? _t;
  bool _busy = false;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _search(String q) {
    _t?.cancel();
    if (q.trim().length < 2) {
      setState(() => _rows = []);
      return;
    }
    _t = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _busy = true);
      final rows = await widget.supabase.claimSearch(q.trim());
      if (mounted) {
        setState(() {
          _rows = rows;
          _busy = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 420,
          height: 380,
          child: Column(children: [
            TextField(
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Name of the space',
                  suffixIcon: _busy
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)))
                      : null),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(children: [
                for (final r in _rows)
                  ListTile(
                    dense: true,
                    title: Text('${r['name'] ?? ''}'),
                    subtitle: Text([r['neighbourhood'], r['city'], r['country']]
                        .where((x) => x != null && '$x'.isNotEmpty)
                        .join(', ')),
                    onTap: () => Navigator.of(context).pop('${r['id']}'),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel')),
        ],
      );
}

/// One job on the control centre's "Next up" card: what it is, why,
/// and where its button goes.
class _NextJob {
  const _NextJob(this.kind, this.title, this.detail, this.button, this.open,
      {this.second, this.onSecond});
  final String kind;
  final String title;
  final String detail;
  final String button;
  final VoidCallback open;

  /// A second way to settle it without opening anything ("Nothing to
  /// change" on a page).
  final String? second;
  final VoidCallback? onSecond;
}

/// A new area Claude wants, with the waiting spaces it would hold.
typedef _AreaGroup = ({
  String key,
  String name,
  String region,
  List<Map<String, dynamic>> spaces,
  String conf
});

/// One row of the tick list.
typedef _BulkInfo = ({
  String area,
  bool areaOk,
  bool areaNew,
  String areaNote,
  String slug,
  List<(String, bool)> parts,
  String siteState,
  String siteWords,
  String siteWhy,
  String siteUrl
});

/// Ask Claude a question of your own about where a space belongs. The
/// answer comes back in about half a minute: a few plain sentences and
/// Claude's options in light of the question.
class _AskClaudeDialog extends StatefulWidget {
  final String venueId;
  final String regionId;
  final String title;
  final List<String> spaces;
  final SupabaseService supabase;
  const _AskClaudeDialog(
      {required this.venueId,
      required this.regionId,
      required this.title,
      required this.spaces,
      required this.supabase});

  @override
  State<_AskClaudeDialog> createState() => _AskClaudeDialogState();
}

class _AskClaudeDialogState extends State<_AskClaudeDialog> {
  final _q = TextEditingController();
  bool _asking = false;
  String? _error;
  Map<String, dynamic>? _answer;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final q = _q.text.trim();
    if (q.isEmpty || _asking) return;
    setState(() {
      _asking = true;
      _error = null;
      _answer = null;
    });
    try {
      final id = await widget.supabase.locationAsk(widget.venueId,
          regionId: widget.regionId, question: q);
      for (var i = 0; i < 45; i++) {
        await Future.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        final a = await widget.supabase.locationAnswer(id);
        final status = '${a['status'] ?? ''}';
        if (status == 'waiting') continue;
        if (!mounted) return;
        setState(() {
          _asking = false;
          if (status == 'done') {
            _answer = a;
          } else {
            _error = '${a['error'] ?? 'Something went wrong.'}';
          }
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _asking = false;
        _error = 'No answer after a minute and a half. Try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _asking = false;
        _error = '$e'.replaceFirst('Exception: ', '');
      });
    }
  }

  static String _sureWord(String c) => switch (c) {
        'high' => 'sure',
        'medium' => 'fairly sure',
        _ => 'unsure'
      };

  @override
  Widget build(BuildContext context) {
    final a = _answer;
    final note = '${a?['note'] ?? ''}'.trim();
    final options = [
      for (final o in (a?['options'] as List? ?? const []))
        if (o is Map) Map<String, dynamic>.from(o)
    ];
    final n = widget.spaces.length;
    return AlertDialog(
      title: Text('Ask Claude about ${widget.title}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    n == 1
                        ? 'About ${widget.spaces.first}.'
                        : 'About ${widget.spaces.first} and ${n - 1} more in this area.',
                    style: const TextStyle(
                        fontSize: 13, color: Brand.inkSecondary)),
                const SizedBox(height: 10),
                TextField(
                  controller: _q,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  enabled: !_asking,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _ask(),
                  decoration: const InputDecoration(
                      hintText: 'For example: would a visitor know this name, '
                          'or is there a better-known area?'),
                ),
                const SizedBox(height: 12),
                if (_asking)
                  const Row(children: [
                    SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 10),
                    Text('Claude is thinking. About half a minute.',
                        style: TextStyle(fontSize: 13)),
                  ]),
                if (_error != null)
                  Text(_error!,
                      style: const TextStyle(fontSize: 13, color: Brand.red)),
                if (note.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Brand.field,
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(note,
                        style: const TextStyle(fontSize: 14, height: 1.45)),
                  ),
                if (options.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text("Claude's options now",
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Brand.inkSecondary)),
                  const SizedBox(height: 4),
                  for (final o in options)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(
                            text: '${o['name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(
                            text: '  ${o['kind'] == 'new' ? 'new area' : 'existing area'}'
                                ' · ${_sureWord('${o['confidence'] ?? ''}')}',
                            style: const TextStyle(
                                fontSize: 12, color: Brand.inkSecondary)),
                        if ('${o['reason'] ?? ''}'.trim().isNotEmpty)
                          TextSpan(
                              text: '\n${o['reason']}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Brand.inkSecondary)),
                      ])),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                      'Close to see the row updated with these options.',
                      style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
                ],
              ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(a == null ? 'Cancel' : 'Close')),
        ElevatedButton(
            onPressed: _asking ? null : _ask,
            child: Text(a == null ? 'Ask' : 'Ask again')),
      ],
    );
  }
}

/// A new area refused by the database (migration 418: a near-copy of an
/// area's name, or a space far from its city) says why in plain words;
/// anything else keeps the usual "That did not save" with the detail.
String areaRefusal(Object e) {
  final s = '$e';
  final m = RegExp(r'message: (.*?)(, code: |\)$)').firstMatch(s);
  final msg = m?.group(1) ?? '';
  if (msg.startsWith('Did you mean') || msg.contains('Is the city right')) {
    return msg;
  }
  return 'That did not save: $s';
}
