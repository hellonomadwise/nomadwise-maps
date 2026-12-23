import 'package:supabase_flutter/supabase_flutter.dart';

/// Where a space's page sits on nomadwise.io. Places to work are at
/// /coworking/<slug>, coliving homes at /coliving/<slug> (Jonathan, 23 Dec
/// 2026). Most screens hold only the slug, so the homes' slugs are read
/// once when the app opens. Until they are in (or if that read fails) a
/// home's link says /coworking/.
class SitePages {
  static final Set<String> homes = {};

  static Future<void> load() async {
    try {
      final rows = await Supabase.instance.client
          .from('venues')
          .select('webflow_slug, website_slug_override')
          .eq('type', 'coliving');
      for (final r in rows as List) {
        for (final s in [r['webflow_slug'], r['website_slug_override']]) {
          if (s != null && '$s'.isNotEmpty) homes.add('$s');
        }
      }
    } catch (_) {}
  }
}

/// "/coworking/<slug>" or "/coliving/<slug>".
String sitePath(Object? slug, {bool home = false}) {
  final s = '${slug ?? ''}';
  return '/${home || SitePages.homes.contains(s) ? 'coliving' : 'coworking'}/$s';
}
