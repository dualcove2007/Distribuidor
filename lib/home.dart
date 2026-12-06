import 'dart:async';
import 'package:flutter/material.dart';
import 'db.dart';
import 'sync.dart';
import 'theme.dart';
import 'tienda_page.dart';
import 'pedido_page.dart';
import 'perfil_page.dart';
import 'ui.dart';

class Home extends StatefulWidget {
  final VoidCallback onLogout;
  const Home({super.key, required this.onLogout});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    Sync.run();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => Sync.run());
  }

  @override
  void dispose() { timer?.cancel(); super.dispose(); }

  Future<void> _nuevaTienda() async {
    final r = await formDialog(context, 'Nueva tienda', {'Nombre': '', 'Contacto': '', 'Dirección / referencia': ''});
    if (r == null || r['Nombre']!.isEmpty) return;
    final c = await Local.db.rawQuery('SELECT COUNT(*) c FROM tiendas');
    await Local.save('tiendas', {'nombre': r['Nombre'], 'contacto': r['Contacto'], 'direccion': r['Dirección / referencia'],
      'orden_ruta': c.first['c'], 'version': 1});
    Sync.run();
  }

  Future<void> _producto([Map<String, Object?>? p]) async {
    final r = await formDialog(context, p == null ? 'Nuevo producto' : 'Editar producto',
        {'Nombre': '${p?['nombre'] ?? ''}', 'Unidad': '${p?['unidad'] ?? 'und'}', 'Precio': '${p?['precio'] ?? ''}'},
        numeric: {'Precio'});
    if (r == null || r['Nombre']!.isEmpty) return;
    await Local.save('productos', {...?p, 'nombre': r['Nombre'], 'unidad': r['Unidad'], 'precio': num0(r['Precio'])});
    Sync.run();
  }

  Future<List<List<String>>> _stats() async {
    if (tab == 0) {
      final t = await Local.db.rawQuery('SELECT COUNT(*) c FROM tiendas');
      final s = await Local.db.rawQuery(
          "SELECT COALESCE(SUM(CASE tipo WHEN 'pago' THEN -valor ELSE valor END),0) s FROM movimientos_cartera");
      return [['Por cobrar', money(s.first['s'] as num)], ['Tiendas', '${t.first['c']}']];
    }
    if (tab == 1) {
      final a = await Local.db.rawQuery('SELECT COUNT(*) c FROM pedidos');
      final b = await Local.db.rawQuery("SELECT COUNT(*) c FROM pedidos WHERE estado != 'entregado'");
      return [['Pedidos', '${a.first['c']}'], ['Por entregar', '${b.first['c']}']];
    }
    final p = await Local.db.rawQuery('SELECT COUNT(*) c FROM productos');
    return [['Productos en catálogo', '${p.first['c']}']];
  }

  Widget _stat(String label, String valor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown,
              child: Text(valor, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
        ]),
      );

  Widget _header(String titulo) => Cabecera(
        child: Column(children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(40)),
              child: const Icon(Icons.local_shipping_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Distribuidor', style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12)),
                Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
            ),
            ValueListenableBuilder<int>(
              valueListenable: Local.pend,
              builder: (_, n, __) => InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  await Sync.run();
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Sync.estado.value)));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(n == 0 ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded, size: 18, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(n == 0 ? 'Al día' : '$n pend.',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Perfil',
              icon: const Icon(Icons.account_circle_rounded, color: Colors.white),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PerfilPage(onLogout: widget.onLogout))),
            ),
          ]),
          const SizedBox(height: 16),
          Q<List<List<String>>>(
            _stats,
            (c, s) => Row(children: [
              for (var i = 0; i < s.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _stat(s[i][0], s[i][1])),
              ],
            ]),
            loading: const SizedBox(height: 62),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    const titulos = ['Ruta y tiendas', 'Pedidos', 'Productos'];
    return Scaffold(
      body: Column(children: [
        _header(titulos[tab]),
        Expanded(child: [_tiendas(), _pedidos(), _productos()][tab]),
      ]),
      floatingActionButton: tab == 1
          ? null
          : FloatingActionButton.extended(
              onPressed: tab == 0 ? _nuevaTienda : () => _producto(),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 0 ? 'Tienda' : 'Producto'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Tiendas'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Pedidos'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Productos'),
        ],
      ),
    );
  }

  Widget _tiendas() => Q<List<Map<String, Object?>>>(
        () => Local.db.rawQuery('''SELECT t.*, COALESCE((SELECT SUM(CASE m.tipo WHEN 'pago' THEN -m.valor ELSE m.valor END)
            FROM movimientos_cartera m WHERE m.tienda_id=t.id),0) AS saldo FROM tiendas t ORDER BY orden_ruta, nombre'''),
        (c, rows) {
          if (rows.isEmpty) return const Vacio(Icons.storefront_outlined, 'Aún no tienes tiendas.\nAgrega la primera con el botón +');
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(children: [
                Icon(Icons.swap_vert_rounded, size: 16, color: Theme.of(c).hintColor),
                const SizedBox(width: 6),
                Text('Arrastra  ⋮⋮  para ordenar tu ruta de visitas', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
              ]),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: 90),
                buildDefaultDragHandles: false,
                itemCount: rows.length,
                onReorder: (a, b) async {
                  if (b > a) b--;
                  final l = List.of(rows);
                  l.insert(b, l.removeAt(a));
                  for (var i = 0; i < l.length; i++) {
                    if (l[i]['orden_ruta'] != i) {
                      final m = Map<String, Object?>.of(l[i]);
                      m['orden_ruta'] = i;
                      m['version'] = ((m['version'] as int?) ?? 1) + 1;
                      await Local.save('tiendas', m);
                    }
                  }
                  Sync.run();
                },
                itemBuilder: (c, i) {
                  final t = rows[i];
                  final saldo = (t['saldo'] as num).toDouble();
                  final debe = saldo > 0;
                  return Tarjeta(
                    key: ValueKey(t['id']),
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => TiendaPage(id: t['id'] as String))),
                    child: Row(children: [
                      Container(
                        width: 42, height: 42, alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: kGradiente),
                        child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${t['nombre']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                                color: (debe ? kRojo : kVerde).withAlpha(30), borderRadius: BorderRadius.circular(10)),
                            child: Text(debe ? 'Debe ${money(saldo)}' : 'Al día',
                                style: TextStyle(color: debe ? kRojo : kVerde, fontWeight: FontWeight.w700, fontSize: 12)),
                          ),
                        ]),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_indicator_rounded, color: Theme.of(c).hintColor)),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ]);
        },
      );

  Widget _pedidos() => Q<List<Map<String, Object?>>>(
        () => Local.db.rawQuery('''SELECT p.*, t.nombre tienda, COALESCE((SELECT SUM(cantidad*precio) FROM detalle_pedido d
            WHERE d.pedido_id=p.id),0) total FROM pedidos p LEFT JOIN tiendas t ON t.id=p.tienda_id ORDER BY p.fecha DESC'''),
        (c, rows) => rows.isEmpty
            ? const Vacio(Icons.receipt_long_outlined, 'Aún no hay pedidos.\nCrea uno desde la ficha de una tienda.')
            : ListView(padding: const EdgeInsets.only(top: 10, bottom: 90), children: [
                for (final p in rows)
                  Tarjeta(
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => PedidoPage(id: p['id'] as String))),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: kVerde.withAlpha(30), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.receipt_long_rounded, color: kVerde),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['tienda']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 4),
                          Text((p['fecha'] as String? ?? '').split('T').first, style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(money(p['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        EstadoChip('${p['estado']}'),
                      ]),
                    ]),
                  ),
              ]),
      );

  Widget _productos() => Q<List<Map<String, Object?>>>(
        () => Local.db.query('productos', orderBy: 'nombre'),
        (c, rows) => rows.isEmpty
            ? const Vacio(Icons.inventory_2_outlined, 'Tu catálogo está vacío.\nAgrega productos con el botón +')
            : ListView(padding: const EdgeInsets.only(top: 10, bottom: 90), children: [
                for (final p in rows)
                  Tarjeta(
                    onTap: () => _producto(p),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: kNaranja.withAlpha(35), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.inventory_2_rounded, color: kNaranja),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['nombre']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text('por ${p['unidad']}', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                        ]),
                      ),
                      Text(money(p['precio'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ]),
                  ),
              ]),
      );
}
