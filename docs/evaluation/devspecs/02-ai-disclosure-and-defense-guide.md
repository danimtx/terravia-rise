# Devspec 02 (Evaluation) — Declaración Transparente de IA, Commits y Guía de Defensa Técnica

## 1. Objetivo

Asegurar el cumplimiento estricto del **Reglamento de Verificación de Código y Trabajo** de la Hackathon Regional 2026 y preparar a **todos los integrantes del equipo Rise** para responder con precisión durante los **3 a 5 minutos de Defensa Técnica (Criterio D + Criterio A)**.

---

## 2. Archivo Obligatorio en Raíz: `AI_DISCLOSURE.md`

Crear y mantener actualizado desde la primera hora del evento el archivo `/AI_DISCLOSURE.md` en la raíz del repositorio con estas 3 secciones claras:

1. **Herramientas de IA Generativa Utilizadas durante el Desarrollo:**
   - Detalle transparente del uso de asistentes/agentes de código (ej. Antigravity / Gemini / Claude / Copilot) para aceleración de *boilerplate*, migraciones SQL, componentes UI en Flutter y suite de pruebas.
2. **Decisiones de Arquitectura y Dominio Diseñadas por el Equipo Humano (Rise):**
   - Modelado del problema **P5/M2** en el contexto real del Valle Central de Tarija (paradas reales de trufis, horarios de retorno, aforos reales de bodegas familiares vs. quintas gastronómicas).
   - Separación arquitectónica entre **IA Semántica** (comprensión de intención, explicación bilingüe y transcripción de voz rural) y **Núcleo Determinista en C#** (aritmética en centavos, solapamiento horario de cupos, rotación en Subgrupos `A`/`B` y Escudo de Retorno Seguro).
   - Diseño *Human-in-the-loop* en Telegram para no imponer paneles web al productor rural, incluyendo consulta de agenda `/agenda` y publicación confirmada.
   - Revisión humana, pruebas de integración y validación de cada módulo antes de hacer commit.
3. **Qué Módulos del Producto Usan IA en Tiempo de Ejecución y Cuáles NO (Criterio B):**

| Módulo / Operación en TerraVia | ¿Usa IA? | Justificación de Ingeniería |
|---|---|---|
| Búsqueda de intención cultural y redacción de razones `ES/EN` | **Sí** (`pgvector` + Gemini 2.5 Flash) | Captura matices de lenguaje natural (*"vino patero tranquilo sin aglomeración"*) que un `LIKE` SQL no comprende. |
| Extracción de novedades/cupos y consulta de agenda por nota de voz `.ogg` | **Sí** (Gemini Multimodal) | Evita que el productor rural escriba en teclado mientras trabaja en viñedo o cocina, manteniendo confirmación humana previa a publicar. |
| Cálculo de presupuestos en Bs, tarifas de trufi/minibús y saldos | **NO** (100% C# en centavos `int`) | Garantiza `0.0%` de errores aritméticos o redondeos de punto flotante. |
| Verificación de cupos horarios, división `Subgrupo A/B` y Escudo de Último Trufi | **NO** (100% SQL + Dominio C#) | Las restricciones físicas de aforo y transporte rural exigen garantías deterministas auditables. |
| Reemplazo de parada en ruta sin señal (**Modo Avión**) | **NO** (100% Dart local sobre `similarPlaceIds`) | Permite continuidad operativa en `< 15 ms` en valles rurales sin cobertura 4G. |

---

## 3. Protocolo de Historial de Commits Continuos (11.5 Horas Efectivas)

> **Regla crítica del jurado:** *"No se aceptarán repositorios con un único commit masivo o código previamente compilado. El historial de commits debe ser continuo durante las 12 horas. Code Freeze 30 minutos antes de los pitches."*

1. **Cadencia objetivo:** **1 commit atómico cada 20–30 minutos** por frente de trabajo (~25 a 40 commits distribuidos orgánicamente entre la Hora 0.5 y la Hora 11.0).
2. **Convención clara (`Conventional Commits`):**
   - `chore(repo): initialize solution structure and AI_DISCLOSURE.md`
   - `feat(db): add relational tables, slot overlap function and producer agenda`
   - `feat(db): add PostGIS geography columns and place_nearest_stop view`
   - `feat(api): implement cached Supabase token broker and institutional stats`
   - `feat(domain): add CapacityChecker, Subgroup A/B rotation and charter model`
   - `feat(ai): integrate hybrid pgvector RAG and automatic stop replanner`
   - `feat(telegram): add parallel confirm-all, auto-replan trigger and /agenda`
   - `feat(mobile): build interactive flutter_map with capacity badges and trufi lines`
   - `feat(mobile): add live semaphore, auto-replan alert and offline stop replacer`
   - `test(eval): run 20 P5 benchmark scenarios and generate RESULTS.md`
3. **Congelamiento interno a las `11.0 horas` (30 min antes del Code Freeze oficial):** Los últimos 30 minutos antes del cierre oficial solo se usan para correr `POST /admin/demo/reset`, verificar `RESULTS.md` y ensayar el demo sin tocar ramas críticas.

---

## 4. Guía Rápida para el Interrogatorio Técnico (3–5 Minutos — Cualquier Integrante)

Todo miembro del equipo debe dominar estas **6 respuestas clave**:

1. **«¿Cómo garantizan que Gemini no invente una bodega, un precio o sobrevenda el cupo de un productor?»**
   - *Respuesta:* Gemini nunca genera texto libre ni suma dinero. Primero PostgreSQL filtra con `PostGIS` y `CapacityChecker` solo locales abiertos y con cupo libre en esa franja horaria; luego pasamos únicamente el Top 14 de UUIDs reales dentro de un `enum` cerrado en `ResponseJsonSchema`. Después, nuestro dominio en C# calcula precios en centavos enteros (`int`) y divide el grupo en `Subgrupo A` y `Subgrupo B` si supera el aforo familiar. Si Gemini falla o tarda más de `8 s`, cae automáticamente al motor determinista `BaselinePlanner`.
2. **«¿Cómo evitan reservas superpuestas si dos grupos piden el mismo viñedo?»**
   - *Respuesta:* No usamos un contador fijo que pueda desincronizarse. Cada reserva guarda `[arrival_time, departure_time]` en la tabla `reservations`, y la función SQL `get_place_occupied_spots` suma en vivo las personas de reservas `pending` y `confirmed` cuyos intervalos se cruzan (`arrival < p_dep AND departure > p_arr`), comparándolo contra `COALESCE(capacity_override, max_capacity)`.
3. **«¿Cómo se entera el dueño de la bodega qué días y horas ya tiene ocupados?»**
   - *Respuesta:* Desde el mismo chat de Telegram sin instalar nada: cada vez que confirma recibe su resumen actualizado del día, y en cualquier momento puede tocar `[📅 Ver mi agenda]`, escribir `/agenda` o `/semana`, o mandar un audio preguntando *"¿qué grupos tengo hoy?"*, lo cual consulta directamente `get_producer_agenda` en PostgreSQL.
4. **«¿Qué ocurre internamente cuando una bodega toca `[❌ Sin cupo]` en Telegram?»**
   - *Respuesta:* `TelegramUpdateHandler` marca esa reserva como `rejected` e invoca inmediatamente `ReplanStopUseCase`, que busca en esa misma ventana horaria otro establecimiento con cupo real libre, cercano y dentro del saldo restante en centavos, actualiza el itinerario y escribe `replaced_by_place_id`. Ese cambio dispara `Supabase Realtime` (y un respaldo HTTP cada `3 s`), actualizando la pantalla del organizador en menos de `2 segundos`.
5. **«¿Cómo manejaron la privacidad y los límites de red sin pedir pantalla de Login?»**
   - *Respuesta:* Cero nombres, correos ni teléfonos de visitantes (100% anónimo, incluso en las estadísticas institucionales de `v_institutional_tourism_stats`). Para evitar el bloqueo por IP de `signInAnonymously()` cuando decenas de equipos comparten el Wi-Fi del evento, el Backend autentica y cachea en memoria por `45 min` un único usuario técnico para Realtime (`POST /auth/session`), mientras cada teléfono aisla sus operaciones con un `UUID` local en `X-Client-Session-Id`.
6. **«¿Cuánto cuesta operar la IA y cómo escala a otras ciudades como Santa Cruz?»**
   - *Respuesta:* Medido en `/evaluation`, armar un recorrido con `gemini-2.5-flash` (`ThinkingBudget = 0`) consume `~2,100` tokens y cuesta **`~USD 0.0013` (menos de 1 centavo de Boliviano por ruta, o `~USD 1.30` por cada `1,000` grupos)**. Y escalar a otra ciudad no requiere tocar código: todas las tablas están particionadas por `city_id`, como ya demostramos en vivo cambiando el selector a `Santa Cruz — Samaipata`.
