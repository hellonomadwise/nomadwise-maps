import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nomadwise_maps/services/supabase_service.dart';
import 'package:nomadwise_maps/theme.dart';
import 'package:nomadwise_maps/widgets/coliving_tab.dart';

// The Coliving section, used as a founder would on a phone, against a
// stand-in for the database.

class FakeDatabase extends SupabaseService {
  final List<Map<String, dynamic>> changes = [];
  List<String> asked = [];

  @override
  Future<Map<String, dynamic>> colivingBoard() async => {
        'left_today': 5,
        'criteria': [
          {'key': 'own_room', 'kind': 'must', 'label': 'Own private room that locks', 'hint': '', 'sort': 1},
          {'key': 'bills', 'kind': 'must', 'label': 'Bills and Wi-Fi included, or extras stated clearly', 'hint': '', 'sort': 2},
          {'key': 'coworking', 'kind': 'pick', 'label': 'Coworking on site', 'hint': '', 'sort': 3},
        ],
        'homes': [
          {
            'id': 'a', 'name': 'Casa Ready', 'town': 'Valencia', 'country': 'Spain',
            'stage': 'ready', 'checked_at': '2026-12-23', 'website': 'https://a.test',
            'seen_in': ['colivingDB'],
            'ticks': {
              'own_room': {'is': 'yes', 'why': 'Twelve private rooms', 'url': 'https://a.test/rooms'},
              'bills': {'is': 'yes', 'why': 'All bills included', 'url': null},
            },
            'facts': {'summary': 'A home by the park.', 'min_stay_days': 30, 'to_confirm': ['Is there a lift?']},
            'rooms': [
              {'name': 'Double with balcony', 'size_m2': 12, 'price_words': '\u20ac750 a month', 'people': 2},
              {'name': 'Single', 'price_words': null},
            ],
          },
          {'id': 'b', 'name': 'Casa Found', 'town': 'Palma', 'country': 'Spain', 'stage': 'found', 'ticks': {}, 'rooms': [], 'facts': {}},
        ],
      };

  @override
  Future<int> colivingCheck(List<String> ids) async {
    asked = ids;
    return ids.length;
  }

  @override
  Future<void> colivingSet(String id, Map<String, dynamic> change) async =>
      changes.add({'id': id, ...change});
}

void main() {
  Future<FakeDatabase> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = FakeDatabase();
    await tester.pumpWidget(MaterialApp(
        theme: nomadwiseTheme(),
        home: Scaffold(body: ColivingTab(supabase: db))));
    await tester.pumpAndSettle();
    return db;
  }

  testWidgets('a ready home opens, a tick is corrected, then approved',
      (tester) async {
    final db = await show(tester);
    expect(find.text('Casa Ready'), findsOneWidget);
    expect(find.text('Casa Found'), findsNothing);
    await tester.tap(find.text('Casa Ready'));
    await tester.pumpAndSettle();
    expect(find.text('Double with balcony'), findsOneWidget);
    expect(find.text('No price shown'), findsOneWidget);
    expect(find.text('Is there a lift?'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_circle_rounded).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('No').last);
    await tester.pumpAndSettle();
    expect(db.changes.single, {'id': 'a', 'tick': 'bills', 'is': 'no'});
    await tester.tap(find.text('Approve this home'));
    await tester.pumpAndSettle();
    expect(db.changes.last['stage'], 'approved');
  });

  testWidgets('found homes are ticked and sent to be checked', (tester) async {
    final db = await show(tester);
    await tester.tap(find.textContaining('Found'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check 1'));
    await tester.pumpAndSettle();
    expect(db.asked, ['b']);
  });

  testWidgets('a step chosen in the control centre shows without its own row',
      (tester) async {
    Map<String, int>? counts;
    Widget at(String stage) => MaterialApp(
        theme: nomadwiseTheme(),
        home: Scaffold(
            body: ColivingTab(
                supabase: FakeDatabase(),
                stage: stage,
                onCounts: (c) => counts = c)));
    await tester.pumpWidget(at('found'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Casa Found'), findsOneWidget);
    expect(find.text('Casa Ready'), findsNothing);
    expect(counts?['found'], 1);
    expect(counts?['ready'], 1);
    expect(counts?['live'], 0);
    await tester.pumpWidget(at('ready'));
    await tester.pumpAndSettle();
    expect(find.text('Casa Ready'), findsOneWidget);
    expect(find.text('Casa Found'), findsNothing);
  });
}
