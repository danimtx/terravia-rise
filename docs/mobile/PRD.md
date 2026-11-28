# PRD — Aplicación Móvil de TerraVia (`/mobile`)

## 1. Propósito del Proyecto

La aplicación móvil de **TerraVia** en **Flutter (Dart)** es la interfaz unificada para **organizadores de grupos, delegaciones estudiantiles/congresos, operadores turísticos y visitantes independientes** que recorren el Valle Central de Tarija (y escalable con 1 clic a Santa Cruz), diseñada para resolver al 100% **P5 (Visitas grupales y experiencias con varios establecimientos)** y visibilizar el trabajo del anfitrión rural de **P4**.

Cumple simultáneamente los **3 Bonus Extra (+5 pts)** de la rúbrica oficial:
1. **Soporte bilingüe instantáneo (`ES / EN`)** sin recargar red.
2. **Funcionamiento Offline / Edge en zonas rurales sin señal 4G** (caché completo de catálogo e itinerario + reemplazo determinista de parada en el propio dispositivo en `< 15 ms`).
3. **Evidencia visual en vivo de IA avanzada ("Modo Rayos X")** comparando frente al jurado el resultado, latencia y costo del motor **RAG Híbrido** contra el motor **Sin IA (Baseline)** sobre el mismo caso.

---

## 2. Problemas de Usuario que Resuelve la App

1. **Cero fricción de entrada y cero bloqueos en el Wi-Fi del salón:** No existen formularios de registro/login. Al abrirse, genera un `clientSessionId` local y opera de inmediato incluso sin conexión, pidiendo en segundo plano al Backend el token compartido para escuchar `Supabase Realtime`.
2. **Planificación para 2 personas o para una delegación de 40:** Adapta automáticamente sus controles y modo de transporte desde trufi público rural (`1–8 pax`) hasta minibús/coaster grupal (`7–60 pax`), mostrando con claridad visual cuándo el grupo se divide en **Subgrupo A y Subgrupo B** para visitar bodegas familiares sin sobrepasar su aforo.
3. **Coordinación paralela sin llamar local por local:** Con un solo botón (**`Confirmar todo el recorrido`**) dispara solicitudes simultáneas a todos los establecimientos y muestra en pantalla un **semáforo en tiempo real** (`⏳ Pendiente`, `✅ Confirmado`, `❌ Sin cupo -> 🔄 Reorganizado`).
4. **Resiliencia ante cancelaciones e imprevistos en ruta:**
   - **Con internet:** Si un anfitrión toca `[❌ Sin cupo]` en Telegram, la app recibe el evento en `< 2 s`, actualiza automáticamente el itinerario con el establecimiento alternativo calculado por el backend y muestra un banner claro listo para confirmar el nuevo local.
   - **Sin internet (Modo Avión en el valle):** Si una parada se complica estando en ruta sin señal, el botón **"Cambiar parada (Offline)"** recalcula localmente en Dart un reemplazo cercano usando `similarPlaceIds`, verificando horario, aforo y saldo restante en centavos.
5. **Visibilidad de Estadísticas Institucionales (`P5`):** Incluye una vista ejecutiva liviana (**`📊 Pulso Turístico`**) para que instituciones y cámaras vean en tiempo real cuántos visitantes llegan, de qué departamentos/exterior vienen y cuánto flujo se distribuye hacia pequeños productores.

---

## 3. Estructura de Pantallas (4 Pestañas Limpias, Cero Pantallas Relleno)

| Pestaña | Nombre | Qué resuelve en el Demo y en P5 | Prioridad |
|---|---|---|---|
| **1. Explorar** (`🗺`) | Mapa Logístico y Aforos Rurales | Pines diferenciados por categoría/escala mostrando **`Cupo máx`**, insignias en vivo **`"🔥 Hoy en la finca"`**, trazado y paradas de trufis rurales, selector `Tarija / Santa Cruz` y toggle `ES / EN`. | **T0** |
| **2. Armar Ruta** (`✨`) | Planificador Multi-Perfil | Selector rápido `Independiente` vs. `Delegación / Grupo`, procedencia (`originRegion`), presupuesto en Bs, horario, movilidad dual, campo de intención + chips de ejemplo en 1 toque para agilizar el pitch. | **T0** |
| **3. Mi Recorrido** (`🧭`) | Coordinador en Vivo + Rayos X + Offline | Cronograma con desglose en Bs, tarjetas paralelas **`Subgrupo A / Subgrupo B`**, botón **`Confirmar todo el recorrido`**, semáforo Realtime, banner de **Auto-Reorganización**, switch **Rayos X (`IA vs. Sin IA`)** y reemplazo local en **Modo Avión**. | **T0** |
| **4. Pulso** (`📊`) | Estadísticas Institucionales | Tarjetas KPI y barras limpias de visitantes confirmados, ranking por **lugar de procedencia**, flujo por zona rural y % de participación de productores familiares/artesanales. | **T0** |

---

## 4. Alcance por `devspecs` Progresivos

1. **[01-shell-i18n-map-and-offline-cache.md](devspecs/01-shell-i18n-map-and-offline-cache.md):** Esqueleto Flutter, identidad `X-Client-Session-Id`, cliente HTTP `Dio`, diccionario `ES/EN`, mapa interactivo sin API key (`flutter_map`), suscripción Realtime a `"🔥 Hoy en la finca"` y caché offline con `ETag`.
2. **[02-route-builder-and-xray-comparator.md](devspecs/02-route-builder-and-xray-comparator.md):** Formulario inteligente para grupos chicos y delegaciones, chips precargados de prueba y modal/panel **Rayos X (`generate-ai` vs. `generate-baseline`)**.
3. **[03-live-itinerary-hitl-replan-and-stats.md](devspecs/03-live-itinerary-hitl-replan-and-stats.md):** Vista de itinerario coordinado (`Subgrupo A/B`, confirmación masiva en 1 clic, semáforo Realtime + polling de respaldo cada `3 s`, reacción en vivo ante cancelación, motor Dart de reemplazo Offline) y pantalla `📊 Pulso Turístico`.

---

## 5. Reglas Innegociables de Mobile

1. **Separación Estricta Funcionalidad vs. Diseño Visual:** Estos documentos definen **únicamente qué datos, estados, acciones y contratos debe cumplir cada pantalla** (sin imponer colores, tipografías ni estilos visuales fijos). El diseño visual, paleta y composición estética se aplicarán el día del evento siguiendo las **imágenes de referencia de UI** que entregará el equipo.
2. **Cero llaves de Google Maps:** Se usa exclusivamente `flutter_map` con teselas gratuitas Carto Voyager / OpenStreetMap (`UserAgentPackageName` configurado), garantizando que funcione idéntico en Android físico, emulador y **Flutter Web (`chrome`) como respaldo de proyector**.
3. **Cero contraseñas ni `SUPABASE_SECRET_KEY` en Dart:** Solo se pasa por `--dart-define` `API_BASE_URL`, `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`).
4. **Dinero siempre en centavos enteros (`int`):** La UI solo divide entre `100` al formatear etiquetas (`Bs 25` o `Bs 25.50`).
5. **Doble red de seguridad en vivo:** Toda espera de confirmación en Telegram escucha simultáneamente `Supabase Realtime` **y** un `Timer.periodic(3 seconds)` hacia `GET /api/v1/itineraries/{id}/reservations` cuando hay reservas `pending`, asegurando que ni siquiera un bloqueo de WebSockets en el router del evento detenga la demo.
