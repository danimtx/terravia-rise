# Devspec 03 (Mobile) — Recorrido Coordinado en Vivo, Auto-Replan, Offline Edge y Pulso Institucional

## 1. Objetivo y Concordancia

Construir las dos pantallas donde se cierra la demostración completa de **P5** *(nota: este documento especifica únicamente funcionalidades, estados, flujos y contratos de datos; los colores, tipografías y layout visual seguirán las imágenes de referencia de UI del equipo)*:
1. **Pantalla 3 (`ActiveItineraryScreen`):** Visualización de rotación `Subgrupo A / Subgrupo B`, botón único **`[Confirmar todo el recorrido]`**, semáforo en tiempo real por establecimiento, reacción instantánea cuando un local rechaza y se **reorganiza automáticamente**, sello de impacto económico local y **Reemplazador Local Offline (`OfflineStopReplacer`)** para cuando el grupo está en ruta sin señal.
2. **Pantalla 4 (`InstitutionalStatsScreen` — `📊 Pulso`):** Tablero de estadísticas unificadas de visitas, aforos confirmados y origen de los visitantes para instituciones de turismo.

- **Concordancia directa:** Consume `POST /api/v1/itineraries/{id}/confirm-all`, `POST /api/v1/reservations`, `GET /api/v1/itineraries/{id}/reservations`, `GET /api/v1/itineraries/{id}`, `POST /api/v1/itineraries/{id}/replan-stop` y `GET /api/v1/cities/{cityId}/stats` ([Backend Devspecs 01, 03, 04](../../backend/PRD.md)), además del Canal Realtime 1 (`reservations`).

---

## 2. Pantalla 3: Recorrido Coordinado en Vivo (`ActiveItineraryScreen`)

### 2.1 Cabecera de Garantías, Billetera y Sello de Impacto Local
- Muestra el mapa compacto superior con la `polyline` de todo el recorrido numerada parada por parada.
- **Barra de Presupuesto y Garantías:**
  - `Total: Bs 2,300 / Bs 2,400` (`Transporte: Bs 560` · `Experiencias: Bs 1,740` · `Saldo libre: Bs 100`).
  - Indicadores de garantía verificada: `🛡️ Cupos verificados`, `🛡️ Dentro del presupuesto` y (si es modo `transit`) `🛡️ Último trufi garantizado (18:30)`.
- **Tarjeta de Impacto Económico Directo (`ImpactSummaryCard`):**
  - Muestra `(budget.localEconomyShareBp / 100.0).toStringAsFixed(bp % 100 == 0 ? 0 : 1)`% destinado directamente a familias productoras y transporte local, más el ahorro frente a taxis individuales (`savedVsTaxiCentavos`).

### 2.2 Visualización de Paradas y Bloques de Rotación (`Subgrupo A` / `Subgrupo B`)
- Cuando dos paradas consecutivas comparten el mismo `arrivalTime` con `subgroupLabel == "A"` y `"B"`, el widget `SubgroupRotationCard` las agrupa visualmente bajo un encabezado destacado:
  > **`🔄 Distribución Simultánea (10:35 – 11:35)`** — *Para respetar el aforo familiar sin saturar a los productores, el grupo de 24 se divide en dos viñedos vecinos y luego se reúne para almorzar:*
  - **Columna / Tarjeta A:** `Subgrupo A (12 pers.)` $\rightarrow$ *Viñedo Familiar Don Benigno* (`Cupo máx: 14`).
  - **Columna / Tarjeta B:** `Subgrupo B (12 pers.)` $\rightarrow$ *Bodega Artesanal La Pampa* (`Cupo máx: 15`).
- Las paradas donde `subgroupLabel == null` (ej. *Quinta Doña Martha*, `24 pers.`, `Cupo máx: 60`) se muestran como bloque unificado de **`👥 Grupo Completo Reunido`**.

### 2.3 Confirmación Simultánea en 1 Clic y Semáforo en Tiempo Real
- **Botón Principal de Coordinación:** **`[📲 Confirmar todo el recorrido (3 establecimientos)]`**
  - Llama a `POST /api/v1/itineraries/{itineraryId}/confirm-all` enviando `X-Client-Session-Id`.
  - Pinta inmediatamente cada parada reservable en estado **`⏳ Esperando confirmación del anfitrión...`**.
  - Abre el listener de `Supabase Realtime` sobre `reservations` (`filter: itinerary_id=eq.<itineraryId>`) **y** arranca un `Timer.periodic(Duration(seconds: 3))` hacia `GET /api/v1/itineraries/{itineraryId}/reservations` mientras quede al menos 1 reserva en `pending`.
- **Actualización en Vivo del Semáforo:**
  - Cuando un establecimiento confirma en Telegram (`status == 'confirmed'`), su tarjeta pasa con animación suave a **`✅ Confirmado por el anfitrión`**.

### 2.4 Reacción Instantánea ante Cancelación y Reorganización Automática (El Momento "WOW")
Cuando un anfitrión toca **`[❌ Sin cupo]`** en Telegram, el backend calcula y guarda primero el reemplazo en `itineraries` (`autoDispatchNotification = false`) y luego ejecuta un único `UPDATE` atómico en `reservations` con `status = 'rejected'` y `replaced_by_place_id`:
1. Al detectar `status == 'rejected'` (parseando `payload.newRecord` en **`snake_case`** por Realtime o vía polling de 3 s en `camelCase`):
   - **Si `replaced_by_place_id != null`:** `ItineraryController` llama inmediatamente a `GET /api/v1/itineraries/{itineraryId}`, actualiza el itinerario en pantalla y en caché local, y despliega **`ReplanAlertBanner`**:
     > **`⚡ Contingencia resuelta automáticamente:`** *Bodega La Pampa reportó sin cupo → Subgrupo B (12 pers.) fue reasignado a **Viñedo Familiar El Molino** en el mismo horario (10:35–11:35) sin exceder tu presupuesto.*
     > Con botón directo de 1 toque: **`[📲 Enviar aviso al nuevo establecimiento]`** (invoca `POST /api/v1/reservations` pasando `itineraryId`, `placeId` del nuevo local, `stopOrder`, `subgroupLabel`, `visitDate`, `arrivalTime`, `partySize`, `groupType`, `originRegion` y `touristLanguage`).
   - **Si `replaced_by_place_id == null` (caso sin alternativa automática `NO_REPLACEMENT_AVAILABLE`):** muestra aviso claro indicando que el local rechazó y habilita el botón manual **`[🔄 Cambiar parada]`** para elegir o ajustar el recorrido.

### 2.5 Reorganización Manual (Con Red vs. Modo Avión Edge `< 15 ms`)
Cada parada tiene también un botón secundario **`[🔄 Cambiar parada]`**:
- **Si hay conexión a internet:** invoca `POST /api/v1/itineraries/{itineraryId}/replan-stop` (`reason = "manual_change"`, `subgroupLabel = stop.subgroupLabel`).
- **Si el teléfono está sin señal / en Modo Avión (`OfflineStopReplacer` en Dart):**
  1. Lee del `CatalogResponse` cacheado en disco la lista precalculada `oldPlace.similarPlaceIds` (y como respaldo el resto de lugares de la misma `category` y `zone`).
  2. Filtra en memoria de Dart (`< 15 ms`, cero red) candidatos que:
     - No estén ya en el itinerario actual.
     - Estén abiertos durante `[stop.arrivalTime, stop.departureTime]` (y no tengan `dailyUpdate.isOpenToday == false`, respetando también `dailyUpdate.availableUntil` si existe).
     - Tengan `(dailyUpdate?.capacityOverride ?? candidate.maxCapacity) >= stop.assignedPartySize`.
     - Si `stop.subgroupLabel != null` (`A` o `B`), verifiquen distancia Haversine `<= 2.5 km` respecto al otro subgrupo del mismo bloque horario para mantener la coherencia geográfica de la rotación.
     - En modo `"transit"`, tengan `nearestStop.walkMin <= 20` y permitan cumplir `lastReturnDeparture`.
     - Calculando `effectivePricePp = dailyUpdate?.priceCentavos ?? candidate.pricePerPersonCentavos`, cumplan `(effectivePricePp * stop.assignedPartySize) <= budget.remainingCentavos + stop.activityCostCentavos`.
  3. Sustituye la parada, recalcula centavos enteros exactos (`newActivities = oldActivities - stop.activityCostCentavos + newStopActivityCost`, `newTotal = transportCentavos + newActivities`, `newRemaining = limitCentavos - newTotal`, más `localEconomyShareBp` redondeado con `.round()`), actualiza la polilínea local, guarda el itinerario modificado en `SharedPreferences` y muestra la insignia **`📴 Recalculado localmente sin conexión (Edge)`**.

---

## 3. Pantalla 4: Pulso Turístico Institucional (`InstitutionalStatsScreen`)

Consume `GET /api/v1/cities/{cityId}/stats` (con botón de refresco en vivo para mostrar cómo suben los números justo después de confirmar el grupo en el demo):
1. **3 Tarjetas KPI Superiores:**
   - **`👥 Total Visitantes Confirmados`** (`totalConfirmedVisitors`).
   - **`🏡 % en Pequeños Productores`** (`(smallProducerVisitorShareBp / 100.0).toStringAsFixed(bp % 100 == 0 ? 0 : 1)` %, destacando equidad territorial).
   - **`📋 Visitas Coordinadas`** (`totalConfirmedVisits` + pendientes en curso).
2. **Gráfico de Barras Horizontales — "¿De dónde nos visitan?" (`byOriginRegion`):**
   - Muestra proporción y conteo por procedencia (`Santa Cruz`, `La Paz`, `Cochabamba`, `Internacional`, `Tarija`).
3. **Distribución por Tipo de Grupo (`byGroupType`) y por Zona del Valle (`byZone`):**
   - Muestra cuánto aportan las `Delegaciones`, `Operadores` e `Independientes`, y qué zonas (`Valle de la Concepción`, `San Lorenzo`, `Calamuchita`) concentran demanda.
4. **Nota de Privacidad Responsable al pie:** *"Estadísticas agregadas 100% anónimas generadas sin recolectar nombres, documentos ni teléfonos de los visitantes"*.

---

## 4. Checklist de Verificación (Definition of Done)

- [ ] Al tocar `Confirmar todo el recorrido`, los celulares vinculados en Telegram suenan a la vez y la app muestra los estados `⏳ Pendiente`.
- [ ] Al confirmar en Telegram 1 local y rechazar en el 2do local, la app pinta el 1ro en `✅` y reemplaza automáticamente el 2do mostrando el `ReplanAlertBanner` en `< 3 s`.
- [ ] Con **Modo Avión activado**, tocar `Cambiar parada` reemplaza la bodega por otra compatible del catálogo local en milisegundos respetando centavos y cupo.
- [ ] Abrir la pestaña `📊 Pulso` tras confirmar la reserva de 24 personas desde Santa Cruz refleja inmediatamente `+24` visitantes en el indicador institucional.
