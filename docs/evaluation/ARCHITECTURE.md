# Arquitectura de la Suite de Evaluación — TerraVia (`/evaluation`)

## 1. Diseño Ligero en el Mismo Ecosistema (.NET 10)

La suite de evaluación se construye como un proyecto de consola independiente en **C# (.NET 10)** sin requerir Python ni entornos virtuales adicionales en las laptops del equipo, pudiendo ejecutarse con un único comando (`dotnet run --project evaluation/TerraVia.Evaluation`) en menos de **45 segundos**.

```mermaid
flowchart LR
  JSON["datasets/p5_scenarios.json (20 Casos P5)"] --> Runner["BenchmarkRunner (C# .NET 10)"]
  Runner -->|"GET /cities/tarija/catalog (Ground Truth)"| API["Backend TerraVia.Api"]
  Runner -->|"1. POST /routes/generate-baseline"| API
  Runner -->|"2. POST /routes/generate-ai"| API
  Runner -->|"3. POST /routes/generate-llm-only (X-Eval-Key)"| API
  Runner -->|"4. POST /itineraries/{id}/replan-stop"| API
  Runner --> Scorer["MetricsCalculator (Alucinación, Cupos, Presupuesto, Equidad, Costo)"]
  Scorer --> MD["evaluation/RESULTS.md"]
  Scorer --> RAW["evaluation/results.json"]
```

---

## 2. Estructura de Carpetas de `/evaluation`

```text
evaluation/
├── TerraVia.Evaluation.csproj       # Consola .NET 10 (solo System.Net.Http.Json + System.Text.Json)
├── datasets/
│   └── p5_scenarios.json            # 20 escenarios etiquetados con expectedIntentTags y simulateCancelFirstWinery
├── src/
│   ├── Program.cs                   # Lee URL y X-Eval-Key, corre los 20 casos y escribe reportes
│   ├── ScenarioModels.cs            # Modelos de entrada y verdad terreno del catálogo
│   ├── MetricsCalculator.cs         # Evalúa exactitud de lugares, cupos, centavos, tags y fairness
│   └── MarkdownReportWriter.cs      # Formatea RESULTS.md listo para subir a GitHub
├── RESULTS.md                       # Reporte generado con datos reales de la corrida
└── results.json                     # Evidencia completa serializada
```

---

## 3. Reglas de Ejecución Confiable en el Evento

1. **Exención de Rate Limiting (`X-Eval-Key`):** Todas las peticiones del runner envían el header `X-Eval-Key: <Evaluation__Key>` para no disparar `429 RATE_LIMITED` al ejecutar `60+` llamadas consecutivas ([Backend Devspec 01](../backend/devspecs/01-core-and-db-basics.md)).
2. **Concurrencia controlada (`MaxDegreeOfParallelism = 2`):** Evita saturar la cuota por minuto (RPM) de Gemini API durante la corrida y produce mediciones realistas de latencia `p50` y `p95`.
3. **Verdad Terreno Dinámica (*Ground Truth*):** Antes de correr los escenarios, el runner descarga `GET /api/v1/cities/tarija/catalog` y `GET /api/v1/cities/santa-cruz/catalog` para verificar contra la base real cada parada de `RawLlmRouteResponse` (devuelta por `POST /api/v1/routes/generate-llm-only`, contrato en [Backend Devspec 03](../backend/devspecs/03-embeddings-and-ai-rag.md)): si los nombres normalizados existen en el catálogo, si respetan `maxCapacity` y cuánto difieren sus precios estimados del precio real.
