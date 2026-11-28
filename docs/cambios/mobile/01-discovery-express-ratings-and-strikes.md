# Cambio Incremental Mobile (Flutter) — Vitrina de Recomendados, Ofertas Limitadas, Ruta Express, Estrellas y Alertas de Paro

> **Instrucción para el Agente de Mobile (`Flutter`):**
> Incorpora estas capacidades funcionales al construir `/mobile` junto con [docs/mobile/PRD.md](../../mobile/PRD.md). Recuerda mantener **separada la funcionalidad de la estética**: respeta fielmente las **imágenes de referencia de diseño** que proporcione el equipo para el aspecto visual de tarjetas, chips, mapas y botones.

---

## 1. Nuevos Campos Disponibles en los Contratos del Backend

1. **En cada elemento de `places[]` (`GET /api/v1/cities/{cityId}/catalog`):**
   - `ratingAvg` (`double`, ej. `4.9`)
   - `ratingCount` (`int`, ej. `18`)
   - `confirmedVisitorsCount` (`int`, ej. `42`) — para mostrar prueba social real (*"42 personas ya visitaron este lugar"*).
2. **En cada elemento de `dailyUpdates[]`:**
   - `isFlashOffer` (`bool`), `priceCentavos` (`int?`) y `availableUntil` (`"HH:mm"`). Si `priceCentavos < place.pricePerPersonCentavos`, permite mostrar el ahorro y la hora límite (*"Oferta hoy hasta las 15:30"*).
3. **En cada elemento de `transportLines[]`:**
   - `serviceStatus`: `"normal"` | `"suspended"`
   - `statusMessageEs` / `statusMessageEn`: motivo del paro o bloqueo en ese corredor.

---

## 2. Las 5 Funcionalidades Clave a Integrar en la App

### 2.1 Vitrina de Descubrimiento y Recomendaciones ("Dónde va la gente")
- En la vista principal de exploración (debajo o integrada al mapa según las referencias de diseño), mostrar una lista/carrusel de **Bodegas Artesanales y Comida Casera Recomendadas** (`scale != "industrial"` ordenadas por Oferta Activa hoy + `ratingAvg` + `confirmedVisitorsCount`).
- Cada tarjeta muestra:
  - Nombre (`ES/EN`), zona y categoría.
  - **`⭐ {ratingAvg} ({ratingCount})`** + indicador de confianza **`👥 {confirmedVisitorsCount} visitas confirmadas`**.
  - Precio en `Bs` y si acepta confirmación directa con el anfitrión.

### 2.2 Bloque / Filtro de "Ofertas por Tiempo Limitado" (`⚡ Hoy en la finca`)
- Destacar en primer plano los lugares que tienen un registro en `dailyUpdates` con `isOpenToday == true` y oferta activa (`specialEs`/`specialEn` + `availableUntil`).
- Mostrar claramente la **ventana límite** (ej. *«Disponible hoy hasta las 15:00 — Bs 25 (antes Bs 35)»*), que se actualiza en vivo vía `Supabase Realtime` cuando un anfitrión manda un audio o mensaje a Telegram.

### 2.3 Acción Rápida de "Ruta Express" (`2 a 3 horas`)
- En la vista de Explorar y en el Armador de Rutas, incluir un acceso directo de 1 toque **`⚡ Armar Ruta Express`**:
  - Preconfigura una salida corta e inmediata (`ventana de 2.5 a 3 horas`, ej. `1 bodega artesanal + 1 lugar de comida casera cercano`) usando `POST /api/v1/routes/generate-ai`, ideal para el visitante que decide sobre la marcha sin planificar todo el día.

### 2.4 Alerta de Paro / Sin Transporte Público (Contexto Bolivia)
- **En el Mapa y Explorador:** Si una o más líneas en `transportLines` vienen con `serviceStatus == "suspended"`, mostrar un aviso visible (*«⚠️ Aviso vial hoy: {statusMessageEs/En} — Sin servicio de trufis en este tramo»*) y trazar esa línea como suspendida/punteada.
- **Al pedir Ruta en Modo Trufi (`mobility = "transit"`):**
  - Si el backend redirigió por otra zona abierta e incluyó un elemento `TRANSPORT_DISRUPTION` en `itinerary.warnings`, mostrar ese aviso arriba del itinerario explicando el desvío preventivo.
  - Si todas las líneas están en paro y el backend responde `422` con `"code": "TRANSIT_SUSPENDED"`, mostrar un diálogo claro (*«Hoy no sale transporte público rural por paro/bloqueo»*) con un botón de 1 toque para **recalcular en Taxi compartido / Movilidad propia (`"car"` / `"charter"`)**.

### 2.5 Calificación con Estrellas (`1 a 5 ⭐`) solo para Visitas Confirmadas
- En `ActiveItineraryScreen`, dentro de cualquier parada cuya reserva tenga **`status == "confirmed"`**, habilitar el botón **`[⭐ Calificar visita]`**.
- Abre un selector limpio de `1 a 5 estrellas` + comentario corto opcional ($\le 160$ caracteres) y envía:
  `POST /api/v1/reservations/{reservationId}/rating` con header `X-Client-Session-Id`.
- Al recibir `201 Created`, muestra agradecimiento, marca esa reserva como ya calificada en estado local y actualiza `ratingAvg` y `ratingCount` del lugar en memoria (`CatalogController`).
