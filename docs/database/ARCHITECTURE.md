# Arquitectura de Base de Datos y Supabase — TerraVia (`/database`)

## 1. Visión General de la Capa en Supabase

Supabase provee cuatro piezas integradas sobre una misma instancia **PostgreSQL 17.12 (`us-east-2`)** con extensiones en el esquema `extensions` (`search_path = public, extensions`) para sostener todos los casos de uso de **P5** y **P4**:
1. **PostgreSQL 17.12 + PostGIS + `pgvector`:** Motor relacional (aforos por franja horaria, agenda del anfitrión y estadísticas institucionales), geoespacial (`geography` WGS84) y vectorial (`vector(768)` con índice `HNSW`).
2. **Supavisor Session Pooler (Puerto `5432`, IPv4):** Canal TCP persistente para `Npgsql` (`NpgsqlDataSource` con `.UseVector()`) + `Dapper` desde el Backend en ASP.NET Core (compatible con contenedores Docker sin IPv6).
3. **Supabase Auth con Usuario Técnico Pre-creado (Cero Login y Cero Bloqueo de IP):** En lugar de llamar a `signInAnonymously()` desde cada teléfono (lo que dispara errores `429 over_request_rate_limit` cuando todos los dispositivos del salón comparten la misma IP pública del Wi-Fi), existe **1 usuario técnico pre-creado y confirmado** (`rise@terravia.com`). El Backend obtiene y cachea en memoria su JWT por `45 minutos` y lo entrega a la app móvil vía `POST /api/v1/auth/session`, mientras cada dispositivo envía su propio `client_session_id` (`uuid`).
4. **Supabase Realtime (WALRUS-safe):** Escucha cambios en `reservations` (confirmaciones grupales y reemplazos por cancelación) y `place_daily_updates` (novedades y cambios de cupo del anfitrión), empujándolos en `< 200 ms` en formato `snake_case` de PostgreSQL a la app Flutter.

---

## 2. Diagrama Entidad-Relación (ER)

```mermaid
erDiagram
  cities ||--o{ places : "contiene"
  cities ||--o{ transport_lines : "opera"
  cities ||--o{ itineraries : "genera"
  transport_lines ||--o{ transport_stops : "tiene paradas"
  places ||--o{ reservations : "recibe (y controla cupo)"
  itineraries ||--o{ reservations : "coordina recorrido"
  places ||--o{ place_daily_drafts : "genera borradores IA"
  places ||--o| place_daily_updates : "publica 1 activa por fecha"

  cities {
    text id PK "slug: tarija, santa-cruz"
    text name_es
    text name_en
    geography center "Point, 4326"
    int default_zoom
    text timezone "America/La_Paz"
    bool is_active
  }

  places {
    uuid id PK
    text city_id FK
    text slug UK
    text zone "valle_concepcion|calamuchita|san_lorenzo..."
    text name_es
    text name_en
    text category "winery|farm|restaurant|viewpoint|lodging|experience"
    text scale "industrial|artisanal|family|community"
    int max_capacity "cupo simultaneo por franja (2..200)"
    text_array tags
    geography location "Point, 4326"
    int price_per_person_centavos
    int avg_visit_min
    jsonb opening_hours
    bool accepts_reservations
    text producer_link_code UK
    bigint producer_telegram_chat_id "nullable"
    vector_768 embedding "nullable hasta rebuild"
    bool is_active
  }

  transport_lines {
    text id PK "slug: tja-concepcion"
    text city_id FK
    int fare_centavos
    int frequency_min
    time first_departure
    time last_departure
    time last_return_departure
    geography path "LineString, 4326"
  }

  transport_stops {
    uuid id PK
    text line_id FK
    text name
    geography location "Point, 4326"
    int sequence
    int minutes_from_origin
  }

  itineraries {
    uuid id PK
    uuid client_session_id "nullable"
    text city_id FK
    text engine "ai|baseline|ai_fallback_baseline"
    int party_size "1..60"
    text group_type "independent|delegation|operator"
    text origin_region "tarija|santa_cruz|la_paz|international..."
    int replan_count
    jsonb request
    jsonb response
    int total_latency_ms
    int estimated_cost_usd_micros
  }

  reservations {
    uuid id PK
    uuid itinerary_id FK "nullable"
    int stop_order "nullable"
    uuid place_id FK
    uuid client_session_id "UUID local del celular"
    uuid auth_user_id "UUID usuario tecnico Supabase"
    date visit_date
    time arrival_time
    time departure_time
    int party_size "1..60 (o tamano del subgrupo)"
    text subgroup_label "nullable: A | B"
    text group_type "independent|delegation|operator"
    text origin_region "procedencia para estadisticas"
    text status "pending|confirmed|rejected|cancelled|expired"
    uuid replaced_by_place_id "nullable FK places"
    bool is_seed_history "true en visitas base del seed"
    bigint telegram_message_id
  }

  place_daily_drafts {
    uuid id PK
    uuid place_id FK
    text city_id FK
    date valid_date
    bool is_open_today
    int capacity_override "nullable"
    text source "telegram_text|telegram_voice"
    text raw_transcript
    text status "draft|published|discarded"
  }

  place_daily_updates {
    uuid id PK
    uuid place_id FK "UNIQUE(place_id, valid_date)"
    text city_id FK
    date valid_date
    bool is_open_today
    int capacity_override "nullable"
    text special_es
    text special_en
    int price_centavos "nullable"
    time available_until "nullable"
  }
```

---

## 3. Estructura de Carpetas de `/database`

```text
database/
├── .env.example                       # DATABASE_URL del Session Pooler para correr apply.ps1
├── apply.ps1                          # Script PowerShell que ejecuta migraciones y seeds en orden con psql
├── migrations/
│   ├── 001_extensions.sql             # Extensiones pgcrypto, postgis y vector
│   ├── 002_relational_tables.sql      # Las 8 tablas, funciones de cupo/agenda y vista v_institutional_tourism_stats
│   ├── 003_postgis_geospatial.sql     # Columnas geography(4326), índices GiST y vista place_nearest_stop
│   ├── 004_pgvector_hybrid_search.sql # Columna vector(768), índice HNSW y RPCs match_places_hybrid + get_similar_places
│   ├── 005_rls_and_realtime.sql       # REVOKE escrituras cliente, RLS policies, REPLICA IDENTITY FULL y supabase_realtime
│   └── 006_demo_reset.sql             # Función reset_demo_state (conserva is_seed_history = true y productores vinculados)
└── seed/
    ├── 100_cities.sql                 # Regiones Tarija y Santa Cruz
    ├── 110_transport_tarija.sql       # Líneas reales de trufis/micros del Valle Central + paradas + polilíneas
    ├── 120_places_tarija.sql          # 28 lugares en Tarija con zonas y max_capacity realistas (12 a 80 cupos)
    ├── 130_places_santacruz.sql       # Muestra multiciudad: 5 lugares y 1 línea en Samaipata
    └── 140_historical_visits_seed.sql # Semilla de visitas históricas anónimas para poblar estadísticas institucionales desde el minuto 1
```

---

## 4. Decisiones Técnicas Críticas

### 4.1 Estrategia de Sesión Sin Login y Sin Bloqueo por IP de Wi-Fi
En un evento presencial donde decenas de celulares y laptops salen por la **misma IP pública NAT**, usar `signInAnonymously()` por dispositivo choca con el límite horario por IP de GoTrue (`429 over_request_rate_limit`). Tampoco debemos incrustar contraseñas en texto plano dentro del repositorio o del binario móvil.
La solución limpia combina dos piezas:
1. **Identidad de dispositivo sin red (`X-Client-Session-Id`):** Al abrirse por primera vez, Flutter genera un `UUID v4` local en `SharedPreferences` y lo envía siempre en el header `X-Client-Session-Id`. No requiere internet ni login.
2. **Token Supabase Brokerizado por el Backend (`POST /api/v1/auth/session`):** Se utiliza **un único usuario técnico pre-creado y confirmado** (`rise@terravia.com`) en Supabase Auth cuyas credenciales residen solo en variables de entorno del Backend (`Supabase__AppUserEmail`, `Supabase__AppUserPassword`). El Backend inicia sesión una sola vez cada `45 minutos`, guarda el JWT en caché en memoria y lo devuelve a cualquier instancia de la app móvil para autenticar su WebSocket de `Supabase Realtime` (`supabase.realtime.setAuth(token)`), usando `SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`) como llave pública del SDK. Al insertar en `reservations` e `itineraries`, el Backend guarda el `auth_user_id` del usuario técnico (o `NULL`) para garantizar visibilidad consistente bajo RLS.

### 4.2 Cálculo Exacto de Cupos por Solapamiento Horario, Concurrencia y Agenda del Productor
En lugar de mantener un campo mutable `available_spots` propenso a corrupción:
- El aforo efectivo del día para un lugar es `COALESCE(u.capacity_override, p.max_capacity)` (permitiendo que el productor reduzca su cupo ese día por audio si tiene menos personal).
- Dos reservas en la misma `visit_date` compiten por el mismo cupo si y solo si **`r.arrival_time < p_departure_time AND r.departure_time > p_arrival_time`** con `r.status IN ('pending', 'confirmed')`.
- Para impedir condiciones de carrera cuando dos solicitudes simultáneas intentan tomar el último cupo, toda escritura transaccional en `reservations` adquiere previamente `pg_advisory_xact_lock(hashtext(place_id::text || ':' || visit_date::text))` (ordenando `place_id` ascendentemente en lotes `confirm-all` para evitar *deadlocks*).
- La misma tabla `reservations` alimenta sin duplicación la función `public.get_producer_agenda(p_place_id, p_from_date, p_days)`, de donde el bot de Telegram lee los días y horas ocupadas para enviárselos al dueño de la bodega.

### 4.3 Diseño WALRUS-Safe para Confirmaciones y Reorganización en Vivo
1. **No se transmite `itineraries.response` por Realtime:** El JSON de un itinerario incluye polilíneas largas que pueden superar límites de trama WAL. En su lugar, cuando un anfitrión toca `[❌ Sin cupo]`, el Backend ejecuta y persiste **primero** el reemplazo en `itineraries` y **al final** ejecuta un único `UPDATE` atómico sobre la fila liviana en `reservations` (`status = 'rejected'`, `replaced_by_place_id = <nuevo_uuid>`). Así sale exactamente **1 evento Realtime** cuando el itinerario ya está listo, evitando condiciones de carrera en la app al invocar `GET /api/v1/itineraries/{id}`.
2. **Separación `place_daily_drafts` (privada) vs. `place_daily_updates` (pública):** Garantiza que las transcripciones sin confirmar nunca sean visibles y que cada `[✅ Publicar]` dispare un `INSERT ... ON CONFLICT DO UPDATE` limpio hacia todos los mapas abiertos.

### 4.4 Concordancia Matemática con C# (`TerraVia.Domain`)
- **Dinero:** `integer` en centavos en PostgreSQL $\leftrightarrow$ `Money(int Centavos)` en C# $\leftrightarrow$ `int` en Dart.
- **Caminata rural (`walk_min`):** `GREATEST(1, CEIL((ST_Distance(p.location, s.location) * 1.3) / 75.0)::integer)` en SQL $\equiv$ `Math.Max(1, (int)Math.Ceiling((distKm * 1.3 / 4.5) * 60.0))` en C#.
