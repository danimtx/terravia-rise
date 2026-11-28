# Devspec 01 (Mobile) — Shell Bilingüe (`ES/EN`), Sesión Sin Login, Mapa Rural y Caché Offline

## 1. Objetivo y Concordancia

Levantar la aplicación Flutter funcional conectada a `/backend` y `Supabase Realtime` *(nota: la estética visual, colores y layout exacto se guiarán por las imágenes de referencia aportadas el día del evento; aquí se especifican las capacidades funcionales)*, entregando:
1. Estructura de navegación de las 4 vistas principales, selector `Tarija / Santa Cruz` y cambio instantáneo **`ES / EN`**.
2. Inicialización de `X-Client-Session-Id` local + sesión Realtime vía `POST /api/v1/auth/session` (**cero pantallas de login**).
3. **Pantalla 1 (`ExploreMapScreen`):** Mapa interactivo `flutter_map` con pines por categoría/escala, visualización de **`Cupo máx` (`maxCapacity`)**, trazado de líneas/paradas de trufis, insignias en vivo **`"🔥 Hoy en la finca"`** vía Realtime y almacenamiento completo en disco con `ETag`.

- **Concordancia directa:** Consume `GET /api/v1/cities`, `POST /api/v1/auth/session` ([Backend Devspec 01](../../backend/devspecs/01-core-and-db-basics.md)), `GET /api/v1/cities/{cityId}/catalog` ([Backend Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md)) y el Canal Realtime 2 (`place_daily_updates` de [Database Devspec 04](../../database/devspecs/04-auth-rls-and-realtime.md)).

---

## 2. Variables de Compilación (`--dart-define`)

```bash
flutter run \
  --dart-define=API_BASE_URL=http://10.0.2.2:5000 \
  --dart-define=SUPABASE_URL=https://<project_ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_<key>
```
*(En celular Android físico conectado por Wi-Fi/Hotspot, reemplazar `10.0.2.2:5000` por la IP LAN de la laptop o la URL HTTPS desplegada en la nube).*

---

## 3. Reglas de Implementación Detalladas

### 3.1 Identidad Local y Sesión Realtime (`SessionIdProvider` + `RealtimeService`)
1. Al iniciar la app, lee `SharedPreferences.getString('terravia_client_session_id')`. Si no existe, genera `const Uuid().v4()`, lo guarda y lo inyecta en todos los requests de `Dio` como header:
   `X-Client-Session-Id: <uuid>`
2. Inicializa `Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabasePublishableKey)` *(parámetro `anonKey` en `supabase_flutter` v2 recibiendo nuestra llave `sb_publishable_...`)* y llama a `POST /api/v1/auth/session`. Si `realtimeEnabled == true` y `accessToken != null`:
   - Ejecuta `Supabase.instance.client.realtime.setAuth(accessToken)`.
   - Programa renovación silenciosa 3 minutos antes de `expiresAtUtc`.
   - Si el teléfono arrancó en **Modo Avión** o `realtimeEnabled == false`, **no muestra error**: opera con los datos cacheados y/o polling HTTP de respaldo.

### 3.2 Sistema Bilingüe Instantáneo (`ES / EN`)
- Un botón visible en el `AppBar` superior (`[🇪🇸 ES | 🇬🇧 EN]`) alterna el estado global `AppLanguage { es, en }`.
- Todos los modelos del backend ya traen ambos textos (`nameEs`/`nameEn`, `descriptionEs`/`descriptionEn`, `specialEs`/`specialEn`, `reasonEs`/`reasonEn`, `summaryEs`/`summaryEn`), por lo que **cambiar de Español a Inglés durante el pitch ocurre en `0 ms` sin llamar al servidor y funciona también en Modo Avión**.

### 3.3 Mapa Logístico Rural (`ExploreMapScreen`)
- **Teselas del mapa (`TileLayer`):**
  - URL primaria limpia y legible: `https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png` (respaldo: `https://tile.openstreetmap.org/{z}/{x}/{y}.png`) con `userAgentPackageName: 'bo.terravia.app'`.
- **Capas superpuestas con controles rápidos (Chips superiores):**
  1. **Filtro de Categoría / Escala:** `Todos`, `🍇 Bodegas Familiares/Artesanales`, `🍽 Comedores Rurales`, `🚐 Líneas de Trufi`, `🔥 Con Novedad Hoy`.
  2. **Capa de Transporte Rural (`PolylineLayer` + `MarkerLayer`):** Dibuja cada `transportLine.path` (lista `[{lat, lng}]` ya entregada por el Backend) con diferenciación visual por línea y sus paradas (`transportLine.stops`). Al tocar una línea o parada muestra: nombre, cabecera de salida, tarifa (`Bs 7`), frecuencia (`cada 20 min`) y **`Último retorno garantizado: 18:30`**.
  3. **Pines de Establecimientos (`MarkerLayer`):**
     - Ícono según `category` y borde destacado para pequeños productores (`scale != 'industrial'`).
     - Si existe un `DailyUpdateDto` con `isOpenToday == true` para ese `placeId`, muestra un pulso/badge flotante **`🔥`** sobre el pin; si `isOpenToday == false`, atenúa el pin como `"Cerrado hoy"`.
- **Ficha Inferior del Establecimiento (`PlaceDetailSheet`):**
  Al tocar un pin despliega:
  - Nombre (`ES/EN`), zona (`Valle de la Concepción`), insignia de escala (`Productor Familiar`), precio por persona (`Bs 30`) y **`👥 Cupo máx por turno: 14 personas`** (o `capacityOverride` si cambió hoy).
  - Si tiene novedad activa hoy (`"🔥 Hoy en la finca"`): muestra `specialEs`/`specialEn`, precio especial y hora límite (`Hasta 17:00`).
  - Distancia real a parada de trufi (`🚐 A 7 min a pie de Parada Concepción`) y botón rápido **`Incluir / Armar ruta aquí`**.

### 3.4 Persistencia Offline del Catálogo (`LocalCacheStore`)
- Guarda bajo la clave `catalog_<cityId>` el JSON crudo devuelto por `GET /api/v1/cities/{cityId}/catalog` y bajo `catalog_etag_<cityId>` el header `ETag`.
- Cuando llega un evento Realtime en `place_daily_updates`, parsea `payload.newRecord` usando `DailyUpdateDto.fromRealtimeRecord` (claves **`snake_case`** de PostgreSQL: `place_id`, `is_open_today`, `capacity_override`, `special_es`, `special_en`, `price_centavos`, `available_until`), actualiza el arreglo `dailyUpdates` en memoria **y también en `SharedPreferences`** para que la novedad quede persistida offline.

---

## 4. Checklist de Verificación (Definition of Done)

- [ ] La app abre directo en el mapa de Tarija en `< 1 s` sin pedir login.
- [ ] Cambiar entre `Tarija` y `Santa Cruz` mueve la cámara del mapa y carga sus pines y líneas correspondientes.
- [ ] Alternar `ES / EN` traduce instantáneamente interfaz, nombres de lugares, líneas y novedades del día.
- [ ] Publicar una novedad por voz/texto desde Telegram hace aparecer la insignia `"🔥"` en el mapa sin recargar la pantalla.
- [ ] Cerrar la app, activar **Modo Avión** y volver a abrirla muestra intactos los lugares, aforos y paradas de trufi cacheados.
