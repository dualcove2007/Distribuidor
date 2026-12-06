import 'package:flutter/material.dart';
import 'db.dart';
import 'theme.dart';

/// Reconstruye cuando cambia la base local (tick).
class Q<T> extends StatelessWidget {
  final Future<T> Function() f;
  final Widget Function(BuildContext, T) b;
  final Widget? loading;
  const Q(this.f, this.b, {this.loading, super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Local.tick,
        builder: (_, __, ___) => FutureBuilder<T>(
          future: f(),
          builder: (c, s) => s.hasData ? b(c, s.data as T) : (loading ?? const Center(child: CircularProgressIndicator())),
        ),
      );
}

Future<Map<String, String>?> formDialog(BuildContext context, String title, Map<String, String> fields,
    {Set<String> numeric = const {}}) {
  final ctrls = {for (final e in fields.entries) e.key: TextEditingController(text: e.value)};
  return showDialog<Map<String, String>>(
    context: context,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in ctrls.entries)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: e.value,
                decoration: deco(e.key, null),
                keyboardType: numeric.contains(e.key) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 46)),
            onPressed: () => Navigator.pop(c, {for (final e in ctrls.entries) e.key: e.value.text.trim()}),
            child: const Text('Guardar')),
      ],
    ),
  );
}

String money(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}\$$b';
}

double num0(String? s) => double.tryParse((s ?? '').replaceAll(',', '.')) ?? 0;
