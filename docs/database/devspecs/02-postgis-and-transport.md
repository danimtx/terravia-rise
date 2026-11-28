# Devspec 02 — Geoespacial con PostGIS y Vista de Transporte Rural

## 1. Objetivo y Concordancia

Incorporar las columnas geográficas sobre el elipsoide terrestre (**WGS84 / SRID `4326`**), los índices espaciales `GiST` y la vista calculada **`public.place_nearest_stop`** que determina automáticamente para cada establecimiento qué parada de trufi/micro le queda más cerca y cuántos minutos reales se camina hasta ella.
- **Concordancia directa:** Provee las columnas y la vista exactas consumidas por [Backend Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md) (`GET /api/v1/cities/{cityId}/catalog` y `POST /api/v1/routes/generate-baseline`, cubriendo tanto `mobility = "transit"` como `mobility = "charter"` y `"car"`).
- **Archivo a crear:** `database/migrations/003_postgis_geospatial.sql`.

---

## 2. Por qué `geography(..., 4326)` y no `geometry`

En `PostGIS`, el tipo `geometry(Point, 4326)` calcula distancias en **grados angulares**, obligando a proyectar a UTM por región (Tarija y Santa Cruz caen en husos distintos). En cambio, **`geography(Point, 4326)`** almacena `[longitud, latitud]` en grados GPS estándar y `ST_Distance` devuelve **metros reales sobre la curvatura terrestre en cualquier ciudad de Bolivia** sin cambiar de SRID — tanto para calcular caminatas desde paradas de trufi como para medir cercanía (`<= 1.8 km`) entre dos viñedos familiares al dividir una delegación en **Subgrupo A y Subgrupo B**.

> **Cuidado con el orden de coordenadas en PostGIS (`WKT` / `ST_MakePoint`):**
> En PostGIS siempre va primero **Longitud (`X`, ej. `-64.7296`)** y segundo **Latitud (`Y`, ej. `-21.5355`)**:
> `ST_SetSRID(ST_MakePoint(lng, lat), 4326)::geography`.

---

## 3. Especificación SQL Exacta (`003_postgis_geospatial.sql`)

### 3.1 Columnas Geoespaciales, Validación de Bolivia e Índices `GiST`

```sql
-- 1. Centro geográfico de cada ciudad
ALTER TABLE public.cities
  ADD COLUMN IF NOT EXISTS center geography(Point, 4326);

-- 2. Ubicación exacta de cada bodega, finca, restaurante o mirador + caja geográfica de Bolivia
ALTER TABLE public.places
  ADD COLUMN IF NOT EXISTS location geography(Point, 4326);

ALTER TABLE public.places
  DROP CONSTRAINT IF EXISTS chk_places_bolivia_bbox;
ALTER TABLE public.places
  ADD CONSTRAINT chk_places_bolivia_bbox CHECK (
    location IS NULL OR (
      ST_Y(location::geometry) BETWEEN -23.5 AND -9.5
      AND ST_X(location::geometry) BETWEEN -70.0 AND -57.0
    )
  );

-- 3. Punto de cabecera y polilínea vial de cada línea de trufi/micro
ALTER TABLE public.transport_lines
  ADD COLUMN IF NOT EXISTS origin_location geography(Point, 4326),
  ADD COLUMN IF NOT EXISTS path geography(LineString, 4326);

-- 4. Ubicación exacta de cada parada rural
ALTER TABLE public.transport_stops
  ADD COLUMN IF NOT EXISTS location geography(Point, 4326);

-- 5. Índices espaciales GiST para búsquedas por cercanía instantáneas
CREATE INDEX IF NOT EXISTS idx_places_location_gist
  ON public.places USING GIST (location);

CREATE INDEX IF NOT EXISTS idx_transport_stops_location_gist
  ON public.transport_stops USING GIST (location);

CREATE INDEX IF NOT EXISTS idx_transport_lines_path_gist
  ON public.transport_lines USING GIST (path);
```

---

### 3.2 Vista `public.place_nearest_stop` (Concordancia Matemática Exacta con C#)

Para cada lugar, encuentra mediante `CROSS JOIN LATERAL` y el operador KNN geográfico `<->` la parada más cercana perteneciente a una línea de su **misma `city_id`**, calculando `distance_m` y `walk_min`:

```sql
CREATE OR REPLACE VIEW public.place_nearest_stop
WITH (security_invoker = true) AS
SELECT
  p.id AS place_id,
  nearest.stop_id,
  nearest.line_id,
  ROUND(nearest.distance_m)::integer AS distance_m,
  GREATEST(1, CEIL((nearest.distance_m * 1.3) / 75.0)::integer) AS walk_min
FROM public.places p
CROSS JOIN LATERAL (
  SELECT
    s.id AS stop_id,
    s.line_id,
    ST_Distance(p.location, s.location) AS distance_m
  FROM public.transport_stops s
  INNER JOIN public.transport_lines l ON l.id = s.line_id
  WHERE l.city_id = p.city_id
  ORDER BY p.location <-> s.location
  LIMIT 1
) nearest;
```

**Demostración de equivalencia con `TravelTimeModel` en el Backend:**
- Factor de sinuosidad de camino rural = `1.3`.
- Velocidad peatonal promedio = $4.5\text{ km/h} = 4500\text{ m} / 60\text{ min} = 75\text{ m/min}$.
- Una bodega a `400 m` en línea recta desde la parada de Valle de la Concepción equivale a `520 m` caminando $\rightarrow$ `CEIL(520 / 75.0)` = **`7 minutos`** (tanto en SQL como en C#).

---

## 4. Contrato de Consultas para el Backend (`Dapper`)

### 4.1 Lectura de lugares con zona, aforo, coordenadas y parada más cercana (`GET /catalog`)
- **Entrada:** `@CityId` (`text`).
- **Salida esperada por fila:**
```sql
SELECT
  p.id,
  p.slug,
  p.zone,
  p.name_es,
  p.name_en,
  p.category,
  p.scale,
  p.max_capacity,
  p.description_es,
  p.description_en,
  p.tags,
  ST_Y(p.location::geometry) AS lat,
  ST_X(p.location::geometry) AS lng,
  p.price_per_person_centavos,
  p.avg_visit_min,
  p.opening_hours::text AS opening_hours_json,
  p.accepts_reservations,
  ns.stop_id AS nearest_stop_id,
  ns.line_id AS nearest_line_id,
  ns.walk_min AS nearest_walk_min
FROM public.places p
LEFT JOIN public.place_nearest_stop ns ON ns.place_id = p.id
WHERE p.city_id = @CityId AND p.is_active = true
ORDER BY p.name_es;
```

### 4.2 Lectura de líneas con su polilínea GeoJSON (`GET /catalog`)
```sql
SELECT
  l.id,
  l.name_es,
  l.name_en,
  l.origin_name,
  ST_Y(l.origin_location::geometry) AS origin_lat,
  ST_X(l.origin_location::geometry) AS origin_lng,
  l.fare_centavos,
  l.frequency_min,
  l.first_departure,
  l.last_departure,
  l.last_return_departure,
  l.avg_duration_min,
  ST_AsGeoJSON(l.path::geometry) AS path_geojson
FROM public.transport_lines l
WHERE l.city_id = @CityId
ORDER BY l.id;
```

### 4.3 Lectura de paradas secuenciales por ciudad (`GET /catalog`)
```sql
SELECT
  s.id,
  s.line_id,
  s.name,
  s.sequence,
  s.minutes_from_origin,
  ST_Y(s.location::geometry) AS lat,
  ST_X(s.location::geometry) AS lng
FROM public.transport_stops s
INNER JOIN public.transport_lines l ON l.id = s.line_id
WHERE l.city_id = @CityId
ORDER BY s.line_id, s.sequence ASC;
```

---

## 5. Catálogo de Errores Geoespaciales Posibles

| `SQLSTATE` / Síntoma | Causa común | Cómo prevenirlo / resolverlo |
|---|---|---|
| `23514` (`chk_places_bolivia_bbox`) | Pasar `(lat, lng)` en vez de `(lng, lat)` a `ST_MakePoint`. | En Tarija, `lng` está cerca de `-64.7` y `lat` cerca de `-21.5`. El `CHECK` rechaza la fila de inmediato indicando qué `slug` falló. |
| `nearest_stop_id IS NULL` | Se cargaron lugares de una ciudad sin cargar antes al menos 1 línea y 1 parada de transporte para esa `city_id`. | Respetar siempre el orden del seed: `100_cities` $\rightarrow$ `110_transport` $\rightarrow$ `120_places`. |

---

## 6. Verificación Rápida (Smoke Test SQL)

```sql
SELECT p.slug,
       p.zone,
       p.max_capacity,
       ST_Y(p.location::geometry) AS lat,
       ST_X(p.location::geometry) AS lng,
       ns.line_id,
       ns.walk_min
FROM public.places p
JOIN public.place_nearest_stop ns ON ns.place_id = p.id
WHERE p.city_id = 'tarija'
ORDER BY ns.walk_min ASC;
```
