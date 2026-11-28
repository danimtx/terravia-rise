# Cambio Incremental Backend — Estrellas Verificadas, Visitas Reales y Alertas de Paro en Transporte

> **Instrucción para el Agente de Backend (`.NET 10`):**
> El proyecto `/backend` **ya compila y está funcionando**. Realiza únicamente las modificaciones puntuales descritas aquí sobre las clases existentes (cero reescrituras estructurales) después de que esté aplicada la migración [007_ratings_and_transport_status.sql](../database/01-ratings-visits-and-transport-alerts.md), y verifica con `dotnet build` + `dotnet test`.

---

## 1. Resumen de Cambios Exactos por Capa

### 1.1 `TerraVia.Domain`

1. **`Domain/Common/ErrorCodes.cs`:** Agregar 3 constantes nuevas:
   ```csharp
   public const string TransitSuspended = "TRANSIT_SUSPENDED";
   public const string ReservationNotConfirmed = "RESERVATION_NOT_CONFIRMED";
   public const string ReservationAlreadyRated = "RESERVATION_ALREADY_RATED";
   public const string TransportLineNotFound = "TRANSPORT_LINE_NOT_FOUND";
   ```

2. **`Domain/Catalog/Place.cs`:** Agregar al final del `record Place` las 3 propiedades de reputación/prueba social (con valores por defecto opcionales para no romper llamadas de tests existentes si las hubiera):
   ```csharp
   double RatingAvg = 4.8,
   int RatingCount = 0,
   int ConfirmedVisitorsCount = 0
   ```

3. **`Domain/Catalog/TransportLine.cs`:** Agregar al final del `record TransportLine`:
   ```csharp
   string ServiceStatus = "normal",
   string? StatusMessageEs = null,
   string? StatusMessageEn = null
   ```
   Y propiedad helper:
   ```csharp
   public bool IsOperational => string.Equals(ServiceStatus, "normal", StringComparison.OrdinalIgnoreCase);
   ```

4. **`Domain/Routes/CandidateRanker.cs`:**
   - Incorporar un ligero bonus de reputación verificada sobre el puntaje de pequeños productores (o desempate por `RatingAvg`) para que a igualdad de intención semántica destaquen los comedores caseros y bodegas artesanales mejor valorados por visitantes previos.

5. **`Domain/Routes/ItineraryScheduler.cs` (Manejo de Paros / Bloqueos en Modo `"transit"`):**
   - Al inicio de `BuildBaselineItinerary` y `ScheduleAndValidateAiSelection`, cuando `mobility == "transit"`:
     - Identificar si existen líneas con `!line.IsOperational` (`ServiceStatus == "suspended"`).
     - **Caso A — Todas las líneas de la ciudad están en paro (`transportLines.Values.All(l => !l.IsOperational)`):** lanzar `DomainException(422, ErrorCodes.TransitSuspended, "Transporte público suspendido hoy", "Hoy no hay servicio de trufis/micros rurales por paro o bloqueo. Puedes cambiar a movilidad propia/taxi o consultar lugares cercanos.")`.
     - **Caso B — Paro parcial (algunas líneas suspendidas y otras normales):** en `FilterByMobilityAndReturn`, excluir lugares cuyo `NearestStop.LineId` apunte a una línea con `!line.IsOperational`, y añadir automáticamente en `warnings` un mensaje claro para la app:
       `"TRANSPORT_DISRUPTION: Línea {line.NameEs} sin servicio hoy ({line.StatusMessageEs ?? "Paro/Bloqueo"}) — recorrido calculado solo por rutas habilitadas."`

---

### 1.2 `TerraVia.Application` y `TerraVia.Infrastructure`

1. **Exponer Reputación, Visitas y Estado de Transporte en `GET /api/v1/cities/{cityId}/catalog`:**
   - En `CatalogRepository.cs` (`GetActivePlacesAsync` y `GetPlaceByIdAsync`): hacer `LEFT JOIN public.place_visit_counts vc ON vc.place_id = p.id` y leer `p.rating_avg`, `p.rating_count`, `COALESCE(vc.confirmed_visitors_count, 0) AS confirmed_visitors_count`.
   - En `CatalogRepository.GetTransportLinesByCityAsync`: seleccionar `l.service_status`, `l.status_message_es`, `l.status_message_en`.
   - En `CatalogUseCases.cs`:
     - Agregar en `PlaceCatalogDto`:
       - `double RatingAvg`
       - `int RatingCount`
       - `int ConfirmedVisitorsCount`
     - Agregar en `TransportLineDto`:
       - `string ServiceStatus` (`"normal"` | `"suspended"`)
       - `string? StatusMessageEs`
       - `string? StatusMessageEn`
     - Agregar en `DailyUpdateDto` una propiedad calculada útil para UI de **Ofertas por Tiempo Limitado**:
       - `bool IsFlashOffer` (`true` cuando `AvailableUntil != null || PriceCentavos != null`)
     - En `ComputeShortVersion`: incluir el estado de las líneas y suma de `ratingCount` para que el `ETag` cambie inmediatamente cuando alguien califique o se reporte un paro.

2. **Nuevo Caso de Uso: Calificar Establecimiento tras Visita Confirmada (`RateReservationUseCase`)**
   - **Endpoint en `ReservationsController` (`WorkflowControllers.cs`):**
     `POST /api/v1/reservations/{reservationId:guid}/rating`
   - **Headers requeridos:** `X-Client-Session-Id: <uuid>`
   - **Request JSON (`RateReservationRequest`):**
     ```json
     {
       "stars": 5,
       "comment": "Excelente atención familiar y vino patero auténtico."
     }
     ```
   - **Validaciones de negocio:**
     1. `stars` debe estar entre `1` y `5` (`400 VALIDATION_FAILED`). `comment` opcional $\le 160$ chars.
     2. La reserva debe existir y pertenecer a `X-Client-Session-Id` (`404 RESERVATION_NOT_FOUND`).
     3. **`reservation.Status` DEBE ser `"confirmed"`** (si está `pending` o `rejected`, responde `422 RESERVATION_NOT_CONFIRMED` — garantizando que solo visitas reales puntuén).
     4. Insertar en `public.place_ratings`; si lanza violación `UNIQUE (reservation_id)` (`SQLSTATE 23505`), responder `409 RESERVATION_ALREADY_RATED`.
   - **Response JSON (`201 Created` — `RateReservationResponse`):**
     ```json
     {
       "reservationId": "b8c4e710-5c11-4d98-9c1a-2290a8f1b101",
       "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
       "stars": 5,
       "newRatingAvg": 4.9,
       "newRatingCount": 15
     }
     ```

3. **Nuevo Endpoint Operativo/Demo: Activar o Levantar Alerta de Paro/Bloqueo (`SetTransportLineStatusUseCase`)**
   - Permite demostrar en **5 segundos en vivo** frente al jurado cómo reacciona TerraVia cuando hay paro de transporte o bloqueo hacia un valle.
   - **Endpoint en `AdminController` (`WorkflowControllers.cs`):**
     `POST /api/v1/admin/transport/{lineId}/status`
   - **Autenticación:** Header `X-Admin-Key: <Admin__Key>`
   - **Request JSON (`UpdateTransportStatusRequest`):**
     ```json
     {
       "serviceStatus": "suspended",
       "statusMessageEs": "Paro de transporte / Bloqueo en cruce El Portillo",
       "statusMessageEn": "Public transit strike / Roadblock at El Portillo junction"
     }
     ```
   - **Response JSON (`200 OK`):**
     ```json
     {
       "lineId": "tja-concepcion",
       "serviceStatus": "suspended",
       "statusMessageEs": "Paro de transporte / Bloqueo en cruce El Portillo",
       "statusMessageEn": "Public transit strike / Roadblock at El Portillo junction",
       "updatedAtUtc": "2026-11-28T15:30:00Z"
     }
     ```

---

## 2. Catálogo de Nuevos Códigos de Error (`ProblemDetails`)

| HTTP | `code` | Cuándo ocurre | Endpoint |
|---|---|---|---|
| `422` | `TRANSIT_SUSPENDED` | Se pidió ruta en `mobility = "transit"` pero todas las líneas rurales de esa ciudad están suspendidas hoy por paro/bloqueo. | `/routes/generate-ai`, `/routes/generate-baseline` |
| `422` | `RESERVATION_NOT_CONFIRMED` | Se intentó calificar con estrellas una reserva que aún no fue confirmada por el anfitrión. | `POST /reservations/{id}/rating` |
| `409` | `RESERVATION_ALREADY_RATED` | Esa reserva ya fue calificada anteriormente. | `POST /reservations/{id}/rating` |
| `404` | `TRANSPORT_LINE_NOT_FOUND` | El `lineId` enviado no existe en `transport_lines`. | `POST /admin/transport/{lineId}/status` |

---

## 3. Checklist de Verificación (Definition of Done)

- [ ] `dotnet build backend/TerraVia.sln` y `dotnet test backend/TerraVia.sln` pasan en verde (`0` errores).
- [ ] `GET /api/v1/cities/tarija/catalog` devuelve `ratingAvg`, `ratingCount` y `confirmedVisitorsCount` en cada `place`, `isFlashOffer` en `dailyUpdates`, y `serviceStatus` en `transportLines`.
- [ ] Suspender `tja-concepcion` con `POST /api/v1/admin/transport/tja-concepcion/status` hace que una ruta en `mobility = "transit"` evite Concepción, arme ruta hacia `San Lorenzo / Tomatitas` y devuelva el aviso vial en `warnings`.
- [ ] Suspender todas las líneas y pedir `mobility = "transit"` devuelve `422 TRANSIT_SUSPENDED`, mientras `mobility = "car"` o `"charter"` sigue funcionando (o según corresponda).
- [ ] `POST /api/v1/reservations/{id}/rating` con `stars = 5` sobre una reserva `confirmed` devuelve `201` y actualiza `newRatingAvg` y `newRatingCount`.
