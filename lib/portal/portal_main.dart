import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'child_page.dart';
import 'portal_cloud.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? err;
  try {
    await PCloud.init();
  } catch (e) {
    err = '$e';
  }
  runApp(PortalApp(error: err));
}

class PortalApp extends StatelessWidget {
  const PortalApp({super.key, this.error});
  final String? error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ebeveyn Portalı',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: error != null
          ? Scaffold(body: Center(child: Text('Başlatılamadı: $error')))
          : const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: PCloud.authChanges,
      builder: (context, snap) {
        final session = snap.data?.session ?? PCloud.session;
        if (session == null) return const LoginPage();
        return const ChildrenPage();
      },
    );
  }
}

// ---------------- Giriş ----------------

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  Future<void> _run(Future<void> Function() action, {String? okMessage}) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await action();
      if (okMessage != null) _info = okMessage;
    } on AuthException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('📖', style: TextStyle(fontSize: 56)),
                const SizedBox(height: 8),
                Text('Ebeveyn Portalı',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'E-posta', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Şifre', border: OutlineInputBorder()),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.red)),
                  ),
                if (_info != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_info!),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() => PCloud.signIn(
                            _email.text.trim(), _pass.text)),
                    child: const Text('Giriş yap'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                              () => PCloud.signUp(
                                  _email.text.trim(), _pass.text),
                              okMessage:
                                  'Kayıt oluşturuldu. E-posta onayı açıksa önce e-postandaki bağlantıya tıkla, sonra giriş yap.',
                            ),
                    child: const Text('Kayıt ol'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Çocuk listesi ----------------

class ChildrenPage extends StatefulWidget {
  const ChildrenPage({super.key});

  @override
  State<ChildrenPage> createState() => _ChildrenPageState();
}

class _ChildrenPageState extends State<ChildrenPage> {
  late final Stream<List<Json>> _stream = PCloud.children();

  Future<void> _add() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çocuk ekle'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Takma ad',
            helperText: 'Gerçek ad yerine takma ad kullanmanı öneririz',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Ekle')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) await PCloud.addChild(name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ebeveyn Portalı'),
        actions: [
          Center(child: Text(PCloud.email ?? '')),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Çıkış',
            onPressed: PCloud.signOut,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Çocuk ekle'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: StreamBuilder<List<Json>>(
            stream: _stream,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snap.data!;
              if (rows.isEmpty) {
                return const Center(
                    child: Text('Henüz çocuk eklemedin. Sağ alttan ekle.'));
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final c in rows)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                            child: Text((c['nickname'] as String)[0])),
                        title: Text(c['nickname'] as String),
                        subtitle: Text(
                          'Cihaz: ${c['device_uid'] != null ? 'eşleşti' : 'eşleşmedi'}'
                          '  •  Onay: ${c['consent'] == true ? 'var' : 'yok'}'
                          '  •  Test: ${c['calibrated'] == true ? 'yapıldı' : 'yapılmadı'}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ChildPage(childId: c['id'] as String),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}