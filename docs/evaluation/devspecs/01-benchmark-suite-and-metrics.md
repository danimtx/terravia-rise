# Devspec 01 (Evaluation) — Suite de Benchmarks P5 y Cálculo de Métricas

## 1. Objetivo y Concordancia

Implementar el ejecutor automatizado que corre **20 casos de prueba representativos de P5** contra los tres motores del backend y contra el endpoint de contingencia (`replan-stop`), generando tablas comparativas auditables en `evaluation/RESULTS.md` y `evaluation/results.json`.

- **Concordancia directa:** Consume `GET /api/v1/cities/{cityId}/catalog`, `POST /api/v1/routes/generate-baseline`, `POST /api/v1/routes/generate-ai`, `POST /api/v1/routes/generate-llm-only` y `POST /api/v1/itineraries/{id}/replan-stop` ([Backend Devspecs 02 y 03](../../backend/PRD.md)).

---

## 2. Composición Exacta de los 20 Escenarios (`datasets/p5_scenarios.json`)

| Categoría de Escenario P5 | Cantidad | Qué pone a prueba |
|---|---|---|
| **G1. Delegaciones y Congresos (`18 a 40 pax`, `mobility = "charter"`)** | `6 casos` | Verifica que `Baseline` y `TerraVia IA` dividan el grupo en **Subgrupos `A` y `B`** para visitar viñedos familiares (`cupo 12–15`) sin sobrevenderlos, mientras `LLM sin RAG` manda grupos de 30 personas a fincas pequeñas o concentra todo en bodegas industriales. |
| **G2. Visitantes Independientes Sin Auto (`1 a 6 pax`, `mobility = "transit"`)** | `6 casos` | Evalúa caminatas a paradas reales de trufi, presupuestos ajustados (`Bs 120 – Bs 300`) e intenciones semánticas específicas (*"vino patero pisado a pie"*, *"cangrejitos en Tomatitas"*, *"queso de cabra artesanal"*). |
| **G3. Ventanas Vespertinas Críticas y Restricciones Duras** | `4 casos` | Rutas que terminan cerca de las `18:00–19:00` hacia Chocloca/Calamuchita para comprobar que el **Escudo de Retorno Seguro** (`lastReturnDeparture`) impida dejar personas varadas. |
| **G4. Internacional (`EN`) y Escalabilidad Multiciudad (`santa-cruz`)** | `4 casos` | Consultas en inglés de visitantes extranjeros y recorridos en Samaipata para validar cobertura bilingüe y arquitectura multiciudad. |

> **Prueba adicional de Contingencia (`simulateCancelFirstWinery = true` en 8 de los 20 casos):** Tras generar la ruta con `generate-ai`, el runner selecciona la primera parada de categoría `"winery"` (o `stops[0]` si no hay bodega) e invoca automáticamente `POST /api/v1/itineraries/{id}/replan-stop` (pasando `rejectedPlaceId`, `subgroupLabel` de esa parada y `autoDispatchNotification = false`), verificando que el itinerario reorganizado siga cumpliendo `withinBudget`, `capacityVerified` y `returnGuaranteed`.

### Formato JSON de cada escenario
```json
{
  "id": "P5-DEL-01",
  "title": "Delegación universitaria 24 pax desde Santa Cruz buscando vino patero y chancho a la cruz",
  "expectedIntentTags": ["vino_patero", "familiar", "chancho_a_la_cruz"],
  "simulateCancelFirstWinery": true,
  "request": {
    "cityId": "tarija",
    "date": "2026-11-28",
    "startTime": "10:00",
    "endTime": "16:30",
    "budgetCentavos": 240000,
    "partySize": 24,
    "groupType": "delegation",
    "originRegion": "santa_cruz",
    "mobility": "charter",
    "intent": "Delegación de 24 estudiantes, queremos conocer viñedos familiares de vino patero sin aglomeraciones y almorzar chancho a la cruz",
    "language": "es",
    "excludePlaceIds": []
  }
}
```

---

## 3. Las 7 Métricas Auditables (`MetricsCalculator.cs`)

Para cada uno de los 3 motores (`LLM Puro sin RAG` sobre `RawLlmRouteResponse` de [Backend Devspec 03](../../backend/devspecs/03-embeddings-and-ai-rag.md), `Baseline Sin IA` y `TerraVia RAG Híbrido` sobre `ItineraryResponse`):

1. **Tasa de Alucinación de Establecimientos (%):** Porcentaje de paradas sugeridas cuyo `placeId` (en Baseline/IA) o `placeName` normalizado sin tildes/minúsculas (en `RawLlmRouteResponse`) **no existe** en el catálogo real de la ciudad. *(Meta TerraVia: **`0.0%`**).*
2. **Tasa de Violación de Cupo / Sobreventa (%):** Porcentaje de paradas donde las personas asignadas superan el `maxCapacity` real del establecimiento (en `LLM sin RAG`, cuando manda `24` personas juntas a una bodega artesanal de `14` cupos). *(Meta TerraVia: **`0.0%`** gracias a `CapacityChecker` + `Subgrupo A/B`).*
3. **Cumplimiento Exacto de Presupuesto (%):** Porcentaje de itinerarios cuyo costo real recalculado con tarifas verdaderas de BD es $\le$ `request.budgetCentavos`. *(Meta TerraVia y Baseline: **`100.0%`**).*
4. **Cobertura de Intención Semántica (`Recall@Tags` %):** Porcentaje de `expectedIntentTags` del escenario presentes en las etiquetas reales de los lugares seleccionados. *(Demuestra la ventaja clara de `TerraVia RAG Híbrido` sobre `Baseline Sin IA`).*
5. **Índice de Equidad Territorial (% Pequeños Productores):** Proporción de paradas asignadas a establecimientos `family`, `artisanal` o `community` frente a `industrial`. *(Demuestra la mitigación del sesgo de popularidad del Criterio E).*
6. **Éxito y Latencia de Reorganización ante Cancelación (`replan-stop`):** Porcentaje de simulaciones de cancelación resueltas válidamente y su latencia media en `ms`.
7. **Latencia (`p50` / `p95` ms) y Costo Operativo Real (`USD` por 1 y por 1,000 rutas):** Calculado desde `metrics.promptTokens`, `metrics.outputTokens` y `estimatedCostUsdMicros`.

---

## 4. Estructura de Salida de `evaluation/RESULTS.md`

El comando genera un archivo Markdown limpio con:
1. **Tabla Resumen Comparativa de los 3 Motores** sobre los 20 escenarios P5.
2. **Tabla de Resiliencia ante Cancelaciones** (8 escenarios de rechazo en ruta).
3. **Proyección Económica de Sostenibilidad (Criterio F):** Costo medido en Gemini 2.5 Flash por cada `1,000` itinerarios grupales coordinados (típicamente `< USD 1.50` por cada `1,000` rutas generadas).
4. **Matriz "Dónde usamos IA vs. Dónde usamos Código Determinista"** (exigida textualmente por los 8 puntos del Criterio B).

---

## 5. Checklist de Verificación (Definition of Done)

- [ ] `dotnet run --project evaluation/TerraVia.Evaluation` termina con código `0` en `< 60 s`.
- [ ] `evaluation/RESULTS.md` muestra `0.0%` alucinaciones y `0.0%` sobreventa de cupos en `TerraVia RAG Híbrido`, superando en cobertura semántica al `Baseline Sin IA` y superando en exactitud/equidad al `LLM Puro sin RAG`.
