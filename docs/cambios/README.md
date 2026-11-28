# Plan de Cambios Incrementales (Feedback de Mentores) — `docs/cambios`

Esta carpeta contiene los **ajustes quirúrgicos y aditivos** sobre la Base de Datos y el Backend ya implementados (más la guía funcional para Mobile) tras la mentoría en la Hackathon, **sin romper ni reescribir nada de lo que ya funciona en P5**.

---

## 1. Qué Resuelve este Paquete de Cambios

1. **Romper el "Efecto Casa Real" con Prueba Social Verificada (`⭐ Estrellas` + `Visitas Confirmadas`):**
   - Las pequeñas bodegas artesanales y comedores de comida casera ahora exponen en el catálogo su calificación real (`ratingAvg`, `ratingCount`) y cuántas personas confirmadas ya los visitaron (`confirmedVisitorsCount`).
   - **Regla anti-fraude:** Solo un cliente cuya reserva pasó a `status = 'confirmed'` por el anfitrión puede calificar de `1 a 5 estrellas` (`POST /api/v1/reservations/{reservationId}/rating`).
2. **Ofertas Relámpago por Tiempo Limitado (`⚡ Flash Deals` del Anfitrión):**
   - Aprovecha la infraestructura ya creada en `place_daily_updates` (`price_centavos` + `available_until` enviado por audio/texto en Telegram) exponiendo el descuento respecto al precio regular para impulsar demanda en horas valle o evitar desperdicio de comida casera.
3. **Ruta Express (`2 a 3 horas`) + Contexto Real de Bolivia (Paros / Bloqueos sin Transporte Público):**
   - Cada línea en `transport_lines` incorpora `service_status` (`'normal' | 'suspended'`) y `status_message_es` / `status_message_en`.
   - Si una ruta rural entra en paro/bloqueo, el sistema avisa claramente que **hoy no sale transporte público en ese tramo**, redirige automáticamente la ruta por corredores habilitados (si existen) o devuelve `422 TRANSIT_SUSPENDED` sugiriendo movilidad alternativa sin engañar al visitante.
4. **Claridad de Público Objetivo y Modelo de Monetización (Criterio C y F):**
   - **Afiliación Bs 0** para bodegas artesanales y comedores caseros (cero barrera de entrada).
   - **Monetización por éxito:** (a) Comisión del `8%–10%` solo por visita efectivamente confirmada (liquidada por QR Simple), (b) Micro-fee por destacar **Ofertas por Tiempo Limitado**, y (c) Fee de coordinación para delegaciones/operadores + reportes estadísticos institucionales.

---

## 2. Orden de Asignación a Sub-Agentes

1. **Primero — Agente Base de Datos (`~5 min`):**
   - Archivo: [database/01-ratings-visits-and-transport-alerts.md](database/01-ratings-visits-and-transport-alerts.md)
   - Qué hace: Crea `database/migrations/007_ratings_and_transport_status.sql` y `database/seed/150_ratings_seed.sql` (100% aditivo con `IF NOT EXISTS`, sin borrar tablas ni perder embeddings/vinculaciones de Telegram) y lo aplica en Supabase.
2. **Segundo — Agente Backend (`~12 min`):**
   - Archivo: [backend/01-ratings-flash-offers-and-transport-status.md](backend/01-ratings-flash-offers-and-transport-status.md)
   - Qué hace: Extiende `Catalog` con `ratingAvg`, `ratingCount`, `confirmedVisitorsCount` y estado de paro en `transportLines`; filtra líneas suspendidas en modo `transit`; agrega `POST /api/v1/reservations/{reservationId}/rating` y `POST /api/v1/admin/transport/{lineId}/status` (para simular un paro en vivo durante el pitch).
3. **En paralelo / Tercero — Agente Mobile Flutter:**
   - Archivo: [mobile/01-discovery-express-ratings-and-strikes.md](mobile/01-discovery-express-ratings-and-strikes.md)
   - Qué hace: Incorpora en la app Flutter las tarjetas de recomendados con estrellas y visitas reales, el bloque de **Ofertas por Tiempo Limitado**, el botón **Ruta Express**, el banner de **Alerta de Paro de Transporte** y el modal de calificación de `1 a 5 ⭐` tras visita confirmada *(manteniendo neutralidad visual para adaptarse a las imágenes de referencia del equipo)*.
