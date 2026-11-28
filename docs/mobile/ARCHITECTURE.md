# Arquitectura de la App Móvil — TerraVia (`/mobile`)

## 1. Principios Arquitectónicos en Flutter

La app en **Flutter 3.x (Dart 3)** sigue una arquitectura **Feature-First pragmática y sin generación de código pesada** (sin `build_runner`, `freezed` ni `injectable` que suelen bloquear compilaciones o confundir a sub-agentes). Todo el parseo JSON usa constructores `fromJson` / `toJson` explícitos, legibles y defendibles en 30 segundos ante el jurado.

```mermaid
flowchart TB
  subgraph UI["Presentación (4 Pantallas + Widgets Limpios)"]
    Explore["ExploreMapScreen"]
    Builder["RouteBuilderScreen + XRaySheet"]
    Active["ActiveItineraryScreen (Subgrupos A/B + Semáforo)"]
    Stats["InstitutionalStatsScreen"]
  end

  subgraph State["Controladores de Estado (flutter_riverpod)"]
    AppCtrl["AppSettingsController (ES/EN, CityId, Connectivity)"]
    CatCtrl["CatalogController (Memoria + Caché Disco + Realtime Updates)"]
    RouteCtrl["ItineraryController (Ruta Activa, ConfirmAll, AutoReplan, OfflineSwap)"]
    StatsCtrl["StatsController"]
  end

  subgraph Core["Servicios e Infraestructura Local"]
    Api["TerraViaApiClient (Dio + X-Client-Session-Id)"]
    Rt["RealtimeSyncService (supabase_flutter + Fallback Polling 3s)"]
    Cache["LocalCacheStore (SharedPreferences JSON: catálogo, ETag, itinerario)"]
    Edge["OfflineStopReplacer (Motor determinista puro en Dart < 15 ms)"]
  end

  UI --> State
  State --> Api
  State --> Rt
  State --> Cache
  State --> Edge
```

---

## 2. Estructura de Carpetas de `/mobile`

```text
mobile/
├── pubspec.yaml
├── .env.example
└── lib/
    ├── main.dart                         # Bootstrap sin bloqueo, carga caché local primero
    ├── app.dart                          # MaterialApp, tema adaptable a imágenes de referencia y navegación principal
    ├── core/
    │   ├── config/
    │   │   └── app_config.dart           # --dart-define (API_BASE_URL, SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY)
    │   ├── i18n/
    │   │   └── app_strings.dart          # Diccionario tipado ES/EN instantáneo + helpers bilingües (nameEs/nameEn)
    │   ├── money/
    │   │   └── centavos_formatter.dart   # 18800 -> "Bs 188" (cero floats en cálculos)
    │   ├── network/
    │   │   ├── session_id_provider.dart  # Genera y persiste UUID v4 en SharedPreferences (X-Client-Session-Id)
    │   │   ├── api_client.dart           # Dio configurado con timeouts, ETag y parseo de ProblemDetails ('code')
    │   │   └── realtime_service.dart     # Obtiene token de POST /auth/session y suscribe canales Realtime
    │   └── storage/
    │       └── local_cache_store.dart    # Guarda catálogo por ciudad, último itinerario y estado offline
    │
    ├── models/                           # Modelos Dart puros 1:1 con los JSON del Backend (.NET)
    │   ├── catalog_models.dart           # CityDto, CatalogResponse, PlaceDto (zone, maxCapacity), TransportLineDto, DailyUpdateDto
    │   ├── itinerary_models.dart         # RouteRequest, ItineraryResponse, ItineraryStopDto (subgroupLabel, assignedPartySize)
    │   ├── reservation_models.dart       # ReservationDto, BatchReservationsResponse, ReplanStopResponse
    │   └── stats_models.dart             # InstitutionalStatsDto
    │
    └── features/
        ├── explore/
        │   ├── catalog_controller.dart
        │   ├── explore_map_screen.dart   # flutter_map + capas de bodegas/trufis + filtro escala/zona
        │   └── widgets/
        │       └── place_detail_sheet.dart
        ├── builder/
        │   ├── route_builder_screen.dart # Selector Independiente/Delegación, origen, presupuesto, intención
        │   └── widgets/
        │       └── xray_comparison_sheet.dart
        ├── itinerary/
        │   ├── itinerary_controller.dart # Orquesta confirm-all, Realtime, auto-replan y modo avión
        │   ├── offline_stop_replacer.dart# Algoritmo Edge local en Dart (< 15 ms sin red)
        │   ├── active_itinerary_screen.dart
        │   └── widgets/
        │       ├── subgroup_rotation_card.dart
        │       ├── replan_alert_banner.dart
        │       └── impact_summary_card.dart
        └── stats/
            ├── stats_controller.dart
            └── institutional_stats_screen.dart
```

---

## 3. Paquetes `pubspec.yaml` (Mínimos, Estables y Compatibles con Android, iOS y Web)

| Paquete | Uso concreto | Por qué este paquete |
|---|---|---|
| `flutter_riverpod` | Estado reactivo único y tipado entre las 4 pestañas (`NotifierProvider`, sin `riverpod_generator`) | Ligero, sin `build_runner`, evita mezclar gestores de estado entre sub-agentes. |
| `dio` | Cliente HTTP REST hacia el Backend `.NET` | Interceptores simples para `X-Client-Session-Id`, `If-None-Match` y `ProblemDetails`. |
| `supabase_flutter` | Solo cliente WebSocket `Realtime` (`setAuth`) | Conecta en `< 200 ms` a `reservations` y `place_daily_updates`. |
| `flutter_map` + `latlong2` | Mapa interactivo con pines SVG/Widget y polilíneas | **Cero Google Maps API Key**, cero bloqueos SHA-1 en Android y corre idéntico en `Chrome` (Flutter Web). |
| `shared_preferences` | Persistencia local de `clientSessionId`, catálogos JSON e itinerario activo | Suficiente para `< 200 KB` de JSON y compatible en móvil y web sin binarios SQLite nativos. |
| `connectivity_plus` | Detectar **Modo Avión / Sin Red** en tiempo real | Activa automáticamente el badge `"📴 Modo Rural Offline"` y el motor local `OfflineStopReplacer`. |
| `uuid` | Generar `X-Client-Session-Id` en el primer arranque | Estándar RFC 4122 v4. |

---

## 4. Decisiones Técnicas Clave para un Demo Infalible

### 4.1 Arranque "Offline-First" No Bloqueante (`< 300 ms`)
Al abrir la app:
1. Lee inmediatamente de `SharedPreferences` el último `CatalogResponse` y el último `ItineraryResponse` guardados y dibuja la UI al instante (aunque el salón no tenga internet).
2. En paralelo y sin bloquear la pantalla:
   - Inicializa `Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabasePublishableKey)` *(en `supabase_flutter` v2 el parámetro se llama `anonKey` aunque reciba `sb_publishable_...`)*.
   - Pide `POST /api/v1/auth/session` al Backend; si recibe `realtimeEnabled == true` y `accessToken != null`, llama a `Supabase.instance.client.realtime.setAuth(accessToken)` y abre el listener de `place_daily_updates`.
   - Pide `GET /api/v1/cities/{cityId}/catalog` enviando `If-None-Match: <etag>`; si responde `200 OK`, actualiza memoria y disco; si responde `304`, conserva la caché.

### 4.2 Contrato de Serialización HTTP (`camelCase`) vs. Supabase Realtime (`snake_case`)
- Todos los endpoints REST del Backend `.NET` entregan JSON en **`camelCase`** (`DailyUpdateDto.fromJson`, `ReservationDto.fromJson`).
- En cambio, los eventos WebSocket de **Supabase Realtime** (`payload.newRecord`) llegan directo desde PostgreSQL en **`snake_case`** (`place_id`, `is_open_today`, `capacity_override`, `special_es`, `replaced_by_place_id`, `stop_order`, `subgroup_label`).
- Por ello, `DailyUpdateDto` y `ReservationRealtimeEvent` deben implementar constructores explícitos **`fromRealtimeRecord(Map<String, dynamic> record)`** para evitar campos `null` silenciosos durante la demo en vivo.

### 4.3 Respaldo Web Instantáneo (`flutter run -d chrome`)
Como todos los paquetes elegidos (`flutter_map`, `dio`, `shared_preferences`, `supabase_flutter`) son **100% compatibles con Web**, si durante el pitch falla el cable USB o la proyección inalámbrica del celular Android, el equipo puede abrir la misma app compilada en navegador móvil responsivo sin cambiar una sola línea de código.

### 4.4 Manejo Uniforme de Errores del Backend (`ProblemDetails`)
El interceptor de `Dio` inspecciona `response.data['code']` y traduce cada código (`BUDGET_INFEASIBLE`, `TRANSIT_GROUP_TOO_LARGE`, `CAR_GROUP_TOO_LARGE`, `CAPACITY_UNAVAILABLE`, `CAPACITY_EXCEEDED`, `NO_REPLACEMENT_AVAILABLE`) a mensajes accionables en Español o Inglés según el idioma activo (por ejemplo, si recibe `TRANSIT_GROUP_TOO_LARGE` o `CAR_GROUP_TOO_LARGE`, ofrece un botón de 1 clic para cambiar la movilidad a `"Transporte Grupal Expreso"`).
