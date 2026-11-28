# PRD — Base de Datos y Plataforma Supabase (`/database`)

## 1. Propósito del Proyecto

El proyecto `/database` define el almacenamiento persistente, el cálculo de disponibilidad multi-establecimiento por franja horaria, la agenda consolidada del anfitrión rural, el motor geoespacial (`PostGIS 3.3.7`), el índice vectorial (`pgvector 0.8.2`), las reglas de seguridad (RLS + vistas `security_invoker`), los canales en tiempo real y las estadísticas institucionales de **TerraVia** sobre **Supabase (PostgreSQL 17.12, región `us-east-2`, extensiones en el esquema `extensions`)**.

Responde de forma directa a **P5 (Visitas grupales y experiencias con varios establecimientos)** y cubre íntegramente **P4 (Gestión de disponibilidad del anfitrión rural)** en concordancia estricta con `/backend` (ASP.NET Core .NET 10) y `/mobile` (Flutter):
- **El Backend es el único escritor:** calcula cupos reales, ejecuta búsquedas híbridas, registra confirmaciones paralelas, reorganiza cancelaciones y consulta la agenda de cada bodega/comedor usando el *Session Pooler* IPv4.
- **La App Móvil nunca escribe directo en la BD ni presenta pantallas de Login:** recibe del Backend un token de lectura cacheado perteneciente a un usuario técnico pre-creado (eliminando bloqueos de IP en redes Wi-Fi compartidas) exclusivamente para escuchar cambios instantáneos vía **Supabase Realtime** (`postgres_changes`).

---

## 2. Problemas de P5 y P4 que Resuelve la Capa de Datos

1. **Verificación de Cupos Reales sin Sobreventa (`M2` / `P4` / `P5`):** En lugar de un contador fijo propenso a desincronizarse, cada establecimiento define su `max_capacity` (y opcionalmente un `capacity_override` diario), mientras la función SQL `get_place_occupied_spots` suma en tiempo real las personas de reservas `pending` y `confirmed` cuyos intervalos `[arrival_time, departure_time]` se solapan en la misma fecha.
2. **Soporte Nativo para Delegaciones y Rotación en Subgrupos (`P5`):** Permite grupos de `1 a 60` personas (`party_size`), clasificando tipo de grupo (`independent`, `delegation`, `operator`) y etiquetando divisiones simultáneas (`subgroup_label = 'A' | 'B'`) para distribuir delegaciones grandes entre bodegas familiares cercanas sin saturarlas.
3. **Agenda Clara del Anfitrión Rural para Telegram (`P4` / `P5`):** La función `get_producer_agenda` entrega directamente desde PostgreSQL el cronograma exacto de días y franjas horarias ocupadas, cantidad de visitantes, origen del grupo y cupos restantes para que el bot de Telegram informe o responda al productor en menos de `100 ms`.
4. **Trazabilidad de Reorganización ante Cancelaciones (`P5`):** Cuando un establecimiento rechaza o cancela una solicitud, la reserva almacena `replaced_by_place_id` y el itinerario incrementa `replan_count`, despertando en vivo a la app móvil vía **Supabase Realtime** sin enviar payloads JSON pesados por el WebSocket.
5. **Registro Unificado de Visitas para Instituciones (`P5` + `Criterio E`):** La vista SQL `v_institutional_tourism_stats` consolida visitas y visitantes por establecimiento, zona del valle (`valle_concepcion`, `calamuchita`, `san_lorenzo`, etc.), escala productiva y **región de procedencia (`origin_region`)** de forma 100% anónima (cero nombres, teléfonos ni correos de visitantes).
6. **Escalabilidad Nacional y Logística Geoespacial:** Catálogo particionado por `city_id` (`tarija`, `santa-cruz`) y `category`, con cálculo exacto de distancias peatonales a paradas de trufis (`PostGIS`) y similitud semántica sobre `vector(768)` (`pgvector` HNSW).

---

## 3. Alcance y Orden de Construcción (`devspecs`)

El proyecto `/database` se organiza en **5 pasos progresivos y autocontenidos**, alineados uno a uno con los devspecs del backend:

| Paso / Devspec | Qué construye | Concordancia directa con | Prioridad |
|---|---|---|---|
| **01. Esquema Relacional, Cupos, Agenda y Analítica** (`01-relational-schema.md`) | Las 8 tablas relacionales con aforos (`max_capacity`, `zone`), ventanas `[arrival_time, departure_time]`, subgrupos (`A`/`B`), procedencia, funciones `get_place_occupied_spots` y `get_producer_agenda`, y vista `v_institutional_tourism_stats`. | Backend `Devspec 01, 02, 04` | **T0** |
| **02. PostGIS y Transporte Rural** (`02-postgis-and-transport.md`) | Extensión `postgis`, columnas `geography(Point/LineString, 4326)`, índices espaciales `GiST` y vista `place_nearest_stop` con fórmula exacta de caminata rural. | Backend `Devspec 02` | **T0** |
| **03. `pgvector` y Búsqueda Híbrida** (`03-pgvector-and-hybrid-rpc.md`) | Extensión `vector`, columna `embedding vector(768)`, índice `HNSW` coseno, RPC `match_places_hybrid` (compatible con `transit`, `charter`, `car`) y función `get_similar_places`. | Backend `Devspec 03` | **T0** |
| **04. Usuario Técnico Sin Login, RLS y Realtime** (`04-auth-rls-and-realtime.md`) | Creación de 1 usuario técnico en Supabase Auth para evitar rate-limits por IP en Wi-Fi del evento, credenciales modernas (`sb_publishable_...` + JWKS), bloqueo total de escritura cliente, RLS y publicación `supabase_realtime`. | Backend `Devspec 01/04` + Mobile | **T0** |
| **05. Datos Semilla P5 y Reset de Demo** (`05-seed-and-demo-reset.md`) | Semilla real de Tarija con capacidades realistas (`12` a `80` pax para activar rotación grupal), visitas históricas semilla (`is_seed_history = true`) para estadísticas institucionales, muestra de Santa Cruz, `reset_demo_state` y `apply.ps1`. | Backend `Admin / Stats` + Evaluación | Tarija y reset: **T0** · Santa Cruz: **T1** |

---

## 4. Reglas Innegociables de Datos

1. **Prohibido usar `numeric`, `real` o `double precision` para dinero:** Todos los precios, tarifas y presupuestos son `integer` en **centavos de Boliviano** (`2500` = Bs 25.00) con `CHECK (... >= 0)`.
2. **Prohibido guardar contadores estáticos de cupos libres en `places`:** La disponibilidad siempre se deriva por solapamiento horario sobre `reservations` (`arrival_time < p_departure AND departure_time > p_arrival`) respetando `COALESCE(daily.capacity_override, places.max_capacity)`.
3. **Prohibido exponer escrituras directas a roles cliente:** Los roles `anon` y `authenticated` tienen revocados `INSERT`, `UPDATE`, `DELETE` y `TRUNCATE` en todas las tablas de `public`.
4. **Cero contraseñas en código fuente o scripts SQL:** El usuario técnico de Supabase Auth se crea en el panel/seed seguro de Auth y sus credenciales viven únicamente en variables de entorno del Backend (`Supabase__AppUserEmail` / `Supabase__AppUserPassword`), jamás hardcodeadas en el repositorio ni en el APK de Flutter.
5. **Cero datos personales reales en el repositorio:** No se guardan nombres ni teléfonos de turistas; los archivos `seed/*.sql` tienen `producer_telegram_chat_id = NULL` y códigos sintéticos (`producer_link_code`, ej. `'TJA-BENIGNO-01'`).
6. **Idempotencia total (`< 15 s`):** Todas las migraciones y semillas se ejecutan sin errores repetibles mediante `database/apply.ps1` preservando vectores `embedding` y chats de Telegram vinculados.

---

## 5. Fuera del Alcance de `/database`

- **Supabase Edge Functions en TypeScript/Deno:** Toda la lógica vive en `/backend` (ASP.NET Core C#) para mantener un único stack de servidor defendible ante el jurado.
- **Supabase Storage:** Los audios `.ogg` de Telegram se procesan en memoria hacia Gemini y solo se almacena la transcripción estructurada.
- **Cuentas individuales por turista:** El modelo combina 1 usuario técnico autenticado para el canal Realtime + `client_session_id` (`uuid` local por dispositivo) para aislar itinerarios y reservas sin formularios de registro.
