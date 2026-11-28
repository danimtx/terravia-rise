# Devspec 02 (Mobile) — Armador Multi-Perfil (`1..60 pax`) y Comparador en Vivo "Rayos X"

## 1. Objetivo y Concordancia

Construir la **Pantalla 2 (`RouteBuilderScreen`)** adaptada a todos los actores de **P5** (visitante independiente, delegación/congreso y operador turístico) y el panel **"Modo Rayos X" (`XRayComparisonSheet`)** que demuestra en vivo frente al jurado por qué nuestra arquitectura **RAG Híbrida + Reglas Deterministas** supera al enfoque tradicional **Sin IA** *(nota: solo se especifican funcionalidades, controles y contratos de datos; el estilo visual seguirá las imágenes de referencia de UI del equipo)*.

- **Concordancia directa:** Consume `POST /api/v1/routes/generate-ai` ([Backend Devspec 03](../../backend/devspecs/03-embeddings-and-ai-rag.md)) y `POST /api/v1/routes/generate-baseline` ([Backend Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md)) usando exactamente el mismo payload `RouteRequest`.

---

## 2. Diseño Funcional del Armador (`RouteBuilderScreen`)

### 2.1 Presets Rápidos de 1 Toque (Aceleradores de Demo en Vivo)
En la parte superior incluye 3 chips de carga instantánea para no perder segundos tipeando en el escenario:
1. **`🎓 Delegación 24 pax (Rotación P5)`:** Carga `partySize = 24`, `groupType = "delegation"`, `originRegion = "santa_cruz"`, `mobility = "charter"`, `budget = Bs 2,400`, `10:00–16:30`, intención: *"Delegación universitaria interesada en viñedos familiares de vino patero y almuerzo de chancho a la cruz"*.
2. **`🎒 Pareja Sin Auto en Trufi`:** Carga `partySize = 2`, `groupType = "independent"`, `originRegion = "la_paz"`, `mobility = "transit"`, `budget = Bs 200`, `10:00–17:30`, intención: *"Viñedo artesanal tranquilo atendido por sus dueños y comida típica cerca de parada de trufi"*.
3. **`🌍 Foreign Visitors (EN)`:** Cambia idioma a `EN`, `partySize = 4`, `originRegion = "international"`, `mobility = "transit"`, `budget = Bs 450`, intención: *"Authentic small family winery, artisanal singani tasting and countryside view"*.

### 2.2 Controles del Formulario y Reglas de UX Inteligente
1. **Tipo de Grupo y Cantidad (`partySize: 1..60`):**
   - Selector segmentado: `Independiente (1–6)` | `Delegación / Congreso (7–60)` | `Operador`.
   - Contador / slider de personas.
   - **Auto-ajuste logístico inteligente:** Si el usuario sube `partySize > 8` teniendo seleccionado `"transit"` (`Trufi Público`) o `partySize > 10` teniendo seleccionado `"car"` (`Auto Propio`), el formulario cambia automáticamente `mobility` a **`"charter"` (`Transporte Grupal Expreso`)** mostrando una nota informativa: *"Para grupos grandes se activa logística en minibús/expreso contratado (unidades de 15 pax) con margen grupal en paradas"*.
2. **Procedencia del Grupo (`originRegion` — Requisito de Estadísticas P5):**
   - Selector desplegable limpio (*"¿De dónde nos visitan?"*): `Santa Cruz`, `La Paz`, `Tarija`, `Cochabamba`, `Chuquisaca`, `Oruro / Potosí`, `Beni / Pando`, `Exterior / Internacional`.
3. **Presupuesto Total del Grupo en Bolivianos (`Bs`):**
   - Slider dinámico que ajusta su rango según `partySize` (ej. de `Bs 50` a `Bs 1,000` para parejas, y hasta `Bs 15,000` para delegaciones grandes), mostrando debajo el equivalente por persona (`"Equivale a Bs 100 / persona"`). Al enviar, multiplica por `100` (`budgetCentavos`).
4. **Ventana Horaria (`startTime` – `endTime`) y Movilidad (`transit` | `charter` | `car`):**
   - Selectores rápidos de hora (`09:00` a `18:00` por defecto).
5. **Intención en Lenguaje Natural (`intent`, máx 240 chars):**
   - Campo de texto corto de 2 líneas para preferencias culturales, gastronómicas o de ritmo del grupo.
6. **Botón Principal:** **`[✨ Generar Recorrido Coordinado]`**
   - Invoca `POST /api/v1/routes/generate-ai`, guarda el resultado en `LocalCacheStore` como itinerario activo y navega automáticamente a la pestaña **3 (`Mi Recorrido`)**.

---

## 3. Comparador en Vivo "Modo Rayos X" (`XRayComparisonSheet`)

Para asegurar los **25 puntos del Criterio B (1er criterio de desempate)** durante el mismo demo:
- En la cabecera de `ActiveItineraryScreen` aparece un botón compacto **`[⚡ Rayos X: Con IA vs. Sin IA]`**.
- Al tocarlo, si aún no se ejecutó la contraparte, llama a `POST /api/v1/routes/generate-baseline` enviando **exactamente el mismo `RouteRequest`** con el que se armó la ruta actual y muestra una comparativa lado a lado con datos reales medidos en vivo:

| Indicador Mostrado en Pantalla | Motor `TerraVia IA (RAG Híbrido)` | Motor `Tradicional Sin IA (Baseline)` |
|---|---|---|
| **Paradas elegidas y distribución** | Lista de paradas + badge `Subgrupo A / B` + razones semánticas contextuales | Selección puramente *greedy* por coincidencia literal de palabras y precio |
| **Coincidencia con la intención (`matchedIntentTags`)** | Destaca matices semánticos comprendidos (ej. *"atendido por dueños"*, *"horno de barro"*) | Solo coincide si la palabra exacta estaba en `tags` |
| **Participación de pequeños productores** | `(budget.localEconomyShareBp / 100.0).toStringAsFixed(bp % 100 == 0 ? 0 : 1)` % (ej. **`100% Economía Familiar/Artesanal`**) | Menor sensibilidad cultural sin embeddings |
| **Garantías Deterministas (C#)** | `✅ Cupo verificado` · `✅ Tope Bs respetado` · `✅ Retorno seguro` | `✅ Cupo verificado` · `✅ Tope Bs respetado` |
| **Latencia y Costo Real de Cómputo** | Ej. `1,420 ms` · `1,840 in / 310 out tokens` · **`USD 0.0013` (`Bs 0.009`)** | Ej. `85 ms` · `0 tokens` · `USD 0.0000` |

Incluye al pie una nota explicativa breve lista para el jurado: *"¿Qué usa IA y qué NO? La IA comprende intención semántica y explica el recorrido; el código determinista C# verifica aforos por hora, divide subgrupos, calcula centavos y garantiza horarios de transporte"*.

---

## 4. Checklist de Verificación (Definition of Done)

- [ ] Tocar el preset `🎓 Delegación 24 pax` y pulsar `Generar` produce en `< 2.5 s` una ruta con `hasSubgroupRotation == true`.
- [ ] Intentar un presupuesto imposible (ej. `Bs 50` para `10` personas) muestra de forma amigable el detalle devuelto por `422 BUDGET_INFEASIBLE` sin pantallas rojas de excepción.
- [ ] Abrir `⚡ Rayos X` ejecuta `/generate-baseline` con el mismo request y muestra latencia en `ms`, tokens y costo en fracción de centavo de dólar/boliviano.
