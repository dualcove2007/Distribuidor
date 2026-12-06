import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'db.dart';
import 'home.dart';
import 'sync.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  await Local.init();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Distribuidor',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const Root(),
      );
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool get _listo => Supabase.instance.client.auth.currentSession != null && Local.distId.isNotEmpty;
  @override
  Widget build(BuildContext context) => _listo
      ? Home(onLogout: () async {
          await Supabase.instance.client.auth.signOut();
          setState(() {});
        })
      : Login(onOk: () => setState(() {}));
}

class Login extends StatefulWidget {
  final VoidCallback onOk;
  const Login({super.key, required this.onOk});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController(), nombre = TextEditingController(),
      miNombre = TextEditingController(), codigo = TextEditingController();
  bool cargando = false, ocultar = true, registro = false;
  String? error;

  Future<void> _go() async {
    setState(() { cargando = true; error = null; });
    try {
      final sb = Supabase.instance.client;
      if (registro) {
        final cod = codigo.text.trim().toUpperCase();
        if (cod.isNotEmpty) {
          final d = await sb.rpc('validar_invitacion', params: {'p_codigo': cod});
          if (d == null) throw 'Código de invitación inválido o vencido';
        }
        await sb.auth.signUp(email: email.text.trim(), password: pass.text, data: {
          'nombre': miNombre.text.trim(),
          if (cod.isNotEmpty)
            'codigo_invitacion': cod
          else
            'distribuidora': nombre.text.trim().isEmpty ? 'Mi distribuidora' : nombre.text.trim(),
        });
      } else {
        await sb.auth.signInWithPassword(email: email.text.trim(), password: pass.text);
      }
      if (sb.auth.currentSession == null) throw 'Confirma tu correo y vuelve a entrar';
      final perfil = await sb.from('perfiles').select('distribuidora_id').single();
      final nueva = perfil['distribuidora_id'] as String;
      if (Local.distId.isNotEmpty && Local.distId != nueva) await Local.reset();
      Local.distId = nueva;
      await Local.setMeta('dist', nueva);
      await Sync.run();
      widget.onOk();
    } catch (e) {
      setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: kGradiente),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(45)),
                    child: const Icon(Icons.local_shipping_rounded, size: 52, color: Colors.white),
                  ),
                  const SizedBox(height: 14),
                  const Text('Distribuidor', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Pedidos, rutas y cartera, incluso sin señal',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withAlpha(220))),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [BoxShadow(color: Colors.black.withAlpha(50), blurRadius: 30, offset: const Offset(0, 14))],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(registro ? 'Crear cuenta' : 'Bienvenido',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 16),
                      if (registro) ...[
                        TextField(
                          controller: codigo,
                          textCapitalization: TextCapitalization.characters,
                          onChanged: (_) => setState(() {}),
                          decoration: deco('Código de invitación (opcional)', Icons.vpn_key_outlined),
                        ),
                        const SizedBox(height: 12),
                        if (codigo.text.trim().isEmpty) ...[
                          TextField(controller: nombre, decoration: deco('Nombre de la distribuidora', Icons.storefront_outlined)),
                          const SizedBox(height: 12),
                        ],
                        TextField(controller: miNombre, decoration: deco('Tu nombre', Icons.person_outline)),
                        const SizedBox(height: 12),
                      ],
                      TextField(controller: email, keyboardType: TextInputType.emailAddress,
                          decoration: deco('Correo', Icons.mail_outline)),
                      const SizedBox(height: 12),
                      TextField(
                        controller: pass,
                        obscureText: ocultar,
                        onSubmitted: (_) => _go(),
                        decoration: deco('Contraseña', Icons.lock_outline,
                            suffix: IconButton(
                              tooltip: ocultar ? 'Mostrar contraseña' : 'Ocultar contraseña',
                              icon: Icon(ocultar ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              onPressed: () => setState(() => ocultar = !ocultar),
                            )),
                      ),
                      if (error != null)
                        Container(
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: kRojo.withAlpha(25), borderRadius: BorderRadius.circular(12)),
                          child: Text(error!, style: const TextStyle(color: kRojo)),
                        ),
                      const SizedBox(height: 18),
                      if (cargando)
                        const Center(child: CircularProgressIndicator())
                      else
                        FilledButton(onPressed: _go, child: Text(registro ? 'Crear cuenta' : 'Entrar')),
                      TextButton(
                        onPressed: () => setState(() { registro = !registro; error = null; }),
                        child: Text(registro ? 'Ya tengo cuenta · Entrar' : '¿Primera vez? Crear cuenta'),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Text('El primer inicio de sesión requiere internet.',
                      style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
