import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String nuevoId() => _uuid.v4();

const schema = <String, Map<String, String>>{
  'tiendas': {'nombre': 'TEXT', 'contacto': 'TEXT', 'direccion': 'TEXT', 'orden_ruta': 'INTEGER', 'version': 'INTEGER'},
  'productos': {'nombre': 'TEXT', 'unidad': 'TEXT', 'precio': 'REAL'},
  'pedidos': {'tienda_id': 'TEXT', 'fecha': 'TEXT', 'estado': 'TEXT', 'version': 'INTEGER', 'usuario_id': 'TEXT'},
  'detalle_pedido': {'pedido_id': 'TEXT', 'producto_id': 'TEXT', 'cantidad': 'REAL', 'precio': 'REAL'},
  'entregas': {'pedido_id': 'TEXT', 'tienda_id': 'TEXT', 'fecha': 'TEXT'},
  'detalle_entrega': {'entrega_id': 'TEXT', 'producto_id': 'TEXT', 'cantidad_entregada': 'REAL', 'cantidad_pendiente': 'REAL'},
  'movimientos_cartera': {'tienda_id': 'TEXT', 'tipo': 'TEXT', 'valor': 'REAL', 'fecha': 'TEXT', 'referencia': 'TEXT'},
};
// Tablas de solo-agregar: un reintento nunca sobrescribe ni duplica
const soloInsertar = {'entregas', 'detalle_entrega', 'movimientos_cartera'};

class Local {
  static late Database db;
  static String distId = '';
  static final tick = ValueNotifier<int>(0);
  static final pend = ValueNotifier<int>(0);

  static Future<void> init() async {
    final path = p.join(await getDatabasesPath(), 'distribuidor.db');
    db = await openDatabase(path, version: 2, onUpgrade: (d, viejo, _) async {
      if (viejo < 2) await d.execute('ALTER TABLE pedidos ADD COLUMN usuario_id TEXT');
    }, onCreate: (d, _) async {
      await d.execute('CREATE TABLE meta(k TEXT PRIMARY KEY, v TEXT)');
      await d.execute('CREATE TABLE cola(n INTEGER PRIMARY KEY AUTOINCREMENT, tabla TEXT, fila_id TEXT, payload TEXT, estado TEXT, intentos INTEGER DEFAULT 0, error TEXT)');
      for (final e in schema.entries) {
        final cols = e.value.entries.map((c) => '${c.key} ${c.value}').join(',');
        await d.execute('CREATE TABLE ${e.key}(id TEXT PRIMARY KEY, distribuidora_id TEXT, updated_at TEXT, $cols)');
      }
    });
    distId = await getMeta('dist') ?? '';
    await notify();
  }

  static Future<void> notify() async {
    final r = await db.rawQuery('SELECT COUNT(*) c FROM cola');
    pend.value = r.first['c'] as int;
    tick.value++;
  }

  static Future<String?> getMeta(String k) async {
    final r = await db.query('meta', where: 'k=?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['v'] as String?;
  }

  static Future<void> setMeta(String k, String v) =>
      db.insert('meta', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);

  static Future<void> reset() async {
    for (final t in schema.keys) { await db.delete(t); }
    await db.delete('cola');
    await db.delete('meta');
    distId = '';
    await notify();
  }

  /// Guarda en SQLite y encola el cambio para sincronizar. Devuelve el id.
  static Future<String> save(String tabla, Map<String, Object?> row) async {
    final id = (row['id'] as String?) ?? nuevoId();
    final r = <String, Object?>{'id': id, 'distribuidora_id': distId};
    if (row['updated_at'] != null) r['updated_at'] = row['updated_at'];
    for (final c in schema[tabla]!.keys) { r[c] = row[c]; }
    await db.insert(tabla, r, conflictAlgorithm: ConflictAlgorithm.replace);

    final payload = jsonEncode(Map.of(r)..remove('updated_at'));
    final n = await db.update('cola', {'payload': payload, 'estado': 'pendiente'},
        where: 'tabla=? AND fila_id=?', whereArgs: [tabla, id]);
    if (n == 0) {
      await db.insert('cola', {'tabla': tabla, 'fila_id': id, 'payload': payload, 'estado': 'pendiente'});
    }
    await notify();
    return id;
  }

  /// Saldo = ventas a credito + ajustes - pagos (siempre calculado desde los movimientos)
  static Future<double> saldo(String tiendaId) async {
    final r = await db.rawQuery(
        "SELECT COALESCE(SUM(CASE tipo WHEN 'pago' THEN -valor ELSE valor END),0) s FROM movimientos_cartera WHERE tienda_id=?",
        [tiendaId]);
    return (r.first['s'] as num).toDouble();
  }
}
