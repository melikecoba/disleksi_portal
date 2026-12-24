import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'portal_cloud.dart';

class _Stats {
  _Stats({
    required this.wpm,
    required this.skipPct,
    required this.trouble,
    required this.confusions,
  });
  final List<double> wpm; // oturum sırasına göre (eskiden yeniye)
  final List<double> skipPct;
  final Map<String, int> trouble;
  final Map<String, int> confusions;
  bool get isEmpty => wpm.isEmpty;
}

const _confusablePairs = {'bd', 'db', 'pq', 'qp', 'bp', 'pb', 'mn', 'nm'};

String _norm(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-zçğıöşü]'), '');

class ProgressTab extends StatefulWidget {
  const ProgressTab({super.key, required this.childId});
  final String childId;

  @override
  State<ProgressTab> createState() => _ProgressTabState();
}

class _ProgressTabState extends State<ProgressTab> {
  late Future<_Stats> _future = _load();

  Future<_Stats> _load() async {
    final sessions = await PCloud.history(widget.childId); // yeniden eskiye
    final done = sessions
        .where((s) =>
            s['status'] == 'done' && (s['duration_ms'] as int? ?? 0) > 0)
        .toList()
        .reversed
        .toList(); // eskiden yeniye
    if (done.isEmpty) {
      return _Stats(wpm: [], skipPct: [], trouble: {}, confusions: {});
    }

    final ids = done.map((s) => s['id'] as String).toList();
    final ev = List<Json>.from(
        await PCloud.c.from('word_events').select().inFilter('session_id', ids));

    final bySession = <String, List<Json>>{};
    for (final e in ev) {
      bySession.putIfAbsent(e['session_id'] as String, () => []).add(e);
    }

    final wpm = <double>[];
    final skipPct = <double>[];
    final trouble = <String, int>{};
    final confusions = <String, int>{};

    for (final s in done) {
      final events = bySession[s['id']] ?? <Json>[];
      final minutes = (s['duration_ms'] as int) / 60000;
      wpm.add((s['words_read'] as int? ?? 0) / minutes);

      var ok = 0, skip = 0;
      for (final e in events) {
        final type = e['event_type'];
        final expected = e['expected_word'] as String;
        if (type == 'ok') {
          ok++;
          final heard = e['heard_word'] as String?;
          if (heard != null) _checkConfusion(expected, heard, confusions);
        } else if (type == 'skip') {
          skip++;
        }
        if (type == 'skip' || type == 'hesitation') {
          final w = _norm(expected);
          if (w.isNotEmpty) trouble[w] = (trouble[w] ?? 0) + 1;
        }
      }
      skipPct.add(ok + skip == 0 ? 0 : skip * 100 / (ok + skip));
    }
    return _Stats(
        wpm: wpm, skipPct: skipPct, trouble: trouble, confusions: confusions);
  }

  /// Beklenen ve duyulan kelime tek bir harfte (b-d, p-q gibi) ayrışıyorsa sayar.
  void _checkConfusion(String expected, String heard, Map<String, int> out) {
    final e = _norm(expected), h = _norm(heard);
    if (e.length != h.length || e == h) return;
    var diffs = 0, at = -1;
    for (var i = 0; i < e.length; i++) {
      if (e[i] != h[i]) {
        diffs++;
        at = i;
      }
    }
    if (diffs != 1) return;
    if (!_confusablePairs.contains('${e[at]}${h[at]}')) return;
    final key = '${e[at]} → ${h[at]}';
    out[key] = (out[key] ?? 0) + 1;
  }

  Widget _line(String title, List<double> values, String unit, Color color) {
    final spots = [
      for (var i = 0; i < values.length; i++)
        FlSpot((i + 1).toDouble(), values[i]),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  gridData: FlGridData(show: true),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles:
                        AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles:
                        AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: false,
                      color: color,
                      barWidth: 3,
                      dotData: FlDotData(show: true),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text('Yatay eksen: oturum sırası  •  Dikey eksen: $unit',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: FutureBuilder<_Stats>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Veri alınamadı: ${snap.error}'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final st = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _future = _load()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Yenile'),
                  ),
                ),
                if (st.isEmpty)
                  const Text(
                      'Henüz tamamlanmış okuma oturumu yok. Çocuk bir metni sonuna kadar okuyunca grafikler burada görünür.')
                else ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      Chip(label: Text('Oturum sayısı: ${st.wpm.length}')),
                      Chip(
                          label: Text(
                              'Son hız: ${st.wpm.last.round()} kelime/dk')),
                      Chip(
                          label: Text(
                              'Son atlama oranı: %${st.skipPct.last.toStringAsFixed(0)}')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _line('Okuma hızı', st.wpm, 'kelime/dakika', Colors.indigo),
                  _line('Atlanan/tanınmayan kelime oranı', st.skipPct,
                      'yüzde', Colors.redAccent),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('En çok takılınan kelimeler',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          if (st.trouble.isEmpty)
                            const Text('Takılınan kelime yok.')
                          else
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final t in (st.trouble.entries.toList()
                                      ..sort((a, b) =>
                                          b.value.compareTo(a.value)))
                                    .take(12))
                                  Chip(label: Text('${t.key} (${t.value})')),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Harf karışıklığı (b-d, p-q, b-p, m-n)',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          if (st.confusions.isEmpty)
                            const Text(
                                'Karışıklık tespit edilmedi. Not: Kısıtlı tanıma modunda duyulan kelime hep metindeki kelimeye zorlandığı için bu analiz sınırlı çalışır.')
                          else
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final c in st.confusions.entries)
                                  Chip(label: Text('${c.key} (${c.value})')),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}