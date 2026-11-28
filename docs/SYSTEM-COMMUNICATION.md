# Comunicación entre Componentes — TerraVia (`P5` + `P4`)

Resumen ejecutivo de cómo interactúan los 4 proyectos del monorepo y los servicios externos para resolver **P5 (Visitas grupales y experiencias con varios establecimientos)** y **P4 (Gestión de disponibilidad del anfitrión rural)**.

```mermaid
flowchart LR
  App["App Móvil (Flutter)"] -->|"1. HTTP REST + X-Client-Session-Id"| API["Backend API (ASP.NET Core .NET 10)"]
  App -->|"2. Realtime WebSocket (Token cacheado)"| SB["Supabase (Postgres + PostGIS + pgvector)"]
  API -->|"3. SQL / Dapper (Session Pooler IPv4)"| SB
  API -->|"4. Embeddings + Structured JSON + Audio"| GEM["Gemini API (2.5 Flash)"]
  API <-->|"5. Bot (Polling local / Webhook nube)"| TG["Telegram Bot API"]
  TG <--> PROD["Anfitriones Rurales (Bodegas / Comedores)"]
  EVAL["Suite Evaluation (C#)"] -->|"6. HTTP REST + X-Eval-Key"| API
```

## Rol de cada componente

1. **App Móvil (`/mobile` — Flutter):** Interfaz bilingüe (`ES/EN`) tanto para **visitantes independientes (`1–6 pax`)** como para **organizadores de grupos, congresos y operadores (`7–60 pax`)**, más una vista de **Estadísticas Institucionales**. Nunca muestra pantallas de login: genera un `clientSessionId` local al instalar y solicita al Backend un token de lectura compartido para `Supabase Realtime` (evitando el límite de IP de Wi-Fi compartido).
2. **Backend (`/backend` — ASP.NET Core C#):** Cerebro y **único escritor** en base de datos. Verifica cupos reales por franja horaria, divide delegaciones grandes en **Subgrupos `A` y `B`** para no saturar bodegas familiares, calcula logística en trufi público o minibús grupal, confirma múltiples establecimientos en paralelo, **reorganiza automáticamente paradas canceladas** y atiende al productor por Telegram.
3. **Base de Datos (`/database` — Supabase):** Almacena ciudades, establecimientos con coordenadas (`PostGIS`), vectores (`pgvector`) y `max_capacity`, líneas/paradas de transporte rural, itinerarios, reservas con horario de entrada/salida, novedades diarias y la vista `v_institutional_tourism_stats`. Notifica cambios en `< 200 ms` mediante `Supabase Realtime`.
4. **Gemini API (`gemini-2.5-flash` + `gemini-embedding-001`):** Genera vectores de 768 dimensiones, selecciona y redacta razones bilingües sobre candidatos reales con cupo verificado (`0%` alucinaciones), y procesa mensajes o **notas de voz `.ogg`** del productor (tanto para actualizar disponibilidad/menú del día como para responder consultas sobre su agenda).
5. **Telegram Bot:** Canal "Cero Teclado" para los anfitriones rurales. Les permite:
   - Confirmar o rechazar reservas grupales/individuales con 1 toque (`[✅ Confirmar]` / `[❌ Sin cupo]`).
   - Consultar en cualquier momento **su calendario de días y horas ocupadas** (`/agenda`, `/semana`, botón `[📅 Ver mi agenda]` o preguntando por audio/texto) y recibir el resumen actualizado tras cada confirmación.
   - Publicar novedades o cambios de cupo del día por nota de voz o texto.
6. **Evaluation (`/evaluation` — Consola C#):** Ejecuta 20 escenarios reales de P5 contra `generate-llm-only`, `generate-baseline`, `generate-ai` y `replan-stop`, generando métricas verificables de precisión de cupos, presupuestos, equidad territorial, latencia y costos en USD.

---

## Los 6 flujos principales de punta a punta

1. **Arranque sin Login ni Bloqueo de IP + Caché Offline:**
   `App` genera `X-Client-Session-Id` local $\rightarrow$ pide `POST /api/v1/auth/session` (`Backend` autentica 1 usuario técnico pre-creado en Supabase y cachea el JWT por 45 min para todos los dispositivos del salón) $\rightarrow$ `GET /api/v1/cities/tarija/catalog` descarga lugares, aforos y rutas de trufi y los guarda en disco para **Modo Avión**.
2. **Armado de Ruta Multi-Establecimiento y Rotación de Subgrupos:**
   `App` envía `POST /api/v1/routes/generate-ai` (ej. `partySize = 24`, `originRegion = "santa_cruz"`, `mobility = "charter"`) $\rightarrow$ `Backend` consulta PostGIS + `pgvector` + cupos ocupados por hora $\rightarrow$ si `24` supera el aforo de una bodega artesanal (`14`), `GroupDistributionPlanner` divide en **Subgrupo A (12) y Subgrupo B (12)** en dos viñedos cercanos y los reúne en un comedor amplio (`60 cupos`) $\rightarrow$ `Gemini` redacta la narrativa ES/EN $\rightarrow$ `Backend` valida presupuesto en centavos.
3. **Confirmación Simultánea de Todo el Recorrido (*Human-in-the-loop* en paralelo):**
   Organizador toca **`[Confirmar todo el recorrido]`** $\rightarrow$ `POST /api/v1/itineraries/{id}/confirm-all` $\rightarrow$ `Backend` inserta reservas `pending` con franja `[arrival_time, departure_time]` y envía en paralelo tarjetas interactivas a los Telegram de todos los locales $\rightarrow$ `App` muestra el semáforo en vivo vía `Supabase Realtime` (con polling de respaldo cada `3 s` a `GET /itineraries/{id}/reservations`).
4. **Cancelación de un Local y Reorganización Automática en `< 2 s`:**
   Bodega 2 toca **`[❌ Sin cupo]`** en Telegram $\rightarrow$ `Backend` ejecuta **primero** `ReplanStopUseCase` (`autoDispatchNotification = false`: busca local alternativo abierto, con cupo real libre en esa misma hora, cercano y dentro del presupuesto restante, y actualiza `itineraries.response`) y **al final** ejecuta un único `UPDATE` atómico en `reservations` (`status = 'rejected'`, `replaced_by_place_id`) $\rightarrow$ `Supabase Realtime` emite 1 solo evento limpio que despierta a la `App`, la cual recarga el itinerario reorganizado y deja que el organizador confirme con 1 clic el envío de la notificación al nuevo anfitrión.
5. **Calendario / Agenda del Productor y Novedades por Voz en Telegram:**
   - El productor toca `[📅 Ver mi agenda]`, escribe `/agenda` o manda un audio *"¿Qué grupos tengo hoy y mañana?"* $\rightarrow$ `Backend` consulta `get_producer_agenda` en PostgreSQL y le responde sus bloques horarios ocupados, origen del grupo y cupos libres restantes.
   - Si envía audio con plato/vino del día o cambio de aforo $\rightarrow$ `Gemini` estructura y traduce ES/EN $\rightarrow$ productor toca `[✅ Publicar]` $\rightarrow$ aparece la insignia `"🔥 Hoy en la finca"` en vivo en el mapa.
6. **Registro Unificado y Analítica Institucional:**
   `App` abre la pestaña **`📊 Pulso Turístico`** $\rightarrow$ `GET /api/v1/cities/tarija/stats` lee `v_institutional_tourism_stats` en Postgres $\rightarrow$ muestra total de visitantes confirmados por establecimiento y zona, procedencia (`Santa Cruz`, `La Paz`, `Exterior`, etc.) y porcentaje de participación de pequeños productores (`0%` datos personales).

---

## Reglas de oro de integración

- **La App nunca escribe directo en Supabase** (toda regla de cupos, presupuestos y replanificación vive en el Backend C#).
- **Cero pantallas de Login y cero `signInAnonymously()` por dispositivo:** un único usuario técnico pre-creado en Supabase Auth es gestionado y cacheado en memoria por el Backend (`POST /api/v1/auth/session`), mientras cada teléfono se distingue con su UUID local `X-Client-Session-Id`.
- **El dinero viaja siempre en centavos enteros (`int`)** en BD, Backend y App (`0%` error de redondeo).
- **Las horas y agendas usan siempre la zona horaria de la ciudad (`America/La_Paz`)**, aunque el servidor corra en UTC.
