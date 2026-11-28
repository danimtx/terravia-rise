# Devspec 03 — Embeddings (`pgvector`), Motor IA RAG Híbrido y Motor de Contingencia (`replan-stop`)

## 1. Objetivo de este Devspec

Incorporar la capa de **Inteligencia Artificial y Reorganización Inteligente** sobre el núcleo determinista de [02-postgis-and-baseline.md](02-postgis-and-baseline.md):
1. **Indexación vectorial (`POST /api/v1/admin/embeddings/rebuild`):** Vectores de `768` dimensiones con `gemini-embedding-001`.
2. **Motor Principal RAG Híbrido (`POST /api/v1/routes/generate-ai`):** Recuperación híbrida (`match_places_hybrid`) + verificación real de cupos + **Equidad Territorial** + **Rotación de Subgrupos `A`/`B`** + **Gemini 2.5 Flash Structured Outputs** + fallback en `8 s`.
3. **Motor de Contingencia ante Cancelaciones (`POST /api/v1/itineraries/{itineraryId}/replan-stop`):** Reemplaza automáticamente una parada cancelada o sin cupo en `< 1.8 s` manteniendo intactos el resto del recorrido, la ventana horaria, el aforo del subgrupo/grupo y el tope de presupuesto.
4. **Comparador LLM Puro sin RAG (`POST /api/v1/routes/generate-llm-only`):** Para cuantificar en `/evaluation` alucinaciones de lugares, excesos de cupo rural y sesgo hacia bodegas industriales.

---

## 2. Flujo Interno del Motor RAG Híbrido con Cupos y Subgrupos (`generate-ai`)

1. **Embedding de `request.intent`** (`gemini-embedding-001` vía `Google.GenAI`, `EmbedContentConfig { OutputDimensionality = 768 }`).
2. **Recuperación Híbrida (`match_places_hybrid`):**
   - Pasa `p_min_unit_capacity = (request.partySize >= 8) ? (int)Math.Ceiling(request.partySize / 2.0) : request.partySize` y **`p_visit_date = request.date`** para respetar al instante `is_open_today`, `capacity_override` y `price_centavos` de novedades publicadas por voz, trayendo tanto establecimientos amplios como pequeños productores aptos para rotación en 2 subgrupos.
3. **Filtro de Cupos por Franja y Ranking con Equidad (`CandidateRanker`):**
   - Descarta lugares cerrados en `opening_hours` o sin cupo real disponible (`CapacityChecker`).
   - Puntúa cada candidato:
     $$\text{score} = 0.50 \cdot \text{semantic} + 0.20 \cdot \text{proximity} + 0.15 \cdot \text{fairness} + 0.15 \cdot \text{budgetFit}$$
     (`fairness = 1.0` para `family`/`community`, `0.8` para `artisanal`, `0.0` para `industrial`).
4. **Selección y Razones Bilingües con Gemini (`gemini-2.5-flash`, `ThinkingConfig { ThinkingBudget = 0 }`):**
   - Envía el **Top 14** de candidatos verificados (incluyendo `maxCapacity`, `availableSpots`, `effectivePricePp` y `zone`) e instruye al modelo: si `partySize` supera el cupo de un viñedo artesanal, puede elegir **dos viñedos cercanos de la misma zona** marcando `subgroup = "A"` y `"B"`, más un comedor con capacidad para el grupo completo.
   - `GenerateContentConfig { ResponseMimeType = "application/json", ResponseJsonSchema = ... }` restringe `placeId` con `enum` cerrado de esos UUIDs reales (`0%` lugares inventados):
     ```json
     {
       "type": "object",
       "properties": {
         "summaryEs": { "type": "string", "maxLength": 240 },
         "summaryEn": { "type": "string", "maxLength": 240 },
         "stops": {
           "type": "array",
           "minItems": 1,
           "maxItems": 5,
           "items": {
             "type": "object",
             "properties": {
               "placeId": { "type": "string", "enum": ["<uuid_1>", "<uuid_2>", "..."] },
               "subgroup": { "type": ["string", "null"], "enum": ["A", "B", null] },
               "reasonEs": { "type": "string", "maxLength": 180 },
               "reasonEn": { "type": "string", "maxLength": 180 },
               "matchedIntentTags": { "type": "array", "items": { "type": "string" } }
             },
             "required": ["placeId", "subgroup", "reasonEs", "reasonEn", "matchedIntentTags"]
           }
         }
       },
       "required": ["summaryEs", "summaryEn", "stops"]
     }
     ```
5. **Validación y Auto-Reparación Determinista (`GroupDistributionPlanner` + `ItineraryValidator`):**
   - El código C# verifica cupos exactos por hora, emparejamiento válido `A`/`B`, tiempos `transit`/`charter`/`car`, retorno seguro y presupuesto en centavos (`Money`). Si alguna restricción falla, repara determinísticamente la parada conflictiva o activa fallback a `BaselinePlanner` si supera `8 s`.

---

## 3. Flujo del Motor de Contingencia (`ReplanStopUseCase` — Clave P5)

Se ejecuta en **dos situaciones**: (a) **automáticamente** desde `HandleProducerDecisionUseCase` (`TelegramUpdateHandler`) cuando un anfitrión toca `[❌ Sin cupo]` (siempre con `autoDispatchNotification = false` para que el organizador confirme con 1 clic el envío al nuevo local), o (b) cuando el organizador pulsa **"Cambiar parada"** en la app móvil.

1. Carga el itinerario vigente (`itineraries.response`) y localiza la parada caída (`rejectedPlaceId`, y opcionalmente `subgroupLabel` para desambiguar).
2. Determina la **ventana de tiempo disponible exacta** `[windowStart, windowEnd]`:
   - **Si es una parada normal (`subgroupLabel == null`):** entre la salida de la parada/bloque previo y el inicio del traslado hacia la parada siguiente.
   - **Si es solo un subgrupo (`subgroupLabel == "A"` o `"B"` de una rotación paralela):** se ancla estrictamente al mismo bloque horario `[partner.arrivalTime, blockEnd]` para **NO mover ni desarmar al otro subgrupo ya confirmado** (`Subgrupo A` queda intacto).
3. Busca en la misma ciudad candidatos activos que cumplan **todas** las condiciones:
   - No estén en el itinerario actual **ni hayan rechazado previamente este `itineraryId`** (`SELECT DISTINCT place_id FROM reservations WHERE itinerary_id = @id AND status = 'rejected'`, evitando bucles de reasignación).
   - Estén abiertos en esa franja (`OpeningHours.IsOpenDuring` + `is_open_today = true`) y tengan `availableSpots >= oldStop.AssignedPartySize`.
   - Permitan llegar a la siguiente parada (y al último trufi si es `transit`) sin retrasar los locales ya confirmados.
   - **Cero exceso de presupuesto (fórmula exacta):** se recalcula el presupuesto total del itinerario candidato con `BudgetCalculator` (usando `effectivePricePp * oldStop.AssignedPartySize` + transporte recalculado) y se exige **`newBudget.TotalCentavos <= itinerary.Budget.LimitCentavos`**.
   - Prioriza la misma `category` y `zone` (para reemplazo de `Subgrupo A/B` exige distancia $\le 2.5\text{ km}$ al subgrupo compañero — relajación intencional de contingencia frente al `2.0 km` del armado inicial) y mayor similitud vectorial con el lugar caído / intención original.
4. Si Gemini responde en `< 1.5 s`, genera `reasonEs`/`reasonEn` contextualizados (*"Reasignado tras falta de cupo en Bodega X, manteniendo horario 10:35 y ahorrando Bs 12"*); si no, redacta la razón determinista de inmediato.
5. Reconstruye `polyline` y `budget`, incrementa atómicamente `itineraries.replan_count = replan_count + 1` (y `response.replanCount`), guarda `lastReplanBannerEs` / `lastReplanBannerEn` y persiste en `itineraries`.

---

## 4. Endpoints del Módulo (Qué enviar y qué devuelve)

### 4.1 `POST /api/v1/admin/embeddings/rebuild`
- **Autenticación:** Header `X-Admin-Key: <Admin__Key>`.
- **Qué devuelve (`200 OK`):**
```json
{
  "model": "gemini-embedding-001",
  "dimensions": 768,
  "processedPlaces": 33,
  "updatedPlaces": 33,
  "durationMs": 4120
}
```

---

### 4.2 `POST /api/v1/routes/generate-ai` — Generar ruta con IA + RAG Híbrido
- **Entrada:** Mismo `RouteRequest` de [02-postgis-and-baseline.md](02-postgis-and-baseline.md) (`partySize: 1..60`, `groupType`, `originRegion`, `mobility`).
- **Salida (`200 OK`):** Mismo `ItineraryResponse` con `engine = "ai"` (o `"ai_fallback_baseline"` si actuó el escudo de 8 s) y métricas reales de tokens/latencia/costo USD.

---

### 4.3 `POST /api/v1/itineraries/{itineraryId}/replan-stop` — Reorganizar parada cancelada sin romper el día
- **Autenticación:** Pública / `X-Client-Session-Id` opcional.
- **Qué enviar (`application/json` — `ReplanStopRequest`):**
```json
{
  "rejectedPlaceId": "18c90123-9981-4d11-b021-99a01238de44",
  "subgroupLabel": "B",
  "reason": "producer_rejected",
  "autoDispatchNotification": false
}
```
- **Qué devuelve (`200 OK` — `ReplanStopResponse`):**
```json
{
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "replanCount": 1,
  "stopOrder": 2,
  "subgroupLabel": "B",
  "previousPlaceId": "18c90123-9981-4d11-b021-99a01238de44",
  "replacementPlaceId": "77a12900-4410-4b22-910a-55f81029cb11",
  "bannerEs": "Bodega La Pampa sin cupo → Subgrupo B reasignado a Viñedo Familiar El Molino (10:35–11:35, cupo verificado).",
  "bannerEn": "La Pampa Winery full → Subgroup B reassigned to El Molino Family Vineyard (10:35–11:35, verified capacity).",
  "newReservationId": null,
  "updatedItinerary": { "...": "Objeto ItineraryResponse completo actualizado" }
}
```
*(Si `autoDispatchNotification = true` y viene `X-Client-Session-Id`, crea además la nueva reserva `pending` y notifica por Telegram al nuevo establecimiento devolviendo `newReservationId`. Cuando el replan se dispara desde un rechazo en Telegram, siempre usa `autoDispatchNotification = false` para que el organizador confirme el envío con 1 toque en la app).*

---

### 4.4 `POST /api/v1/routes/generate-llm-only` — LLM crudo sin RAG (Solo para `/evaluation`)
- **Autenticación:** Header `X-Eval-Key: <Evaluation__Key>`.
- **Entrada:** Mismo `RouteRequest` de [02-postgis-and-baseline.md](02-postgis-and-baseline.md).
- Consulta a `gemini-2.5-flash` (`ThinkingBudget = 0`) **sin pasar catálogo, sin PostGIS y sin cupos reales**, pidiendo un itinerario estructurado para medir objetivamente en `/evaluation` cuántas veces inventa establecimientos, sobrevende el aforo de bodegas familiares, yerra presupuestos o concentra todo en bodegas industriales.
- **Qué devuelve (`200 OK` — `RawLlmRouteResponse`, contrato 1:1 con `/evaluation`):**
```json
{
  "cityId": "tarija",
  "model": "gemini-2.5-flash",
  "stops": [
    {
      "order": 1,
      "placeName": "Bodega Campos de Solana",
      "category": "winery",
      "assignedPartySize": 24,
      "estimatedPricePerPersonCentavos": 5000,
      "arrivalTime": "10:30",
      "departureTime": "12:00",
      "reason": "Bodega reconocida del valle."
    }
  ],
  "estimatedTotalCentavos": 180000,
  "metrics": {
    "totalLatencyMs": 1240,
    "llmLatencyMs": 1225,
    "promptTokens": 280,
    "outputTokens": 310,
    "estimatedCostUsdMicros": 859
  }
}
```

---

## 5. Catálogo de Errores de este Módulo

| HTTP | `code` | Cuándo ocurre | Endpoint |
|---|---|---|---|
| `404` | `ITINERARY_NOT_FOUND` | `itineraryId` inexistente. | `replan-stop` |
| `404` | `STOP_NOT_IN_ITINERARY` | `rejectedPlaceId` no forma parte de las paradas actuales del itinerario. | `replan-stop` |
| `422` | `NO_REPLACEMENT_AVAILABLE` | Ningún otro establecimiento de la ciudad tiene cupo libre y presupuesto compatible en esa franja horaria exacta. | `replan-stop` |
| `401` | `ADMIN_KEY_INVALID` / `EVAL_KEY_INVALID` | Llave faltante o incorrecta en endpoints internos. | `rebuild`, `generate-llm-only` |

---

## 6. Checklist de Verificación (Definition of Done)

- [ ] `POST /api/v1/routes/generate-ai` para `24` personas en Tarija genera rotación `Subgrupo A + Subgrupo B` en viñedos familiares + almuerzo grupal con `0` sobreventas y `0` exceso de presupuesto.
- [ ] `POST /api/v1/itineraries/{id}/replan-stop` reemplaza una parada en `< 1.8 s` manteniendo intactas las demás paradas y rellenando `lastReplanBannerEs`/`En`.
