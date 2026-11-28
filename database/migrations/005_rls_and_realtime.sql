-- 005_rls_and_realtime.sql
-- Bloqueo de escrituras cliente, Row Level Security (RLS) y Supabase Realtime

-- 1. Ningún cliente móvil o externo puede hacer INSERT, UPDATE, DELETE ni TRUNCATE directo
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
REVOKE ALL ON public.place_daily_drafts FROM anon, authenticated;
REVOKE ALL ON public.v_institutional_tourism_stats FROM anon, authenticated;

-- 2. Activar RLS en las 8 tablas
ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.places ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transport_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transport_stops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.itineraries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reservations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.place_daily_drafts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.place_daily_updates ENABLE ROW LEVEL SECURITY;

-- Catálogo público (lectura abierta de registros activos)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'cities' AND policyname = 'cities_select_public') THEN
    CREATE POLICY cities_select_public ON public.cities
      FOR SELECT TO anon, authenticated
      USING (is_active = true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'places' AND policyname = 'places_select_public') THEN
    CREATE POLICY places_select_public ON public.places
      FOR SELECT TO anon, authenticated
      USING (is_active = true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'transport_lines' AND policyname = 'transport_lines_select_public') THEN
    CREATE POLICY transport_lines_select_public ON public.transport_lines
      FOR SELECT TO anon, authenticated
      USING (true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'transport_stops' AND policyname = 'transport_stops_select_public') THEN
    CREATE POLICY transport_stops_select_public ON public.transport_stops
      FOR SELECT TO anon, authenticated
      USING (true);
  END IF;

  -- Tablero en vivo "Hoy en la finca" (confirmadas por el productor)
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'place_daily_updates' AND policyname = 'daily_updates_select_public') THEN
    CREATE POLICY daily_updates_select_public ON public.place_daily_updates
      FOR SELECT TO anon, authenticated
      USING (true);
  END IF;

  -- Reservas para Realtime: bloqueadas a 'anon' externo; visibles al token 'authenticated' del usuario técnico
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'reservations' AND policyname = 'reservations_select_authenticated') THEN
    CREATE POLICY reservations_select_authenticated ON public.reservations
      FOR SELECT TO authenticated
      USING (auth_user_id IS NULL OR auth_user_id = (SELECT auth.uid()));
  END IF;

  -- Itinerarios autenticados
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'itineraries' AND policyname = 'itineraries_select_authenticated') THEN
    CREATE POLICY itineraries_select_authenticated ON public.itineraries
      FOR SELECT TO authenticated
      USING (auth_user_id IS NULL OR auth_user_id = (SELECT auth.uid()));
  END IF;
END
$$;

-- place_daily_drafts queda SIN políticas (0 acceso externo)

-- 3. Configuración idempotente de Supabase Realtime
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
