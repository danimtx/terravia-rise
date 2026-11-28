# Devspec 02 — PostGIS, Cupos por Franja, Rotación de Subgrupos (`A`/`B`), Logística Dual y Baseline Sin IA

## 1. Objetivo de este Devspec

Construir todo el núcleo **geoespacial, de capacidad multi-establecimiento y de distribución grupal determinista** en C# (**sin depender de IA**):
1. Entregar el **catálogo georreferenciado completo** (`GET /api/v1/cities/{cityId}/catalog`) con `zone`, `maxCapacity`, parada de trufi más cercana (`walkMin`), líneas de transporte y novedades/cupos del día (`capacityOverride`).
2. Implementar en `TerraVia.Domain` y cubrir con xUnit:
   - **`CapacityChecker`:** validación real de cupos disponibles por solapamiento horario `[arrivalTime, departureTime]`.
   - **`GroupDistributionPlanner`:** división automática de delegaciones grandes en **Subgrupos `A` y `B`** simultáneos entre dos bodegas familiares/artesanales cercanas (`<= 2.0 km`) cuando un solo productor pequeño no tiene aforo para todo el contingente, reencontrándolos luego en un comedor amplio.
   - **`TravelTimeModel`:** logística dual para grupos chicos (`"transit"` en trufi público con Escudo de Retorno Seguro, o `"car"`) y delegaciones (`"charter"` en minibús/coaster contratado con buffer operativo de ascenso/descenso).
3. Exponer el **Motor Generador de Rutas Sin IA (`POST /api/v1/routes/generate-baseline`)** para tener el flujo P5 completo temprano y alimentar la comparativa obligatoria de la rúbrica.

---

## 2. Reglas de Negocio y Fórmulas Deterministas (`TerraVia.Domain`)

### 2.1 Verificación de Cupos Reales, Horarios y Precio Efectivo (`CapacityChecker` + `OpeningHours`)
1. Antes de planificar para `request.date`, el repositorio carga de una sola vez todas las reservas activas del día (`status IN ('pending', 'confirmed')`) y los `place_daily_updates` de `request.date` en esa ciudad.
2. El aforo máximo efectivo hoy y el precio efectivo por persona son:
   $$\text{effectiveMax} = \text{dailyUpdate?.CapacityOverride} \ ?? \ \text{place.MaxCapacity}$$
   $$\text{effectivePricePp} = \text{dailyUpdate?.PriceCentavos} \ ?? \ \text{place.PricePerPersonCentavos}$$
3. **Regla de apertura (`OpeningHours.IsOpenDuring`):** un lugar es válido en `[arrival, departure]` si y solo si:
   - Existe un rango `[open, close]` en `opening_hours[dayKey]` (`mon..sun`) tal que `open <= arrival && departure <= close` (y `departure <= 23:59`).
   - Si existe `dailyUpdate` para `request.date`: `dailyUpdate.IsOpenToday == true` y (si `dailyUpdate.AvailableUntil != null`) `departure <= dailyUpdate.AvailableUntil`.
4. Para cualquier candidato evaluado en `[arrival, departure]`:
   $$\text{occupied} = \sum \{ r.\text{PartySize} \mid r.\text{PlaceId} = p.\text{Id} \land r.\text{ArrivalTime} < \text{departure} \land r.\text{DepartureTime} > \text{arrival} \}$$
   $$\text{availableSpots} = \max(0, \text{effectiveMax} - \text{occupied})$$

### 2.2 Distribución y Rotación de Grupos Grandes (`GroupDistributionPlanner` — Clave P5)
- **Caso Estándar (`request.partySize <= place.availableSpots`):** el grupo completo ingresa junto (`subgroupLabel = null`, `assignedPartySize = request.partySize`).
- **Caso División en Subgrupos (`request.partySize > place.availableSpots` y `request.partySize >= 8`):**
  - En lugar de descartar a los viñedos familiares (`maxCapacity = 12..15`) y enviar toda la delegación a una bodega industrial, el planificador busca un **par de establecimientos compatibles `(PlaceA, PlaceB)`** de la misma categoría (`winery` o `farm`) tales que:
    1. Distancia geográfica entre `PlaceA` y `PlaceB` sea $\le 2.0\text{ km}$ (misma zona rural, ej. `valle_concepcion`).
    2. `sizeA = (int)Math.Ceiling(partySize / 2.0)` y `sizeB = partySize - sizeA`.
    3. `availableSpots(PlaceA) >= sizeA` y `availableSpots(PlaceB) >= sizeB` en la misma ventana `[arrival, departure]`.
  - **Regla de Bloque Horario Paralelo (Cero doble cobro y cero traslado falso en serie):**
    - El par `(Stop A, Stop B)` conforma **un único bloque simultáneo**: ambos inician a la **misma `arrivalTime`** y el reloj de salida del bloque para la siguiente parada es **`blockEnd = Max(A.departureTime, B.departureTime)`**.
    - El traslado hacia el bloque se contabiliza **una sola vez** sobre `Stop A` (`A.transportToHere` lleva la duración y costo del tramo hacia el clúster). En `Stop B`, `transportToHere.costCentavos = 0` (`durationMin = 0` cuando `units >= 2` porque la 2da unidad va directo en paralelo; o `<= 5 min` de bajada corta cuando `units == 1` para grupos `8..15`), y **nunca suma distancia ni vehículo adicional** al cálculo de `totalDistKm`.
    - La siguiente parada del itinerario (ej. almuerzo de reencuentro) parte desde `blockEnd` usando la distancia `Max(dist(PlaceA, Next), dist(PlaceB, Next))` para garantizar que ambos subgrupos lleguen a tiempo.
    - La `polyline` conecta los puntos en orden visual (`Origen -> PlaceA -> PlaceB -> Next -> Origen`) solo para renderizado de mapa, pero `totalDistKm` de facturación cuenta el tramo del bloque **una sola vez** (usando el centroide `(PlaceA, PlaceB)`).
  - Para la parada gastronómica de almuerzo (`category == "restaurant"`), exige un único establecimiento amplio con `availableSpots >= request.partySize` para reunir a toda la delegación (`subgroupLabel = null`).

### 2.3 Modelo Logístico Dual (`TravelTimeModel`) e Impacto Económico (`ImpactCalculator`)
- **Caminata (`walk`):** $\text{walkMin} = \max(1, \lceil (\text{distKm} \times 1.3 / 4.5) \times 60 \rceil)$ *(equivalencia 1:1 con `place_nearest_stop` en SQL)*.
- **Modo Trufi Público (`mobility = "transit"`, permitido para `partySize` de `1` a `8`):**
  - Exige `nearestStop.walkMin <= 20`. Si `partySize > 8` y envían `"transit"`, devuelve `422 TRANSIT_GROUP_TOO_LARGE` sugiriendo `"charter"` (los trufis rurales regulares llevan pasajeros locales y no admiten una delegación de 20 personas de golpe).
  - Costo por tramo = `line.fareCentavos * partySize`.
  - **Escudo de Retorno Seguro:** `boardingTime <= line.lastReturnDeparture`.
- **Modo Transporte Grupal Contratado (`mobility = "charter"`, ideal para `7..60` personas):**
  - Calcula cantidad de minibuses/unidades (`CharterMinibusCap = 15` pax por unidad): `units = (int)Math.Ceiling(partySize / 15.0)`.
  - Tiempo entre paradas/bloques = $\lceil (\text{distKm} \times 1.4 / 38.0) \times 60 \rceil + 8\text{ min}$ (**margen operativo de subida/bajada de grupo** para evitar retrasos en cadena).
  - Costo total de transporte del recorrido = `units * (CharterMinibusBaseCentavos + (int)Math.Round(totalDistKm * CharterMinibusCentavosPerKm))`, distribuido proporcionalmente en centavos enteros sobre los tramos no paralelos (absorbiendo cualquier resto de redondeo en `returnTrip.costCentavos` para que la suma de tramos sea **idéntica** a `budget.transportCentavos`).
- **Modo Auto Propio (`mobility = "car"`, `1..10` personas):**
  - Si `partySize > 10` y envían `"car"`, devuelve `422 CAR_GROUP_TOO_LARGE` sugiriendo `"charter"`.
  - Duración = $\lceil (\text{distKm} \times 1.4 / 40.0) \times 60 \rceil\text{ min}$, `costCentavos = 0`.
- **Fórmula exacta de `localEconomyShareBp` (`ImpactCalculator`, en basis points `0..10000`):**
  - `smallProducerActivities = SUM(stop.activityCostCentavos WHERE stop.scale IN ('family','artisanal','community'))`
  - `localTransport = (mobility == "transit" || mobility == "charter") ? budget.transportCentavos : 0`
  - `localEconomyShareBp = budget.totalCentavos == 0 ? 10000 : (int)Math.Round((smallProducerActivities + localTransport) * 10000.0 / budget.totalCentavos)` *(sin división entera truncada)*.

---

## 3. Endpoints del Módulo (Qué enviar y qué devuelve)

### 3.1 `GET /api/v1/cities/{cityId}/catalog` — Catálogo geoespacial con zonas y aforos
Incluye headers `ETag` / `If-None-Match` (`304 Not Modified`) y entrega `similarPlaceIds` para reemplazo offline en el celular.

- **Qué devuelve (`200 OK`):**
```json
{
  "cityId": "tarija",
  "version": "b72e901a",
  "generatedAt": "2026-11-28T13:30:00Z",
  "places": [
    {
      "id": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "slug": "vinedo-familiar-don-benigno",
      "zone": "valle_concepcion",
      "nameEs": "Viñedo Familiar Don Benigno",
      "nameEn": "Don Benigno Family Vineyard",
      "category": "winery",
      "scale": "family",
      "maxCapacity": 14,
      "descriptionEs": "Bodega familiar en Valle de la Concepción con vino patero artesanal y atención de sus dueños.",
      "descriptionEn": "Family-run winery in Valle de la Concepción offering traditional patero wine hosted by the owners.",
      "tags": ["vino_patero", "familiar", "tranquilo", "degustacion"],
      "location": { "lat": -21.6932, "lng": -64.6551 },
      "pricePerPersonCentavos": 3000,
      "avgVisitMin": 60,
      "openingHours": {
        "mon": [],
        "tue": [["09:00", "17:30"]],
        "wed": [["09:00", "17:30"]],
        "thu": [["09:00", "17:30"]],
        "fri": [["09:00", "18:00"]],
        "sat": [["09:00", "18:00"]],
        "sun": [["09:30", "16:30"]]
      },
      "acceptsReservations": true,
      "nearestStop": {
        "stopId": "9102ab10-1122-4a89-8011-77c81209fa02",
        "lineId": "tja-concepcion",
        "walkMin": 7
      },
      "similarPlaceIds": [
        "77a12900-4410-4b22-910a-55f81029cb11",
        "18c90123-9981-4d11-b021-99a01238de44"
      ]
    }
  ],
  "transportLines": [
    {
      "id": "tja-concepcion",
      "nameEs": "Trufi Valle de la Concepción",
      "nameEn": "Valle de la Concepción Shared Van",
      "originName": "Parada al Chaco / Mercado Campesino",
      "originLocation": { "lat": -21.5342, "lng": -64.7251 },
      "fareCentavos": 700,
      "frequencyMin": 20,
      "firstDeparture": "06:30",
      "lastDeparture": "18:00",
      "lastReturnDeparture": "18:30",
      "avgDurationMin": 35,
      "path": [
        { "lat": -21.5342, "lng": -64.7251 },
        { "lat": -21.6901, "lng": -64.6510 }
      ],
      "stops": [
        {
          "id": "9102ab10-1122-4a89-8011-77c81209fa02",
          "name": "Plaza Valle de la Concepción",
          "sequence": 5,
          "minutesFromOrigin": 35,
          "location": { "lat": -21.6901, "lng": -64.6510 }
        }
      ]
    }
  ],
  "dailyUpdates": [
    {
      "id": "e44109a2-7721-4c09-a812-33d90182ab77",
      "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "validDate": "2026-11-28",
      "isOpenToday": true,
      "capacityOverride": 12,
      "specialEs": "Empanadas blanqueadas recién horneadas y cata de vino patero",
      "specialEn": "Freshly baked glazed pastries and traditional patero wine tasting",
      "priceCentavos": 2500,
      "availableUntil": "17:00"
    }
  ]
}
```

---

### 3.2 `POST /api/v1/routes/generate-baseline` — Generar ruta determinista Sin IA (`P5`)

- **Headers opcionales:** `X-Client-Session-Id: <uuid>`.
- **Qué enviar (`application/json` — `RouteRequest`):**

| Campo | Tipo | Obligatorio | Validaciones |
|---|---|---|---|
| `cityId` | `string` | Sí | Ej. `"tarija"` o `"santa-cruz"`. |
| `date` | `string` (`YYYY-MM-DD`) | Sí | Fecha válida del recorrido. |
| `startTime` | `string` (`HH:mm`) | Sí | `06:00` a `20:00`. |
| `endTime` | `string` (`HH:mm`) | Sí | `<= 23:30` y `endTime - startTime >= 120 min`. |
| `budgetCentavos` | `int` | Sí | Presupuesto **total del grupo** en centavos: `5000` (Bs 50) a `3000000` (Bs 30,000 para delegaciones). |
| `partySize` | `int` | Sí | Entre `1` y `60` personas. |
| `groupType` | `string` | No | `"independent"` (default si `<= 6`), `"delegation"` o `"operator"`. |
| `originRegion` | `string` | No | `"tarija"` (default), `"santa_cruz"`, `"la_paz"`, `"cochabamba"`, `"chuquisaca"`, `"oruro_potosi"`, `"beni_pando"`, `"international"`. |
| `mobility` | `string` | Sí | `"transit"` (`1..8` pax), `"charter"` (`1..60` pax) o `"car"` (`1..10` pax). |
| `intent` | `string` | No | `0` a `240` caracteres. |
| `language` | `string` | Sí | `"es"` o `"en"`. |
| `excludePlaceIds` | `uuid[]` | No | Hasta `20` IDs a excluir. |

- **Qué devuelve (`200 OK` — `ItineraryResponse`):**
```json
{
  "itineraryId": "c180f921-6b44-4e11-8a92-1109ab882310",
  "engine": "baseline",
  "cityId": "tarija",
  "date": "2026-11-28",
  "partySize": 24,
  "groupType": "delegation",
  "originRegion": "santa_cruz",
  "hasSubgroupRotation": true,
  "replanCount": 0,
  "lastReplanBannerEs": null,
  "lastReplanBannerEn": null,
  "stops": [
    {
      "order": 1,
      "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "zone": "valle_concepcion",
      "nameEs": "Viñedo Familiar Don Benigno",
      "nameEn": "Don Benigno Family Vineyard",
      "category": "winery",
      "scale": "family",
      "maxCapacity": 14,
      "availableSpotsAtArrival": 14,
      "assignedPartySize": 12,
      "subgroupLabel": "A",
      "location": { "lat": -21.6932, "lng": -64.6551 },
      "arrivalTime": "10:35",
      "departureTime": "11:35",
      "activityCostCentavos": 36000,
      "transportToHere": {
        "mode": "charter",
        "lineId": null,
        "costCentavos": 24000,
        "durationMin": 35,
        "walkMin": 0
      },
      "reasonEs": "Subgrupo A (12 personas): cupo verificado (14 disp.) en Valle de la Concepción.",
      "reasonEn": "Subgroup A (12 guests): verified capacity (14 avail.) in Valle de la Concepción.",
      "matchedIntentTags": ["vino_patero", "familiar"],
      "dailySpecial": null
    },
    {
      "order": 2,
      "placeId": "18c90123-9981-4d11-b021-99a01238de44",
      "zone": "valle_concepcion",
      "nameEs": "Bodega Artesanal La Pampa",
      "nameEn": "La Pampa Artisanal Winery",
      "category": "winery",
      "scale": "artisanal",
      "maxCapacity": 15,
      "availableSpotsAtArrival": 15,
      "assignedPartySize": 12,
      "subgroupLabel": "B",
      "location": { "lat": -21.6961, "lng": -64.6572 },
      "arrivalTime": "10:35",
      "departureTime": "11:35",
      "activityCostCentavos": 36000,
      "transportToHere": {
        "mode": "charter",
        "lineId": null,
        "costCentavos": 0,
        "durationMin": 0,
        "walkMin": 0
      },
      "reasonEs": "Subgrupo B (12 personas) en paralelo (unidad 2) a 400 m para no saturar el aforo rural.",
      "reasonEn": "Subgroup B (12 guests) simultaneously (unit 2) 400 m away to respect rural capacity.",
      "matchedIntentTags": ["artesanal"],
      "dailySpecial": null
    },
    {
      "order": 3,
      "placeId": "52a19010-2214-4f91-a100-44b89100aa12",
      "zone": "valle_concepcion",
      "nameEs": "Quinta Campestre Doña Martha",
      "nameEn": "Doña Martha Countryside Restaurant",
      "category": "restaurant",
      "scale": "family",
      "maxCapacity": 60,
      "availableSpotsAtArrival": 60,
      "assignedPartySize": 24,
      "subgroupLabel": null,
      "location": { "lat": -21.6889, "lng": -64.6502 },
      "arrivalTime": "11:50",
      "departureTime": "13:20",
      "activityCostCentavos": 102000,
      "transportToHere": {
        "mode": "charter",
        "lineId": null,
        "costCentavos": 10000,
        "durationMin": 15,
        "walkMin": 0
      },
      "reasonEs": "Reencuentro del grupo completo (24 pers.) para almuerzo típico de chancho a la cruz.",
      "reasonEn": "Full group reunion (24 guests) for traditional chancho a la cruz lunch.",
      "matchedIntentTags": ["chancho_a_la_cruz", "familiar"],
      "dailySpecial": {
        "specialEs": "Chancho a la cruz con choclo y papa",
        "specialEn": "Wood-fired pork with local corn and potato",
        "priceCentavos": 4250,
        "availableUntil": "16:00"
      }
    }
  ],
  "returnTrip": {
    "mode": "charter",
    "lineId": null,
    "boardingStopId": null,
    "departureTime": "13:20",
    "lastDepartureTime": null,
    "costCentavos": 22000
  },
  "budget": {
    "limitCentavos": 240000,
    "transportCentavos": 56000,
    "activitiesCentavos": 174000,
    "totalCentavos": 230000,
    "remainingCentavos": 10000,
    "localEconomyShareBp": 10000,
    "taxiEstimateCentavos": 72000,
    "savedVsTaxiCentavos": 16000
  },
  "guarantees": {
    "withinBudget": true,
    "allOpenAtArrival": true,
    "capacityVerified": true,
    "returnGuaranteed": true
  },
  "polyline": [ { "lat": -21.5355, "lng": -64.7296 }, { "lat": -21.6932, "lng": -64.6551 } ],
  "summaryEs": "Recorrido determinista para 24 personas con rotación en 2 viñedos familiares y almuerzo grupal.",
  "summaryEn": "Deterministic itinerary for 24 guests rotating across 2 family vineyards and a group lunch.",
  "metrics": {
    "totalLatencyMs": 92,
    "llmLatencyMs": 0,
    "embeddingLatencyMs": 0,
    "promptTokens": 0,
    "outputTokens": 0,
    "estimatedCostUsdMicros": 0,
    "model": null,
    "candidatesConsidered": 21,
    "validationRepairs": 0
  },
  "warnings": []
}
```

---

## 4. Catálogo de Errores de este Módulo

| HTTP | `code` | Cuándo ocurre |
|---|---|---|
| `400` | `VALIDATION_FAILED` | `partySize` fuera de `1..60`, `budgetCentavos < 5000`, ventana `< 120 min` o enum inválido. |
| `404` | `CITY_NOT_FOUND` | `cityId` no existe o está inactivo. |
| `422` | `TRANSIT_GROUP_TOO_LARGE` | Se envió `mobility = "transit"` con `partySize > 8` (debe usar `"charter"`). |
| `422` | `CAR_GROUP_TOO_LARGE` | Se envió `mobility = "car"` con `partySize > 10` (debe usar `"charter"`). |
| `422` | `BUDGET_INFEASIBLE` | El presupuesto no cubre transporte mínimo + visita mínima para `partySize` personas. |
| `422` | `CAPACITY_UNAVAILABLE` | Ningún establecimiento (ni par de subgrupos) tiene cupo libre suficiente en esa fecha/horario. |
| `422` | `NO_CANDIDATES` | Ningún lugar cumple horario de apertura y retorno seguro. |

---

## 5. Checklist de Verificación (Definition of Done)

- [ ] `TerraVia.Domain.Tests` valida: solapamiento horario de cupos, división exacta `24 -> 12 (A) + 12 (B)`, rechazo de `transit` con `20` personas y Escudo de Retorno Seguro.
- [ ] `GET /api/v1/cities/tarija/catalog` incluye `zone`, `maxCapacity` y `capacityOverride`.
- [ ] `POST /api/v1/routes/generate-baseline` arma rutas válidas tanto para `2` personas en `transit` como para `24` personas en `charter` en `< 300 ms`.
