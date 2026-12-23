import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';
import 'enquiry_review.dart';
import '../services/site_pages.dart';

/// One enquiry waiting to be passed on to a space (migration 113): a
/// nomad used Send an enquiry on a page that has no owner yet, or whose
/// owner is on Free. Pass on emails it to the space (their reply goes
/// straight to the nomad) and, if ticked, tells the nomad it went.
class PassOnCard extends StatelessWidget {
  final Map<String, dynamic> e;
  final SupabaseService supabase;

  /// Reloads the control centre after an action.
  final Future<void> Function() onDone;

  /// Opens the space search and returns the chosen space, for an
  /// enquiry whose listing was not recognised.
  final Future<Map<String, dynamic>?> Function(String initial) chooseSpace;

  const PassOnCard({
    super.key,
    required this.e,
    required this.supabase,
    required this.onDone,
    required this.chooseSpace,
  });

  String get _first =>
      (e['name'] ?? '').toString().trim().split(' ').first.isEmpty
          ? 'them'
          : (e['name'] ?? '').toString().trim().split(' ').first;

  bool get _matched => e['venue_id'] != null;

  bool get _verified => e['tier'] == 'verified';

  /// When we asked the nomad for more details (migration 230), if we did.
  DateTime? get _asked =>
      DateTime.tryParse('${e['asked_at'] ?? ''}')?.toLocal();

  static String _when(String? ts) {
    final t = ts == null ? null : DateTime.tryParse(ts)?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    final clock = DateFormat('d MMM, HH:mm').format(t);
    if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago  ·  $clock';
    return clock;
  }

  void _snack(BuildContext context, String text, {bool bad = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text), backgroundColor: bad ? Brand.red : null));
  }

  Future<void> _open(String url) async {
    var u = url.trim();
    if (u.isEmpty) return;
    if (!u.startsWith('http')) u = 'https://$u';
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  }

  // ------------------------------------------------------------ actions

  Future<void> _passOn(BuildContext context) async {
    final suggestions = <String>[
      if ((e['owner_email'] ?? '').toString().contains('@'))
        (e['owner_email'] as String).trim().toLowerCase(),
      for (final s in (e['contact_emails'] as List? ?? const []))
        if ('$s'.contains('@')) '$s'.trim().toLowerCase(),
    ].toSet().toList();
    final ctl = TextEditingController(
        text: suggestions.isEmpty ? '' : suggestions.first);
    var tell = true;
    final checked = e['contact_checked'] == true;

    final ok = await showDialog<Object>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Step 1 of 2: send to ${e['venue_name'] ?? 'the space'}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (suggestions.isNotEmpty) ...[
                      Text(
                          (e['owner_email'] ?? '').toString().isNotEmpty
                              ? 'The owner, and addresses from their website:'
                              : 'Found on their website:',
                          style: const TextStyle(
                              fontSize: 12.5, color: Brand.inkSecondary)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final s in suggestions)
                          ChoiceChip(
                            label: Text(s, style: const TextStyle(fontSize: 12.5)),
                            selected: ctl.text.trim().toLowerCase() == s,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setD(() => ctl.text = s),
                          ),
                      ]),
                      const SizedBox(height: 12),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                            checked
                                ? 'No email found on their website. Try the links '
                                    'below and paste one here, or send it by '
                                    'WhatsApp with their number.'
                                : 'Still looking for an email on their website. '
                                    'Check back in a few minutes, or paste one below.',
                            style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                                color: Brand.goldTextDark)),
                      ),
                    TextField(
                      controller: ctl,
                      keyboardType: TextInputType.emailAddress,
                      onChanged: (_) => setD(() {}),
                      decoration:
                          const InputDecoration(labelText: 'Send it to'),
                    ),
                    const SizedBox(height: 6),
                    SpaceLinks(e: e),
                    if (_matched) ...[
                      const SizedBox(height: 4),
                      ContactPhoneBox(
                          venueId: '${e['venue_id']}',
                          supabase: supabase,
                          initial: '${e['contact_phone'] ?? ''}',
                          // No email, or he would sooner message them:
                          // the enquiry as a WhatsApp draft (migration 316).
                          onWhatsApp: (number) => Navigator.pop(ctx, number)),
                      // Or by a Facebook or Instagram message, sent by
                      // hand (migration 388).
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                            onPressed: () => Navigator.pop(ctx, #message),
                            icon: const Icon(Icons.forum_outlined, size: 16),
                            label: const Text(
                                'Send it by Facebook or Instagram')),
                      ),
                    ],
                    const SizedBox(height: 4),
                    CheckboxListTile(
                      value: tell,
                      onChanged: (v) => setD(() => tell = v ?? true),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text('Tell $_first it has been passed on',
                          style: const TextStyle(fontSize: 13.5)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                        _verified
                            ? 'They get the enquiry (their reply goes straight to '
                                '$_first) and a reminder to add an enquiry address, '
                                'so the next ones reach them directly.'
                            : (e['owner_email'] ?? '').toString().isNotEmpty
                            ? 'They get the enquiry (their reply goes straight to '
                                '$_first) and a line about Verified, which sends '
                                'enquiries straight to their inbox.'
                            : 'They get the enquiry (their reply goes straight to '
                                '$_first) and a link to claim their page for free.',
                        style: const TextStyle(
                            fontSize: 12, height: 1.45, color: Brand.inkMuted)),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton.icon(
                onPressed: ctl.text.contains('@')
                    ? () => Navigator.pop(ctx, true)
                    : null,
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('Check the emails')),
          ],
        ),
      ),
    );
    final to = ctl.text.trim();
    if (!context.mounted) return;
    if (ok is String) {
      await _byWhatsApp(context, ok, tell);
      return;
    }
    if (ok == #message) {
      await _byMessage(context, tell);
      return;
    }
    if (ok != true) return;
    // Every email shown as it will arrive, editable, before anything
    // is sent (migration 194).
    final r = await Navigator.of(context).push<EnquiryReviewResult>(
        MaterialPageRoute(
            builder: (_) => EnquiryReviewScreen(
                supabase: supabase,
                targets: [
                  EnquiryTarget('${e['id']}', '${e['venue_name'] ?? 'the space'}', to)
                ],
                tellCustomer: tell,
                customerName: '${e['name'] ?? ''}')));
    if (r == null || !context.mounted) return;
    _snack(
        context,
        r.passed == 0
            ? 'That did not send. Please try again.'
            : 'Passed on to ${e['venue_name'] ?? 'the space'}'
                '${r.customerTold ? ', and $_first has been told' : ''}'
                '${r.customerSkipped ? '. The email to $_first did not go: write to them by hand' : ''}.',
        bad: r.passed == 0 || r.customerSkipped);
    await onDone();
  }

  /// The enquiry as a WhatsApp draft (migration 316; Jonathan, 11 Nov
  /// 2026, on Coworking Space H24, which has no email anywhere: "need
  /// to have a button that provides a draft message to whatsapp").
  /// WhatsApp opens with the words; he presses send there, then says
  /// so here, and only then does the enquiry leave the list.
  Future<void> _byWhatsApp(
      BuildContext context, String number, bool tellFirst) async {
    final digits = number.replaceAll(RegExp(r'[^0-9]'), '');
    var draft = '';
    // The email the customer gets once it has gone (migration 319;
    // Jonathan, 11 Nov 2026: "how do i know the customer will receive
    // the text i want ... i just want to be able to see what will be
    // sent"). Shown in the window, and his to change.
    var mailTo = '${e['email'] ?? ''}';
    var mailSubject = '';
    var mailBody = '';
    try {
      final d = await supabase.enquiryWhatsAppDraft('${e['id']}');
      draft = '${d['text'] ?? ''}';
      if ('${d['nomad_to'] ?? ''}'.isNotEmpty) mailTo = '${d['nomad_to']}';
      mailSubject = '${d['nomad_subject'] ?? ''}';
      mailBody = '${d['nomad_body'] ?? ''}';
    } catch (_) {}
    if (draft.trim().isEmpty) {
      final msg = (e['message'] ?? '').toString().trim();
      draft = 'Hi, this is Jonathan from Nomadwise. A remote worker found '
          '$_space on our site and sent this enquiry for you:\n\n'
          '${msg.isEmpty ? '' : '"$msg"\n\n'}'
          'Name: ${e['name'] ?? ''}\nEmail: ${e['email'] ?? ''}\n\n'
          'Could you reply to $_first directly? Thank you.';
    }
    if (!context.mounted) return;
    final text = TextEditingController(text: draft);
    final mail = TextEditingController(text: mailBody);
    // Without the words to show, he is not asked to send them unseen.
    final mailKnown = mailBody.trim().isNotEmpty;
    var tell = tellFirst && mailKnown;
    var opened = false;

    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('WhatsApp to $_space'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('1. To $_space by WhatsApp, $number. Change the '
                        'words if you like.',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Brand.ink)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: text,
                      minLines: 5,
                      maxLines: 10,
                      style: const TextStyle(fontSize: 13.5, height: 1.45),
                      decoration: const InputDecoration(
                          labelText: 'WhatsApp message',
                          alignLabelWithHint: true),
                    ),
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      value: tell,
                      onChanged: mailKnown
                          ? (v) => setD(() => tell = v ?? true)
                          : null,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text('2. Email $_first that it has been passed on',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Brand.ink)),
                    ),
                    if (!mailKnown)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 6),
                        child: Text(
                            'The email could not be read just now, so none '
                            'will be sent. Close this and try again to send one.',
                            style: TextStyle(
                                fontSize: 12, height: 1.45, color: Brand.goldTextDark)),
                      ),
                    if (tell && mailKnown) ...[
                      const SizedBox(height: 4),
                      Text('To $mailTo  ·  $mailSubject',
                          style: const TextStyle(
                              fontSize: 12.5, color: Brand.inkSecondary)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: mail,
                        minLines: 5,
                        maxLines: 10,
                        style: const TextStyle(fontSize: 13.5, height: 1.45),
                        decoration: const InputDecoration(
                            labelText: 'Email to the customer',
                            alignLabelWithHint: true),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                          'Sent as written here when you press "I sent it".',
                          style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
                    ],
                    const SizedBox(height: 8),
                    Text(
                        opened
                            ? 'Sent it in WhatsApp? Press "I sent it" and the '
                                'enquiry leaves this list'
                                '${tell ? ', and $_first gets the email above' : ''}.'
                            : 'WhatsApp opens with these words. Nothing is '
                                'sent until you press send there.',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: opened ? Brand.goldTextDark : Brand.inkMuted)),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(opened ? 'Not sent' : 'Cancel')),
            opened
                ? TextButton(
                    onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/$digits'
                            '?text=${Uri.encodeComponent(text.text.trim())}'),
                        mode: LaunchMode.externalApplication),
                    child: const Text('Open again'))
                : FilledButton.icon(
                    onPressed: () async {
                      await launchUrl(
                          Uri.parse('https://wa.me/$digits'
                              '?text=${Uri.encodeComponent(text.text.trim())}'),
                          mode: LaunchMode.externalApplication);
                      setD(() => opened = true);
                    },
                    icon: const Icon(Icons.chat_outlined, size: 16),
                    label: const Text('Open WhatsApp')),
            if (opened)
              FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('I sent it')),
          ],
        ),
      ),
    );
    if (sent != true || !context.mounted) return;
    try {
      final told = await supabase.enquiryPassedByWhatsApp(
          '${e['id']}', number,
          body: text.text.trim(),
          tellNomad: tell,
          nomadSubject: tell && mailSubject.isNotEmpty ? mailSubject : null,
          nomadBody: tell && mail.text.trim().isNotEmpty ? mail.text.trim() : null);
      if (!context.mounted) return;
      _snack(context,
          'Passed on to $_space by WhatsApp${told ? ', and $_first has been told' : ''}.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  /// The enquiry by a Facebook or Instagram message (migration 388;
  /// Jonathan, 6 Dec 2026, after sending Naplab Chula's on Facebook by
  /// hand). Neither opens with the words written, so the message is
  /// copied; he pastes and sends it there, then says so here.
  Future<void> _byMessage(BuildContext context, bool tellFirst) async {
    final website = (e['website'] ?? '').toString().trim();
    final instagram = (e['instagram'] ?? '').toString().trim();
    final fbLink = website.contains('facebook.com') ? website : '';
    final igLink = instagram.isEmpty
        ? ''
        : instagram.startsWith('http')
            ? instagram
            : 'https://instagram.com/${instagram.replaceAll('@', '')}';
    var channel = fbLink.isEmpty && igLink.isNotEmpty ? 'instagram' : 'facebook';
    final drafts = <String, Map<String, dynamic>>{};
    Future<Map<String, dynamic>> draftFor(String c) async {
      if (drafts[c] != null) return drafts[c]!;
      try {
        drafts[c] = await supabase.enquiryMessageDraft('${e['id']}', c);
      } catch (_) {
        drafts[c] = {};
      }
      return drafts[c]!;
    }

    var d = await draftFor(channel);
    var draft = '${d['text'] ?? ''}';
    if (draft.trim().isEmpty) {
      final msg = (e['message'] ?? '').toString().trim();
      draft = 'Hi, this is Jonathan from Nomadwise. A remote worker found '
          '$_space on our site and sent this enquiry for you:\n\n'
          '${msg.isEmpty ? '' : '"$msg"\n\n'}'
          'Name: ${e['name'] ?? ''}\nEmail: ${e['email'] ?? ''}\n\n'
          'Could you reply to $_first directly? Thank you.';
    }
    if (!context.mounted) return;
    final text = TextEditingController(text: draft);
    final mail = TextEditingController(text: '${d['nomad_body'] ?? ''}');
    var mailTo = '${d['nomad_to'] ?? e['email'] ?? ''}';
    var mailSubject = '${d['nomad_subject'] ?? ''}';
    var mailEdited = false;
    var tell = tellFirst && mail.text.trim().isNotEmpty;
    var copied = false;

    String word(String c) => c == 'instagram' ? 'Instagram' : 'Facebook';
    String link(String c) => c == 'instagram' ? igLink : fbLink;

    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final mailKnown = mail.text.trim().isNotEmpty;
          Future<void> pick(String c) async {
            if (c == channel) return;
            final nd = await draftFor(c);
            setD(() {
              channel = c;
              if (!mailEdited && '${nd['nomad_body'] ?? ''}'.isNotEmpty) {
                mail.text = '${nd['nomad_body']}';
                mailSubject = '${nd['nomad_subject'] ?? mailSubject}';
                mailTo = '${nd['nomad_to'] ?? mailTo}';
              }
            });
          }

          return AlertDialog(
            title: Text('${word(channel)} message to $_space'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 8, children: [
                        for (final c in ['facebook', 'instagram'])
                          ChoiceChip(
                            label: Text(word(c)),
                            selected: channel == c,
                            showCheckmark: false,
                            onSelected: copied ? null : (_) => pick(c),
                          ),
                      ]),
                      const SizedBox(height: 10),
                      Text('1. To $_space on ${word(channel)}. Change the '
                          'words if you like.',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Brand.ink)),
                      const SizedBox(height: 10),
                      TextField(
                        controller: text,
                        minLines: 5,
                        maxLines: 10,
                        style: const TextStyle(fontSize: 13.5, height: 1.45),
                        decoration: const InputDecoration(
                            labelText: 'Message', alignLabelWithHint: true),
                      ),
                      const SizedBox(height: 10),
                      CheckboxListTile(
                        value: tell && mailKnown,
                        onChanged: mailKnown
                            ? (v) => setD(() => tell = v ?? true)
                            : null,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text('2. Email $_first that it has been passed on',
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Brand.ink)),
                      ),
                      if (!mailKnown)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 6),
                          child: Text(
                              'The email could not be read just now, so none '
                              'will be sent. Close this and try again to send one.',
                              style: TextStyle(
                                  fontSize: 12, height: 1.45, color: Brand.goldTextDark)),
                        ),
                      if (tell && mailKnown) ...[
                        const SizedBox(height: 4),
                        Text('To $mailTo  ·  $mailSubject',
                            style: const TextStyle(
                                fontSize: 12.5, color: Brand.inkSecondary)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: mail,
                          minLines: 5,
                          maxLines: 10,
                          onChanged: (_) => mailEdited = true,
                          style: const TextStyle(fontSize: 13.5, height: 1.45),
                          decoration: const InputDecoration(
                              labelText: 'Email to the customer',
                              alignLabelWithHint: true),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                            'Sent as written here when you press "I sent it".',
                            style: TextStyle(fontSize: 12, color: Brand.inkMuted)),
                      ],
                      const SizedBox(height: 8),
                      Text(
                          copied
                              ? 'The message is copied. Paste it to them on '
                                  '${word(channel)} and send it, then press '
                                  '"I sent it" and the enquiry leaves this list'
                                  '${tell && mailKnown ? ', and $_first gets the email above' : ''}.'
                              : link(channel).isEmpty
                                  ? 'This copies the message. Open their '
                                      '${word(channel)} yourself to paste it.'
                                  : 'This copies the message and opens their '
                                      '${word(channel)}. Nothing is sent until '
                                      'you send it there.',
                          style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: copied ? Brand.goldTextDark : Brand.inkMuted)),
                    ]),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(copied ? 'Not sent' : 'Cancel')),
              copied
                  ? TextButton(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: text.text.trim()));
                        if (link(channel).isNotEmpty) await _open(link(channel));
                      },
                      child: const Text('Copy again'))
                  : FilledButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: text.text.trim()));
                        if (link(channel).isNotEmpty) await _open(link(channel));
                        setD(() => copied = true);
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: Text(link(channel).isEmpty
                          ? 'Copy the message'
                          : 'Copy and open ${word(channel)}')),
              if (copied)
                FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('I sent it')),
            ],
          );
        },
      ),
    );
    if (sent != true || !context.mounted) return;
    final canTell = tell && mail.text.trim().isNotEmpty;
    try {
      final told = await supabase.enquiryPassedByMessage('${e['id']}', channel,
          body: text.text.trim(),
          tellNomad: canTell,
          nomadSubject: canTell && mailSubject.isNotEmpty ? mailSubject : null,
          nomadBody: canTell ? mail.text.trim() : null);
      if (!context.mounted) return;
      _snack(context,
          'Passed on to $_space on ${word(channel)}${told ? ', and $_first has been told' : ''}.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  Future<void> _close(BuildContext context, String reason) async {
    var tell = true;
    if (reason == 'unreachable') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setD) => AlertDialog(
            title: const Text('Can\'t reach the space?'),
            content: DialogBody(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'The enquiry is closed without going to '
                      '${e['venue_name'] ?? 'the space'}.',
                      style: const TextStyle(fontSize: 13.5, height: 1.45)),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: tell,
                    onChanged: (v) => setD(() => tell = v ?? true),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                        'Send $_first their website and Google Maps link, so '
                        'they can contact them directly',
                        style: const TextStyle(fontSize: 13.5)),
                  ),
                ])),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Close it')),
            ],
          ),
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    try {
      await supabase.closeEnquiry('${e['id']}', reason,
          tellNomad: reason == 'unreachable' && tell);
      if (!context.mounted) return;
      _snack(
          context,
          switch (reason) {
            'handled' => 'Marked as handled.',
            'spam' => 'Marked as spam.',
            'test' => 'Marked as a test. Nothing was sent, and it is left '
                'out of the request counts.',
            _ => tell ? 'Closed, and $_first has their details.' : 'Closed.',
          });
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  String get _space {
    final v = (e['venue_name'] ?? '').toString().trim();
    if (v.isNotEmpty) return v;
    final l = (e['listing_text'] ?? '').toString().split(',').first.trim();
    return l.isEmpty ? 'the space' : l;
  }

  /// "Ask for more details" (Jonathan, 30 Oct 2026: an enquiry that
  /// said only "Tuesday 3"). The question goes from our own inbox; this
  /// only prepares it and, with "I sent it", notes that we asked. The
  /// enquiry stays here until they answer and it is passed on.
  Future<void> _askDetails(BuildContext context) async {
    final email = (e['email'] ?? '').toString().trim();
    final subject = TextEditingController(text: 'Your enquiry about $_space');
    final body = TextEditingController(
        text: 'Hi ${_first == 'them' ? 'there' : _first},\n\n'
            'Thanks for your enquiry about $_space. So I can pass it to the '
            'right person, could you tell me a little more: which day or '
            'dates, how many people, and what you are looking for (a day '
            'pass, a desk, a meeting room or an office)?\n\n'
            'Jonathan');
    String? note;
    final sent = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Ask for more details'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('To: ${e['name'] ?? 'them'}  <$email>',
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: subject,
                        decoration:
                            const InputDecoration(labelText: 'Subject')),
                    const SizedBox(height: 10),
                    TextField(
                        controller: body,
                        minLines: 6,
                        maxLines: 12,
                        decoration: const InputDecoration(labelText: 'Email')),
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, children: [
                      TextButton.icon(
                          onPressed: () async {
                            final uri = Uri.tryParse('mailto:$email'
                                '?subject=${Uri.encodeComponent(subject.text.trim())}'
                                '&body=${Uri.encodeComponent(body.text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'))}');
                            if (uri != null) {
                              try {
                                await launchUrl(uri);
                              } catch (_) {}
                            }
                            setD(() => note = 'Opened in your email app. '
                                'Send it from there.');
                          },
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('Open in my email')),
                      TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: body.text));
                            setD(() => note = 'Email copied.');
                          },
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy email')),
                    ]),
                    if (note != null)
                      Text(note!,
                          style: const TextStyle(
                              fontSize: 12.5, color: Brand.success)),
                    const SizedBox(height: 6),
                    const Text(
                        'Nothing is sent from here. Send it from your own '
                        'inbox, then press I sent it: the enquiry stays in '
                        'this list, marked as asked, until they answer and '
                        'you pass it on.',
                        style: TextStyle(
                            fontSize: 12, height: 1.4, color: Brand.inkMuted)),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('I sent it')),
          ],
        ),
      ),
    );
    subject.dispose();
    body.dispose();
    if (sent != true || !context.mounted) return;
    try {
      await supabase.enquiryAsked('${e['id']}');
      if (!context.mounted) return;
      _snack(context, 'Noted: you asked $_first for more details.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  Future<void> _askUndo(BuildContext context) async {
    try {
      await supabase.enquiryAsked('${e['id']}', undo: true);
      if (!context.mounted) return;
      _snack(context, 'Taken back: not marked as asked.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  Future<void> _attach(BuildContext context) async {
    final listing = (e['listing_text'] ?? '').toString();
    final picked = await chooseSpace(listing.split(',').first.trim());
    if (picked == null || !context.mounted) return;
    try {
      await supabase.attachEnquiry('${e['id']}', '${picked['id']}');
      if (!context.mounted) return;
      _snack(context, 'Linked to ${picked['name']}.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  // ------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final owner = (e['owner_email'] ?? '').toString().isNotEmpty;
    final badge = !_matched
        ? ('Not matched', Brand.goldTextDark)
        : _verified
            ? ('Verified, no enquiry address', Brand.success)
            : owner
                ? ('Claimed', Brand.accent)
                : ('Not claimed', Brand.inkSecondary);
    final title = _matched
        ? '${e['venue_name']}${(e['city'] ?? '').toString().isEmpty ? '' : ', ${e['city']}'}'
        : (e['listing_text'] ?? 'Unknown listing').toString();
    final earlier = (e['earlier'] as num?)?.toInt() ?? 0;
    final phone = (e['phone'] ?? '').toString().trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Brand.ink)),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: badge.$2.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(6)),
              child: Text(badge.$1,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: badge.$2)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              [
                _when(e['created_at']?.toString()),
                if (earlier > 0)
                  '$earlier earlier ${earlier == 1 ? 'enquiry' : 'enquiries'} for this space',
              ].where((s) => s.isNotEmpty).join('  ·  '),
              style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
          const SizedBox(height: 10),
          Text.rich(TextSpan(children: [
            TextSpan(
                text: '${e['name'] ?? 'Someone'}  ',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: '${e['email'] ?? ''}${phone.isEmpty ? '' : '  ·  $phone'}'),
          ]),
              style: const TextStyle(fontSize: 13.5, color: Brand.ink)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Brand.field, borderRadius: BorderRadius.circular(8)),
            child: Text(
                (e['message'] ?? '').toString().trim().isEmpty
                    ? '(No message)'
                    : (e['message'] ?? '').toString().trim(),
                style: const TextStyle(
                    fontSize: 13.5, height: 1.5, color: Brand.ink)),
          ),
          if (e['wants_stay'] == true) ...[
            const SizedBox(height: 8),
            const Row(children: [
              Icon(Icons.hotel_outlined, size: 16, color: Brand.inkSecondary),
              SizedBox(width: 6),
              Expanded(
                  child: Text('Also asked about somewhere to stay',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Brand.inkSecondary))),
            ]),
          ],
          if (_asked != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                  color: Brand.goldTint, borderRadius: BorderRadius.circular(8)),
              child: Text(
                  'You asked $_first for more details on '
                  '${DateFormat('d MMM').format(_asked!)}. When they answer, '
                  'add it in Review and send and pass it on.',
                  style: const TextStyle(
                      fontSize: 13, height: 1.4, color: Brand.goldTextDark)),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_matched)
                  FilledButton.icon(
                      onPressed: () => _passOn(context),
                      icon: const Icon(Icons.rate_review_outlined, size: 16),
                      label: const Text('Review and send'))
                else
                  FilledButton.icon(
                      onPressed: () => _attach(context),
                      icon: const Icon(Icons.search, size: 16),
                      label: const Text('Choose the space')),
                if (_matched && (e['slug'] ?? '').toString().isNotEmpty)
                  TextButton(
                      onPressed: () => _open(
                          'https://www.nomadwise.io${sitePath(e['slug'])}'),
                      child: const Text('Their page')),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (r) => switch (r) {
                    'ask' => _askDetails(context),
                    'ask_undo' => _askUndo(context),
                    _ => _close(context, r),
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'ask', child: Text('Ask for more details...')),
                    if (_asked != null)
                      const PopupMenuItem(
                          value: 'ask_undo',
                          child: Text('Not asked after all')),
                    const PopupMenuItem(
                        value: 'handled', child: Text('Already handled')),
                    if (_matched)
                      const PopupMenuItem(
                          value: 'unreachable',
                          child: Text('Can\'t reach the space')),
                    const PopupMenuItem(value: 'spam', child: Text('Spam')),
                    // Ours, not a customer's: closed, never sent to the
                    // space, and left out of the request counts
                    // (migration 350).
                    const PopupMenuItem(
                        value: 'test', child: Text('It was a test by us')),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Text('More',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Brand.inkSecondary)),
                  ),
                ),
              ]),
          if (_matched)
          // Nothing goes out from here (Jonathan, 22 Oct 2026: "it looks
          // like it will do an action that is irreversible").
            const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
                'Nothing is sent yet. Next you choose the addresses, then see '
                'every email as it will arrive, and only Send sends them.',
                style: TextStyle(
                    fontSize: 12, height: 1.4, color: Brand.inkMuted)),
          ),
        ]),
      ),
    );
  }
}

/// The addresses to suggest for a space: the owner's, then the ones
/// found on its website.
List<String> passOnSuggestions(Map<String, dynamic> e) => <String>[
      if ((e['owner_email'] ?? '').toString().contains('@'))
        (e['owner_email'] as String).trim().toLowerCase(),
      for (final s in (e['contact_emails'] as List? ?? const []))
        if ('$s'.contains('@')) '$s'.trim().toLowerCase(),
    ].toSet().toList();

/// Quick links for finding a space's contact details by hand: its
/// Google listing (phone, website, opening hours), its website and
/// Instagram. Jonathan, 22 Oct 2026: for spaces with no email found.
class SpaceLinks extends StatelessWidget {
  final Map<String, dynamic> e;
  const SpaceLinks({super.key, required this.e});

  static Future<void> _open(String url) async {
    var u = url.trim();
    if (u.isEmpty) return;
    if (!u.startsWith('http')) u = 'https://$u';
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final name = (e['venue_name'] ?? '').toString().trim();
    final city = (e['city'] ?? '').toString().trim();
    final website = (e['website'] ?? '').toString().trim();
    final instagram = (e['instagram'] ?? '').toString().trim();
    final query = [name, city].where((x) => x.isNotEmpty).join(' ');
    Widget link(IconData icon, String label, String url) => TextButton.icon(
          onPressed: () => _open(url),
          style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8)),
          icon: Icon(icon, size: 16),
          label: Text(label, style: const TextStyle(fontSize: 13)),
        );
    return Wrap(spacing: 2, runSpacing: 0, children: [
      if (query.isNotEmpty)
        link(Icons.place_outlined, 'Google listing',
            'https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(query)}'),
      if (website.isNotEmpty) link(Icons.language, 'Website', website),
      if (instagram.isNotEmpty)
        link(
            Icons.camera_alt_outlined,
            'Instagram',
            instagram.startsWith('http')
                ? instagram
                : 'https://instagram.com/${instagram.replaceAll('@', '')}'),
    ]);
  }
}

/// A phone or WhatsApp number for a space, kept in Outreach with its
/// own button (migration 199; Jonathan, 22 Oct 2026: numbers he finds
/// by hand should be kept on the space's record). Nothing is sent.
class ContactPhoneBox extends StatefulWidget {
  final String venueId;
  final SupabaseService supabase;

  /// The number already kept on the space in Outreach, if any.
  final String initial;

  /// Given, a button under the box sends what is being passed on by
  /// WhatsApp to this number (migration 316). The number is saved first.
  final void Function(String number)? onWhatsApp;

  const ContactPhoneBox(
      {super.key,
      required this.venueId,
      required this.supabase,
      this.initial = '',
      this.onWhatsApp});

  @override
  State<ContactPhoneBox> createState() => _ContactPhoneBoxState();
}

class _ContactPhoneBoxState extends State<ContactPhoneBox> {
  final _ctl = TextEditingController();
  bool _saving = false;
  String? _saved; // the number as kept
  String? _error;

  @override
  void initState() {
    super.initState();
    final n = widget.initial.trim();
    if (n.isNotEmpty) {
      _ctl.text = n;
      _saved = n;
    }
  }

  /// WhatsApp needs the country code, and only a "+" says it is there.
  bool get _whatsAppReady =>
      _ctl.text.trim().startsWith('+') &&
      _ctl.text.replaceAll(RegExp(r'[^0-9]'), '').length >= 8;

  Future<void> _whatsApp() async {
    if (!(_saved != null && _saved == _ctl.text.trim())) {
      await _save();
      if (!mounted || _error != null) return;
    }
    widget.onWhatsApp?.call(_saved ?? _ctl.text.trim());
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _looksLikeNumber =>
      _ctl.text.replaceAll(RegExp(r'[^0-9]'), '').length >= 7;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final r = await widget.supabase
          .rememberContact(widget.venueId, phone: _ctl.text.trim());
      if (!mounted) return;
      setState(() => _saved = '${r['phone'] ?? _ctl.text.trim()}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e'.contains('phone number')
          ? 'That does not look like a phone number.'
          : 'Could not save it. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved != null && _saved == _ctl.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: TextField(
            controller: _ctl,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
                isDense: true,
                labelText: 'Phone or WhatsApp (optional)',
                hintText: '+84 90 123 4567'),
          ),
        ),
        const SizedBox(width: 8),
        saved
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.check_circle, size: 16, color: Brand.success),
                  SizedBox(width: 4),
                  Text('Saved',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Brand.success)),
                ]),
              )
            : TextButton(
                onPressed: _looksLikeNumber && !_saving ? _save : null,
                child: Text(_saving ? 'Saving' : 'Save to Outreach')),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
            _error ??
                (saved
                    ? 'Kept on this space in Outreach. Nothing was sent.'
                    : 'Kept on this space in Outreach when you press Save. '
                        'Email addresses you send to are kept automatically.'),
            style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: _error != null ? Brand.red : Brand.inkMuted)),
      ),
      if (widget.onWhatsApp != null && _looksLikeNumber)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _whatsAppReady
              ? OutlinedButton.icon(
                  onPressed: _saving ? null : _whatsApp,
                  icon: const Icon(Icons.chat_outlined, size: 16),
                  label: const Text('Send it by WhatsApp'))
              : const Text(
                  'To send it by WhatsApp, start the number with the '
                  'country code, for example +66.',
                  style: TextStyle(
                      fontSize: 11.5, height: 1.35, color: Brand.goldTextDark)),
        ),
    ]);
  }
}

/// Several enquiries from the same person, as one card (migration 193;
/// Jonathan, 21 Oct 2026: Ellie, a team of two, asked six spaces in Ho
/// Chi Minh City in one evening). One press passes it on to every
/// space that has an address, and the person gets ONE email listing
/// them all, instead of one each.
class PassOnGroupCard extends StatelessWidget {
  /// The waiting enquiries from this person, oldest first.
  final List<Map<String, dynamic>> items;
  final SupabaseService supabase;
  final Future<void> Function() onDone;
  final Future<Map<String, dynamic>?> Function(String initial) chooseSpace;

  const PassOnGroupCard({
    super.key,
    required this.items,
    required this.supabase,
    required this.onDone,
    required this.chooseSpace,
  });

  Map<String, dynamic> get _first => items.first;

  String get _firstName {
    final n = (_first['name'] ?? '').toString().trim().split(' ').first;
    return n.isEmpty || n == 'Someone' ? 'them' : n;
  }

  void _snack(BuildContext context, String text, {bool bad = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text), backgroundColor: bad ? Brand.red : null));
  }

  static (String, Color) _badge(Map<String, dynamic> e) => e['venue_id'] == null
      ? ('Not matched', Brand.goldTextDark)
      : e['tier'] == 'verified'
          ? ('Verified', Brand.success)
          : (e['owner_email'] ?? '').toString().isNotEmpty
              ? ('Claimed', Brand.accent)
              : ('Not claimed', Brand.inkSecondary);

  Future<void> _passOnAll(BuildContext context) async {
    final matched = items.where((e) => e['venue_id'] != null).toList();
    final ctls = [
      for (final e in matched)
        TextEditingController(
            text: passOnSuggestions(e).isEmpty ? '' : passOnSuggestions(e).first)
    ];
    final include = [for (final c in ctls) c.text.contains('@')];
    var tell = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        final n = [
          for (var i = 0; i < matched.length; i++)
            if (include[i] && ctls[i].text.contains('@')) i
        ].length;
        return AlertDialog(
          title: const Text('Step 1 of 2: who it goes to'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                        'Each space gets the enquiry on its own (their reply goes '
                        'straight to the customer), with a free claim link, or a '
                        'line about Verified if they have claimed.',
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: Brand.inkSecondary)),
                    const SizedBox(height: 10),
                    for (var i = 0; i < matched.length; i++) ...[
                      Row(children: [
                        Checkbox(
                            value: include[i],
                            onChanged: (v) =>
                                setD(() => include[i] = v ?? false)),
                        Expanded(
                          child: Text('${matched[i]['venue_name'] ?? 'A space'}',
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      Padding(
                        padding: const EdgeInsets.only(left: 12, bottom: 10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: ctls[i],
                                keyboardType: TextInputType.emailAddress,
                                onChanged: (_) => setD(() {
                                  if (ctls[i].text.contains('@')) {
                                    include[i] = true;
                                  }
                                }),
                                decoration: InputDecoration(
                                    isDense: true,
                                    labelText: 'Send it to',
                                    helperText: passOnSuggestions(matched[i])
                                            .isEmpty
                                        ? (matched[i]['contact_checked'] == true
                                            ? 'No email on their website: try the links below, or leave it out'
                                            : 'Still looking on their website: paste one, or leave it out')
                                        : null),
                              ),
                              if (passOnSuggestions(matched[i]).length > 1)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                                    for (final s in passOnSuggestions(matched[i]))
                                      ChoiceChip(
                                        label: Text(s,
                                            style: const TextStyle(fontSize: 12)),
                                        selected:
                                            ctls[i].text.trim().toLowerCase() == s,
                                        showCheckmark: false,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) => setD(() {
                                          ctls[i].text = s;
                                          include[i] = true;
                                        }),
                                      ),
                                  ]),
                                ),
                              const SizedBox(height: 2),
                              SpaceLinks(e: matched[i]),
                              const SizedBox(height: 4),
                              ContactPhoneBox(
                                  key: ValueKey('phone-${matched[i]['venue_id']}'),
                                  venueId: '${matched[i]['venue_id']}',
                                  supabase: supabase),
                            ]),
                      ),
                    ],
                    if (matched.length < items.length)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                            '${items.length - matched.length} not matched to a '
                            'space yet: choose the space on the card first.',
                            style: const TextStyle(
                                fontSize: 12.5, color: Brand.goldTextDark)),
                      ),
                    CheckboxListTile(
                      value: tell,
                      onChanged: (v) => setD(() => tell = v ?? true),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                          'Tell $_firstName once, with the list of spaces it went to',
                          style: const TextStyle(fontSize: 13.5)),
                    ),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton.icon(
                onPressed: n > 0 ? () => Navigator.pop(ctx, true) : null,
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: Text(n == 1
                    ? 'Check the email (1 space)'
                    : 'Check the emails ($n spaces)')),
          ],
        );
      }),
    );
    final targets = <EnquiryTarget>[
      for (var i = 0; i < matched.length; i++)
        if (include[i] && ctls[i].text.contains('@'))
          EnquiryTarget('${matched[i]['id']}',
              '${matched[i]['venue_name'] ?? 'A space'}', ctls[i].text.trim())
    ];
    for (final c in ctls) {
      c.dispose();
    }
    if (ok != true || !context.mounted || targets.isEmpty) return;
    // Every email shown as it will arrive, editable, before anything
    // is sent (migration 194).
    final r = await Navigator.of(context).push<EnquiryReviewResult>(
        MaterialPageRoute(
            builder: (_) => EnquiryReviewScreen(
                supabase: supabase,
                targets: targets,
                tellCustomer: tell,
                customerName: '${_first['name'] ?? ''}')));
    if (r == null || !context.mounted) return;
    _snack(
        context,
        [
          'Passed on to ${r.passed} ${r.passed == 1 ? 'space' : 'spaces'}',
          if (r.customerTold) '$_firstName has one email with the list',
          if (r.customerSkipped)
            'the email to $_firstName did not go: write to them by hand',
          if (r.failed.isNotEmpty) 'not sent to ${r.failed.join(', ')}',
        ].join('. ') + '.',
        bad: r.failed.isNotEmpty || r.customerSkipped);
    await onDone();
  }

  Future<void> _closeAll(BuildContext context, String reason) async {
    var n = 0;
    for (final e in items) {
      try {
        await supabase.closeEnquiry('${e['id']}', reason);
        n++;
      } catch (_) {}
    }
    if (!context.mounted) return;
    _snack(context,
        reason == 'spam' ? '$n marked as spam.' : '$n marked as handled.');
    await onDone();
  }

  Future<void> _attach(BuildContext context, Map<String, dynamic> e) async {
    final listing = (e['listing_text'] ?? '').toString();
    final picked = await chooseSpace(listing.split(',').first.trim());
    if (picked == null || !context.mounted) return;
    try {
      await supabase.attachEnquiry('${e['id']}', '${picked['id']}');
      if (!context.mounted) return;
      _snack(context, 'Linked to ${picked['name']}.');
      await onDone();
    } catch (err) {
      if (context.mounted) _snack(context, 'That did not work: $err', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = (_first['phone'] ?? '').toString().trim();
    final messages = items
        .map((e) => (e['message'] ?? '').toString().trim())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();
    final cities = items
        .map((e) => (e['city'] ?? '').toString().trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .join(', ');
    final latest = items
        .map((e) => '${e['created_at'] ?? ''}')
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(
                  '${_first['name'] ?? 'Someone'} asked ${items.length} spaces'
                  '${cities.isEmpty ? '' : ' in $cities'}',
                  style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Brand.ink)),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: Brand.violet.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(6)),
              child: const Text('One customer',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Brand.violet)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(PassOnCard._when(latest),
              style: const TextStyle(fontSize: 12, color: Brand.inkMuted)),
          const SizedBox(height: 10),
          Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '${_first['name'] ?? 'Someone'}  ',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(
                    text:
                        '${_first['email'] ?? ''}${phone.isEmpty ? '' : '  ·  $phone'}'),
              ]),
              style: const TextStyle(fontSize: 13.5, color: Brand.ink)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Brand.field, borderRadius: BorderRadius.circular(8)),
            child: Text(
                messages.isEmpty
                    ? '(No message)'
                    : messages.first +
                        (messages.length > 1
                            ? '\n\n(${messages.length - 1} of the others are worded a '
                                'little differently; each space gets its own.)'
                            : ''),
                style: const TextStyle(
                    fontSize: 13.5, height: 1.5, color: Brand.ink)),
          ),
          const SizedBox(height: 10),
          for (final e in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                const Icon(Icons.storefront_outlined,
                    size: 16, color: Brand.inkMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      e['venue_id'] == null
                          ? (e['listing_text'] ?? 'Unknown listing').toString()
                          : '${e['venue_name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5)),
                ),
                if (e['venue_id'] == null)
                  TextButton(
                      onPressed: () => _attach(context, e),
                      child: const Text('Choose the space'))
                else
                  Text(_badge(e).$1,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _badge(e).$2)),
              ]),
            ),
          const SizedBox(height: 6),
          Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                    onPressed: items.any((e) => e['venue_id'] != null)
                        ? () => _passOnAll(context)
                        : null,
                    icon: const Icon(Icons.rate_review_outlined, size: 16),
                    label: const Text('Review and send to all')),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (r) => _closeAll(context, r),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'handled', child: Text('All already handled')),
                    PopupMenuItem(value: 'spam', child: Text('All spam')),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Text('More',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Brand.inkSecondary)),
                  ),
                ),
              ]),
          // Nothing goes out from here (Jonathan, 22 Oct 2026: "it looks
          // like it will do an action that is irreversible").
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
                'Nothing is sent yet. Next you choose the addresses, then see '
                'every email as it will arrive, and only Send sends them.',
                style: TextStyle(
                    fontSize: 12, height: 1.4, color: Brand.inkMuted)),
          ),
        ]),
      ),
    );
  }
}
