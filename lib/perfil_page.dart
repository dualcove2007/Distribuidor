import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'db.dart';
import 'theme.dart';

class PerfilPage extends StatefulWidget {
  final VoidCallback onLogout;
  const PerfilPage({super.key, required this.onLogout});
  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  SupabaseClient get _sb => Supabase.instance.client;
  Map<String, dynamic>? perfil; // nombre, correo, rol, distribuidora
  List<Map<String, dynamic>> equipo = [];
  bool cargando = true, offline = false, generando = false;
  String? codigo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final u = _sb.auth.currentUser;
    if (u == null) return;
    try {
      final p = await _sb.from('perfiles').select('nombre, rol, distribuidoras(nombre)').eq('user_id', u.id).single();
      final datos = <String, dynamic>{
        'nombre': p['nombre'],
        'correo': u.email,
        'rol': p['rol'],
        'distribuidora': (p['distribuidoras'] as Map?)?['nombre'],
      };
      await Local.setMeta('perfil_${u.id}', jsonEncode(datos));
      final eq = await _sb.from('perfiles').select('user_id, nombre, rol');
      if (!mounted) return;
      setState(() {
        perfil = datos;
        equipo = List<Map<String, dynamic>>.from(eq);
        offline = false;
        cargando = false;
      });
    } catch (_) {
      final c = await Local.getMeta('perfil_${u.id}');
      if (!mounted) return;
      setState(() {
        if (c != null) perfil = jsonDecode(c) as Map<String, dynamic>;
        offline = true;
        cargando = false;
      });
    }
  }

  Future<void> _invitar() async {
    setState(() => generando = true);
    try {
      final c = await _sb.rpc('crear_invitacion') as String;
      if (mounted) setState(() => codigo = c);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo generar el código. Revisa tu conexión.')));
      }
    } finally {
      if (mounted) setState(() => generando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = perfil;
    final nombre = '${p?['nombre'] ?? ''}';
    final esDueno = p?['rol'] == 'propietario';
    final miId = _sb.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil', style: TextStyle(fontWeight: FontWeight.w800))),
      body: cargando
          ? const Center(child: CircularProgressIndicator())
          : p == null
              ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('Conéctate a internet para cargar tu perfil.')))
              : ListView(padding: const EdgeInsets.only(bottom: 30), children: [
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      width: 84, height: 84, alignment: Alignment.center,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: kGradiente),
                      child: Text(nombre.isEmpty ? '?' : nombre[0].toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(child: Text(nombre, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                  if (offline)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Center(child: Text('Sin conexión · datos guardados', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12))),
                    ),
                  const SizedBox(height: 14),
                  _fila(Icons.mail_outline, 'Correo', '${p['correo'] ?? ''}'),
                  _fila(Icons.badge_outlined, 'Rol', esDueno ? 'Propietario' : 'Ayudante'),
                  _fila(Icons.storefront_outlined, 'Distribuidora', '${p['distribuidora'] ?? ''}'),
                  if (equipo.isNotEmpty) ...[
                    seccion(context, 'Equipo'),
                    for (final m in equipo)
                      _fila(m['rol'] == 'propietario' ? Icons.workspace_premium_outlined : Icons.person_outline,
                          m['rol'] == 'propietario' ? 'Propietario' : 'Ayudante',
                          '${m['nombre'] ?? ''}${m['user_id'] == miId ? ' (tú)' : ''}'),
                  ],
                  if (esDueno) ...[
                    seccion(context, 'Invitar a un ayudante'),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text('Genera un código de un solo uso (vence en 7 días). El ayudante lo escribe al crear su cuenta.',
                          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                    ),
                    if (codigo != null)
                      Tarjeta(
                        onTap: () async {
                          await Clipboard.setData(ClipboardData(text: codigo!));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Código copiado')));
                          }
                        },
                        child: Row(children: [
                          Expanded(
                            child: Text(codigo!,
                                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4)),
                          ),
                          const Icon(Icons.copy_rounded),
                        ]),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: FilledButton.icon(
                        onPressed: generando ? null : _invitar,
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: Text(codigo == null ? 'Generar código' : 'Generar otro código'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onLogout();
                      },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Cerrar sesión'),
                    ),
                  ),
                ]),
    );
  }

  Widget _fila(IconData i, String etiqueta, String valor) => Tarjeta(
        child: Row(children: [
          Icon(i, color: kVerde),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(etiqueta, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
              Text(valor, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
          ),
        ]),
      );
}
