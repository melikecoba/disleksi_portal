import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

typedef Json = Map<String, dynamic>;

/// Ebeveyn portalının Supabase işlemleri.
class PCloud {
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabaseAnonKey);
    _ready = true;
  }

  static SupabaseClient get c => Supabase.instance.client;
  static String get uid => c.auth.currentUser!.id;
  static String? get email => c.auth.currentUser?.email;
  static Stream<AuthState> get authChanges => c.auth.onAuthStateChange;
  static Session? get session => c.auth.currentSession;

  // ---- Hesap ----
  static Future<void> signIn(String email, String pass) async {
    await c.auth.signInWithPassword(email: email, password: pass);
  }

  static Future<void> signUp(String email, String pass) async {
    await c.auth.signUp(email: email, password: pass);
  }

  static Future<void> signOut() => c.auth.signOut();

  // ---- Çocuklar ----
  static Stream<List<Json>> children() =>
      c.from('children').stream(primaryKey: ['id']).eq('parent_id', uid);

  static Stream<Json?> child(String id) => c
      .from('children')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((r) => r.isEmpty ? null : r.first);

  static Future<void> addChild(String nickname) async {
    await c.from('children').insert({'parent_id': uid, 'nickname': nickname});
  }

  static Future<void> updateChild(String id, Json values) async {
    await c.from('children').update(values).eq('id', id);
  }

  static Future<void> setConsent(String id, bool v) => updateChild(id, {
        'consent': v,
        'consent_at': v ? DateTime.now().toUtc().toIso8601String() : null,
      });

  static Future<String> pairCode(String childId) async {
    final r = await c.rpc('create_pair_code', params: {'p_child': childId});
    return r as String;
  }

  // ---- Metinler ve oturumlar ----
  static Future<List<Json>> passages() async =>
      List<Json>.from(await c.from('passages').select().order('created_at'));

  static Future<Json> passage(String id) async =>
      await c.from('passages').select().eq('id', id).single();

  /// Önceki bekleyen komutları iptal eder, yenisini oluşturur.
  static Future<void> startSession(String childId, String passageId) async {
    await c
        .from('reading_sessions')
        .update({'status': 'cancelled'})
        .eq('child_id', childId)
        .eq('status', 'requested');
    await c
        .from('reading_sessions')
        .insert({'child_id': childId, 'passage_id': passageId});
  }

  static Future<void> cancelSession(String sessionId) async {
    await c
        .from('reading_sessions')
        .update({'status': 'cancelled'})
        .eq('id', sessionId)
        .neq('status', 'done');
  }

  static Stream<List<Json>> sessions(String childId) => c
      .from('reading_sessions')
      .stream(primaryKey: ['id']).eq('child_id', childId);

  static Stream<List<Json>> events(String sessionId) => c
      .from('word_events')
      .stream(primaryKey: ['id']).eq('session_id', sessionId);

  static Future<List<Json>> sessionEvents(String sessionId) async =>
      List<Json>.from(
          await c.from('word_events').select().eq('session_id', sessionId));

  static Future<List<Json>> history(String childId) async => List<Json>.from(
      await c
          .from('reading_sessions')
          .select('*, passages(title)')
          .eq('child_id', childId)
          .order('requested_at', ascending: false));

  static Future<void> requestTts(String sessionId, int wordIndex) async {
    await c
        .from('tts_requests')
        .insert({'session_id': sessionId, 'word_index': wordIndex});
  }
}