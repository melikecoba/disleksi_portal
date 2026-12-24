import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

// Sütun adların farklıysa sadece bu ikisini değiştir.
const kDateField = 'started_at';
const kWordsField = 'words_read';

class BadgeInfo {
  final String emoji, title, desc;
  final bool earned;
  const BadgeInfo(this.emoji, this.title, this.desc, this.earned);
}

class GameStats {
  final int streak, bestStreak, sessions, words;
  final List<BadgeInfo> badges;
  const GameStats(this.streak, this.bestStreak, this.sessions, this.words, this.badges);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

GameStats computeStats(List<Map<String, dynamic>> sessions) {
  final days = <DateTime>{};
  var words = 0;
  for (final s in sessions) {
    final raw = s[kDateField];
    if (raw != null) days.add(_day(DateTime.parse(raw.toString()).toLocal()));
    final w = s[kWordsField];
    if (w is num) words += w.toInt();
  }

  // Güncel seri: bugün okuduysa bugünden, okumadıysa dünden geriye say.
  var cur = _day(DateTime.now());
  if (!days.contains(cur)) cur = DateTime(cur.year, cur.month, cur.day - 1);
  var streak = 0;
  while (days.contains(cur)) {
    streak++;
    cur = DateTime(cur.year, cur.month, cur.day - 1);
  }

  // En uzun seri
  final sorted = days.toList()..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in sorted) {
    run = (prev != null && d == DateTime(prev.year, prev.month, prev.day + 1))
        ? run + 1
        : 1;
    best = max(best, run);
    prev = d;
  }

  final n = sessions.length;
  final badges = [
    BadgeInfo('🌱', 'İlk okuma', 'İlk metnini bitirdin', n >= 1),
    BadgeInfo('📚', '5 okuma', '5 metin bitirdin', n >= 5),
    BadgeInfo('🏅', '10 okuma', '10 metin bitirdin', n >= 10),
    BadgeInfo('🔥', '3 gün seri', 'Üst üste 3 gün okudun', best >= 3),
    BadgeInfo('⚡', '7 gün seri', 'Üst üste 7 gün okudun', best >= 7),
    BadgeInfo('✏️', '100 kelime', 'Toplam 100 kelime okudun', words >= 100),
    BadgeInfo('🚀', '500 kelime', 'Toplam 500 kelime okudun', words >= 500),
  ];
  return GameStats(streak, best, n, words, badges);
}

final _db = Supabase.instance.client;

Future<List<Map<String, dynamic>>> _doneSessions(String childId) async {
  final rows = await _db
      .from('reading_sessions')
      .select()
      .eq('child_id', childId)
      .eq('status', 'done');
  return List<Map<String, dynamic>>.from(rows as List);
}

Future<GameStats> fetchStats(String childId) async =>
    computeStats(await _doneSessions(childId));

/// Çocuğun daha önce okuduğu metinlerden eşleştirme oyunu kelimeleri.
Future<List<String>> fetchGameWords(String childId, {int count = 4}) async {
  const fallback = ['dede', 'baba', 'bal', 'balon', 'kuş', 'top', 'kedi', 'yağmur'];
  final pool = <String>{};
  try {
    final ids = (await _doneSessions(childId))
        .map((s) => s['passage_id'])
        .where((e) => e != null)
        .toSet()
        .toList();
    if (ids.isNotEmpty) {
      final rows = await _db.from('passages').select('body').inFilter('id', ids);
      for (final r in rows as List) {
        for (final w in (r['body'] as String).split(RegExp(r'\s+'))) {
          final clean = w
              .replaceAll(RegExp(r'[^A-Za-zÇĞİÖŞÜçğıöşü]'), '')
              .toLowerCase();
          if (clean.length >= 3 && clean.length <= 7) pool.add(clean);
        }
      }
    }
  } catch (_) {}
  final list = pool.toList()..shuffle();
  for (final f in (List.of(fallback)..shuffle())) {
    if (list.length >= count) break;
    if (!list.contains(f)) list.add(f);
  }
  return list.take(count).toList();
}