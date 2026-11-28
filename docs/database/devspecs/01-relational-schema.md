# Devspec 01 — Esquema Relacional, Cupos por Horario, Agenda del Productor y Estadísticas
 
## 1. Objetivo y Concordancia

Crear las extensiones base, las **8 tablas relacionales** de TerraVia adaptadas al 100% a **P5** y **P4**, las dos funciones SQL de disponibilidad y calendario del anfitrión (`get_place_occupied_spots` y `get_producer_agenda`), y la vista institucional anónima (`v_institutional_tourism_stats`).
- **Concordancia directa:** Provee las tablas, funciones y vistas consumidas por [Backend Devspec 01](../../backend/devspecs/01-core-and-db-basics.md), [Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md) y [Devspec 04](../../backend/devspecs/04-telegram-hitl-and-voice.md).
- **Archivos a crear:** `database/migrations/001_extensions.sql` y `database/migrations/002_relational_tables.sql`.

---

## 2. Especificación Detallada de Migraciones

### 2.1 `001_extensions.sql` — Extensiones requeridas en Supabase
> En nuestra instancia real de Supabase (PostgreSQL `17.12`), las extensiones `pgcrypto (1.3)`, `postgis (3.3.7)` y `vector (0.8.2)` viven en el esquema `extensions` y el `search_path` incluye `public, extensions`. Por ello se declaran siempre `WITH SCHEMA extensions` para mantener 100% idempotencia tanto en Supabase como en entornos locales.

```sql
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA extensions;
```

---

### 2.2 `002_relational_tables.sql` — Definición Exacta de Tablas y Constraints

#### Función utilitaria para `updated_at`
```sql
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;
```

#### Tabla 1: `public.cities`
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `text` | `PRIMARY KEY`, `CHECK (id ~ '^[a-z0-9-]+$')` | Slug inmutable (`'tarija'`, `'santa-cruz'`). |
| `name_es` | `text` | `NOT NULL` | Nombre visible en español. |
| `name_en` | `text` | `NOT NULL` | Nombre visible en inglés. |
| `default_zoom` | `integer` | `NOT NULL DEFAULT 11`, `CHECK (default_zoom BETWEEN 5 AND 18)` | Zoom inicial del mapa móvil. |
| `timezone` | `text` | `NOT NULL DEFAULT 'America/La_Paz'` | Zona horaria IANA para cálculo de horarios, agenda y trufis. |
| `is_active` | `boolean` | `NOT NULL DEFAULT true` | Controla visibilidad en `GET /api/v1/cities`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Fecha de alta. |

*(La columna `center geography(Point, 4326)` se incorpora en `003_postgis_geospatial.sql`).*

#### Tabla 2: `public.places`
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY DEFAULT gen_random_uuid()` | UUID único del establecimiento/lugar. |
| `city_id` | `text` | `NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT` | Ciudad a la que pertenece. |
| `slug` | `text` | `NOT NULL UNIQUE`, `CHECK (slug ~ '^[a-z0-9-]+$')` | Identificador legible para seeds idempotentes. |
| `zone` | `text` | `NOT NULL CHECK (zone IN ('valle_concepcion','calamuchita','san_lorenzo','tomatitas','chocloca','santa_ana','centro','samaipata'))` | Subzona geográfica para agrupación de subgrupos y analítica institucional. |
| `name_es` | `text` | `NOT NULL` | Nombre comercial/local en español. |
| `name_en` | `text` | `NOT NULL` | Nombre adaptado al inglés. |
| `category` | `text` | `NOT NULL CHECK (category IN ('winery','farm','restaurant','viewpoint','lodging','experience'))` | Categoría multicategoría. |
| `scale` | `text` | `NOT NULL CHECK (scale IN ('industrial','artisanal','family','community'))` | Escala productiva (usada en `fairness` e impacto local). |
| `max_capacity` | `integer` | `NOT NULL DEFAULT 15 CHECK (max_capacity BETWEEN 2 AND 200)` | **Aforo máximo simultáneo por franja horaria** (ej. `12` viñedo familiar, `60` quinta campestre). |
| `description_es` | `text` | `NOT NULL` | Descripción curada en español. |
| `description_en` | `text` | `NOT NULL` | Descripción curada en inglés. |
| `tags` | `text[]` | `NOT NULL DEFAULT '{}'` | Etiquetas normalizadas (`'vino_patero'`, `'chancho_a_la_cruz'`). |
| `price_per_person_centavos` | `integer` | `NOT NULL CHECK (price_per_person_centavos BETWEEN 0 AND 200000)` | Precio referencial por persona en centavos (`0` para miradores libres). |
| `avg_visit_min` | `integer` | `NOT NULL CHECK (avg_visit_min BETWEEN 15 AND 300)` | Duración promedio estimada de la visita en minutos. |
| `opening_hours` | `jsonb` | `NOT NULL` | Mapa `mon..sun` con arreglos de rangos `[["09:00","18:00"]]`. |
| `accepts_reservations` | `boolean` | `NOT NULL DEFAULT true` | Si permite confirmación de llegada por Telegram. |
| `producer_link_code` | `text` | `UNIQUE` | Código corto para `/start <codigo>` en Telegram (nullable en miradores públicos). |
| `producer_telegram_chat_id` | `bigint` | `NULL` | ID de chat de Telegram vinculado en vivo (nunca cargado en seed). |
| `source` | `text` | `NOT NULL` | Fuente verificable del dato (auditoría Criterio E). |
| `source_url` | `text` | `NULL` | Enlace opcional de respaldo de la fuente. |
| `is_active` | `boolean` | `NOT NULL DEFAULT true` | Activo en catálogo y búsquedas. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Creación. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Actualizado por trigger `set_updated_at` (usado para `ETag`). |

#### Tabla 3: `public.transport_lines`
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `text` | `PRIMARY KEY`, `CHECK (id ~ '^[a-z0-9-]+$')` | Slug de línea (`'tja-concepcion'`, `'tja-san-lorenzo'`). |
| `city_id` | `text` | `NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT` | Ciudad donde opera. |
| `name_es` | `text` | `NOT NULL` | Nombre de la línea en español. |
| `name_en` | `text` | `NOT NULL` | Nombre de la línea en inglés. |
| `origin_name` | `text` | `NOT NULL` | Nombre de la parada cabecera en ciudad. |
| `fare_centavos` | `integer` | `NOT NULL CHECK (fare_centavos BETWEEN 50 AND 50000)` | Tarifa por tramo y por persona en centavos (`700` = Bs 7.00). |
| `frequency_min` | `integer` | `NOT NULL CHECK (frequency_min BETWEEN 5 AND 180)` | Frecuencia promedio de salida en minutos. |
| `first_departure` | `time` | `NOT NULL` | Primera salida hacia la zona rural. |
| `last_departure` | `time` | `NOT NULL` | Última salida desde la ciudad. |
| `last_return_departure` | `time` | `NOT NULL` | **Último trufi de retorno garantizado hacia la ciudad.** |
| `avg_duration_min` | `integer` | `NOT NULL CHECK (avg_duration_min BETWEEN 5 AND 240)` | Duración media cabecera a cabecera. |
| `source` | `text` | `NOT NULL` | Fuente del relevamiento de transporte. |

#### Tabla 4: `public.transport_stops`
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY DEFAULT gen_random_uuid()` | UUID de la parada. |
| `line_id` | `text` | `NOT NULL REFERENCES public.transport_lines(id) ON DELETE CASCADE` | Línea a la que pertenece. |
| `name` | `text` | `NOT NULL` | Nombre referencial de la parada. |
| `sequence` | `integer` | `NOT NULL CHECK (sequence >= 1)`, `UNIQUE (line_id, sequence)` | Orden secuencial desde el origen (`1..N`). |
| `minutes_from_origin` | `integer` | `NOT NULL CHECK (minutes_from_origin >= 0)` | Minutos acumulados de viaje en vehículo desde la parada 1. |

#### Tabla 5: `public.itineraries`
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY` | Generado por el backend al armar la ruta. |
| `client_session_id` | `uuid` | `NULL` | `X-Client-Session-Id` local del dispositivo organizador/turista. |
| `auth_user_id` | `uuid` | `NULL` | `sub` del usuario técnico de Supabase si vino autenticado. |
| `city_id` | `text` | `NOT NULL REFERENCES public.cities(id)` | Ciudad de la ruta. |
| `engine` | `text` | `NOT NULL CHECK (engine IN ('ai','baseline','ai_fallback_baseline'))` | Motor que produjo el resultado. |
| `party_size` | `integer` | `NOT NULL DEFAULT 2 CHECK (party_size BETWEEN 1 AND 60)` | Tamaño total del grupo o delegación. |
| `group_type` | `text` | `NOT NULL DEFAULT 'independent' CHECK (group_type IN ('independent','delegation','operator'))` | Tipo de visitante/organizador. |
| `origin_region` | `text` | `NOT NULL DEFAULT 'tarija' CHECK (origin_region IN ('tarija','santa_cruz','la_paz','cochabamba','chuquisaca','oruro_potosi','beni_pando','international'))` | Procedencia declarada del grupo. |
| `replan_count` | `integer` | `NOT NULL DEFAULT 0 CHECK (replan_count >= 0)` | Cantidad de reorganizaciones automáticas realizadas sobre este recorrido. |
| `request` | `jsonb` | `NOT NULL` | Payload `RouteRequest` recibido. |
| `response` | `jsonb` | `NOT NULL` | Payload `ItineraryResponse` vigente (se actualiza al replanificar una parada). |
| `total_latency_ms` | `integer` | `NOT NULL CHECK (total_latency_ms >= 0)` | Latencia total extremo a extremo. |
| `llm_latency_ms` | `integer` | `NOT NULL DEFAULT 0 CHECK (llm_latency_ms >= 0)` | Tiempo consumido en Gemini. |
| `prompt_tokens` | `integer` | `NOT NULL DEFAULT 0 CHECK (prompt_tokens >= 0)` | Tokens de entrada. |
| `output_tokens` | `integer` | `NOT NULL DEFAULT 0 CHECK (output_tokens >= 0)` | Tokens de salida. |
| `estimated_cost_usd_micros` | `integer` | `NOT NULL DEFAULT 0 CHECK (estimated_cost_usd_micros >= 0)` | Costo estimado en millonésimas de USD. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Fecha/hora de creación. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Actualizado por trigger `set_updated_at`. |

#### Tabla 6: `public.reservations` *(Registro Unificado de Visitas, Cupos y Agenda del Anfitrión)*
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY DEFAULT gen_random_uuid()` | ID de la reserva. |
| `itinerary_id` | `uuid` | `NULL REFERENCES public.itineraries(id) ON DELETE SET NULL` | Recorrido al que pertenece (permite confirmación y consulta grupal). |
| `stop_order` | `integer` | `NULL CHECK (stop_order IS NULL OR stop_order >= 1)` | Orden de la parada dentro del itinerario. |
| `place_id` | `uuid` | `NOT NULL REFERENCES public.places(id) ON DELETE RESTRICT` | Establecimiento reservado. |
| `client_session_id` | `uuid` | `NOT NULL` | UUID local del celular que originó la reserva. |
| `auth_user_id` | `uuid` | `NULL` | UUID del usuario técnico de Supabase Auth (usado en RLS de Realtime). |
| `visit_date` | `date` | `NOT NULL` | Fecha de visita en `America/La_Paz`. |
| `arrival_time` | `time` | `NOT NULL` | Hora estimada de llegada. |
| `departure_time` | `time` | `NOT NULL CHECK (departure_time > arrival_time)` | **Hora estimada de salida** (clave para cruce de cupos y agenda del productor). |
| `party_size` | `integer` | `NOT NULL CHECK (party_size BETWEEN 1 AND 60)` | Personas asignadas a este local (en rotación grupal guarda el tamaño del subgrupo). |
| `subgroup_label` | `text` | `NULL CHECK (subgroup_label IS NULL OR subgroup_label IN ('A','B'))` | `'A'` o `'B'` cuando una delegación se divide entre dos bodegas cercanas. |
| `group_type` | `text` | `NOT NULL DEFAULT 'independent' CHECK (group_type IN ('independent','delegation','operator'))` | Perfil del grupo para estadísticas institucionales. |
| `origin_region` | `text` | `NOT NULL DEFAULT 'tarija' CHECK (origin_region IN ('tarija','santa_cruz','la_paz','cochabamba','chuquisaca','oruro_potosi','beni_pando','international'))` | Procedencia del grupo para estadísticas institucionales. |
| `tourist_language` | `text` | `NOT NULL CHECK (tourist_language IN ('es','en'))` | Idioma preferido del visitante/grupo. |
| `note` | `text` | `NULL CHECK (char_length(note) <= 140)` | Nota breve opcional. |
| `status` | `text` | `NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','rejected','cancelled','expired'))` | Estado actual del flujo HITL. |
| `replaced_by_place_id` | `uuid` | `NULL REFERENCES public.places(id) ON DELETE SET NULL` | Si el anfitrión rechazó (`rejected`), indica qué establecimiento asignó automáticamente el replanificador. |
| `is_seed_history` | `boolean` | `NOT NULL DEFAULT false` | `true` únicamente en filas históricas base del seed (no se borran en `reset_demo_state`). |
| `telegram_message_id` | `bigint` | `NULL` | ID del mensaje enviado al productor en Telegram. |
| `producer_responded_at` | `timestamptz` | `NULL` | Timestamp de confirmación/rechazo. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Creación (usado para expirar `pending` a los 30 min). |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Actualizado por trigger `set_updated_at`. |

#### Tabla 7: `public.place_daily_drafts` *(Privada al Backend — antes de confirmar)*
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY DEFAULT gen_random_uuid()` | ID usado en el botón `u:{id}:p` / `u:{id}:d`. |
| `place_id` | `uuid` | `NOT NULL REFERENCES public.places(id) ON DELETE CASCADE` | Lugar del productor. |
| `city_id` | `text` | `NOT NULL REFERENCES public.cities(id)` | Ciudad del lugar. |
| `valid_date` | `date` | `NOT NULL` | Fecha local de vigencia. |
| `is_open_today` | `boolean` | `NOT NULL` | Si declaró estar abierto hoy. |
| `capacity_override` | `integer` | `NULL CHECK (capacity_override IS NULL OR capacity_override BETWEEN 1 AND 200)` | Cupo excepcional del día si el productor lo modificó por voz/texto. |
| `special_es` | `text` | `NULL CHECK (char_length(special_es) <= 140)` | Novedad en español. |
| `special_en` | `text` | `NULL CHECK (char_length(special_en) <= 140)` | Novedad traducida al inglés. |
| `price_centavos` | `integer` | `NULL CHECK (price_centavos >= 0)` | Precio especial opcional en centavos. |
| `available_until` | `time` | `NULL` | Hora tope opcional de atención/oferta hoy. |
| `source` | `text` | `NOT NULL CHECK (source IN ('telegram_text','telegram_voice'))` | Origen del mensaje. |
| `raw_transcript` | `text` | `NOT NULL` | Texto original o transcripción del audio `.ogg`. |
| `status` | `text` | `NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','discarded'))` | Estado de revisión humana. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Creación. |
| `decided_at` | `timestamptz` | `NULL` | Cuándo el productor tocó Publicar o Descartar. |

#### Tabla 8: `public.place_daily_updates` *(Tablero Público en Vivo — 100% Confirmadas)*
| Columna | Tipo SQL | Restricciones | Descripción |
|---|---|---|---|
| `id` | `uuid` | `PRIMARY KEY DEFAULT gen_random_uuid()` | ID público de la novedad. |
| `place_id` | `uuid` | `NOT NULL REFERENCES public.places(id) ON DELETE CASCADE` | Lugar actualizado. |
| `city_id` | `text` | `NOT NULL REFERENCES public.cities(id)` | Ciudad (usada como filtro en Realtime y catálogo). |
| `valid_date` | `date` | `NOT NULL` | Día de validez (`UNIQUE (place_id, valid_date)`). |
| `is_open_today` | `boolean` | `NOT NULL` | Si abre hoy (`false` permite cerrar el resto del día en 1 clic). |
| `capacity_override` | `integer` | `NULL CHECK (capacity_override IS NULL OR capacity_override BETWEEN 1 AND 200)` | Si no es `NULL`, reemplaza a `places.max_capacity` durante `valid_date`. |
| `special_es` | `text` | `NULL CHECK (char_length(special_es) <= 140)` | Texto ES para insignia `"🔥 Hoy en la finca"`. |
| `special_en` | `text` | `NULL CHECK (char_length(special_en) <= 140)` | Texto EN para insignia `"🔥 Today at the farm"`. |
| `price_centavos` | `integer` | `NULL CHECK (price_centavos >= 0)` | Precio del día en centavos. |
| `available_until` | `time` | `NULL` | Hora límite del día. |
| `source` | `text` | `NOT NULL CHECK (source IN ('telegram_text','telegram_voice'))` | Canal de origen. |
| `published_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Primera publicación. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` | Última actualización (trigger `set_updated_at`). |

---

### 2.3 Funciones SQL de Disponibilidad y Agenda del Productor (incluidas en `002_relational_tables.sql`)

#### 1) `public.get_place_occupied_spots` — Personas ya ocupando una franja horaria
```sql
CREATE OR REPLACE FUNCTION public.get_place_occupied_spots(
  p_place_id uuid,
  p_visit_date date,
  p_arrival time,
  p_departure time
)
RETURNS integer
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT COALESCE(SUM(r.party_size), 0)::integer
  FROM public.reservations r
  WHERE r.place_id = p_place_id
    AND r.visit_date = p_visit_date
    AND r.status IN ('pending', 'confirmed')
    AND r.arrival_time < p_departure
    AND r.departure_time > p_arrival;
$$;

REVOKE ALL ON FUNCTION public.get_place_occupied_spots(uuid, date, time, time) FROM PUBLIC, anon, authenticated;
```

#### 2) `public.get_producer_agenda` — Calendario claro de días y horas ocupadas para Telegram
Permite que el bot de Telegram responda `/agenda`, `/semana`, el botón `[📅 Ver mi agenda]` o consultas por voz del dueño de la bodega leyendo directamente desde PostgreSQL:

```sql
CREATE OR REPLACE FUNCTION public.get_producer_agenda(
  p_place_id uuid,
  p_from_date date,
  p_days integer DEFAULT 7
)
RETURNS TABLE (
  reservation_id uuid,
  visit_date date,
  arrival_time time,
  departure_time time,
  party_size integer,
  subgroup_label text,
  group_type text,
  origin_region text,
  tourist_language text,
  status text,
  note text,
  effective_max_capacity integer,
  occupied_in_slot integer,
  remaining_in_slot integer
)
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT
    r.id AS reservation_id,
    r.visit_date,
    r.arrival_time,
    r.departure_time,
    r.party_size,
    r.subgroup_label,
    r.group_type,
    r.origin_region,
    r.tourist_language,
    r.status,
    r.note,
    COALESCE(du.capacity_override, p.max_capacity) AS effective_max_capacity,
    public.get_place_occupied_spots(r.place_id, r.visit_date, r.arrival_time, r.departure_time) AS occupied_in_slot,
    GREATEST(
      0,
      COALESCE(du.capacity_override, p.max_capacity)
      - public.get_place_occupied_spots(r.place_id, r.visit_date, r.arrival_time, r.departure_time)
    ) AS remaining_in_slot
  FROM public.reservations r
  INNER JOIN public.places p ON p.id = r.place_id
  LEFT JOIN public.place_daily_updates du
    ON du.place_id = p.id AND du.valid_date = r.visit_date
  WHERE r.place_id = p_place_id
    AND r.visit_date BETWEEN p_from_date AND (p_from_date + GREATEST(0, p_days - 1))
    AND r.status IN ('confirmed', 'pending')
  ORDER BY r.visit_date ASC, r.arrival_time ASC;
$$;

REVOKE ALL ON FUNCTION public.get_producer_agenda(uuid, date, integer) FROM PUBLIC, anon, authenticated;
```

---

### 2.4 Vista `public.v_institutional_tourism_stats` — Registro Unificado de Visitas (`P5`)
Alimenta el endpoint `GET /api/v1/cities/{cityId}/stats` del Backend sin exponer ningún identificador de sesión o usuario. Se declara con **`WITH (security_invoker = true)`** para cumplir el Supabase Security Advisor en PostgreSQL 17 (cero alertas `security_definer_view`) y su acceso queda reservado al Backend:

```sql
CREATE OR REPLACE VIEW public.v_institutional_tourism_stats
WITH (security_invoker = true) AS
SELECT
  p.city_id,
  p.id AS place_id,
  p.name_es AS place_name_es,
  p.name_en AS place_name_en,
  p.zone,
  p.category,
  p.scale,
  r.visit_date,
  r.origin_region,
  r.group_type,
  r.status,
  COUNT(r.id)::integer AS reservation_count,
  COALESCE(SUM(r.party_size), 0)::integer AS total_visitors
FROM public.reservations r
INNER JOIN public.places p ON p.id = r.place_id
WHERE r.status IN ('confirmed', 'pending')
GROUP BY
  p.city_id, p.id, p.name_es, p.name_en, p.zone, p.category, p.scale,
  r.visit_date, r.origin_region, r.group_type, r.status;
```

> **Nota sobre bloqueo de concurrencia y medianoche (`reservations`):**
> - Toda inserción transaccional de reservas desde el Backend debe ejecutar `SELECT pg_advisory_xact_lock(hashtext(@PlaceId::text || ':' || @VisitDate::text));` antes de invocar `get_place_occupied_spots` para evitar sobreventa bajo clics o grupos concurrentes.
> - El Backend debe garantizar que `arrival_time + avg_visit_min <= '23:59'` antes de insertar para respetar `CHECK (departure_time > arrival_time)` sin desbordar medianoche.

#### Índices Relacionales Obligatorios
- `idx_places_city_active` en `places (city_id, is_active)`
- `idx_places_city_zone` en `places (city_id, zone)` `WHERE is_active = true`
- `idx_places_telegram_chat` en `places (producer_telegram_chat_id)` `WHERE producer_telegram_chat_id IS NOT NULL`
- `idx_transport_lines_city` en `transport_lines (city_id)`
- `idx_transport_stops_line_seq` en `transport_stops (line_id, sequence)`
- `idx_reservations_place_slot` en `reservations (place_id, visit_date, arrival_time, departure_time)` `WHERE status IN ('pending','confirmed')` *(acelera verificación de cupos y `/agenda`)*
- `idx_reservations_itinerary` en `reservations (itinerary_id, stop_order)` `WHERE itinerary_id IS NOT NULL`
- `idx_reservations_session` en `reservations (client_session_id, created_at DESC)`
- `idx_reservations_pending_exp` en `reservations (created_at)` `WHERE status = 'pending'`
- `idx_daily_updates_city_date` en `place_daily_updates (city_id, valid_date)`

---

## 3. Catálogo de Restricciones y Errores SQL (`SQLSTATE`)

| `SQLSTATE` | Nombre en Postgres | Cuándo ocurre | Cómo lo maneja el Backend (.NET) |
|---|---|---|---|
| `23505` | `unique_violation` | Slug duplicado en `places` o `producer_link_code` repetido. | En seeds se usa `UPSERT`; en escritura inesperada responde `409`. |
| `23503` | `foreign_key_violation` | `city_id`, `place_id` o `itinerary_id` inexistente al insertar. | Validación previa del caso de uso devuelve `404`. |
| `23514` | `check_violation` | Centavos negativos, `party_size` fuera de `1..60`, `departure_time <= arrival_time` o enum inválido. | El DTO frena antes con `400 VALIDATION_FAILED`; el `CHECK` actúa como segunda barrera. |

---

## 4. Verificación Rápida (Smoke Test SQL)

```sql
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;
-- Debe listar las 8 tablas base:
-- cities, itineraries, place_daily_drafts, place_daily_updates,
-- places, reservations, transport_lines, transport_stops
```
