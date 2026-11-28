# PRD — Backend de TerraVia (`/backend`)

## 1. Propósito del Proyecto

El Backend de **TerraVia** es una API REST en **ASP.NET Core (.NET 10, C#)** que resuelve de forma integral **P5 (Visitas grupales y experiencias con varios establecimientos)** y **P4 (Gestión de disponibilidad del anfitrión rural)** en el Valle Central de Tarija, sobre una arquitectura multiciudad (`cityId`) y multicategoría (`category`) lista para escalar a Santa Cruz y el resto de Bolivia.

Actúa como **único orquestador y único punto de escritura**: verifica disponibilidad simultánea por franja horaria en múltiples establecimientos, distribuye delegaciones grandes en **Subgrupos `A` y `B`** para incluir a pequeños productores sin saturarlos, adapta la logística entre trufi público y transporte grupal contratado, coordina confirmaciones en paralelo por **Telegram**, **reorganiza automáticamente el recorrido cuando un local cancela**, responde al productor su **calendario de días y horas ocupadas** y genera estadísticas institucionales anónimas.

---

## 2. Problemas de P5 y P4 que Resuelve el Backend

1. **Coordinación Multi-Establecimiento y Cupos Reales (`P5` / `P4`):** Verifica en milisegundos el aforo disponible (`COALESCE(capacity_override, max_capacity) - ocupados_en_franja`) de bodegas, viñedos y comedores antes de armar cualquier itinerario, impidiendo reservas superpuestas o sobreventa.
2. **Distribución Inteligente de Grupos Grandes sin Excluir al Pequeño Productor (`P5` + `Criterio E`):** Si una delegación (`ej. 24 personas`) supera el cupo de un viñedo familiar (`14 cupos`), el motor determinista activa el **Modo Rotación (`Subgrupo A` y `Subgrupo B`)** entre dos bodegas artesanales cercanas en la misma franja y luego reúne a todo el grupo en un comedor campestre amplio.
3. **Logística Rural Dual (`1–6 pax` vs. `7–60 pax`):**
   - **Modo Trufi Público (`transit`):** Calcula caminatas PostGIS hasta paradas reales, tarifas en Bs y aplica el **Escudo de Retorno Seguro** (`lastReturnDeparture`).
   - **Modo Transporte Grupal (`charter`):** Dimensiona unidades de transporte grupal contratado (`CharterMinibusCap = 15` pax por unidad, escalando de `1` a `4` unidades hasta `60` pax), calcula y prorratea costos en centavos y suma un margen operativo de ascenso/descenso grupal (`+8 min` por parada).
4. **Confirmación Simultánea + Contingencia Automática ante Cancelación (`P5`):**
   - Un solo llamado (`POST /itineraries/{id}/confirm-all`) notifica en paralelo a todos los establecimientos del recorrido.
   - Si un anfitrión toca **`[❌ Sin cupo]`** en Telegram, el backend invoca automáticamente al **Motor de Contingencia (`ReplanStopUseCase`)**: reemplaza únicamente esa parada por otra abierta en ese mismo horario, cercana, con cupo suficiente y dentro del presupuesto restante.
5. **Anfitrión Rural "Cero Teclado" con Calendario en Telegram (`P4` / `P5`):** El dueño de la bodega no usa paneles web: confirma con 1 botón, consulta en cualquier momento **qué días y horas tiene ocupados** (`/agenda`, `/semana`, botón `[📅 Ver mi agenda]` o preguntando por nota de voz/texto) y publica platos/vinos o cambios de aforo del día enviando un audio de 10 segundos.
6. **Sesión Sin Login ni Bloqueo por IP + Analítica Institucional:** Provee un broker cacheado de sesión (`POST /auth/session`) que evita el límite por IP de Wi-Fi compartido en Supabase Auth, y expone `GET /cities/{cityId}/stats` con métricas agregadas de visitas y procedencia (`originRegion`) para instituciones de turismo.

---

## 3. Alcance Funcional y Priorización (`T0` vs `T1`)

| Bloque / Devspec | Funcionalidades incluidas | Prioridad |
|---|---|---|
| **01. Core, Sesión Cacheada y Analítica** (`01-core-and-db-basics.md`) | Salud (`/health`), broker de token técnico sin login ni rate-limit por IP (`POST /auth/session` + `X-Client-Session-Id`), ciudades (`GET /cities`), lectura de itinerario (`GET /itineraries/{id}`), estado de reservas individual y por recorrido (`GET /reservations/{id}`, `GET /itineraries/{id}/reservations`), estadísticas institucionales (`GET /cities/{cityId}/stats`) y reset de demo (`POST /admin/demo/reset`). | **T0** (Imprescindible) |
| **02. PostGIS, Cupos, Subgrupos y Baseline Sin IA** (`02-postgis-and-baseline.md`) | Catálogo con `maxCapacity` y `zone` (`GET /cities/{cityId}/catalog` + `ETag`), verificador de solapamiento de cupos, **Planificador de Subgrupos `A`/`B`**, logística dual (`transit`/`charter`/`car`) y motor determinista **Sin IA** (`POST /routes/generate-baseline`). | **T0** (`ETag` 304 es **T1**) |
| **03. Embeddings, RAG Híbrido y Contingencia** (`03-embeddings-and-ai-rag.md`) | Indexador `vector(768)` (`POST /admin/embeddings/rebuild`), Motor **RAG Híbrido** con equidad territorial (`POST /routes/generate-ai`), **Replanificador ante Cancelaciones** (`POST /itineraries/{id}/replan-stop`) y comparador **LLM puro sin RAG** (`POST /routes/generate-llm-only`). | `rebuild`, `generate-ai` y `replan-stop`: **T0** · `generate-llm-only`: **T1** |
| **04. Telegram Paralelo, Auto-Replan, Agenda y Voz** (`04-telegram-hitl-and-voice.md`) | Reserva individual (`POST /reservations`), **Confirmación Simultánea del Recorrido** (`POST /itineraries/{id}/confirm-all`), **disparo automático de replanificación al rechazar en Telegram**, **Agenda / Calendario del productor** (`/agenda`, `/semana`, botón y consulta por voz) y novedades `.ogg` bilingües. | Confirmación paralela, auto-replan y `/agenda`: **T0** · Audio novedades y expirador: **T1** |

---

## 4. Reglas de Negocio Innegociables

1. **Dinero exclusivamente en centavos enteros (`int`):** `Bs 25.00` = `2500`. Prohibido usar `float` o `double`.
2. **Tope estricto de presupuesto grupal:** `budget.totalCentavos` **jamás** supera `request.budgetCentavos` (ni en el armado inicial ni al replanificar una parada cancelada).
3. **Cero sobreventa de cupos:** Ninguna parada asignada a `assignedPartySize` personas es válida si `occupiedSpotsInSlot + assignedPartySize > effectiveMaxCapacity`.
4. **Escudo de Retorno Seguro (`mobility = "transit"`):** La llegada a la parada de regreso jamás puede superar `lastReturnDeparture`.
5. **Cero lugares inventados + Fallback en `8 s`:** Gemini recibe únicamente UUIDs reales pre-filtrados en un `enum` cerrado; si tarda $> 8\text{ s}$ o falla, `generate-ai` responde `200 OK` con `engine = "ai_fallback_baseline"`.
6. **Supervisión humana obligatoria (*Human-in-the-loop*):**
   - Toda reserva nace en `pending` y requiere clic explícito del anfitrión.
   - Cuando una parada rechazada en Telegram se reorganiza automáticamente, la nueva parada se inserta lista en el itinerario (`autoDispatchNotification = false`) e informa en tiempo real al organizador para que confirme con 1 clic el envío de la notificación al nuevo establecimiento.
   - Las novedades por voz nacen en `draft` hasta que el productor toca `[✅ Publicar]`.
7. **Privacidad y cero credenciales en código:** Cero nombres/teléfonos de visitantes; el usuario técnico de Supabase Auth se lee exclusivamente desde variables de entorno del Backend.

---

## 5. Requisitos No Funcionales (SLAs para Demo y Evaluación)

| Métrica | Objetivo |
|---|---|
| Latencia `POST /auth/session` (en caché) | $< 15\text{ ms}$ (`0` llamadas a Supabase salvo 1 renovación cada 45 min) |
| Latencia `POST /routes/generate-baseline` | $< 300\text{ ms}$ (p95) |
| Latencia `POST /routes/generate-ai` | p50 $< 2.5\text{ s}$, p95 $< 6.0\text{ s}$, tope duro $< 9.0\text{ s}$ |
| Latencia `POST /itineraries/{id}/replan-stop` | $< 1.8\text{ s}$ (reorganización acotada de 1 parada) |
| Tasa de sobreventa de cupo o exceso de presupuesto | **0.0%** (garantizado por dominio + suite `/evaluation`) |
| Explicabilidad para Defensa Técnica | C# directo sin `MediatR`, `AutoMapper` ni `EF Core` |
