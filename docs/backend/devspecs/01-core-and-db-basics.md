# Devspec 01 — Base de la API, Sesión Sin Login (Anti-Bloqueo IP), Lecturas y Estadísticas P5

## 1. Objetivo de este Devspec

Levantar la base desplegable del backend en **ASP.NET Core (.NET 10)** conectada a **PostgreSQL (Supabase)**, resolviendo:
1. **Sesión sin pantallas de Login y sin límite por IP de Wi-Fi compartido:** Endpoint `POST /api/v1/auth/session` respaldado por `CachedSupabaseTokenBroker` (1 inicio de sesión técnico cada 45 min en memoria) + header `X-Client-Session-Id` (`uuid` local por celular).
2. **Infraestructura transversal:** Reloj regional `America/La_Paz`, `ProblemDetails` uniforme, Rate Limiting con exención para benchmarks (`X-Eval-Key`) y Docker.
3. **Lecturas relacionales clave y Analítica Institucional de P5:** `/health`, `/cities`, `/itineraries/{id}`, `/reservations/{id}`, `/itineraries/{id}/reservations`, **`GET /cities/{cityId}/stats`** y `/admin/demo/reset`.

---

## 2. Tablas y Vistas Utilizadas

Solo lecturas relacionales limpias con **Dapper** (más `reset_demo_state`):
- `cities`, `itineraries`, `reservations` y vista **`v_institutional_tourism_stats`**.

---

## 3. Reglas Internas y Configuración Transversal

1. **Solución de 4 capas + Tests:** `TerraVia.Domain`, `TerraVia.Application`, `TerraVia.Infrastructure`, `TerraVia.Api` y `TerraVia.Domain.Tests`.
   - En `TerraVia.Infrastructure/DependencyInjection.cs` registrar `NpgsqlDataSource` (`Singleton`) con `.UseVector()`, `Dapper.DefaultTypeMap.MatchNamesWithUnderscores = true;`, `VectorTypeHandler`, `SafeDateOnlyTypeHandler` y `SafeTimeOnlyTypeHandler` (evita `InvalidCastException` al leer/escribir columnas `date`/`time` en .NET 10).
   - Declarar en `TerraVia.Application/Routes/` la interfaz `IReplanStopUseCase` y los DTOs `ReplanStopRequest`/`ReplanStopResponse` para que el Agente de `04-telegram-hitl-and-voice` compile en paralelo sin esperar al Agente de `03-embeddings-and-ai-rag`.
2. **Broker de Sesión Cacheado (`CachedSupabaseTokenBroker`):**
   - Registrado como `Singleton`. Mantiene en memoria el `access_token` y `expires_at` del usuario técnico configurado en `Supabase:AppUserEmail` y `Supabase:AppUserPassword`.
   - Usa `SemaphoreSlim(1, 1)`: si el token en memoria vence en más de `5 minutos`, lo devuelve en `< 1 ms` sin salir a internet. Si falta menos o no existe, hace `POST {Supabase:Url}/auth/v1/token?grant_type=password` con header `apikey: {Supabase:PublishableKey}` y guarda el nuevo token por `45 minutos`.
3. **Identidad de Dispositivo (`X-Client-Session-Id`):**
   - Middleware `ClientSessionContextMiddleware` lee el header `X-Client-Session-Id` (`Guid`). Si un endpoint transaccional de reservas lo requiere y no viene o no es UUID válido, responde `400 VALIDATION_FAILED`.
4. **Rate Limiting y Exenciones Internas:**
   - Lecturas: `120 req/min` por IP; `/routes/*`: `30 req/min`; `/reservations*` y `/confirm-all`: `20 req/min`.
   - Cualquier request con `X-Eval-Key` o `X-Admin-Key` válida usa `RateLimitPartition.GetNoLimiter("internal")`.

---

## 4. Endpoints del Módulo (Qué enviar y qué devuelve)

### 4.1 `GET /health` — Estado de salud del servidor y BD
- **Autenticación:** Pública.
- **Qué devuelve (`200 OK`):**
```json
{
  "status": "healthy",
  "database": "connected",
  "aiConfigured": true,
  "authBrokerConfigured": true,
  "telegramMode": "polling",
  "serverTimeUtc": "2026-11-28T13:15:00Z"
}
```

---

### 4.2 `POST /api/v1/auth/session` — Obtener token cacheado para Supabase Realtime (Cero Login)
Entrega a la app Flutter el JWT vigente del usuario técnico para autenticar su WebSocket de `Supabase Realtime` sin usar pantallas de login ni disparar `signInAnonymously()` desde la IP del salón.

- **Autenticación:** Pública (acepta opcionalmente `X-Client-Session-Id`).
- **Qué enviar:** Sin body (`{}` opcional).
- **Qué devuelve (`200 OK`):**
```json
{
  "accessToken": "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9...",
  "authUserId": "550e8400-e29b-41d4-a716-446655440000",
  "expiresAtUtc": "2026-11-28T14:05:00Z",
  "realtimeEnabled": true
}
```
> **Resiliencia:** Si aún no se configuró el usuario técnico en Supabase, devuelve `200 OK` con `"accessToken": null, "realtimeEnabled": false` para que la app opere normalmente usando el polling HTTP de respaldo cada `3 s` sin romperse.

---

### 4.3 `GET /api/v1/cities` — Listar regiones/ciudades activas
- **Autenticación:** Pública.
- **Nota SQL:** Extrae coordenadas mediante `ST_Y(center::geometry) AS lat, ST_X(center::geometry) AS lng` (requiere migración `003_postgis_geospatial.sql` aplicada).
- **Qué devuelve (`200 OK`):**
```json
[
  {
    "id": "tarija",
    "nameEs": "Tarija — Valle Central",
    "nameEn": "Tarija — Central Valley",
    "center": { "lat": -21.5355, "lng": -64.7296 },
    "defaultZoom": 11,
    "timezone": "America/La_Paz",
    "isActive": true
  },
  {
    "id": "santa-cruz",
    "nameEs": "Santa Cruz — Samaipata",
    "nameEn": "Santa Cruz — Samaipata",
    "center": { "lat": -18.1795, "lng": -63.8755 },
    "defaultZoom": 12,
    "timezone": "America/La_Paz",
    "isActive": true
  }
]
```

---

### 4.4 `GET /api/v1/cities/{cityId}/stats` — Estadísticas Unificadas para Instituciones (`P5`)
Resuelve la falta de estadísticas confiables señalada en **P5** (*"las instituciones no saben cuántos visitantes reciben ni de dónde vienen"*), leyendo la vista `public.v_institutional_tourism_stats` sin datos personales.

- **Autenticación:** Pública.
- **Parámetros de ruta:** `cityId` (`string`, ej. `"tarija"`).
- **Reglas exactas de agregación:**
  - `totalConfirmedVisits`, `totalConfirmedVisitors`, `smallProducerVisitorShareBp`, `byOriginRegion`, `byGroupType`, `byZone` y `topPlaces` filtran exclusivamente filas con **`status = 'confirmed'`**.
  - `pendingRequestsCount` suma `reservation_count` de las filas con **`status = 'pending'`**.
  - `smallProducerVisitorShareBp` (basis points `0..10000`, donde `10000 = 100%`): si `totalConfirmedVisitors == 0` devuelve `0`; en caso contrario `(int)Math.Round(smallProducerConfirmedVisitors * 10000.0 / totalConfirmedVisitors)` considerando `scale IN ('family', 'artisanal', 'community')`.
- **Qué devuelve (`200 OK`):**
```json
{
  "cityId": "tarija",
  "generatedAtUtc": "2026-11-28T15:10:00Z",
  "totalConfirmedVisits": 14,
  "totalConfirmedVisitors": 118,
  "pendingRequestsCount": 2,
  "smallProducerVisitorShareBp": 8475,
  "byOriginRegion": [
    { "originRegion": "santa_cruz", "visits": 6, "visitors": 54 },
    { "originRegion": "la_paz", "visits": 4, "visitors": 32 },
    { "originRegion": "cochabamba", "visits": 2, "visitors": 18 },
    { "originRegion": "international", "visits": 2, "visitors": 14 }
  ],
  "byGroupType": [
    { "groupType": "delegation", "visits": 4, "visitors": 76 },
    { "groupType": "operator", "visits": 3, "visitors": 28 },
    { "groupType": "independent", "visits": 7, "visitors": 14 }
  ],
  "byZone": [
    { "zone": "valle_concepcion", "visits": 7, "visitors": 62 },
    { "zone": "san_lorenzo", "visits": 4, "visitors": 34 },
    { "zone": "calamuchita", "visits": 3, "visitors": 22 }
  ],
  "topPlaces": [
    {
      "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "nameEs": "Viñedo Familiar Don Benigno",
      "nameEn": "Don Benigno Family Vineyard",
      "scale": "family",
      "zone": "valle_concepcion",
      "confirmedVisitors": 36
    }
  ]
}
```

---

### 4.5 `GET /api/v1/itineraries/{itineraryId}` — Recuperar el itinerario vigente
Devuelve el `ItineraryResponse` actual desde `itineraries.response` (incluyendo cualquier reorganización automática ya aplicada si un local rechazó).

- **Autenticación:** Pública (UUID v4 no enumerable).

---

### 4.6 `GET /api/v1/itineraries/{itineraryId}/reservations` — Semáforo completo de reservas del recorrido
Devuelve todas las reservas asociadas a un itinerario ordenadas por `stop_order` y `subgroup_label`. Sirve tanto para inicializar el semáforo en pantalla como de **respaldo automático cada 3 segundos** si se cae el WebSocket de Realtime.

- **Headers obligatorios:** `X-Client-Session-Id: <uuid>` (solo devuelve reservas cuyo `client_session_id` coincida).
- **Qué devuelve (`200 OK`):**
```json
{
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "replanCount": 1,
  "reservations": [
    {
      "reservationId": "b8c4e710-5c11-4d98-9c1a-2290a8f1b101",
      "stopOrder": 1,
      "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "subgroupLabel": "A",
      "partySize": 12,
      "arrivalTime": "10:30",
      "departureTime": "11:30",
      "status": "confirmed",
      "replacedByPlaceId": null,
      "updatedAt": "2026-11-28T14:22:05Z"
    },
    {
      "reservationId": "b8c4e710-5c11-4d98-9c1a-2290a8f1b102",
      "stopOrder": 2,
      "placeId": "18c90123-9981-4d11-b021-99a01238de44",
      "subgroupLabel": "B",
      "partySize": 12,
      "arrivalTime": "10:30",
      "departureTime": "11:30",
      "status": "rejected",
      "replacedByPlaceId": "77a12900-4410-4b22-910a-55f81029cb11",
      "updatedAt": "2026-11-28T14:22:18Z"
    }
  ]
}
```

### 4.7 `GET /api/v1/reservations/{reservationId}` — Consultar estado de una reserva individual
- **Headers obligatorios:** `X-Client-Session-Id: <uuid>` (solo devuelve la reserva si coincide `client_session_id`).
- **Qué devuelve (`200 OK` — `ReservationDto`):**
```json
{
  "reservationId": "b8c4e710-5c11-4d98-9c1a-2290a8f1b102",
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "stopOrder": 2,
  "placeId": "18c90123-9981-4d11-b021-99a01238de44",
  "subgroupLabel": "B",
  "visitDate": "2026-11-28",
  "arrivalTime": "10:35",
  "departureTime": "11:35",
  "partySize": 12,
  "groupType": "delegation",
  "originRegion": "santa_cruz",
  "touristLanguage": "es",
  "status": "pending",
  "replacedByPlaceId": null,
  "producerRespondedAt": null,
  "updatedAt": "2026-11-28T14:22:18Z"
}
```

---

### 4.8 `POST /api/v1/admin/demo/reset` — Limpiar ensayos antes del Pitch
Invoca `SELECT * FROM public.reset_demo_state(@ClearItineraries);` preservando catálogo, embeddings, chats vinculados de Telegram y las visitas históricas semilla (`preservedSeedVisits`).

- **Autenticación:** Header `X-Admin-Key: <Admin__Key>`.
- **Qué enviar (`application/json`, opcional):** `{ "clearItineraries": false }`
- **Qué devuelve (`200 OK`):**
```json
{
  "deletedReservations": 6,
  "deletedDailyUpdates": 2,
  "deletedDailyDrafts": 2,
  "deletedItineraries": 0,
  "preservedLinkedProducers": 3,
  "preservedSeedVisits": 10
}
```

---

## 5. Catálogo de Errores de este Módulo

| HTTP | `code` | Cuándo ocurre |
|---|---|---|
| `400` | `VALIDATION_FAILED` | Falta `X-Client-Session-Id` en consulta de reservas o UUID mal formado. |
| `401` | `ADMIN_KEY_INVALID` | Falta o no coincide `X-Admin-Key` en `/admin/demo/reset`. |
| `404` | `CITY_NOT_FOUND` | `cityId` inexistente en `/cities/{cityId}/stats`. |
| `404` | `ITINERARY_NOT_FOUND` | `itineraryId` inexistente. |
| `404` | `RESERVATION_NOT_FOUND` | Reserva no existe o pertenece a otro `X-Client-Session-Id`. |
| `503` | `DATABASE_UNAVAILABLE` | PostgreSQL no responde en `/health`. |

---

## 6. Checklist de Verificación (Definition of Done)

- [ ] `dotnet build backend/TerraVia.sln` compila sin errores.
- [ ] `POST /api/v1/auth/session` llamado 20 veces seguidas responde en `< 10 ms` desde la 2da llamada usando caché en memoria.
- [ ] `GET /api/v1/cities/tarija/stats` devuelve los agregados de `v_institutional_tourism_stats` en `camelCase`.
- [ ] `POST /api/v1/admin/demo/reset` borra reservas de prueba pero mantiene `preservedSeedVisits >= 10`.
