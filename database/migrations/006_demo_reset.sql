-- 006_demo_reset.sql
-- Función administrativa reset_demo_state: limpia ensayos preservando catálogo, vectores, chats vinculados e historial seed

CREATE OR REPLACE FUNCTION public.reset_demo_state(
  p_clear_itineraries boolean DEFAULT false
)
RETURNS TABLE (
  deleted_reservations integer,
  deleted_daily_updates integer,
  deleted_daily_drafts integer,
  deleted_itineraries integer,
  preserved_linked_producers integer,
  preserved_seed_visits integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_res integer := 0;
  v_upd integer := 0;
  v_drf integer := 0;
  v_iti integer := 0;
  v_lnk integer := 0;
  v_his integer := 0;
BEGIN
  DELETE FROM public.reservations WHERE is_seed_history = false;
  GET DIAGNOSTICS v_res = ROW_COUNT;

  DELETE FROM public.place_daily_updates WHERE true;
  GET DIAGNOSTICS v_upd = ROW_COUNT;

  DELETE FROM public.place_daily_drafts WHERE true;
  GET DIAGNOSTICS v_drf = ROW_COUNT;

  IF p_clear_itineraries THEN
    DELETE FROM public.itineraries WHERE true;
    GET DIAGNOSTICS v_iti = ROW_COUNT;
  END IF;

  SELECT count(*)::integer INTO v_lnk
  FROM public.places
  WHERE producer_telegram_chat_id IS NOT NULL;

  SELECT count(*)::integer INTO v_his
  FROM public.reservations
  WHERE is_seed_history = true;

  RETURN QUERY SELECT v_res, v_upd, v_drf, v_iti, v_lnk, v_his;
END;
$$;

REVOKE ALL ON FUNCTION public.reset_demo_state(boolean) FROM PUBLIC, anon, authenticated;
