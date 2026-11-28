# TerraVia Mobile (`/mobile`)

Aplicación móvil multiplataforma en **Flutter (Android, iOS y Web)** para coordinar recorridos grupales e independientes en el Valle Central de Tarija y Santa Cruz — Samaipata.

## Capacidades Implementadas

1. **Arranque Offline-First sin Login (`Devspec 01`):**
   - Identidad local UUID v4 (`X-Client-Session-Id`) en `SharedPreferences`.
   - Sesión Realtime compartida vía `POST /api/v1/auth/session` + `Supabase Realtime` (sin exponer `SUPABASE_SECRET_KEY`).
   - Toggle bilingüe instantáneo **`ES / EN`** (`0 ms`, offline).
   - Mapa rural sin API Key (`flutter_map` + Carto Voyager / OSM), selector `Tarija / Santa Cruz`, aforos por turno, trazado/paradas de trufis, caché offline con `ETag` y novedades en vivo `"🔥 Hoy en la finca"`.
   - Vitrina de recomendados con prueba social verificada (`⭐ ratingAvg`, `confirmedVisitorsCount`), carrusel de **Ofertas por Tiempo Limitado**, botón de 1 toque **Ruta Express** (`2.5–3 h`) y alertas de **Paro / Suspensión de Transporte**.
2. **Armador Multi-Perfil y Comparador Rayos X (`Devspec 02`):**
   - Presets de 1 toque (`Delegación 24 pax`, `Pareja en Trufi`, `Foreign Visitors EN`, `Ruta Express`).
   - Perfil `Independiente / Delegación / Operador` (`1..60 pax`) con auto-ajuste inteligente a `charter`, procedencia (`originRegion`), presupuesto en centavos exactos y manejo accionable de `ProblemDetails` (`BUDGET_INFEASIBLE`, `TRANSIT_GROUP_TOO_LARGE`, `CAR_GROUP_TOO_LARGE`, `TRANSIT_SUSPENDED`).
   - **Modo Rayos X (`XRayComparisonSheet`)** comparando en vivo `/generate-ai` vs. `/generate-baseline` sobre el mismo `RouteRequest`.
3. **Recorrido Coordinado en Vivo, Edge Offline y Pulso Institucional (`Devspec 03`):**
   - Visualización de rotación simultánea **`Subgrupo A / Subgrupo B`**, confirmación paralela en 1 toque (`confirm-all`), semáforo en vivo con `Supabase Realtime` + polling de respaldo cada `3 s`, banner de auto-reorganización con aviso en 1 clic al nuevo anfitrión, calificación verificada `1–5 ⭐` tras visita confirmada y motor determinista **`OfflineStopReplacer`** en Dart (`< 15 ms` en Modo Avión).
   - Tablero institucional **`Pulso Turístico`** (`/stats`) con KPIs y gráficos por procedencia, tipo de grupo, zona rural y establecimientos top.

## Ejecución Rápida

La app ya apunta por defecto al backend desplegado en `https://terravia-rise-api.onrender.com` (puedes sobreescribirlo con `--dart-define=API_BASE_URL=...` para desarrollo local).

```bash
cd mobile
flutter pub get

# Android / iOS / Emulador (usa https://terravia-rise-api.onrender.com por defecto)
flutter run \
  --dart-define=SUPABASE_URL=https://<project_ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_<key>

# Respaldo Web instantáneo (Chrome) — usa --profile si Windows/Antivirus bloquea el debug WebSocket (AppConnectionException)
flutter run -d chrome --profile \
  --dart-define=API_BASE_URL=https://terravia-rise-api.onrender.com \
  --dart-define=SUPABASE_URL=https://<project_ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_<key>
```

## Verificación

```bash
flutter analyze
flutter test
flutter build web --release
```
