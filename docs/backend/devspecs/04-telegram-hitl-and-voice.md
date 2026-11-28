# Devspec 04 — Confirmación Simultánea, Auto-Replan en Telegram, Calendario del Productor y Voz

## 1. Objetivo de este Devspec

Cerrar el ciclo completo de coordinación multi-establecimiento de **P5** y la gestión sin esfuerzo del anfitrión rural de **P4**:
1. **Confirmación Simultánea en 1 Clic (`POST /api/v1/itineraries/{itineraryId}/confirm-all`):** Notifica en paralelo a todas las bodegas, fincas y comedores del itinerario (incluyendo Subgrupos `A` y `B`) sin hacer llamadas uno por uno. *(Mantiene también `POST /api/v1/reservations` para reservas individuales).*
2. **Reorganización Automática en Vivo al Rechazar (`[❌ Sin cupo]`):** Cuando un anfitrión rechaza en Telegram, el backend marca `rejected`, ejecuta automáticamente `ReplanStopUseCase`, anota `replaced_by_place_id` y despierta al celular del organizador por **Supabase Realtime** en `< 2 s`.
3. **Calendario / Agenda del Anfitrión Rural en Telegram (`/agenda`, `/semana`, botón `[📅 Ver mi agenda]` y consulta por voz):** El dueño de la bodega puede pedir en cualquier momento sus días y horas ocupadas (y también recibe el resumen actualizado de su día cada vez que confirma una visita), leído directamente desde `public.get_producer_agenda` en PostgreSQL.
4. **Novedades y Cupo del Día por Texto o Nota de Voz `.ogg`:** El productor manda un audio corto para anunciar su plato/vino del día o ajustar su cupo de hoy (`capacityOverride`), traducido a `ES/EN` y publicado tras tocar `[✅ Publicar]`.

---

## 2. Comandos, Botones y Flujos del Bot de Telegram (`TelegramUpdateHandler`)

> **Regla de 2 bots:** `terravia_dev_bot` con `Telegram:Mode = "polling"` en local (funciona detrás de cualquier Wi-Fi/hotspot sin URL pública) y `terravia_demo_bot` con `Telegram:Mode = "webhook"` en la nube.

### 2.1 Vinculación del Establecimiento (`/start <codigo>`)
- Vincula `places.producer_telegram_chat_id = chat.Id` (ej. `/start TJA-BENIGNO-01`). Para que `/agenda` y las notas de voz resuelvan sin ambigüedad a un único establecimiento por chat, antes de asignar limpia cualquier vinculación previa de ese mismo `chat.Id` en otra fila de `places` (`UPDATE places SET producer_telegram_chat_id = NULL WHERE producer_telegram_chat_id = @ChatId AND producer_link_code <> @Code`).
- Envía mensaje de bienvenida con teclado rápido inline `[📅 Ver mi agenda de hoy]` (`a:today`) y `[📆 Próximos 7 días]` (`a:week`).

### 2.2 Tarjeta de Solicitud de Reserva que Recibe el Productor
Cada vez que entra una solicitud (individual o parte de un recorrido grupal), el productor recibe toda la información operativa + **cómo queda su aforo en esa hora**:
```text
🍇 Nueva solicitud de visita — Viñedo Familiar Don Benigno
📅 Fecha: Sáb 28/11/2026 | 🕙 Horario: 10:35 – 11:35
👥 Grupo: 12 personas (Subgrupo A — Delegación desde Santa Cruz)
🗣 Idioma: Español
📊 Tu cupo en esa hora si aceptas: 12 / 14 ocupados (quedan 2 libres)
```
Con 3 botones inline (todos verificados $\le 40\text{ bytes}$, muy por debajo del límite estricto de **`64 bytes`** de Telegram Bot API):
- `[✅ Confirmar llegada]` $\rightarrow$ `r:{reservationId}:c` *(40 bytes)*
- `[❌ Sin cupo / No puedo]` $\rightarrow$ `r:{reservationId}:x` *(40 bytes)*
- `[📅 Ver mi agenda]` $\rightarrow$ `a:today` *(7 bytes)*

### 2.3 Acción al Confirmar (`r:{reservationId}:c`) vs. Rechazar (`r:{reservationId}:x`)
> **Regla `Telegram.Bot` v22+:** Responder siempre `AnswerCallbackQuery` inmediatamente (dentro de `< 2 s`) y verificar que `place.producer_telegram_chat_id == callbackQuery.Message.Chat.Id` antes de mutar la reserva.

- **Si toca `[✅ Confirmar llegada]`:**
  1. Actualiza de forma idempotente `reservations.status = 'confirmed'`, `producer_responded_at = now()` (`WHERE id = @id AND status = 'pending'`).
  2. Consulta `public.get_producer_agenda(placeId, visitDate, 1)` y edita el mensaje en Telegram mostrando **`✅ CONFIRMADA`** + el **resumen actualizado de su agenda de ese día** (*"📌 Tu día 28/11 ahora: 2 visitas confirmadas (16 personas en total). Próxima llegada: 10:35"*).
  3. Supabase Realtime actualiza a confirmado el semáforo en la app del organizador.
- **Si toca `[❌ Sin cupo / No puedo]` (Disparo Automático Atómico — Cero Race Condition en Realtime):**
  1. Verifica de forma idempotente que la reserva siga en `status = 'pending'` (si ya fue respondida, edita/responde que ya fue procesada sin duplicar nada).
  2. Si la reserva tiene `itinerary_id != null`, invoca **PRIMERO** `IReplanStopUseCase` con **`autoDispatchNotification = false`** para calcular y persistir en `itineraries` el establecimiento de reemplazo (`replacementPlaceId`) sin alterar las demás paradas confirmadas. Si no existe alternativa (`NO_REPLACEMENT_AVAILABLE`), captura la excepción limpiamente y deja `replacementPlaceId = null`.
  3. **AL FINAL**, ejecuta **UN ÚNICO `UPDATE` atómico** en `reservations`:
     `UPDATE public.reservations SET status = 'rejected', producer_responded_at = now(), replaced_by_place_id = @ReplacementPlaceId WHERE id = @Id AND status = 'pending'`.
     *(Garantiza que salga exactamente **1 evento de Supabase Realtime** con `status = 'rejected'` y `replaced_by_place_id` ya poblado cuando `itineraries.response` ya está comprometido en BD, evitando que Flutter recargue el itinerario viejo).*
  4. Edita el mensaje del productor con `❌ RECHAZADA (Sin cupo — el grupo fue reasignado a otro establecimiento)` (o `❌ RECHAZADA — avisamos al organizador` si `replacementPlaceId == null`).

### 2.4 Calendario / Agenda del Productor Bajo Demanda y por Voz
El dueño de la bodega puede consultar sus días y horas ocupadas de **4 maneras**:
1. Comando **`/agenda`** o botón **`[📅 Ver mi agenda]`** (`a:today`): devuelve hoy y mañana (`p_days = 2`).
2. Comando **`/semana`** o botón **`[📆 Próximos 7 días]`** (`a:week`): devuelve los próximos 7 días (`p_days = 7`).
3. **Pregunta por texto o nota de voz `.ogg`** (ej. *"Hola bot, ¿qué grupos tengo anotados hoy y mañana y a qué hora vienen?"*): `GeminiProducerAssistant` detecta `"intent": "query_agenda"` y `daysAhead`, el backend consulta **`public.get_producer_agenda`** en PostgreSQL (cero alucinación: datos 100% de BD) y le envía su calendario formateado:
```text
📅 Agenda — Viñedo Familiar Don Benigno (Aforo base: 14 pax)

🔹 HOY Sáb 28/11:
• 10:35 – 11:35 | ✅ 12 pers. (Subgrupo A · Delegación · Santa Cruz) — Libres: 2
• 15:00 – 16:00 | ⏳ 4 pers. (Independiente · La Paz · Pendiente) — Libres: 10
🔥 Especial publicado hoy: Empanadas blanqueadas y vino patero (Bs 25)

🔹 DOM 29/11:
• Sin reservas registradas (14 cupos libres todo el día).
```
Incluyendo debajo el botón rápido **`[🔒 Cerrar cupos por el resto de hoy]`** (`a:close_today`, 13 bytes): al tocarlo, el bot pide confirmación explícita con `[✅ Sí, cerrar hoy]` (`a:close_confirm`, 15 bytes) y `[↩ Cancelar]` (`a:close_cancel`, 14 bytes); solo al confirmar publica `is_open_today = false` en `place_daily_updates` para hoy.

### 2.5 Asistente Multimodal del Productor (`GeminiProducerAssistant`)
- **Descarga de voz `.ogg` en `Telegram.Bot` v22+:** usar `await bot.GetInfoAndDownloadFile(message.Voice.FileId, memoryStream, ct)` (máx `60 s` / `2 MB`), reiniciar `memoryStream.Position = 0` y pasar bytes en `Part { InlineData = new Blob { MimeType = "audio/ogg", Data = memoryStream.ToArray() } }` a `Google.GenAI` (`gemini-2.5-flash`, `ThinkingBudget = 0`, `ResponseMimeType = "application/json"`, `ResponseJsonSchema`).
- Un único esquema JSON estricto procesa cualquier texto o nota de voz `.ogg` diferenciando si **pregunta por su agenda** o **actualiza su estado/menú/cupo de hoy**:
```json
{
  "type": "object",
  "properties": {
    "intent": { "type": "string", "enum": ["query_agenda", "update_daily_status"] },
    "agendaDaysAhead": { "type": "integer", "minimum": 1, "maximum": 14 },
    "isOpenToday": { "type": "boolean" },
    "capacityOverride": { "type": ["integer", "null"], "minimum": 1, "maximum": 200 },
    "specialEs": { "type": ["string", "null"], "maxLength": 140 },
    "specialEn": { "type": ["string", "null"], "maxLength": 140 },
    "priceCentavos": { "type": ["integer", "null"] },
    "availableUntil": { "type": ["string", "null"], "pattern": "^([01]\\d|2[0-3]):[0-5]\\d$" },
    "transcript": { "type": "string" }
  },
  "required": [
    "intent", "agendaDaysAhead", "isOpenToday", "capacityOverride",
    "specialEs", "specialEn", "priceCentavos", "availableUntil", "transcript"
  ]
}
```
Si `intent == "update_daily_status"`, guarda borrador en `place_daily_drafts` y pide confirmación con `[✅ Publicar en el mapa]` (`u:{draftId}:p`) y `[🗑 Descartar]` (`u:{draftId}:d`).

---

## 3. Endpoints HTTP del Módulo (Qué enviar y qué devuelve)

### 3.1 `POST /api/v1/itineraries/{itineraryId}/confirm-all` — Confirmar todo el recorrido en paralelo (`P5`)
Crea en una sola transacción las reservas `pending` para todas las paradas del itinerario con `acceptsReservations == true` que aún no tengan reserva activa (`pending` o `confirmed`) en esa `(itinerary_id, place_id, stop_order)`, adquiriendo locks por `(place_id, visit_date)` ordenados por `place_id ASC` (`pg_advisory_xact_lock`, cero sobreventas y cero *deadlocks*), verificando cupos disponibles, guardando `auth_user_id` del usuario técnico (o `NULL` para RLS de Realtime) y despachando en paralelo (`Task.WhenAll`) los mensajes de Telegram a cada anfitrión nuevo.

- **Idempotencia ante doble clic:** Si el organizador pulsa dos veces seguidas el botón y todas las paradas ya tienen reserva activa (`pending` o `confirmed`), **no duplica filas ni reenvía Telegrams**: devuelve `200 OK` (o `201`) con `createdCount = 0` y la lista de las reservas activas existentes.
- **Headers obligatorios:** `X-Client-Session-Id: <uuid>`.
- **Qué enviar (`application/json`, opcional):**
```json
{
  "note": "Delegación universitaria puntual, agradecemos confirmación."
}
```
- **Qué devuelve (`201 Created` si creó reservas, `200 OK` si fue idempotente sin nuevas inserciones — `BatchReservationsResponse`):**
```json
{
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "createdCount": 3,
  "skippedNonReservableCount": 0,
  "reservations": [
    {
      "reservationId": "b8c4e710-5c11-4d98-9c1a-2290a8f1b101",
      "stopOrder": 1,
      "placeId": "3f91a2c0-8812-4c31-9e12-09a11bc28190",
      "subgroupLabel": "A",
      "partySize": 12,
      "arrivalTime": "10:35",
      "departureTime": "11:35",
      "status": "pending",
      "notificationSent": true
    }
  ],
  "warnings": []
}
```
> **Resiliencia clave para el Demo:** En `confirm-all`, si uno de los 3 locales del seed aún no tiene un celular físico vinculado en Telegram (`producer_telegram_chat_id IS NULL`), **no falla todo el lote con 409**: crea igualmente la reserva `pending` con `"notificationSent": false` y añade un aviso en `"warnings"`, enviando normalmente los mensajes de Telegram a los locales que sí están vinculados en el escenario (`skippedNonReservableCount` solo cuenta paradas donde `acceptsReservations == false`, ej. miradores públicos libres).

---

### 3.2 `POST /api/v1/reservations` — Solicitar reserva de una parada individual
Útil para confirmar con 1 clic el nuevo local tras una reorganización o para un visitante individual.

- **Headers obligatorios:** `X-Client-Session-Id: <uuid>`.
- **Qué enviar (`application/json`):**
```json
{
  "placeId": "77a12900-4410-4b22-910a-55f81029cb11",
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "stopOrder": 2,
  "subgroupLabel": "B",
  "visitDate": "2026-11-28",
  "arrivalTime": "10:35",
  "partySize": 12,
  "groupType": "delegation",
  "originRegion": "santa_cruz",
  "touristLanguage": "es",
  "note": "Subgrupo B reasignado."
}
```
- **Reglas transaccionales:** Calcula `departureTime = arrivalTime.AddMinutes(place.avgVisitMin)` validando que **no cruce medianoche (`<= 23:59`)** (si la excede devuelve `400 VALIDATION_FAILED`), adquiere `pg_advisory_xact_lock(placeId, visitDate)`, verifica cupo disponible, guarda `auth_user_id` del usuario técnico (o `NULL`) y despacha Telegram.
- **Qué devuelve (`201 Created` — `ReservationDto`):**
```json
{
  "reservationId": "c910a442-1190-4f88-8b21-7712e901ac55",
  "itineraryId": "9f21d08a-3c12-49e0-b811-77a9012bc401",
  "stopOrder": 2,
  "placeId": "77a12900-4410-4b22-910a-55f81029cb11",
  "subgroupLabel": "B",
  "visitDate": "2026-11-28",
  "arrivalTime": "10:35",
  "departureTime": "11:35",
  "partySize": 12,
  "groupType": "delegation",
  "originRegion": "santa_cruz",
  "touristLanguage": "es",
  "status": "pending",
  "replacedByPlaceId": null,
  "notificationSent": true,
  "producerRespondedAt": null,
  "updatedAt": "2026-11-28T14:23:05Z"
}
```

---

### 3.3 `POST /api/v1/webhooks/telegram` — Receptor de eventos en la nube
Valida `X-Telegram-Bot-Api-Secret-Token` en tiempo constante y responde siempre `200 OK` en `< 2 s`.

---

## 4. Catálogo de Errores de este Módulo

| HTTP | `code` | Cuándo ocurre | Endpoint |
|---|---|---|---|
| `400` | `VALIDATION_FAILED` | Falta `X-Client-Session-Id`, `partySize` fuera de `1..60` o fecha pasada. | `/reservations`, `/confirm-all` |
| `404` | `ITINERARY_NOT_FOUND` / `PLACE_NOT_FOUND` | Recurso inexistente. | `/confirm-all`, `/reservations` |
| `409` | `CAPACITY_EXCEEDED` | Entre el armado de ruta y la confirmación otro grupo ocupó los cupos de esa franja horaria. | `/reservations`, `/confirm-all` |
| `409` | `PRODUCER_NOT_LINKED` | En reserva individual (`/reservations`), el lugar no vinculó Telegram aún. | `/reservations` |
| `422` | `RESERVATIONS_NOT_ACCEPTED` | Lugar de acceso público libre (`accepts_reservations = false`). | `/reservations` |

---

## 5. Checklist de Verificación (Definition of Done)

- [ ] `POST /api/v1/itineraries/{id}/confirm-all` hace sonar en simultáneo los celulares vinculados en Telegram mostrando `partySize`, `subgroupLabel` y el cálculo de cupos restantes.
- [ ] Tocar `[❌ Sin cupo]` en uno de los celulares dispara automáticamente `ReplanStopUseCase`, guarda `replaced_by_place_id` y actualiza `itineraries.response` en `< 2 s`.
- [ ] Enviar `/agenda` o un audio *"¿Qué horarios tengo ocupados hoy?"* devuelve el cronograma real leído desde `get_producer_agenda`.
- [ ] Enviar un audio *"Hoy solo recibo hasta 10 personas y tenemos chancho a la cruz a 45 bolivianos"* actualiza `capacity_override = 10` y el especial bilingüe tras tocar `[✅ Publicar]`.
