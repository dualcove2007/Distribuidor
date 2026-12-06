import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'db.dart';

class Sync {
  static bool _running = false;
  static final estado = ValueNotifier<String>('');
  static SupabaseClient get _sb => Supabase.instance.client;
  static const _orden = ['tiendas', 'productos', 'pedidos', 'detalle_pedido', 'entregas', 'detalle_entrega', 'movimientos_cartera'];

  static Future<void> run() async {
    if (_running || _sb.auth.currentUser == null) return;
    _running = true;
    try {
      await _push();
      await _pull();
      estado.value = 'Sincronizado';
    } catch (e) {
      estado.value = 'Pendiente (sin conexion o error): $e';
    } finally {
      _running = false;
      await Local.notify();
    }
  }

  // Envia la cola en orden. Los ids son UUID locales => reintentar no duplica (upsert idempotente).
  static Future<void> _push() async {
    final rows = await Local.db.query('cola', orderBy: 'n');
    for (final r in rows) {
      final tabla = r['tabla'] as String;
      final payloadStr = r['payload'] as String;
      try {
        await _sb.from(tabla).upsert(jsonDecode(payloadStr) as Map<String, dynamic>,
            ignoreDuplicates: soloInsertar.contains(tabla));
        // Solo borra si no cambio mientras se enviaba
        await Local.db.delete('cola', where: 'n=? AND payload=?', whereArgs: [r['n'], payloadStr]);
      } catch (e) {
        await Local.db.rawUpdate("UPDATE cola SET intentos=intentos+1, estado='error', error=? WHERE n=?", ['$e', r['n']]);
        rethrow;
      }
    }
  }

  static Future<void> _pull() async {
    for (final t in _orden) {
      var since = await Local.getMeta('sync_$t') ?? '1970-01-01T00:00:00Z';
      while (true) {
        final data = await _sb.from(t).select().gt('updated_at', since).order('updated_at').limit(500);
        if (data.isEmpty) break;
        final pend = (await Local.db.query('cola', columns: ['fila_id'], where: 'tabla=?', whereArgs: [t]))
            .map((e) => e['fila_id']).toSet();
        final batch = Local.db.batch();
        for (final m in data) {
          if (pend.contains(m['id'])) continue; // no pisar cambios locales sin enviar
          final row = <String, Object?>{'id': m['id'], 'distribuidora_id': m['distribuidora_id'], 'updated_at': m['updated_at']};
          for (final c in schema[t]!.keys) { row[c] = m[c]; }
          batch.insert(t, row, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
        since = data.last['updated_at'] as String;
        await Local.setMeta('sync_$t', since);
        if (data.length < 500) break;
      }
    }
  }
}
