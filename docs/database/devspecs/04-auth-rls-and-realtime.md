# Devspec 04 — Usuario Técnico Sin Login (Anti-Bloqueo de IP), RLS y Supabase Realtime

## 1. Objetivo y Concordancia

Blindar la seguridad de datos en Supabase, habilitar notificaciones en tiempo real hacia la app móvil y **eliminar por completo dos riesgos operativos de hackathon**: las pantallas de login y el límite horario por IP de `signInAnonymously()` en redes Wi-Fi compartidas:
1. Configurar **un único Usuario Técnico Pre-creado en Supabase Auth** (`rise@terravia.com`) cuyas credenciales viven únicamente en el `.env` del Backend `.NET`. El Backend obtiene y cachea su JWT por `45 minutos` y lo sirve en `POST /api/v1/auth/session`, mientras cada celular se identifica con su `X-Client-Session-Id` (`uuid` local).
2. Bloquear toda escritura directa desde clientes externos y activar **Row Level Security (RLS)** en las **8 tablas**.
3. Configurar `REPLICA IDENTITY FULL` y la publicación **`supabase_realtime`** sobre `reservations` (confirmación paralela de grupos y aviso instantáneo de reemplazo ante rechazo) y `place_daily_updates` (novedades y cupos del día).

- **Concordancia directa:** Conecta [Backend Devspec 01](../../backend/devspecs/01-core-and-db-basics.md) (`POST /api/v1/auth/session` + `X-Client-Session-Id`), [Backend Devspec 04](../../backend/devspecs/04-telegram-hitl-and-voice.md) y [Mobile Devspec 01/03](../../mobile/devspecs/01-shell-i18n-map-and-offline-cache.md).
- **Archivo SQL a crear:** `database/migrations/005_rls_and_realtime.sql`.

---

## 2. Por qué Usuario Técnico Brokerizado en el Backend (y NO `signInAnonymously()` en cada celular)

- **El riesgo real del Wi-Fi del evento:** En Supabase Auth, `signInAnonymously()` ejecuta un alta de usuario nueva por cada instalación/emulador y aplica un tope estricto por dirección IP pública. Cuando todo el equipo, emuladores y jurados salen por el mismo router NAT del salón, se dispara `429 over_request_rate_limit` bloqueando la creación de reservas.
- **Por qué tampoco hardcodeamos usuario/contraseña dentro de Flutter ni en Git:** Incrustar contraseñas en código Dart o en archivos versionados expone credenciales y penaliza en **Criterio A (Calidad de Repo)** y **Criterio E (Seguridad/Privacidad)**.
- **Cómo funciona nuestra solución híbrida:**
  1. En `Supabase Dashboard -> Authentication -> Users -> Add User`, ya existe creado y confirmado el usuario técnico único `rise@terravia.com` (`Auto Confirm User = ON`) y sus credenciales viven **únicamente en las variables de entorno del Backend** (`Supabase__AppUserEmail`, `Supabase__AppUserPassword`).
  2. El Backend se autentica contra Supabase **1 sola vez cada 45 minutos** (16 llamadas en todo el día de hackathon sin importar cuántos teléfonos abran la app) y entrega ese `accessToken` de lectura a Flutter en `POST /api/v1/auth/session`.
  3. Flutter inicializa `Supabase.initialize(url: ..., anonKey: AppConfig.supabasePublishableKey)` *(nota: en `supabase_flutter` v2 el parámetro del constructor conserva el nombre `anonKey`, pero se le pasa siempre nuestra llave moderna `sb_publishable_...`)* y pasa el token recibido a `supabase.realtime.setAuth(accessToken)` para escuchar Realtime con rol `authenticated`.
  4. Para distinguir el teléfono A del teléfono B sin pedir login, Flutter genera al primer arranque un `UUID v4` aleatorio en `SharedPreferences` y lo manda en `X-Client-Session-Id`.

---

## 3. Checklist Operativo en el Dashboard de Supabase (2 minutos)

1. **Credenciales Modernas (`Project Settings -> API Keys`):**
   - Copiar la **Publishable Key** (`sb_publishable_...`) para la app Flutter (`SUPABASE_PUBLISHABLE_KEY`). No usar llaves legacy `anon` ni `service_role`.
2. **Verificar el Usuario Técnico Único (`Authentication -> Users`):**
   - Email ya pre-creado: `rise@terravia.com` (`Auto Confirm User = YES`).
   - Password: `<password_fuerte>` (copiado solo a `Supabase__AppUserPassword` del Backend).
3. **Firma Asimétrica JWKS (`Project Settings -> JWT Keys`):**
   - Verificar que responda `https://<project_ref>.supabase.co/auth/v1/.well-known/openid-configuration` (algoritmo `ES256`).
4. **Cadena de Conexión del Backend (`Connect -> Connection Pooler`):**
   - Seleccionar **Session Mode (puerto `5432`, IPv4)** en región `us-east-2` para `ConnectionStrings__Postgres`.

---

## 4. Especificación SQL Exacta (`005_rls_and_realtime.sql`)

### 4.1 Bloqueo Total de Escritura para Roles Cliente
```sql
-- Ningún cliente móvil o externo puede hacer INSERT, UPDATE, DELETE ni TRUNCATE directo
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN SCHEMA public FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLES FROM anon, authenticated;

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.cities,
                public.places,
                public.transport_lines,
                public.transport_stops,
                public.place_nearest_stop,
                public.place_daily_updates,
                public.reservations,
                public.itineraries
TO anon, authenticated;

-- place_daily_drafts y v_institutional_tourism_stats son privadas al Backend
-- (Mobile consume estadísticas exclusivamente vía GET /api/v1/cities/{cityId}/stats)
REVOKE ALL ON public.place_daily_drafts FROM anon, authenticated;
REVOKE ALL ON public.v_institutional_tourism_stats FROM anon, authenticated;
```

---

### 4.2 Políticas RLS Tabla por Tabla

```sql
ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.places ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transport_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transport_stops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.itineraries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reservations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.place_daily_drafts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.place_daily_updates ENABLE ROW LEVEL SECURITY;

-- 1. Catálogo público (lectura abierta de registros activos)
DROP POLICY IF EXISTS cities_select_public ON public.cities;
CREATE POLICY cities_select_public ON public.cities
  FOR SELECT TO anon, authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS places_select_public ON public.places;
CREATE POLICY places_select_public ON public.places
  FOR SELECT TO anon, authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS transport_lines_select_public ON public.transport_lines;
CREATE POLICY transport_lines_select_public ON public.transport_lines
  FOR SELECT TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS transport_stops_select_public ON public.transport_stops;
CREATE POLICY transport_stops_select_public ON public.transport_stops
  FOR SELECT TO anon, authenticated
  USING (true);

-- 2. Tablero en vivo "Hoy en la finca" (confirmadas por el productor)
DROP POLICY IF EXISTS daily_updates_select_public ON public.place_daily_updates;
CREATE POLICY daily_updates_select_public ON public.place_daily_updates
  FOR SELECT TO anon, authenticated
  USING (true);

-- 3. Reservas para Realtime: bloqueadas a 'anon' externo; visibles al token 'authenticated' del usuario técnico
-- (Nota: la tabla reservations NO contiene PII; además los endpoints HTTP filtran por X-Client-Session-Id)
DROP POLICY IF EXISTS reservations_select_authenticated ON public.reservations;
CREATE POLICY reservations_select_authenticated ON public.reservations
  FOR SELECT TO authenticated
  USING (auth_user_id IS NULL OR auth_user_id = (SELECT auth.uid()));

-- 4. Itinerarios autenticados
DROP POLICY IF EXISTS itineraries_select_authenticated ON public.itineraries;
CREATE POLICY itineraries_select_authenticated ON public.itineraries
  FOR SELECT TO authenticated
  USING (auth_user_id IS NULL OR auth_user_id = (SELECT auth.uid()));

-- 5. place_daily_drafts queda SIN políticas (0 acceso externo)
```

---

### 4.3 Configuración Idempotente de Supabase Realtime

```sql
ALTER TABLE public.reservations REPLICA IDENTITY FULL;
ALTER TABLE public.place_daily_updates REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'reservations'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.reservations;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'place_daily_updates'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.place_daily_updates;
  END IF;
END
$$;
```

---

## 5. Contrato de Canales Realtime (Qué escucha la App Flutter)

### Canal 1: Semáforo de recorrido completo y alerta de Reorganización en vivo
- **Requisito previo en móvil:** haber llamado a `POST /api/v1/auth/session` y ejecutado `supabase.realtime.setAuth(accessToken)`.
- **Configuración del listener (1 sola suscripción cubre todas las paradas del recorrido):**
  - `schema`: `'public'`
  - `table`: `'reservations'`
  - `event`: `UPDATE`
  - `filter`: `itinerary_id=eq.<itineraryId>` *(o `id=eq.<reservationId>` si fue reserva suelta sin itinerario)*
- **Payload recibido en móvil (`payload.new`):**
```json
{
  "id": "b8c4e710-5c11-4d98-9c1a-2290a8f1b102",
  "itinerary_id": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "stop_order": 2,
  "place_id": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
  "subgroup_label": "B",
  "status": "rejected",
  "replaced_by_place_id": "77a12900-4410-4b22-910a-55f81029cb11",
  "producer_responded_at": "2026-11-28T14:22:10.12041+00:00",
  "updated_at": "2026-11-28T14:22:10.12041+00:00"
}
```
> **Acción inmediata en Flutter (y trampa `snake_case`):**
> - Todos los campos de `payload.newRecord` en Supabase Realtime llegan en **`snake_case` de PostgreSQL** (`replaced_by_place_id`, `stop_order`, `subgroup_label`, `is_open_today`), a diferencia del `camelCase` de la API HTTP. Flutter debe mapearlos explícitamente.
> - El Backend garantiza atomicidad: primero guarda el nuevo itinerario en `itineraries` y luego ejecuta **un único `UPDATE`** sobre `reservations` poniendo `status = 'rejected'` y `replaced_by_place_id` a la vez.
> - Si `status == 'confirmed'`, actualiza el estado visual a confirmado (`✅`). Si `status == 'rejected'` y `replaced_by_place_id != null`, llama inmediatamente a `GET /api/v1/itineraries/<itineraryId>` y despliega el banner de **Parada Reorganizada Automáticamente**; si `replaced_by_place_id == null`, informa que el local rechazó sin alternativa automática disponible y ofrece `[🔄 Cambiar parada]`.

### Canal 2: Insignia `"🔥 Hoy en la finca"` y cambios de aforo en vivo
- **Configuración del listener (respeta el límite de 1 filtro por canal `postgres_changes`):**
  - `schema`: `'public'`, `table`: `'place_daily_updates'`, `event`: `*`, `filter`: `city_id=eq.<cityId>`
- **Payload recibido (`payload.newRecord`, en `snake_case`):** incluye `place_id`, `valid_date`, `is_open_today`, `capacity_override`, `special_es`, `special_en`, `price_centavos` y `available_until`.

---

## 6. Catálogo de Errores de Seguridad y Realtime

| Código / Síntoma | Causa | Cómo diagnosticar y corregir |
|---|---|---|
| `42501` (`permission denied`) | Intento de escritura directa desde cliente externo. | Esperado: toda escritura pasa por el Backend `.NET`. |
| `POST /auth/session` devuelve `200 OK` con `realtimeEnabled: false` y `accessToken: null` | Correo/contraseña del usuario técnico mal copiados en el `.env` del Backend o Supabase Auth temporalmente no disponible. | Verificar en Supabase `Authentication -> Users` que `rise@terravia.com` exista y esté confirmado, y revisar logs `Warning` del Backend. Aun sin Realtime, el polling HTTP cada `3 s` a `GET /itineraries/{id}/reservations` mantiene el demo vivo al 100%. |

---

## 7. Verificación Rápida (Smoke Test SQL)

```sql
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
```
