import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../services/supabase_service.dart';
import '../theme.dart';

/// Ask a temporarily closed space whether and when it opens again, by
/// email, WhatsApp or Instagram, whichever we hold (Jonathan, 4 Dec
/// 2026: "For these temp closed spaces I'd like to be able to send an
/// email or WhatsApp message to them if we have those details, to ask
/// them if or when they will be opening up again"). The email goes
/// from Jonathan through the outreach sender; WhatsApp and Instagram
/// open with the message ready and are recorded with "I sent it".
/// Returns true when a message was sent or recorded (migration 385).
Future<bool> showReopenAsk(BuildContext context, SupabaseService supabase,
    {required String venueId, required String name}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => _ReopenAsk(supabase: supabase, venueId: venueId, name: name),
  );
  return r == true;
}

class _ReopenAsk extends StatefulWidget {
  final SupabaseService supabase;
  final String venueId;
  final String name;
  const _ReopenAsk(
      {required this.supabase, required this.venueId, required this.name});
  @override
  State<_ReopenAsk> createState() => _ReopenAskState();
}

class _ReopenAskState extends State<_ReopenAsk> {
  Map<String, dynamic>? _c;
  String? _error;
  String _channel = '';
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _edited = false;
  bool _busy = false;
  bool _opened = false;
  DateTime? _openedAt;
  bool _force = false;
  bool _askForce = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  String get _url => '${_c?['url'] ?? ''}';
  String get _email => '${_c?['email'] ?? ''}'.trim();
  String get _whatsapp => '${_c?['whatsapp'] ?? ''}'.trim();
  String get _instagram => '${_c?['instagram'] ?? ''}'.trim();

  Future<void> _load() async {
    try {
      final c = await widget.supabase.reopenContact(widget.venueId);
      if (!mounted) return;
      setState(() {
        _c = c;
        _channel = _email.isNotEmpty
            ? 'email'
            : _whatsapp.isNotEmpty
                ? 'whatsapp'
                : _instagram.isNotEmpty
                    ? 'instagram'
                    : '';
        _fill();
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// The wording for the chosen way, until it has been edited.
  void _fill() {
    if (_edited) return;
    final n = widget.name;
    final link = _url.isEmpty ? '' : _url;
    _subject.text = 'Is $n opening again?';
    _body.text = _channel == 'email'
        ? 'Hi,\n\n'
            'I\'m Jonathan from Nomadwise. $n has a page on nomadwise.io, '
            'where remote workers look for places to work'
            '${link.isEmpty ? '.' : ': $link'}\n\n'
            'Google now shows $n as temporarily closed. Are you planning to '
            'open again, and if so, roughly when? Let us know and we will '
            'keep your page up to date for the people looking for you.\n\n'
            'Thanks,\nJonathan'
        : 'Hi, it\'s Jonathan from Nomadwise. $n has a page on our site for '
            'remote workers${link.isEmpty ? '' : ': $link'}. Google shows it as '
            'temporarily closed. Are you planning to open again, and roughly '
            'when? We\'ll keep your page up to date. Thanks!';
  }

  Uri? _waLink() {
    final digits = _whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    return Uri.https('wa.me', '/$digits', {'text': _body.text.trim()});
  }

  Uri? _igLink() {
    var h = _instagram;
    if (h.isEmpty) return null;
    if (h.startsWith('http')) return Uri.tryParse(h);
    h = h.replaceAll('@', '').trim();
    return h.isEmpty ? null : Uri.https('www.instagram.com', '/$h/');
  }

  Future<void> _send() async {
    final body = _body.text.trim();
    if (body.isEmpty) {
      setState(() => _error = 'The message is empty.');
      return;
    }
    if (_channel == 'email') {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await widget.supabase.reopenEmail(
            widget.venueId, _subject.text.trim(), body, force: _force);
        if (mounted) Navigator.pop(context, true);
      } catch (e) {
        if (!mounted) return;
        final msg = _plain(e);
        setState(() {
          _busy = false;
          _error = msg;
          _askForce = msg.contains('send anyway');
        });
      }
      return;
    }
    if (!_opened) {
      final u = _channel == 'whatsapp' ? _waLink() : _igLink();
      if (u == null) {
        setState(() => _error = _channel == 'whatsapp'
            ? 'This number does not look complete. It needs the country code.'
            : 'This Instagram address does not look right.');
        return;
      }
      if (_channel == 'instagram') {
        // Instagram cannot be opened with the message written: it is
        // copied, to paste into their messages.
        await Clipboard.setData(ClipboardData(text: body));
      }
      launchUrl(u, mode: LaunchMode.externalApplication).catchError((_) => false);
      setState(() {
        _opened = true;
        _openedAt ??= DateTime.now();
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.supabase
          .reopenSent(widget.venueId, _channel, body, at: _openedAt);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _plain(e);
        });
      }
    }
  }

  static String _plain(Object e) =>
      e is PostgrestException ? e.message : '$e';

  Widget _wayChip(String key, String label, String detail) {
    final on = _channel == key;
    return ChoiceChip(
      label: Text(detail.isEmpty ? label : '$label · $detail',
          overflow: TextOverflow.ellipsis),
      selected: on,
      onSelected: _opened || _busy
          ? null
          : (_) => setState(() {
                _channel = key;
                _error = null;
                _askForce = false;
                _fill();
              }),
      selectedColor: Brand.accentTint,
      labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
          color: on ? Brand.red : Brand.ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      showCheckmark: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final asked = c?['asked_at'] == null
        ? null
        : DateTime.tryParse('${c!['asked_at']}')?.toLocal();
    final none = c != null && _channel.isEmpty;
    final button = switch (_channel) {
      'email' => 'Send email',
      'whatsapp' => _opened ? 'I sent it' : 'Open WhatsApp',
      'instagram' => _opened ? 'I sent it' : 'Copy and open Instagram',
      _ => '',
    };
    return AlertDialog(
      title: Text('Is ${widget.name} opening again?'),
      content: SizedBox(
        width: 520,
        child: c == null && _error == null
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator(color: Brand.red)))
            : SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (asked != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                              'Already asked on ${asked.day}/${asked.month} by '
                              '${c?['asked_via'] ?? 'message'}.',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Brand.goldTextDark)),
                        ),
                      if (none)
                        const Text(
                            'We have no email, WhatsApp number or Instagram for '
                            'this space, so there is nobody to ask here.',
                            style: TextStyle(fontSize: 13.5, height: 1.4))
                      else if (c != null) ...[
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (_email.isNotEmpty) _wayChip('email', 'Email', _email),
                          if (_whatsapp.isNotEmpty)
                            _wayChip('whatsapp', 'WhatsApp', _whatsapp),
                          if (_instagram.isNotEmpty)
                            _wayChip('instagram', 'Instagram', ''),
                        ]),
                        const SizedBox(height: 12),
                        if (_channel == 'email') ...[
                          TextField(
                              controller: _subject,
                              enabled: !_busy,
                              decoration: const InputDecoration(
                                  labelText: 'Subject', isDense: true)),
                          const SizedBox(height: 10),
                        ],
                        TextField(
                          controller: _body,
                          enabled: !_busy && !_opened,
                          minLines: 5,
                          maxLines: 12,
                          onChanged: (_) => _edited = true,
                          decoration: const InputDecoration(
                              labelText: 'Message', alignLabelWithHint: true),
                        ),
                        const SizedBox(height: 8),
                        Text(
                            switch (_channel) {
                              'email' =>
                                'Sent from you, answers go to spaces@. An '
                                    'unsubscribe line is added at the end.',
                              'whatsapp' => _opened
                                  ? 'Send it in WhatsApp, then press "I sent it".'
                                  : 'This opens WhatsApp with the message '
                                      'written; nothing goes until you press '
                                      'send there.',
                              _ => _opened
                                  ? 'The message is copied. Paste it into a '
                                      'message to them on Instagram, send it, '
                                      'then press "I sent it".'
                                  : 'This copies the message and opens their '
                                      'Instagram page.',
                            },
                            style: const TextStyle(
                                fontSize: 12, height: 1.4, color: Brand.inkMuted)),
                        if (_askForce)
                          CheckboxListTile(
                            value: _force,
                            onChanged: (x) => setState(() => _force = x == true),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text('Send anyway'),
                          ),
                      ],
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(_error!,
                              style: const TextStyle(color: Brand.red, fontSize: 13)),
                        ),
                    ]),
              ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: Text(_opened ? 'Not sent' : (none ? 'Close' : 'Cancel'))),
        if (button.isNotEmpty)
          FilledButton(
              onPressed: _busy ? null : _send,
              style: FilledButton.styleFrom(backgroundColor: Brand.red),
              child: Text(_busy ? 'One moment' : button)),
      ],
    );
  }
}
