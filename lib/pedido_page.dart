import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'db.dart';
import 'sync.dart';
import 'theme.dart';
import 'ui.dart';

class NuevoPedidoPage extends StatefulWidget {
  final String tiendaId;
  const NuevoPedidoPage({super.key, required this.tiendaId});
  @override
  State<NuevoPedidoPage> createState() => _NuevoPedidoState();
}

class _NuevoPedidoState extends State<NuevoPedidoPage> {
  final qty = <String, double>{};
  late final Future<List<Map<String, Object?>>> _prods = Local.db.query('productos', orderBy: 'nombre');

  double _total(List<Map<String, Object?>> prods) =>
      prods.fold(0.0, (s, p) => s + (qty[p['id']] ?? 0) * (p['precio'] as num).toDouble());

  Future<void> _guardar(List<Map<String, Object?>> prods) async {
    final items = prods.where((p) => (qty[p['id']] ?? 0) > 0).toList();
    if (items.isEmpty) return;
    final pid = await Local.save('pedidos', {'tienda_id': widget.tiendaId,
      'fecha': DateTime.now().toUtc().toIso8601String(), 'estado': 'pendiente', 'version': 1,
      'usuario_id': Supabase.instance.client.auth.currentUser?.id});
    for (final p in items) {
      await Local.save('detalle_pedido', {'pedido_id': pid, 'producto_id': p['id'], 'cantidad': qty[p['id']], 'precio': p['precio']});
    }
    Sync.run();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
        future: _prods,
        builder: (c, s) {
          final prods = s.data ?? [];
          final total = _total(prods);
          return Scaffold(
            body: Column(children: [
              Cabecera(
                child: Row(children: [
                  botonCab(Icons.arrow_back_rounded, () => Navigator.pop(c)),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Nuevo pedido', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800))),
                ]),
              ),
              Expanded(
                child: prods.isEmpty
                    ? const Vacio(Icons.inventory_2_outlined, 'Primero agrega productos\nen la pestaña Productos')
                    : ListView(padding: const EdgeInsets.only(top: 10, bottom: 100), children: [
                        for (final p in prods)
                          Builder(builder: (_) {
                            final id = p['id'] as String;
                            final q = qty[id] ?? 0;
                            return Tarjeta(
                              child: Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${p['nombre']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                    Text('${money(p['precio'] as num)} por ${p['unidad']}',
                                        style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                                  ]),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: q > 0 ? kVerde.withAlpha(28) : Theme.of(c).colorScheme.surfaceContainerHighest.withAlpha(120),
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove_rounded),
                                      onPressed: q <= 0 ? null : () => setState(() => qty[id] = q - 1),
                                    ),
                                    SizedBox(width: 26, child: Text(q.toStringAsFixed(0), textAlign: TextAlign.center,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                                    IconButton(
                                      icon: const Icon(Icons.add_rounded),
                                      onPressed: () => setState(() => qty[id] = q + 1),
                                    ),
                                  ]),
                                ),
                              ]),
                            );
                          }),
                      ]),
              ),
            ]),
            floatingActionButton: total > 0
                ? FloatingActionButton.extended(
                    onPressed: () => _guardar(prods),
                    icon: const Icon(Icons.check_rounded),
                    label: Text('Guardar · ${money(total)}'),
                  )
                : null,
          );
        },
      );
}

class PedidoPage extends StatelessWidget {
  final String id;
  const PedidoPage({super.key, required this.id});

  Future<Map<String, dynamic>> _load() async => {
        'p': (await Local.db.rawQuery('SELECT p.*, t.nombre tienda FROM pedidos p LEFT JOIN tiendas t ON t.id=p.tienda_id WHERE p.id=?', [id])).first,
        'lineas': await Local.db.rawQuery('''SELECT d.*, pr.nombre producto, pr.unidad,
            COALESCE((SELECT SUM(de.cantidad_entregada) FROM detalle_entrega de JOIN entregas e ON e.id=de.entrega_id
            WHERE e.pedido_id=d.pedido_id AND de.producto_id=d.producto_id),0) entregado
            FROM detalle_pedido d LEFT JOIN productos pr ON pr.id=d.producto_id WHERE d.pedido_id=?''', [id]),
      };

  Future<void> _entregar(BuildContext context, Map<String, Object?> pedido, List<Map<String, Object?>> lineas) async {
    final pend = [for (final l in lineas) (l['cantidad'] as num).toDouble() - (l['entregado'] as num).toDouble()];
    final keys = [for (var i = 0; i < lineas.length; i++) '${lineas[i]['producto']} (pend. ${pend[i].toStringAsFixed(0)})'];
    final r = await formDialog(context, 'Registrar entrega',
        {for (var i = 0; i < lineas.length; i++) keys[i]: pend[i].toStringAsFixed(0)},
        numeric: keys.toSet());
    if (r == null) return;
    final vals = r.values.toList();
    final ent = [for (var i = 0; i < lineas.length; i++) num0(vals[i]).clamp(0, pend[i]).toDouble()];
    if (ent.every((e) => e <= 0)) return;

    final eid = await Local.save('entregas', {'pedido_id': id, 'tienda_id': pedido['tienda_id'],
      'fecha': DateTime.now().toUtc().toIso8601String()});
    double total = 0;
    var completo = true;
    for (var i = 0; i < lineas.length; i++) {
      final falta = pend[i] - ent[i];
      await Local.save('detalle_entrega', {'entrega_id': eid, 'producto_id': lineas[i]['producto_id'],
        'cantidad_entregada': ent[i], 'cantidad_pendiente': falta});
      total += ent[i] * (lineas[i]['precio'] as num).toDouble();
      if (falta > 0) completo = false;
    }
    // La entrega genera una venta a credito en la cartera de la tienda
    await Local.save('movimientos_cartera', {'tienda_id': pedido['tienda_id'], 'tipo': 'venta_credito', 'valor': total,
      'fecha': DateTime.now().toUtc().toIso8601String(), 'referencia': 'entrega:$eid'});
    final pm = Map<String, Object?>.of(pedido)..remove('tienda');
    pm['estado'] = completo ? 'entregado' : 'parcial';
    pm['version'] = ((pedido['version'] as int?) ?? 1) + 1;
    await Local.save('pedidos', pm);
    Sync.run();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Q<Map<String, dynamic>>(_load, (c, d) {
          final p = d['p'] as Map<String, Object?>;
          final lineas = (d['lineas'] as List).cast<Map<String, Object?>>();
          final total = lineas.fold<double>(0, (s, l) => s + (l['cantidad'] as num) * (l['precio'] as num));
          final hint = Theme.of(c).hintColor;
          return Column(children: [
            Cabecera(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  botonCab(Icons.arrow_back_rounded, () => Navigator.pop(c)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                    child: EstadoChip('${p['estado']}'),
                  ),
                ]),
                const SizedBox(height: 10),
                Text('${p['tienda']}', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                Text((p['fecha'] as String? ?? '').split('T').first, style: TextStyle(color: Colors.white.withAlpha(215))),
                const SizedBox(height: 14),
                Text('Total del pedido', style: TextStyle(color: Colors.white.withAlpha(210))),
                Text(money(total), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.only(top: 10, bottom: 20), children: [
                for (final l in lineas)
                  Builder(builder: (_) {
                    final cant = (l['cantidad'] as num).toDouble();
                    final ent = (l['entregado'] as num).toDouble();
                    final ratio = cant == 0 ? 0.0 : (ent / cant).clamp(0.0, 1.0);
                    return Tarjeta(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${l['producto']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                          Text(money(cant * (l['precio'] as num)), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: ratio, minHeight: 8,
                            color: ratio >= 1 ? kVerde : kAzul,
                            backgroundColor: kVerde.withAlpha(30),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Entregado ${ent.toStringAsFixed(0)} de ${cant.toStringAsFixed(0)} ${l['unidad'] ?? ''}',
                            style: TextStyle(color: hint, fontSize: 12)),
                      ]),
                    );
                  }),
              ]),
            ),
            if (p['estado'] != 'entregado')
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.local_shipping_rounded),
                      label: const Text('Registrar entrega (total o parcial)'),
                      onPressed: () => _entregar(c, p, lineas),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      );
}
