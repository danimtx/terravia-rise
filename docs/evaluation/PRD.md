# PRD — Suite de Evaluación, Evidencia de IA y Defensa Técnica (`/evaluation`)

## 1. Propósito del Proyecto

El proyecto `/evaluation` es una aplicación de consola automatizada en **C# (.NET 10)** más la documentación de gobernanza (`AI_DISCLOSURE.md` y Guía de Defensa) diseñada específicamente para ganar con puntaje perfecto el **Criterio B (25 puntos — 1er Criterio Oficial de Desempate)**, respaldar el **Criterio E (10 puntos — Mitigación de alucinaciones y sesgos)** y el **Criterio F (Costos reales de operación)**.

En lugar de presentar afirmaciones subjetivas en diapositivas, `/evaluation` ejecuta **20 escenarios reproducibles de P5** contra el servidor real midiendo matemáticamente qué aporta nuestra arquitectura híbrida frente a dos líneas base:
1. **`LLM Puro sin RAG` (`POST /api/v1/routes/generate-llm-only`):** Demuestra qué pasa cuando se usa IA generativa sin base de datos de cupos ni validación determinista (inventa locales, sobrevende el aforo de bodegas familiares, yerra en aritmética de Bs y concentra $> 85\%$ de las recomendaciones en las 3 bodegas industriales conocidas).
2. **`Baseline Tradicional Sin IA` (`POST /api/v1/routes/generate-baseline`):** Demuestra qué resuelve bien el código determinista puro (`0%` error de presupuesto y cupos, `< 100 ms`), pero dónde se queda corto frente a intenciones semánticas complejas, matices bilingües y explicaciones contextualizadas para grupos.
3. **`TerraVia RAG Híbrido + Contingencia` (`POST /api/v1/routes/generate-ai` + `replan-stop`):** Demuestra cómo la combinación de reglas duras en C# + PostGIS/`pgvector` + Equidad Territorial + Gemini Structured Outputs logra **`0.0%` alucinaciones**, **`0.0%` sobreventa de cupos**, **`0.0%` exceso de presupuesto**, alta coincidencia semántica, **distribución equitativa hacia pequeños productores** y reorganización automática ante cancelaciones en `< 2 s`.

---

## 2. Entregables Auditables que Genera este Proyecto

| Archivo Generado / Documento | Propósito frente al Jurado | Prioridad |
|---|---|---|
| `evaluation/datasets/p5_scenarios.json` | 20 casos de prueba variados (delegaciones de `24–40 pax`, parejas en trufi, turistas en inglés, horarios límite de retorno y cancelaciones en ruta). | **T0** |
| `evaluation/RESULTS.md` | Reporte Markdown autogenerado con tablas comparativas reales (latencia p50/p95, tasa de alucinación, violación de cupos, cumplimiento de presupuesto, % productores familiares y costo en USD por 1,000 rutas). | **T0** |
| `evaluation/results.json` | Evidencia cruda auditable caso por caso con timestamps y conteo exacto de tokens. | **T0** |
| `AI_DISCLOSURE.md` *(en raíz del repo)* | Declaración formal exigida por el reglamento: herramientas de IA usadas en desarrollo vs. decisiones de arquitectura/dominio tomadas por el equipo humano, y qué módulos del producto usan IA vs. código determinista. | **T0** |
| Guía de Defensa Técnica (`02-ai-disclosure-and-defense-guide.md`) | Resumen ejecutivo de cómo funciona cada módulo internamente para que **cualquier integrante del equipo** responda con solvencia la ronda de preguntas de 3–5 minutos. | **T0** |

---

## 3. Alcance por `devspecs`

1. **[01-benchmark-suite-and-metrics.md](devspecs/01-benchmark-suite-and-metrics.md):** Especificación del runner C#, estructura de los 20 casos de prueba P5, fórmulas exactas de las 7 métricas comparativas y plantilla de `RESULTS.md`.
2. **[02-ai-disclosure-and-defense-guide.md](devspecs/02-ai-disclosure-and-defense-guide.md):** Estructura obligatoria de `AI_DISCLOSURE.md`, protocolo de commits orgánicos durante las 11.5 horas efectivas y banco de preguntas y respuestas técnicas del jurado.
