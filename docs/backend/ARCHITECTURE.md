# Arquitectura del Backend — TerraVia (`/backend`)

## 1. Estilo Arquitectónico: Clean / Hexagonal Pragmática

El backend se construye en **ASP.NET Core (.NET 10, C#)** siguiendo **Arquitectura Limpia / Hexagonal (Ports & Adapters)** optimizada para dos objetivos de hackathon:
1. **Desacoplamiento real y demostrable** (cambiar Gemini por otro LLM, o Telegram por WhatsApp Cloud API, solo requiere implementar una interfaz en `Infrastructure`).
2. **Explicabilidad total en la Defensa Técnica (3–5 min):** Cero librerías "mágicas" (`MediatR`, `AutoMapper`, `EntityFrameworkCore`). Controladores limpios invocando Casos de Uso explícitos y consultas SQL legibles con **Dapper**.

```mermaid
flowchart TB
  subgraph Api["TerraVia.Api (Capa HTTP REST)"]
    Controllers["Controllers + Middlewares + Session Extraction (X-Client-Session-Id)"]
  end

  subgraph App["TerraVia.Application (Casos de Uso y Puertos)"]
    UseCases["GenerateAiRoute, ConfirmAllReservations, ReplanStop, ProducerAgenda, GetStats..."]
    Ports["ICatalogRepository, IReservationRepository, IItineraryPlanner, INotificationProvider, ISupabaseTokenBroker"]
    UseCases --> Ports
  end

  subgraph Domain["TerraVia.Domain (Núcleo Determinista Puro — 0 dependencias)"]
    Entities["Money (centavos), OpeningHours, CapacitySlot, TravelTimeModel"]
    Services["CapacityChecker, GroupDistributionPlanner, CandidateRanker, ItineraryScheduler, StopReplanner, BudgetCalculator"]
  end

  subgraph Infra["TerraVia.Infrastructure (Adaptadores Externos)"]
    Pg["Persistence: Npgsql + Dapper + PostGIS + Pgvector"]
    Auth["Auth: CachedSupabaseTokenBroker (1 login c/45 min)"]
    Ai["Ai: Google.GenAI (Gemini 2.5 Flash + Embeddings 768d)"]
    Tg["Telegram: Telegram.Bot (Confirmaciones, Auto-Replan, /agenda y Voz)"]
    Clock["Time: CityClock (America/La_Paz)"]
  end

  Controllers --> UseCases
  UseCases --> Domain
  Infra -.->|"implementa"| Ports
  Infra --> Domain
```

---

## 2. Estructura de Carpetas de la Solución

```text
backend/
├── TerraVia.sln
├── Dockerfile
├── .env.example
├── src/
│   ├── TerraVia.Domain/
│   │   ├── Common/               # Money, LatLng, DomainException, ErrorCodes
│   │   ├── Catalog/              # City, Place (con Zone y MaxCapacity), OpeningHours, TransportLine, DailySpecial
│   │   ├── Routes/               # TravelTimeModel (transit/charter/car), CapacityChecker,
│   │   │                         # GroupDistributionPlanner (Subgrupos A/B), CandidateRanker,
│   │   │                         # ItineraryScheduler, StopReplanner, BudgetCalculator, ImpactCalculator
│   │   └── Reservations/         # Reservation, ProducerAgendaDay, reglas de transición idempotentes
│   │
│   ├── TerraVia.Application/
│   │   ├── Common/               # IClock, ISupabaseTokenBroker, opciones tipadas
│   │   ├── Auth/                 # GetAppSessionUseCase
│   │   ├── Catalog/              # GetCitiesUseCase, GetCityCatalogUseCase, GetCityStatsUseCase, ICatalogRepository
│   │   ├── Routes/               # DTOs, GenerateBaselineRouteUseCase, GenerateAiRouteUseCase,
│   │   │                         # ReplanStopUseCase, GenerateRawLlmRouteUseCase, RebuildEmbeddingsUseCase
│   │   ├── Reservations/         # CreateReservationUseCase, ConfirmItineraryReservationsUseCase,
│   │   │                         # GetReservationStatusUseCase, GetItineraryReservationsUseCase,
│   │   │                         # HandleProducerDecisionUseCase (dispara ReplanStopUseCase si rechaza)
│   │   └── ProducerAssistant/    # GetProducerAgendaUseCase, CreateProducerUpdateDraftUseCase,
│   │                             # PublishProducerUpdateUseCase, IProducerAssistantAi
│   │
│   ├── TerraVia.Infrastructure/
│   │   ├── DependencyInjection.cs
│   │   ├── Auth/                 # CachedSupabaseTokenBroker (HttpClient + SemaphoreSlim, caché 45 min)
│   │   ├── Persistence/          # NpgsqlConnectionFactory, repositorios Dapper (catálogo, cupos, agenda, stats)
│   │   ├── Ai/                   # GeminiEmbeddingProvider, GeminiItineraryPlanner, GeminiProducerAssistant
│   │   ├── Telegram/             # TelegramNotificationProvider, TelegramUpdateHandler (/start, /agenda, /semana,
│   │   │                         # callbacks r:/u:/a:, notas de voz .ogg), TelegramPollingHostedService,
│   │   │                         # ReservationExpirationHostedService
│   │   └── Time/                 # CityClock (UTC -> America/La_Paz)
│   │
│   └── TerraVia.Api/
│       ├── Program.cs            # DI, JwtBearer opcional, Rate Limiting con exención X-Eval-Key, CORS, Swagger
│       ├── Middleware/           # ExceptionHandlingMiddleware + ClientSessionContextMiddleware
│       └── Controllers/
│           ├── HealthController.cs
│           ├── AuthController.cs
│           ├── CitiesController.cs        # incluye GET /cities/{cityId}/catalog y GET /cities/{cityId}/stats
│           ├── RoutesController.cs
│           ├── ItinerariesController.cs   # GET {id}, POST {id}/confirm-all, GET {id}/reservations, POST {id}/replan-stop
│           ├── ReservationsController.cs
│           ├── TelegramWebhookController.cs
│           └── AdminController.cs
│
└── tests/
    └── TerraVia.Domain.Tests/    # Suite xUnit (< 2 s): centavos, cupos solapados, split Subgrupo A/B, charter, replan
```

---

## 3. Paquetes NuGet Oficiales por Capa

| Proyecto | Paquetes NuGet | Propósito |
|---|---|---|
| `TerraVia.Domain` | *(Ninguno)* | Lógica pura 100% determinista y portable |
| `TerraVia.Application` | `Microsoft.Extensions.Logging.Abstractions`, `Microsoft.Extensions.Options` | Casos de uso y puertos desacoplados |
| `TerraVia.Infrastructure` | `Npgsql`, `Dapper`, `Pgvector`, `Pgvector.Dapper`, `Google.GenAI`, `Telegram.Bot`, `Microsoft.Extensions.Hosting.Abstractions` | Postgres/PostGIS/pgvector, Gemini y Telegram Bot v22+ |
| `TerraVia.Api` | `Microsoft.AspNetCore.Authentication.JwtBearer`, `Swashbuckle.AspNetCore` | Validación JWT y documentación OpenAPI `/swagger` |
| `TerraVia.Domain.Tests` | `Microsoft.NET.Test.Sdk`, `xunit`, `xunit.runner.visualstudio` | Pruebas unitarias deterministas |

---

## 4. Decisiones Transversales Clave

### 4.1 Broker de Sesión Sin Login y Sin Bloqueo por IP (`CachedSupabaseTokenBroker`)
- **Cómo evita el problema del Wi-Fi del evento:** En vez de que cada celular cree usuarios anónimos contra Supabase desde la misma IP pública, `CachedSupabaseTokenBroker` (registrado como `Singleton`) inicia sesión contra `{Supabase:Url}/auth/v1/token?grant_type=password` usando el usuario técnico configurado en `Supabase:AppUserEmail` y `Supabase:AppUserPassword`, y **guarda en memoria el `access_token` durante 45 minutos** protegido con `SemaphoreSlim(1, 1)`.
- **Identidad por dispositivo (`X-Client-Session-Id`):** Un middleware liviano lee el header `X-Client-Session-Id` (`Guid`). En reservas e itinerarios, ese UUID identifica al teléfono del organizador sin pedir formularios de registro ni depender de la red de Supabase Auth.

### 4.2 Conexión Supabase Session Pooler IPv4 + `NpgsqlDataSource` + `Dapper` (.NET 10)
- `ConnectionStrings:Postgres` usa el **Session Pooler IPv4 (puerto `5432`)** en región `us-east-2`.
- **Trampa real de SDKs evitada explícitamente en `DependencyInjection.cs`:**
  1. Construir y registrar **`NpgsqlDataSource`** como `Singleton` usando `new NpgsqlDataSourceBuilder(connectionString).UseVector().Build()` (inyectar `NpgsqlDataSource` en `NpgsqlConnectionFactory` y abrir conexiones con `dataSource.OpenConnectionAsync()` — **nunca** `new NpgsqlConnection(cs)` directo, o `.UseVector()` no se aplica y `pgvector` falla en runtime).
  2. Configurar `Dapper.DefaultTypeMap.MatchNamesWithUnderscores = true;` y registrar globalmente al arranque:
     - `SqlMapper.AddTypeHandler(new VectorTypeHandler());` (`Pgvector.Dapper`)
     - `SqlMapper.AddTypeHandler(new SafeDateOnlyTypeHandler());` *(acepta tanto `DateOnly` nativo de Npgsql como `DateTime`, escribiendo `DbType.Date`)*
     - `SqlMapper.AddTypeHandler(new SafeTimeOnlyTypeHandler());` *(acepta tanto `TimeOnly` nativo de Npgsql como `TimeSpan`, escribiendo `DbType.Time`)*
     Sin estos dos handlers seguros, Dapper puede lanzar `InvalidCastException` al mapear columnas `date`/`time` (`visit_date`, `arrival_time`, `departure_time`, `first_departure`, `last_return_departure`) en .NET 10.

### 4.3 Estándar Único de Errores (`ProblemDetails` — RFC 7807)
Todos los errores responden `application/problem+json` con la propiedad fija `"code"` (`BUDGET_INFEASIBLE`, `CAPACITY_EXCEEDED`, `NO_REPLACEMENT_AVAILABLE`, `PRODUCER_NOT_LINKED`, etc.) y `"traceId"`.

---

## 5. Variables de Entorno del Backend (`.env.example`)

```ini
# Base de datos (Supabase Session Pooler IPv4, puerto 5432, región us-east-2)
ConnectionStrings__Postgres="Host=aws-0-us-east-2.pooler.supabase.com;Port=5432;Database=postgres;Username=postgres.<project_ref>;Password=<password>;SSL Mode=Require;Trust Server Certificate=true"

# Supabase + Usuario Técnico Único (Cero Login, Cero Rate-Limit por IP)
Supabase__Url="https://<project_ref>.supabase.co"
Supabase__PublishableKey="sb_publishable_<key>"
Supabase__AppUserEmail="rise@terravia.com"
Supabase__AppUserPassword="<password_usuario_tecnico_supabase>"

# Inteligencia Artificial (Google GenAI)
Gemini__ApiKey="<api_key_con_billing>"
Gemini__Model="gemini-2.5-flash"
Gemini__EmbeddingModel="gemini-embedding-001"
Gemini__TimeoutSeconds="8"
Gemini__PriceInputPerMTokUsd="0.30"
Gemini__PriceOutputPerMTokUsd="2.50"

# Bot de Telegram (bot DEV con polling en local; bot DEMO con webhook en nube)
Telegram__BotToken="<bot_token>"
Telegram__Mode="polling" # polling | webhook
Telegram__WebhookSecret="<secreto_alfanumerico_32_chars>"
Telegram__PublicWebhookUrl=""

# Parámetros de Negocio, Logística Dual y Ranking
Ranking__WeightSemantic="0.50"
Ranking__WeightProximity="0.20"
Ranking__WeightFairness="0.15"
Ranking__WeightBudgetFit="0.15"
Routing__MaxTransitWalkMinutes="20"
Routing__TaxiCentavosPerKm="600"
Routing__CharterMinibusCap="15"
Routing__CharterMinibusCentavosPerKm="900"
Routing__CharterMinibusBaseCentavos="18000"
Routing__GroupBoardingBufferMinutes="8"

# Llaves operativas y CORS
Admin__Key="<llave_admin>"
Evaluation__Enabled="true"
Evaluation__Key="<llave_suite_evaluacion>"
Cors__AllowedOrigins="*"
```

---

## 6. Orden de Construcción para Sub-Agentes en Paralelo (Sin Colisiones de Archivos)

1. **`01-core-and-db-basics.md` (Base compartida — ~45 min):** Levanta `TerraVia.sln`, `NpgsqlDataSource` + `TypeHandlers`, broker de sesión, lecturas base, estadísticas institucionales y deja declaradas en `TerraVia.Application` las interfaces puente (`IReplanStopUseCase` + `ReplanStopRequest`/`ReplanStopResponse`, `ISupabaseTokenBroker`) y los métodos de extensión `AddRoutingModule()` / `AddTelegramModule()`. Una vez listo, corren **dos sub-agentes Backend en paralelo** sin pisarse archivos:
   - **Agente Motor P5 (`02` $\rightarrow$ `03`):** `Domain/Routes/`, `Application/Catalog/GetCityCatalog*`, `Application/Routes/`, `Infrastructure/Ai/`, `RoutesController.cs` (y registra sus endpoints en `AddRoutingModule()`).
   - **Agente Coordinación y Anfitrión (`04`):** `Domain/Reservations/`, `Application/Reservations/`, `Application/ProducerAssistant/`, `Infrastructure/Telegram/`, `ReservationsController.cs`, `TelegramWebhookController.cs` (inyecta `IReplanStopUseCase` por interfaz y registra sus servicios en `AddTelegramModule()`).
2. **Ensamblaje liviano de 2 controladores compartidos:** Al integrar, solo se añaden las acciones `POST /itineraries/{id}/replan-stop` (`03`), `POST /itineraries/{id}/confirm-all` (`04`) en `ItinerariesController.cs` y `POST /admin/embeddings/rebuild` (`03`) en `AdminController.cs` (o mediante controladores dedicados con `[Route("api/v1/itineraries/{itineraryId:guid}")]`).
