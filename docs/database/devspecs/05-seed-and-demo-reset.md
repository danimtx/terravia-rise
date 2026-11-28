# Devspec 05 — Datos Semilla P5 (Tarija + Santa Cruz + Estadísticas), Reset de Demo y `apply.ps1`

## 1. Objetivo y Concordancia

Poblar la base de datos con un catálogo **realista, balanceado en escalas y capacidades (`max_capacity`) y con fuentes documentadas** del Valle Central de Tarija, incorporar visitas históricas semilla para que el tablero institucional de **P5** muestre analítica realista desde el primer segundo, incluir la muestra de Santa Cruz, crear `reset_demo_state` y automatizar todo en `database/apply.ps1`.
- **Concordancia directa:**
  - Las capacidades (`12` a `14` en viñedos familiares vs. `50` a `80` en quintas gastronómicas) están calibradas para que una delegación de `24 personas` dispare automáticamente la **Rotación en Subgrupos `A (12)` y `B (12)`** en [Backend Devspec 02](../../backend/devspecs/02-postgis-and-baseline.md).
  - `140_historical_visits_seed.sql` marca sus filas con `is_seed_history = true`, de modo que `POST /api/v1/admin/demo/reset` borre las reservas de ensayo pero preserve la base estadística institucional (`GET /api/v1/cities/{cityId}/stats`).
- **Archivos a crear:** `database/migrations/006_demo_reset.sql`, `database/seed/100_cities.sql`, `110_transport_tarija.sql`, `120_places_tarija.sql`, `130_places_santacruz.sql`, `140_historical_visits_seed.sql`, `database/.env.example` y `database/apply.ps1`.

---

## 2. Función Administrativa `public.reset_demo_state` (`006_demo_reset.sql`)

Limpia los datos transaccionales de ensayos antes del pitch en milisegundos, **preservando intactos**:
1. El catálogo (`cities`, `places`, `transport_lines`, `transport_stops`) y sus vectores `places.embedding`.
2. Los chats de Telegram ya vinculados en los celulares del equipo (`places.producer_telegram_chat_id`).
3. Las visitas históricas semilla (`reservations.is_seed_history = true`) que dan base al tablero institucional.

```sql
CREATE OR REPLACE FUNCTION public.reset_demo_state(
  p_clear_itineraries boolean DEFAULT false
)
RETURNS TABLE (
  deleted_reservations integer,
  deleted_daily_updates integer,
  deleted_daily_drafts integer,
  deleted_itineraries integer,
  preserved_linked_producers integer,
  preserved_seed_visits integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_res integer := 0;
  v_upd integer := 0;
  v_drf integer := 0;
  v_iti integer := 0;
  v_lnk integer := 0;
  v_his integer := 0;
BEGIN
  DELETE FROM public.reservations WHERE is_seed_history = false;
  GET DIAGNOSTICS v_res = ROW_COUNT;

  DELETE FROM public.place_daily_updates WHERE true;
  GET DIAGNOSTICS v_upd = ROW_COUNT;

  DELETE FROM public.place_daily_drafts WHERE true;
  GET DIAGNOSTICS v_drf = ROW_COUNT;

  IF p_clear_itineraries THEN
    DELETE FROM public.itineraries WHERE true;
    GET DIAGNOSTICS v_iti = ROW_COUNT;
  END IF;

  SELECT count(*)::integer INTO v_lnk
  FROM public.places
  WHERE producer_telegram_chat_id IS NOT NULL;

  SELECT count(*)::integer INTO v_his
  FROM public.reservations
  WHERE is_seed_history = true;

  RETURN QUERY SELECT v_res, v_upd, v_drf, v_iti, v_lnk, v_his;
END;
$$;

REVOKE ALL ON FUNCTION public.reset_demo_state(boolean) FROM PUBLIC, anon, authenticated;
```

---

## 3. Especificación de los Archivos `seed/*.sql`

> **Regla de Oro de Idempotencia (`UPSERT` seguro):**
> Todos los `INSERT` en `places` usan `ON CONFLICT (slug) DO UPDATE SET ...`, **pero NUNCA sobrescriben `embedding`, `embedding_model` ni `producer_telegram_chat_id`**.

### 3.1 `100_cities.sql` — Ciudades Activas
| `id` | `name_es` | `name_en` | `center (lng, lat)` | `default_zoom` | `timezone` |
|---|---|---|---|---|---|
| `'tarija'` | `'Tarija — Valle Central'` | `'Tarija — Central Valley'` | `(-64.7296, -21.5355)` | `11` | `'America/La_Paz'` |
| `'santa-cruz'` | `'Santa Cruz — Samaipata'` | `'Santa Cruz — Samaipata'` | `(-63.8755, -18.1795)` | `12` | `'America/La_Paz'` |

### 3.2 `110_transport_tarija.sql` — Corredores Reales de Trufis/Micros Rurales
4 líneas rurales estructuradas con `path` y paradas secuenciales:
1. **`tja-concepcion`:** Tarija (Parada al Chaco / Campesino) $\rightarrow$ El Portillo $\rightarrow$ Cruce Santa Ana $\rightarrow$ Muturayo $\rightarrow$ Plaza Valle de la Concepción. Tarifa `700` centavos (Bs 7), frecuencia `20 min`, último retorno `18:30`.
2. **`tja-calamuchita`:** Tarija $\rightarrow$ Concepción $\rightarrow$ Calamuchita / La Compañía. Tarifa `800` centavos (Bs 8), frecuencia `30 min`, último retorno `18:00`.
3. **`tja-san-lorenzo`:** Tarija (Parada del Norte) $\rightarrow$ Tomatitas $\rightarrow$ Rancho Norte $\rightarrow$ Plaza San Lorenzo $\rightarrow$ Lajas. Tarifa `500` centavos (Bs 5), frecuencia `15 min`, último retorno `19:30`.
4. **`tja-chocloca`:** Tarija $\rightarrow$ Concepción $\rightarrow$ Chocloca / Juntas. Tarifa `1000` centavos (Bs 10), frecuencia `40 min`, último retorno `17:45` *(ideal para probar el Escudo de Retorno Seguro)*.

### 3.3 `120_places_tarija.sql` — 28 Lugares Reales con Zonas y Capacidades Calibradas para P5
Distribución diseñada para activar tanto visitas individuales en trufi como **rotación de delegaciones (`Subgrupo A / B`)** y **reorganización ante cancelación**:

| Grupo | Cantidad | Escala (`scale`) | `max_capacity` | Rol clave en P5 y Evaluación |
|---|---|---|---|---|
| Bodegas industriales icónicas | `3–4` | `'industrial'` | `50 – 80` | Demuestran que sin rotación ni equidad un grupo de 25 personas terminaría siempre aquí. |
| Viñedos familiares (en clústeres cercanos `< 1.5 km` en `valle_concepcion` y `calamuchita`) | `10–12` | `'family'` | **`12 – 15`** | **Calibración exacta:** Al menos 4 viñedos familiares en Concepción están a `< 1.2 km` entre sí con `max_capacity = 14`, de modo que un grupo de `24 personas` se divida limpiamente en `12 + 12`, y si uno rechaza en Telegram haya un **3er viñedo familiar vecino libre** para el reemplazo instantáneo. |
| Bodegas artesanales medianas | `3–4` | `'artisanal'` | `18 – 25` | Alternativa intermedia para grupos medianos (`15–20 pax`). |
| Quintas gastronómicas y comedores rurales (`tomatitas`, `san_lorenzo`, `valle_concepcion`) | `6–7` | `'family'`, `'community'` | **`45 – 80`** | Punto de **reencuentro del grupo completo** al mediodía tras la rotación matutina en viñedos (`chancho_a_la_cruz`, `cangrejitos`, `picante_de_gallina`, `empanadas_blanqueadas`). |
| Fincas agroturísticas y experiencias | `3` | `'family'`, `'community'` | `15 – 30` | Cosecha, queso de cabra, miel y huerta en `san_lorenzo` y `chocloca`. |
| Miradores / patrimonio libre | `2` | `'community'` | `100` | `price_per_person_centavos = 0`, `accepts_reservations = false`, `producer_link_code = NULL`. |

> **Regla obligatoria de `opening_hours` en el seed:** Todos los establecimientos clave de Tarija y Santa Cruz deben estar **abiertos los días sábado y domingo (`sat`, `sun`, ej. `[["09:00","18:00"]]`)**, además de martes a viernes, para garantizar candidatos plenos durante los demos de fin de semana de la hackathon.

### 3.4 `130_places_santacruz.sql` — Muestra Multiciudad (`T1`)
- 1 línea `scz-samaipata` + 5 lugares en `zone = 'samaipata'` con `max_capacity` entre `14` y `60`.

### 3.5 `140_historical_visits_seed.sql` — Semilla de Visitas Históricas para Estadísticas (`P5`)
Inserta de forma idempotente (`ON CONFLICT (id) DO NOTHING`, usando UUIDs fijos deterministas) **10 reservas confirmadas de días previos** (`visit_date = (CURRENT_DATE - INTERVAL '1..5 days')::date`, **estrictamente `< CURRENT_DATE`** para jamás ocupar cupos del día del demo ni aparecer en `/agenda` de hoy, con **`is_seed_history = true`**) distribuidas entre:
- Procedencias variadas: `santa_cruz` (42%), `la_paz` (25%), `cochabamba` (15%), `international` (10%), `tarija` (8%).
- Perfiles variados: `delegation`, `operator` e `independent`.
- Así, `GET /api/v1/cities/tarija/stats` muestra gráficos poblados y creíbles en cualquier momento, y **cuando durante el pitch en vivo se confirma la delegación de 24 personas, el contador salta en vivo (+24 visitantes)** frente al jurado.

---

## 4. Script Automatizado `database/apply.ps1`

```powershell
param(
    [string]$DatabaseUrl = $env:DATABASE_URL,
    [switch]$SkipSeed
)

if ([string]::IsNullOrWhiteSpace($DatabaseUrl)) {
    Write-Error "Falta DATABASE_URL (usa la cadena del Session Pooler puerto 5432)."
    exit 1
}

$files = Get-ChildItem -Path "$PSScriptRoot/migrations/*.sql" | Sort-Object Name
if (-not $SkipSeed) {
    $files += Get-ChildItem -Path "$PSScriptRoot/seed/*.sql" | Sort-Object Name
}

foreach ($f in $files) {
    Write-Host "Aplicando $($f.Name)..." -ForegroundColor Cyan
    psql $DatabaseUrl -v ON_ERROR_STOP=1 -f $f.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Fallo al ejecutar $($f.Name)"
        exit $LASTEXITCODE
    }
}

Write-Host "Base de datos actualizada correctamente." -ForegroundColor Green
```

---

## 5. Verificación Final de la Base Completa (Smoke Test Integral)

```sql
-- 1. Verificar clúster de viñedos familiares en Concepción con cupo 12..15 para rotación P5
SELECT slug, zone, scale, max_capacity
FROM public.places
WHERE city_id = 'tarija' AND zone = 'valle_concepcion' AND category = 'winery'
ORDER BY max_capacity ASC;

-- 2. Verificar que la vista de estadísticas institucionales ya entregue datos por origen
SELECT origin_region, group_type, SUM(total_visitors) AS personas
FROM public.v_institutional_tourism_stats
WHERE city_id = 'tarija'
GROUP BY origin_region, group_type
ORDER BY personas DESC;

-- 3. Probar reset_demo_state verificando que preserved_seed_visits sea >= 10
SELECT * FROM public.reset_demo_state(false);
```
