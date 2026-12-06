# Distribuidor (Samoré) – app offline-first

Flutter + SQLite local + Supabase (PostgreSQL, Auth, RLS).

## Puesta en marcha
1. **Supabase**: crea un proyecto > SQL Editor > pega y ejecuta `supabase/schema.sql`.
   En Authentication > Providers > Email desactiva "Confirm email" (para desarrollo).
2. Copia la URL y la anon key (Project Settings > API) en `lib/config.dart`.
3. En la carpeta del proyecto:
   ```
   flutter create --platforms=android --project-name distribuidor .
   rm -rf test
   ```
   Luego agrega en `android/app/src/main/AndroidManifest.xml`, antes de `<application`:
   `<uses-permission android:name="android.permission.INTERNET"/>`
4. `flutter pub get && flutter run`

## GitHub
```
git init && git add . && git commit -m "Primera version"
git branch -M main
git remote add origin https://github.com/TU_USUARIO/distribuidor.git
git push -u origin main
```
Cada push a `main` compila el APK (Actions > build-apk > Artifacts).
