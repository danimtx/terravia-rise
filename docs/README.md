# Documentación Maestra del Proyecto — TerraVia (`terravia-rise`)

> **Problemática Oficial Objetivo (Sede Tarija):** **P5 — Visitas grupales y experiencias con varios establecimientos** *(Macro M2: Coordinación entre solicitudes y disponibilidad agroturística, cubriendo nativamente también los requerimientos de **P4 — Gestión de disponibilidad del anfitrión rural**)*.

La documentación está organizada **por proyecto** (cada proyecto tiene su `PRD.md`, su `ARCHITECTURE.md` y su carpeta `devspecs/` con contratos HTTP/SQL, esquemas JSON y catálogo de errores autocontenidos), más un resumen global de comunicación entre componentes.

## 1. Vista Global del Sistema
- [SYSTEM-COMMUNICATION.md](SYSTEM-COMMUNICATION.md): Resumen ejecutivo de cómo se comunican la App Móvil, el Backend, Supabase, Gemini, el Bot de Telegram del productor (reservas, voz y agenda) y la suite de Evaluación.

---

## 2. Proyectos del Monorepo

### A. Base de Datos y Plataforma Supabase (`/database` — PostgreSQL + PostGIS + `pgvector` + Realtime)
- [database/PRD.md](database/PRD.md): Qué almacena y garantiza la capa de datos para P5/P4 (cupos por franja horaria, subgrupos A/B, agenda del anfitrión, estadísticas institucionales y sesión sin límite de IP).
- [database/ARCHITECTURE.md](database/ARCHITECTURE.md): Diagrama ER de las 8 tablas, funciones SQL de ocupación/agenda, vista institucional, sesión técnica sin login y diseño WALRUS-safe para Realtime.
- **Devspecs progresivos (alineados 1 a 1 con Backend):**
  1. [database/devspecs/01-relational-schema.md](database/devspecs/01-relational-schema.md): Extensiones base, las 8 tablas relacionales (con `max_capacity`, `zone`, `departure_time`, `subgroup_label`, `origin_region`, `group_type`), funciones `get_place_occupied_spots` / `get_producer_agenda` y vista `v_institutional_tourism_stats`.
  2. [database/devspecs/02-postgis-and-transport.md](database/devspecs/02-postgis-and-transport.md): Columnas `geography(Point/LineString, 4326)`, validación geográfica de Bolivia, índices `GiST` y vista `place_nearest_stop`.
  3. [database/devspecs/03-pgvector-and-hybrid-rpc.md](database/devspecs/03-pgvector-and-hybrid-rpc.md): Columna `vector(768)`, índice `HNSW` coseno, función RPC `match_places_hybrid` (soportando `transit`, `charter` y `car`) y helper `get_similar_places`.
  4. [database/devspecs/04-auth-rls-and-realtime.md](database/devspecs/04-auth-rls-and-realtime.md): Usuario técnico pre-creado en Supabase Auth sin pantalla de login ni bloqueo por IP compartida de Wi-Fi, políticas RLS y canales `supabase_realtime`.
  5. [database/devspecs/05-seed-and-demo-reset.md](database/devspecs/05-seed-and-demo-reset.md): Función `reset_demo_state`, semilla real de Tarija con aforos diferenciados (`12` a `80` cupos para probar rotación grupal), visitas históricas semilla para estadísticas, muestra de Santa Cruz y script `apply.ps1`.

### B. Backend (`/backend` — ASP.NET Core .NET 10, C#)
- [backend/PRD.md](backend/PRD.md): Módulos funcionales para P5, distribución de grupos grandes, logística dual (`transit`/`charter`/`car`), confirmación paralela, auto-replanificación ante cancelaciones, agenda del productor y reglas de negocio.
- [backend/ARCHITECTURE.md](backend/ARCHITECTURE.md): Arquitectura Clean/Hexagonal sin magia oculta, estructura de proyectos `.csproj`, paquetes NuGet, broker de sesión JWT cacheado, centavos enteros y `ProblemDetails`.
- **Devspecs progresivos:**
  1. [backend/devspecs/01-core-and-db-basics.md](backend/devspecs/01-core-and-db-basics.md): Esqueleto de la API, sesión cacheada sin login (`POST /auth/session` + `X-Client-Session-Id`), lecturas base (`/health`, `/cities`, `/itineraries/{id}`, `/reservations/{id}`, `/itineraries/{id}/reservations`), estadísticas institucionales (`GET /cities/{cityId}/stats`) y `/admin/demo/reset`.
  2. [backend/devspecs/02-postgis-and-baseline.md](backend/devspecs/02-postgis-and-baseline.md): Catálogo PostGIS con aforos (`GET /cities/{cityId}/catalog` + `ETag`), verificador de cupos por franja horaria, **Planificador de Rotación en Subgrupos (`A`/`B`)**, logística dual (`transit`/`charter`/`car`) y motor **Sin IA** (`POST /routes/generate-baseline`).
  3. [backend/devspecs/03-embeddings-and-ai-rag.md](backend/devspecs/03-embeddings-and-ai-rag.md): Indexador `pgvector` (`/admin/embeddings/rebuild`), Motor **RAG Híbrido** con equidad territorial (`POST /routes/generate-ai`), **Motor de Contingencia / Auto-Replanificación** (`POST /itineraries/{id}/replan-stop`) y comparador sin RAG (`/routes/generate-llm-only`).
  4. [backend/devspecs/04-telegram-hitl-and-voice.md](backend/devspecs/04-telegram-hitl-and-voice.md): Confirmación individual (`/reservations`) y **Confirmación Simultánea de todo el recorrido** (`/itineraries/{id}/confirm-all`), **Reorganización automática cuando un local rechaza en Telegram**, **Agenda / Calendario del productor** (`/agenda`, `/semana`, botón y consulta por voz) y novedades rurales `.ogg` bilingües.

### C. App Móvil (`/mobile` — Flutter, Dart)
- [mobile/PRD.md](mobile/PRD.md): Experiencia multi-perfil (visitante independiente `1–6` y organizador de grupo/delegación `7–60`), soporte `ES/EN`, modo offline e indicadores institucionales.
- [mobile/ARCHITECTURE.md](mobile/ARCHITECTURE.md): Estructura por features en Flutter, mapas gratuitos sin API key (`flutter_map`), gestión de estado reactiva, caché local y Realtime resiliente con fallback HTTP.
- **Devspecs progresivos:**
  1. [mobile/devspecs/01-shell-i18n-map-and-offline-cache.md](mobile/devspecs/01-shell-i18n-map-and-offline-cache.md): Arranque instantáneo sin login, diccionario bilingüe `ES/EN`, mapa interactivo con aforos/trufis/insignias en vivo y persistencia offline con `ETag`.
  2. [mobile/devspecs/02-route-builder-and-xray-comparator.md](mobile/devspecs/02-route-builder-and-xray-comparator.md): Formulario adaptable (independiente vs. delegación, procedencia, movilidad automática) y **Modo Rayos X (`Con IA` vs. `Sin IA`)**.
  3. [mobile/devspecs/03-live-itinerary-hitl-replan-and-stats.md](mobile/devspecs/03-live-itinerary-hitl-replan-and-stats.md): Itinerario con tarjetas `Subgrupo A/B`, botón **`Confirmar todo el recorrido`**, semáforo Realtime + alerta de auto-reorganización ante cancelación, reemplazo offline en Modo Avión y pestaña **`📊 Pulso Institucional`**.

### D. Suite de Evaluación y Defensa (`/evaluation` — Consola C# .NET 10)
- [evaluation/PRD.md](evaluation/PRD.md): Evidencia cuantitativa reproducible para ganar el **Criterio B (25 pts — 1er criterio de desempate)** y respaldar el **Criterio E (Ética/Sesgos)**.
- [evaluation/ARCHITECTURE.md](evaluation/ARCHITECTURE.md): Diseño del runner automatizado en C#, métricas auditables y generación de reportes en el repositorio.
- **Devspecs progresivos:**
  1. [evaluation/devspecs/01-benchmark-suite-and-metrics.md](evaluation/devspecs/01-benchmark-suite-and-metrics.md): Set de 20 casos de prueba P5 (independientes, delegaciones de 24–40 pax con subgrupos y simulaciones de cancelación), comparativa triple (`LLM Puro` vs. `Baseline Sin IA` vs. `TerraVia RAG Híbrido`) y generación de `RESULTS.md`.
  2. [evaluation/devspecs/02-ai-disclosure-and-defense-guide.md](evaluation/devspecs/02-ai-disclosure-and-defense-guide.md): Plantilla oficial `AI_DISCLOSURE.md`, protocolo de commits continuos de 12 horas y guía de respuestas para la Defensa Técnica de 3–5 minutos.
