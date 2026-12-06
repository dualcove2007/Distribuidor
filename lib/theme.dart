import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const kVerde = Color(0xFF16A34A);
const kTeal = Color(0xFF0F766E);
const kNaranja = Color(0xFFF59E0B);
const kAzul = Color(0xFF2563EB);
const kRojo = Color(0xFFDC2626);
const kGradiente = LinearGradient(colors: [kTeal, kVerde], begin: Alignment.topLeft, end: Alignment.bottomRight);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: kVerde, brightness: b),
    scaffoldBackgroundColor: dark ? const Color(0xFF0E1512) : const Color(0xFFF1F6F3),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
  );
}

InputDecoration deco(String label, IconData? icon, {Widget? suffix}) => InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      suffixIcon: suffix,
      filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    );

Widget _circulo(double d) => Container(
      width: d,
      height: d,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(22)),
    );

/// Cabecera con degradado y circulos decorativos
class Cabecera extends StatelessWidget {
  final Widget child;
  const Cabecera({super.key, required this.child});
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: kGradiente),
            child: Stack(children: [
              Positioned(right: -40, top: -40, child: _circulo(150)),
              Positioned(left: -30, bottom: -55, child: _circulo(120)),
              Padding(
                padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 10, 20, 22),
                child: child,
              ),
            ]),
          ),
        ),
      );
}

Widget botonCab(IconData i, VoidCallback f) => IconButton(
      onPressed: f,
      icon: Icon(i, color: Colors.white),
      style: IconButton.styleFrom(backgroundColor: Colors.white.withAlpha(40)),
    );

class Tarjeta extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const Tarjeta({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withAlpha(110)),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class EstadoChip extends StatelessWidget {
  final String estado;
  const EstadoChip(this.estado, {super.key});
  @override
  Widget build(BuildContext context) {
    final (Color c, String t) = switch (estado) {
      'entregado' => (kVerde, 'Entregado'),
      'parcial' => (kAzul, 'Parcial'),
      _ => (kNaranja, 'Pendiente'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withAlpha(38), borderRadius: BorderRadius.circular(20)),
      child: Text(t, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class Vacio extends StatelessWidget {
  final IconData icono;
  final String texto;
  const Vacio(this.icono, this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(shape: BoxShape.circle, color: kVerde.withAlpha(28)),
              child: Icon(icono, size: 44, color: kVerde),
            ),
            const SizedBox(height: 16),
            Text(texto, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ]),
        ),
      );
}

Widget seccion(BuildContext c, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Text(t, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    );
