-- =============================================================================
-- DEMO DATA: rider payouts (Admin -> Finance -> Riders shows In process / Paid)
-- Run AFTER rider_payouts_migration.sql, in Supabase -> SQL Editor.
--
-- For every rider with unpaid ONLINE-paid delivered orders:
--   oldest ~half  -> payout COMPLETED  (Paid)
--   next ~quarter -> payout PROCESSING (In process)
--   rest stay unpaid                   (Payable now)
-- COD orders are never put in payouts (the rider keeps that earning from cash).
-- Re-runnable: riders that already have demo payouts are skipped.
-- =============================================================================
DO $$
DECLARE
  v_admin BIGINT;
  r       RECORD;
  v_ids   BIGINT[];
  v_n     INT; v_done INT; v_proc INT;
  v_part  BIGINT[];
  v_pid   BIGINT;
  v_made  INT := 0;
  v_step  INT;
BEGIN
  SELECT id INTO v_admin FROM public.users WHERE lower(role) = 'admin' ORDER BY id LIMIT 1;

  FOR r IN
    SELECT DISTINCT rider_user_id FROM public.tz_rider_order_earnings(NULL, NULL, NULL)
     WHERE NOT is_cod AND payout_id IS NULL AND earning > 0
  LOOP
    CONTINUE WHEN EXISTS (SELECT 1 FROM public.rider_payouts
                           WHERE rider_user_id = r.rider_user_id AND idempotency_key LIKE 'demo-rider-payout-%');

    SELECT array_agg(order_id ORDER BY delivered_at, order_id) INTO v_ids
      FROM public.tz_rider_order_earnings(r.rider_user_id, NULL, NULL)
     WHERE NOT is_cod AND payout_id IS NULL AND earning > 0;
    v_n := COALESCE(array_length(v_ids, 1), 0);
    CONTINUE WHEN v_n = 0;

    IF v_n = 1 THEN v_done := 0; v_proc := 1;
    ELSE v_done := GREATEST(1, v_n / 2); v_proc := GREATEST(1, (v_n - v_done + 1) / 2);
    END IF;

    FOR v_step IN 1..2 LOOP
      IF v_step = 1 THEN
        CONTINUE WHEN v_done = 0;
        v_part := v_ids[1:v_done];
      ELSE
        v_part := v_ids[v_done + 1 : v_done + v_proc];
      END IF;

      INSERT INTO public.rider_payouts (rider_user_id, amount, gross_amount, commission_amount, entry_count,
        order_ids, method, reference, note, status, idempotency_key, period_start, period_end,
        recorded_by, updated_by, created_at, processed_at, completed_at, updated_at)
      SELECT r.rider_user_id, SUM(earning), SUM(delivery_charge), SUM(commission), COUNT(*),
             v_part,
             CASE WHEN v_step = 1 THEN 'Bank transfer' ELSE 'JazzCash' END,
             CASE WHEN v_step = 1 THEN 'DEMO-RTXN-' || r.rider_user_id ELSE NULL END,
             CASE WHEN v_step = 1 THEN 'Demo payout (completed)' ELSE 'Demo payout (processing)' END,
             CASE WHEN v_step = 1 THEN 'completed' ELSE 'processing' END,
             'demo-rider-payout-' || r.rider_user_id || '-' || v_step,
             MIN(delivered_at), MAX(delivered_at), v_admin, v_admin,
             NOW() - CASE WHEN v_step = 1 THEN INTERVAL '6 days' ELSE INTERVAL '1 day' END,
             NOW() - CASE WHEN v_step = 1 THEN INTERVAL '5 days' ELSE INTERVAL '2 hours' END,
             CASE WHEN v_step = 1 THEN NOW() - INTERVAL '4 days' ELSE NULL END,
             NOW()
        FROM public.tz_rider_order_earnings(r.rider_user_id, NULL, NULL)
       WHERE order_id = ANY(v_part)
      RETURNING id INTO v_pid;

      INSERT INTO public.rider_payout_items (order_id, payout_id, rider_user_id, delivery_charge, commission, amount)
      SELECT order_id, v_pid, r.rider_user_id, delivery_charge, commission, earning
        FROM public.tz_rider_order_earnings(r.rider_user_id, NULL, NULL)
       WHERE order_id = ANY(v_part);
      v_made := v_made + 1;
    END LOOP;
  END LOOP;

  RAISE NOTICE 'Demo rider payouts created: % (riders with only COD orders get none - their earning is kept from cash)', v_made;
END $$;

SELECT id, rider_user_id, status, amount, entry_count, method, reference
  FROM public.rider_payouts WHERE idempotency_key LIKE 'demo-rider-payout-%' ORDER BY rider_user_id, id;

-- CLEANUP (optional):
-- DELETE FROM public.rider_payouts WHERE idempotency_key LIKE 'demo-rider-payout-%';
--   (payout items are removed automatically, those orders become payable again)
