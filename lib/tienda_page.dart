import 'package:flutter/material.dart';
import 'db.dart';
import 'pedido_page.dart';
import 'sync.dart';
import 'theme.dart';
import 'ui.dart';

class TiendaPage extends StatelessWidget {
  final String id;
  const TiendaPage({super.key, required this.id});

  Future<Map<String, dynamic>> _load() async => {
        't': (await Local.db.query('tiendas', where: 'id=?', whereArgs: [id])).first,
        'saldo': await Local.saldo(id),
        'movs': await Local.db.query('movimientos_cartera', where: 'tienda_id=?', whereArgs: [id], orderBy: 'fecha DESC'),
        'peds': await Local.db.rawQuery('''SELECT p.*, COALESCE((SELECT SUM(cantidad*precio) FROM detalle_pedido d
            WHERE d.pedido_id=p.id),0) total FROM pedidos p WHERE p.tienda_id=? ORDER BY p.fecha DESC''', [id]),
      };

  Future<void> _abono(BuildContext context) async {
    final r = await formDialog(context, 'Registrar abono', {'Valor': ''}, numeric: {'Valor'});
    final v = num0(r?['Valor']);
    if (v <= 0) return;
    await Local.save('movimientos_cartera', {'tienda_id': id, 'tipo': 'pago', 'valor': v,
      'fecha': DateTime.now().toUtc().toIso8601String(), 'referencia': 'abono'});
    Sync.run();
  }

  Future<void> _editar(BuildContext context, Map<String, Object?> t) async {
    final r = await formDialog(context, 'Editar tienda', {'Nombre': '${t['nombre']}', 'Contacto': '${t['contacto'] ?? ''}',
      'Dirección / referencia': '${t['direccion'] ?? ''}'});
    if (r == null || r['Nombre']!.isEmpty) return;
    final m = Map<String, Object?>.of(t);
    m['nombre'] = r['Nombre']; m['contacto'] = r['Contacto']; m['direccion'] = r['Dirección / referencia'];
    m['version'] = ((t['version'] as int?) ?? 1) + 1;
    await Local.save('tiendas', m);
    Sync.run();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Q<Map<String, dynamic>>(_load, (c, d) {
          final t = d['t'] as Map<String, Object?>;
          final saldo = d['saldo'] as double;
          final peds = (d['peds'] as List).cast<Map<String, Object?>>();
          final movs = (d['movs'] as List).cast<Map<String, Object?>>();
          final hint = Theme.of(c).hintColor;
          return Column(children: [
            Cabecera(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  botonCab(Icons.arrow_back_rounded, () => Navigator.pop(c)),
                  const Spacer(),
                  botonCab(Icons.edit_outlined, () => _editar(c, t)),
                ]),
                const SizedBox(height: 10),
                Text('${t['nombre']}', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                if ('${t['contacto'] ?? ''}'.isNotEmpty || '${t['direccion'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text([if ('${t['contacto'] ?? ''}'.isNotEmpty) '${t['contacto']}', if ('${t['direccion'] ?? ''}'.isNotEmpty) '${t['direccion']}'].join(' · '),
                        style: TextStyle(color: Colors.white.withAlpha(215))),
                  ),
                const SizedBox(height: 16),
                Text(saldo > 0 ? 'Saldo pendiente' : 'Saldo', style: TextStyle(color: Colors.white.withAlpha(210))),
                Text(money(saldo), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.only(top: 14, bottom: 30), children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.add_shopping_cart_rounded),
                        label: const Text('Nuevo pedido'),
                        onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => NuevoPedidoPage(tiendaId: id))),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.payments_rounded),
                        label: const Text('Abono'),
                        onPressed: () => _abono(c),
                      ),
                    ),
                  ]),
                ),
                seccion(c, 'Pedidos'),
                if (peds.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6), child: Text('Sin pedidos todavía', style: TextStyle(color: hint))),
                for (final p in peds)
                  Tarjeta(
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => PedidoPage(id: p['id'] as String))),
                    child: Row(children: [
                      Expanded(child: Text((p['fecha'] as String? ?? '').split('T').first, style: const TextStyle(fontWeight: FontWeight.w600))),
                      EstadoChip('${p['estado']}'),
                      const SizedBox(width: 12),
                      Text(money(p['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                seccion(c, 'Movimientos de cartera'),
                if (movs.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6), child: Text('Sin movimientos todavía', style: TextStyle(color: hint))),
                for (final m in movs)
                  Builder(builder: (_) {
                    final pago = m['tipo'] == 'pago';
                    final nombre = switch ('${m['tipo']}') { 'pago' => 'Abono', 'venta_credito' => 'Venta a crédito', _ => 'Ajuste' };
                    final col = pago ? kVerde : kRojo;
                    return Tarjeta(
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: col.withAlpha(30)),
                          child: Icon(pago ? Icons.south_west_rounded : Icons.north_east_rounded, color: col, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text((m['fecha'] as String? ?? '').split('T').first, style: TextStyle(color: hint, fontSize: 12)),
                          ]),
                        ),
                        Text('${pago ? '-' : '+'}${money(m['valor'] as num)}', style: TextStyle(color: col, fontWeight: FontWeight.w800)),
                      ]),
                    );
                  }),
              ]),
            ),
          ]);
        }),
      );
}
