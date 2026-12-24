import 'package:flutter/material.dart';

import '../models/reader_settings.dart';
import 'portal_cloud.dart';
import 'progress_tab.dart';
import 'game_card.dart';

String _fmt(String? iso) {
  if (iso == null) return '-';
  final d = DateTime.parse(iso).toLocal();
  return '${d.day}.${d.month}.${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
}

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

Widget _page(Widget child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: child,
      ),
    );

class ChildPage extends StatefulWidget {
  const ChildPage({super.key, required this.childId});
  final String childId;

  @override
  State<ChildPage> createState() => _ChildPageState();
}

class _ChildPageState extends State<ChildPage> {
  late final Stream<Json?> _stream = PCloud.child(widget.childId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Json?>(
      stream: _stream,
      builder: (context, snap) {
        final child = snap.data;
        if (child == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: snap.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator()
                  : const Text('Çocuk bulunamadı'),
            ),
          );
        }
        return DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: Text(child['nickname'] as String),
              bottom: const TabBar(tabs: [
                Tab(text: 'Okuma'),
                Tab(text: 'Geçmiş'),
                Tab(text: 'Gelişim'),
                Tab(text: 'Ayarlar'),
              ]),
            ),
            body: TabBarView(
              children: [
                _ReadingTab(child: child),
                _HistoryTab(childId: child['id'] as String),
                Column(
                  children: [
                    GameSummaryCard(childId: child['id'] as String),
                    Expanded(child: ProgressTab(childId: child['id'] as String)),
                  ],
                ),
                _SettingsTab(child: child),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =============================================================
// OKUMA SEKMESİ
// =============================================================

class _ReadingTab extends StatefulWidget {
  const _ReadingTab({required this.child});
  final Json child;

  @override
  State<_ReadingTab> createState() => _ReadingTabState();
}

class _ReadingTabState extends State<_ReadingTab> {
  List<Json> _passages = [];
  String? _passageId;
  bool _busy = false;
  late final Stream<List<Json>> _sessions =
      PCloud.sessions(widget.child['id'] as String);

  @override
  void initState() {
    super.initState();
    _loadPassages();
  }

  Future<void> _loadPassages() async {
    final p = await PCloud.passages();
    if (!mounted) return;
    setState(() {
      _passages = p;
      _passageId = p.isNotEmpty ? p.first['id'] as String : null;
    });
  }

  String? get _blocker {
    final c = widget.child;
    if (c['device_uid'] == null) {
      return 'Çocuğun cihazı henüz eşleşmedi. "Ayarlar" sekmesinden kod üret.';
    }
    if (c['consent'] != true) {
      return 'Okuma başlatmak için önce "Ayarlar" sekmesinden onay vermelisin.';
    }
    if (c['calibrated'] != true) {
      return 'Çocuk henüz açılış testini tamamlamadı.';
    }
    return null;
  }

  Future<void> _start() async {
    if (_passageId == null) return;
    setState(() => _busy = true);
    try {
      await PCloud.startSession(widget.child['id'] as String, _passageId!);
    } catch (e) {
      if (mounted) _snack(context, 'Başlatılamadı: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  String _statusText(String s) {
    switch (s) {
      case 'requested':
        return 'Komut gönderildi, çocuğun cihazı bekleniyor...';
      case 'active':
        return 'Okuyor';
      case 'done':
        return 'Tamamlandı';
      case 'cancelled':
        return 'İptal edildi / yarıda kaldı';
      default:
        return s;
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocker = _blocker;
    return _page(ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (blocker != null)
          Card(
            color: Colors.amber.shade100,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(blocker),
            ),
          ),
        const SizedBox(height: 8),
        const Text('Okunacak metin'),
        DropdownButton<String>(
          isExpanded: true,
          value: _passageId,
          items: [
            for (final p in _passages)
              DropdownMenuItem(
                  value: p['id'] as String, child: Text(p['title'] as String)),
          ],
          onChanged: (v) => setState(() => _passageId = v),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: (blocker != null || _busy || _passageId == null)
              ? null
              : _start,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Okumayı başlat'),
        ),
        const Divider(height: 32),
        StreamBuilder<List<Json>>(
          stream: _sessions,
          builder: (context, snap) {
            final list = [...(snap.data ?? <Json>[])];
            if (list.isEmpty) {
              return const Text('Henüz okuma oturumu yok.');
            }
            list.sort((a, b) => (b['requested_at'] as String)
                .compareTo(a['requested_at'] as String));
            final s = list.first;
            final status = s['status'] as String;
            final open = status == 'requested' || status == 'active';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Son oturum: ${_statusText(status)}',
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    if (open)
                      TextButton(
                        onPressed: () =>
                            PCloud.cancelSession(s['id'] as String),
                        child: const Text('İptal et'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _LiveSession(key: ValueKey(s['id']), session: s),
              ],
            );
          },
        ),
      ],
    ));
  }
}

class _LiveSession extends StatefulWidget {
  const _LiveSession({super.key, required this.session});
  final Json session;

  @override
  State<_LiveSession> createState() => _LiveSessionState();
}

class _LiveSessionState extends State<_LiveSession> {
  late final Stream<List<Json>> _events =
      PCloud.events(widget.session['id'] as String);
  late final Future<Json> _passage =
      PCloud.passage(widget.session['passage_id'] as String);

  @override
  Widget build(BuildContext context) {
    final sid = widget.session['id'] as String;
    final active = widget.session['status'] == 'active';

    return FutureBuilder<Json>(
      future: _passage,
      builder: (context, ps) {
        if (!ps.hasData) return const LinearProgressIndicator();
        final words = (ps.data!['body'] as String)
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();

        return StreamBuilder<List<Json>>(
          stream: _events,
          builder: (context, es) {
            final events = es.data ?? <Json>[];
            final ok = <int>{}, skip = <int>{}, hes = <int>{};
            final tts = <int>{};
            var repeats = 0;
            var maxOk = -1;
            for (final e in events) {
              final i = e['word_index'] as int;
              switch (e['event_type']) {
                case 'ok':
                  ok.add(i);
                  if (i > maxOk) maxOk = i;
                  break;
                case 'skip':
                  skip.add(i);
                  break;
                case 'hesitation':
                  hes.add(i);
                  break;
                case 'repeat':
                  repeats++;
                  break;
                case 'tts':
                  tts.add(i);
                  break;
              }
            }
            final next = maxOk + 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(label: Text('Takip edilen: ${ok.length}/${words.length}')),
                    Chip(label: Text('Atlanan/tanınmayan: ${skip.length}')),
                    Chip(label: Text('Tekrar: $repeats')),
                    Chip(label: Text('Duraksama: ${hes.length}')),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: const [
                    _Legend(Colors.green, 'okundu'),
                    _Legend(Colors.red, 'atlandı/tanınmadı'),
                    _Legend(Colors.orange, 'duraksadı'),
                    _Legend(Colors.amber, 'şu an burada'),
                  ],
                ),
                const SizedBox(height: 12),
                if (active)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                        'İpucu: Bir kelimeye tıklarsan çocuğun telefonu o kelimeyi seslendirir.'),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < words.length; i++)
                      InkWell(
                        onTap: active
                            ? () async {
                                await PCloud.requestTts(sid, i);
                                if (context.mounted) {
                                  _snack(context,
                                      'Seslendirme isteği gönderildi: ${words[i]}');
                                }
                              }
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: skip.contains(i)
                                ? Colors.red.shade100
                                : hes.contains(i)
                                    ? Colors.orange.shade100
                                    : (active && i == next)
                                        ? Colors.amber.shade200
                                        : ok.contains(i)
                                            ? Colors.green.shade100
                                            : null,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: tts.contains(i)
                                  ? Colors.blue
                                  : Colors.black12,
                              width: tts.contains(i) ? 2 : 1,
                            ),
                          ),
                          child: Text(words[i],
                              style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: color.withValues(alpha: 0.6)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

// =============================================================
// GEÇMİŞ SEKMESİ
// =============================================================

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.childId});
  final String childId;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  late Future<List<Json>> _future = PCloud.history(widget.childId);

  @override
  Widget build(BuildContext context) {
    return _page(FutureBuilder<List<Json>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => setState(
                    () => _future = PCloud.history(widget.childId)),
                icon: const Icon(Icons.refresh),
                label: const Text('Yenile'),
              ),
            ),
            if (rows.isEmpty) const Text('Henüz kayıtlı oturum yok.'),
            for (final s in rows) _SessionTile(session: s),
          ],
        );
      },
    ));
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});
  final Json session;

  @override
  Widget build(BuildContext context) {
    final title = (session['passages'] is Map)
        ? (session['passages'] as Map)['title'] as String? ?? 'Metin'
        : 'Metin';
    final dur = (session['duration_ms'] as int? ?? 0) / 1000;
    return Card(
      child: ExpansionTile(
        title: Text('$title  •  ${_fmt(session['requested_at'] as String?)}'),
        subtitle: Text(
            '${session['status']}  •  ${dur.toStringAsFixed(1)} sn  •  ${session['words_read']} kelime'),
        children: [_SessionDetail(session: session)],
      ),
    );
  }
}

class _SessionDetail extends StatelessWidget {
  const _SessionDetail({required this.session});
  final Json session;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Json>>(
      future: PCloud.sessionEvents(session['id'] as String),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
              padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        }
        final ev = snap.data!;
        int count(String t) => ev.where((e) => e['event_type'] == t).length;

        // Takılınan/atlanan kelimeler
        final trouble = <String, int>{};
        for (final e in ev) {
          final t = e['event_type'];
          if (t == 'skip' || t == 'hesitation') {
            final w = e['expected_word'] as String;
            trouble[w] = (trouble[w] ?? 0) + 1;
          }
        }
        final top = trouble.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final minutes = (session['duration_ms'] as int? ?? 0) / 60000;
        final wpm = minutes > 0
            ? ((session['words_read'] as int? ?? 0) / minutes).round()
            : 0;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  Chip(label: Text('Okunan: ${count('ok')}')),
                  Chip(label: Text('Atlanan/tanınmayan: ${count('skip')}')),
                  Chip(label: Text('Tekrar: ${count('repeat')}')),
                  Chip(label: Text('Duraksama: ${count('hesitation')}')),
                  Chip(label: Text('Seslendirme: ${count('tts')}')),
                  Chip(label: Text('Hız: $wpm kelime/dk')),
                ],
              ),
              const SizedBox(height: 8),
              if (top.isEmpty)
                const Text('Takılınan kelime yok.')
              else ...[
                const Text('Takılınan / atlanan kelimeler:'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in top.take(8))
                      Chip(label: Text('${t.key} (${t.value})')),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// =============================================================
// AYARLAR SEKMESİ
// =============================================================

class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.child});
  final Json child;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late String _font;
  late int _preset;
  late double _size, _letter, _word, _line;
  late bool _showLine, _focus;
  String? _code;
  bool _saving = false;

  String get _id => widget.child['id'] as String;

  @override
  void initState() {
    super.initState();
    final raw = widget.child['settings'];
    final m = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final f = m['fontName'];
    _font = (f is String && fontChoices.containsKey(f)) ? f : 'Varsayılan';
    _preset = (m['presetIndex'] as num?)?.toInt() ?? 1;
    _size = (m['fontSize'] as num?)?.toDouble() ?? 28;
    _letter = (m['letterSpacing'] as num?)?.toDouble() ?? 1.5;
    _word = (m['wordSpacing'] as num?)?.toDouble() ?? 14;
    _line = (m['lineHeight'] as num?)?.toDouble() ?? 1.9;
    _showLine = m['showLine'] as bool? ?? true;
    _focus = m['focusMode'] as bool? ?? false;
  }

  Future<void> _genCode() async {
    try {
      final c = await PCloud.pairCode(_id);
      if (mounted) setState(() => _code = c);
    } catch (e) {
      if (mounted) _snack(context, 'Kod üretilemedi: $e');
    }
  }

  Future<void> _toggleConsent(bool v) async {
    if (v) {
      final ok = await _askConsent();
      if (ok != true) return;
    }
    await PCloud.setConsent(_id, v);
  }

  Future<bool?> _askConsent() {
    var agreed = false;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Çocuğunuz adına onay'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bu uygulama, çocuğunuzun okuma verilerini (okunan, atlanan ve '
                  'tekrarlanan kelimeler, duraksama ve süre bilgisi) hizmeti '
                  'sunmak ve size raporlamak için işler.\n\n'
                  '• Ses kaydı saklanmaz ve sunucuya gönderilmez; ses yalnızca '
                  'cihazda anlık olarak işlenir.\n'
                  '• Veriler yalnızca sizin hesabınızda görünür.\n'
                  '• Onayı istediğiniz zaman geri alabilirsiniz; geri aldığınızda '
                  'çocuğun cihazı veri göndermeyi durdurur.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: agreed,
                  onChanged: (v) => setD(() => agreed = v ?? false),
                  title: const Text(
                      'Okudum, çocuğum adına onay veriyorum.'),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: agreed ? () => Navigator.pop(ctx, true) : null,
                child: const Text('Onayla')),
          ],
        ),
      ),
    );
  }

  Future<void> _saveSettings() async {
    setState(() => _saving = true);
    try {
      await PCloud.updateChild(_id, {
        'settings': {
          'fontName': _font,
          'presetIndex': _preset,
          'fontSize': _size,
          'letterSpacing': _letter,
          'wordSpacing': _word,
          'lineHeight': _line,
          'showLine': _showLine,
          'focusMode': _focus,
        },
      });
      if (mounted) _snack(context, 'Ayarlar kaydedildi');
    } catch (e) {
      if (mounted) _snack(context, 'Kaydedilemedi: $e');
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _slider(String label, double v, double min, double max,
      ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${v.toStringAsFixed(1)}'),
        Slider(value: v, min: min, max: max, onChanged: onChanged),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.child;
    final preset = colorPresets[_preset];
    return _page(ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // --- Eşleştirme ---
        Text('Cihaz eşleştirme',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(c['device_uid'] != null
            ? 'Çocuğun cihazı eşleşti ✅'
            : 'Henüz eşleşmedi. Kod üretip çocuğun uygulamasına yaz.'),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _genCode,
          child: Text(c['device_uid'] != null
              ? 'Yeni cihazla eşleştirmek için kod üret'
              : 'Eşleştirme kodu üret'),
        ),
        if (_code != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Kod: $_code   (15 dakika geçerli)',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(letterSpacing: 4)),
          ),
        const Divider(height: 32),

        // --- İzinler ---
        Text('İzinler', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Veri toplama onayı'),
          subtitle: const Text(
              'Kapalıyken çocuğun uygulaması çalışmaz ve veri gönderemez.'),
          value: c['consent'] == true,
          onChanged: _toggleConsent,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Çocuk kelimeye dokunarak seslendirebilsin'),
          subtitle: const Text(
              'Kapalıyken seslendirmeyi sadece sen "Okuma" sekmesinden başlatırsın.'),
          value: c['tts_enabled'] == true,
          onChanged: (v) => PCloud.updateChild(_id, {'tts_enabled': v}),
        ),
                SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Çocuk kamerayla metin tarayabilsin'),
          subtitle: const Text(
              'Fotoğraf ve taranan metin kaydedilmez; cihazda işlenir ve okuma bitince silinir. Tarama oturumları bu portalda görünmez.'),
          value: c['scan_enabled'] == true,
          onChanged: (v) => PCloud.updateChild(_id, {'scan_enabled': v}),
        ),
        const Divider(height: 32),

        // --- Görünüm ---
        Text('Okuma görünümü',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: preset.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black26),
          ),
          child: Text(
            'Ali topu attı. Ayşe topu tuttu.',
            style: TextStyle(
              fontFamily: fontChoices[_font],
              fontSize: _size,
              letterSpacing: _letter,
              wordSpacing: _word,
              height: _line,
              color: preset.text,
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text('Yazı tipi'),
        DropdownButton<String>(
          isExpanded: true,
          value: _font,
          items: fontChoices.keys
              .map((k) => DropdownMenuItem(value: k, child: Text(k)))
              .toList(),
          onChanged: (v) => setState(() => _font = v ?? _font),
        ),
        _slider('Yazı boyutu', _size, 18, 44, (v) => setState(() => _size = v)),
        _slider('Harf aralığı', _letter, 0, 4,
            (v) => setState(() => _letter = v)),
        _slider('Kelime aralığı', _word, 4, 30,
            (v) => setState(() => _word = v)),
        _slider('Satır yüksekliği', _line, 1.2, 2.6,
            (v) => setState(() => _line = v)),
        const Text('Renk teması'),
        Wrap(
          spacing: 8,
          children: [
            for (var i = 0; i < colorPresets.length; i++)
              ChoiceChip(
                label: Text(colorPresets[i].name),
                selected: _preset == i,
                onSelected: (_) => setState(() => _preset = i),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Okuma çizgisi'),
          value: _showLine,
          onChanged: (v) => setState(() => _showLine = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Odak penceresi (3 satır)'),
          value: _focus,
          onChanged: (v) => setState(() => _focus = v),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _saving ? null : _saveSettings,
          child: Text(_saving ? 'Kaydediliyor...' : 'Ayarları kaydet'),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () async {
            await PCloud.updateChild(_id, {'calibrated': false});
            if (context.mounted) {
              _snack(context,
                  'Çocuğun uygulaması açılış testini yeniden gösterecek.');
            }
          },
          child: const Text('Açılış testini yeniden yaptır'),
        ),
      ],
    ));
  }
}