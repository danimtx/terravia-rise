# Devspec 03 — Vectores (`pgvector`), Índice HNSW y RPC de Búsqueda Híbrida

## 1. Objetivo y Concordancia

Agregar soporte vectorial de **768 dimensiones** sobre la tabla `places`, construir el índice aproximado de similitud coseno **`HNSW`** y definir las dos funciones SQL que usan el motor RAG Híbrido, el replanificador ante cancelaciones y el catálogo offline:
1. **`public.match_places_hybrid`:** Ejecuta en una sola consulta en base de datos el filtrado determinista duro (ciudad, activo, tope de precio por persona, distancia caminable a parada de trufi en modo `transit`, sin restricción peatonal en `charter` y `car`) junto con el puntaje semántico coseno en `pgvector`, devolviendo además `max_capacity` y `zone`.
2. **`public.get_similar_places`:** Devuelve hasta 5 UUIDs similares para cada lugar (usando distancia coseno si ya existen embeddings, o respaldo por categoría/zona/distancia si aún no se corrió el indexador).

- **Concordancia directa:** Coincide parámetro por parámetro y columna por columna con [Backend Devspec 03](../../backend/devspecs/03-embeddings-and-ai-rag.md) (`gemini-embedding-001` a `768` dimensiones + `Pgvector.Dapper`) y [Backend Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md) (`similarPlaceIds`).
- **Archivo a crear:** `database/migrations/004_pgvector_hybrid_search.sql`.

---

## 2. Por qué `HNSW` con `vector_cosine_ops` (y no `IVFFlat`)

- **Cero bloqueo con tablas vacías:** `IVFFlat` calcula centroides (*k-means*) al ejecutar `CREATE INDEX`; sobre tabla vacía genera un índice degradado. **`HNSW`** construye un grafo incremental que rinde al máximo aunque la migración se corra antes del seed o antes de llamar a `POST /api/v1/admin/embeddings/rebuild`.
- **Nota clave sobre cupos en `match_places_hybrid`:** La función SQL **no descarta** lugares cuyo `max_capacity < partySize`, porque cuando una delegación tiene `24` personas y dos viñedos familiares cercanos tienen `max_capacity = 14`, el `GroupDistributionPlanner` en C# necesita recibir ambos candidatos para armar el bloque de **Rotación `Subgrupo A (12) + Subgrupo B (12)`**. El filtro mínimo en SQL solo exige `max_capacity >= CEIL(partySize / 2.0)` (pasado por el backend en `p_min_unit_capacity`).

---

## 3. Especificación SQL Exacta (`004_pgvector_hybrid_search.sql`)

### 3.1 Columnas Vectoriales e Índice `HNSW`

```sql
ALTER TABLE public.places
  ADD COLUMN IF NOT EXISTS embedding vector(768),
  ADD COLUMN IF NOT EXISTS embedding_model text;

CREATE INDEX IF NOT EXISTS idx_places_embedding_hnsw
  ON public.places
  USING hnsw (embedding vector_cosine_ops);
```

---

### 3.2 Función RPC `public.match_places_hybrid`

#### Firma de entrada (Parámetros que envía el Backend)
| Parámetro | Tipo SQL | Obligatorio | Descripción |
|---|---|---|---|
| `p_city_id` | `text` | Sí | Slug de ciudad (`'tarija'`, `'santa-cruz'`). |
| `p_query_embedding` | `vector(768)` | Sí *(acepta `NULL`)* | Embedding de `request.intent`. Si viene vacío y se pasa `NULL`, devuelve `semantic_score = 0.5`. |
| `p_max_price_pp_centavos` | `integer` | Sí | Precio máximo admisible por persona en centavos. |
| `p_mobility` | `text` | Sí | `'transit'` (exige parada de trufi a $\le$ `p_max_walk_min`), `'charter'` (transporte grupal contratado) o `'car'` (auto propio). |
| `p_min_unit_capacity` | `integer` | Sí | Capacidad mínima por local (`partySize` si no se permite split, o `CEIL(partySize / 2.0)` cuando se permite rotación en 2 subgrupos). |
| `p_max_walk_min` | `integer` | Sí | Tope de minutos a pie desde parada de trufi en modo `'transit'` (ej. `20`). |
| `p_limit` | `integer` | Sí | Cantidad máxima de candidatos a devolver al `CandidateRanker` de C# (ej. `28`). |
| `p_visit_date` | `date` | No (`DEFAULT NULL`) | Fecha del recorrido para aplicar en vivo `place_daily_updates` (`is_open_today`, `capacity_override`, `price_centavos`). |

#### Columnas que devuelve (`RETURNS TABLE`)
| Columna | Tipo SQL | Mapeo en C# (`Dapper`) | Descripción |
|---|---|---|---|
| `place_id` | `uuid` | `Guid PlaceId` | ID del lugar candidato. |
| `zone` | `text` | `string Zone` | Zona geográfica (`valle_concepcion`, `san_lorenzo`, etc.). |
| `max_capacity` | `integer` | `int MaxCapacity` | Aforo efectivo del establecimiento (`COALESCE(du.capacity_override, p.max_capacity)`). |
| `semantic_score` | `double precision` | `double SemanticScore` | Similitud coseno en `[0.0, 1.0]` (`0.5` si no hay vector). |
| `walk_min` | `integer` | `int? WalkMin` | Minutos a pie desde la parada más cercana. |
| `line_id` | `text` | `string? LineId` | Línea de trufi asociada a esa parada. |
| `stop_id` | `uuid` | `Guid? StopId` | UUID de la parada de trufi más cercana. |

#### Implementación SQL Completa
```sql
CREATE OR REPLACE FUNCTION public.match_places_hybrid(
  p_city_id text,
  p_query_embedding vector(768),
  p_max_price_pp_centavos integer,
  p_mobility text,
  p_min_unit_capacity integer DEFAULT 1,
  p_max_walk_min integer DEFAULT 20,
  p_limit integer DEFAULT 28,
  p_visit_date date DEFAULT NULL
)
RETURNS TABLE (
  place_id uuid,
  zone text,
  max_capacity integer,
  semantic_score double precision,
  walk_min integer,
  line_id text,
  stop_id uuid
)
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT
    p.id AS place_id,
    p.zone,
    COALESCE(du.capacity_override, p.max_capacity) AS max_capacity,
    CASE
      WHEN p_query_embedding IS NULL OR p.embedding IS NULL THEN 0.5::double precision
      ELSE GREATEST(0.0, LEAST(1.0, 1.0 - (p.embedding <=> p_query_embedding)))::double precision
    END AS semantic_score,
    ns.walk_min,
    ns.line_id,
    ns.stop_id
  FROM public.places p
  LEFT JOIN public.place_nearest_stop ns ON ns.place_id = p.id
  LEFT JOIN public.place_daily_updates du
    ON p_visit_date IS NOT NULL
   AND du.place_id = p.id
   AND du.valid_date = p_visit_date
  WHERE p.city_id = p_city_id
    AND p.is_active = true
    AND COALESCE(du.is_open_today, true) = true
    AND COALESCE(du.price_centavos, p.price_per_person_centavos) <= p_max_price_pp_centavos
    AND COALESCE(du.capacity_override, p.max_capacity) >= p_min_unit_capacity
    AND (
      p_mobility <> 'transit'
      OR (ns.walk_min IS NOT NULL AND ns.walk_min <= p_max_walk_min)
    )
  ORDER BY
    CASE
      WHEN p_query_embedding IS NULL OR p.embedding IS NULL THEN 0.5
      ELSE (p.embedding <=> p_query_embedding)
    END ASC,
    COALESCE(du.price_centavos, p.price_per_person_centavos) ASC
  LIMIT p_limit;
$$;

REVOKE ALL ON FUNCTION public.match_places_hybrid(text, vector, integer, text, integer, integer, integer, date) FROM PUBLIC, anon, authenticated;
```

---

### 3.3 Función `public.get_similar_places` (Para reemplazo Offline en el celular y Contingencia rápida)

```sql
CREATE OR REPLACE FUNCTION public.get_similar_places(
  p_place_id uuid,
  p_limit integer DEFAULT 5
)
RETURNS uuid[]
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  WITH target AS (
    SELECT id, city_id, category, location, embedding
    FROM public.places
    WHERE id = p_place_id
  )
  SELECT COALESCE(array_agg(sub.id), '{}'::uuid[])
  FROM (
    SELECT p2.id
    FROM public.places p2
    CROSS JOIN target t
    WHERE p2.city_id = t.city_id
      AND p2.is_active = true
      AND p2.id <> t.id
    ORDER BY
      CASE
        WHEN t.embedding IS NOT NULL AND p2.embedding IS NOT NULL
          THEN (p2.embedding <=> t.embedding)
        ELSE
          (CASE WHEN p2.category = t.category THEN 0.0 ELSE 1.0 END)
      END ASC,
      ST_Distance(p2.location, t.location) ASC
    LIMIT p_limit
  ) sub;
$$;

REVOKE ALL ON FUNCTION public.get_similar_places(uuid, integer) FROM PUBLIC, anon, authenticated;
```

---

## 4. Catálogo de Errores Vectoriales Posibles

| `SQLSTATE` / Error | Cuándo ocurre | Cómo prevenirlo / resolverlo |
|---|---|---|
| `22000` (`different vector dimensions 3072 and 768`) | Se llamó a `gemini-embedding-001` sin fijar `OutputDimensionality = 768`. | En `GeminiEmbeddingProvider` (.NET), pasar siempre `EmbedContentConfig { OutputDimensionality = 768 }`. |
| `42883` (`operator does not exist: vector <=> parameter`) | En C# se envió `Vector` o `float[]` sin usar `NpgsqlDataSource` con `.UseVector()` ni `VectorTypeHandler`. | Registrar `NpgsqlDataSource` (`Singleton`) construido con `new NpgsqlDataSourceBuilder(cs).UseVector().Build()` **y** `SqlMapper.AddTypeHandler(new VectorTypeHandler());` en `DependencyInjection.cs`. |
| Todos los `semantic_score` devuelven `0.5` | Aún no se corrió `POST /api/v1/admin/embeddings/rebuild`. | Ejecutar `rebuild` tras aplicar `seed/*.sql`. |

---

## 5. Verificación Rápida (Smoke Test SQL)

```sql
-- 1. Probar match_places_hybrid para delegación de 24 personas (min_unit_capacity = 12 en modo charter)
SELECT * FROM public.match_places_hybrid('tarija', NULL, 12000, 'charter', 12, 20, 15);

-- 2. Comprobar cobertura de embeddings tras rebuild
SELECT count(*) AS total_activos, count(embedding) AS con_embedding
FROM public.places
WHERE is_active = true;
```
