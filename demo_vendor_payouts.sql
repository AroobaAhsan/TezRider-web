-- =============================================================================
-- DEMO DATA: vendor payouts (Admin -> Finance shows "In process" and "Paid")
--
-- Run in Supabase -> SQL Editor (runs as postgres, so the payout write guard
-- is bypassed). Needs vendor_commission_payouts_migration.sql already applied.
--
-- For every vendor that has unpaid earnings in vendor_commission_ledger:
--   * oldest ~half of the orders  -> one payout marked COMPLETED  (=> Paid)
--   * next ~quarter of the orders -> one payout marked PROCESSING (=> In process)
--   * the rest stay unpaid                                         (=> Payable)
--   A vendor with only 1 unpaid order gets a PROCESSING payout.
--
-- Re-runnable: vendors that already have demo payouts are skipped.
-- To remove the demo data, run the CLEANUP block at the bottom.
-- =============================================================================
DO $$
DECLARE
  v_admin   BIGINT;
  r         RECORD;
  v_ids     BIGINT[];
  v_n       INTEGER;
  v_done_n  INTEGER;
  v_proc_n  INTEGER;
  v_part    BIGINT[];
  v_payout  BIGINT;
  v_made    INTEGER := 0;
BEGIN
  SELECT id INTO v_admin FROM public.users WHERE role = 'admin' ORDER BY id LIMIT 1;

  FOR r IN
    SELECT vendor_user_id
      FROM public.vendor_commission_ledger
     WHERE status = 'earned' AND payout_id IS NULL
     GROUP BY vendor_user_id
  LOOP
    IF EXISTS (SELECT 1 FROM public.vendor_payouts
                WHERE vendor_user_id = r.vendor_user_id
                  AND idempotency_key LIKE 'demo-payout-%') THEN
      CONTINUE;
    END IF;

    SELECT array_agg(id ORDER BY earned_at, id) INTO v_ids
      FROM public.vendor_commission_ledger
     WHERE vendor_user_id = r.vendor_user_id
       AND status = 'earned' AND payout_id IS NULL;

    v_n := COALESCE(array_length(v_ids, 1), 0);
    CONTINUE WHEN v_n = 0;

    IF v_n = 1 THEN
      v_done_n := 0;
      v_proc_n := 1;
    ELSE
      v_done_n := GREATEST(1, v_n / 2);
      v_proc_n := GREATEST(1, (v_n - v_done_n + 1) / 2);
    END IF;

    -- ---- COMPLETED payout (Paid) -------------------------------------------
    IF v_done_n > 0 THEN
      v_part := v_ids[1:v_done_n];
      INSERT INTO public.vendor_payouts (
        vendor_user_id, amount, method, reference, note, recorded_by, created_at,
        status, source, gross_amount, commission_amount, entry_count,
        period_start, period_end, ledger_entry_ids, idempotency_key,
        processed_at, completed_at, updated_by, updated_at
      )
      SELECT r.vendor_user_id, SUM(net_amount), 'Bank Transfer',
             'DEMO-TXN-' || r.vendor_user_id || '-1', 'Demo payout (completed)',
             v_admin, NOW() - INTERVAL '6 days',
             'completed', 'ledger', SUM(gross_amount), SUM(commission_amount), COUNT(*),
             MIN(earned_at), MAX(earned_at), v_part, 'demo-payout-' || r.vendor_user_id || '-1',
             NOW() - INTERVAL '5 days', NOW() - INTERVAL '4 days', v_admin, NOW() - INTERVAL '4 days'
        FROM public.vendor_commission_ledger
       WHERE id = ANY(v_part)
      RETURNING id INTO v_payout;

      UPDATE public.vendor_commission_ledger
         SET payout_id = v_payout, updated_at = NOW()
       WHERE id = ANY(v_part);
      v_made := v_made + 1;
    END IF;

    -- ---- PROCESSING payout (In process) ------------------------------------
    IF v_proc_n > 0 THEN
      v_part := v_ids[v_done_n + 1 : v_done_n + v_proc_n];
      INSERT INTO public.vendor_payouts (
        vendor_user_id, amount, method, note, recorded_by, created_at,
        status, source, gross_amount, commission_amount, entry_count,
        period_start, period_end, ledger_entry_ids, idempotency_key,
        processed_at, updated_by, updated_at
      )
      SELECT r.vendor_user_id, SUM(net_amount), 'JazzCash',
             'Demo payout (processing)', v_admin, NOW() - INTERVAL '1 day',
             'processing', 'ledger', SUM(gross_amount), SUM(commission_amount), COUNT(*),
             MIN(earned_at), MAX(earned_at), v_part, 'demo-payout-' || r.vendor_user_id || '-2',
             NOW() - INTERVAL '2 hours', v_admin, NOW() - INTERVAL '2 hours'
        FROM public.vendor_commission_ledger
       WHERE id = ANY(v_part)
      RETURNING id INTO v_payout;

      UPDATE public.vendor_commission_ledger
         SET payout_id = v_payout, updated_at = NOW()
       WHERE id = ANY(v_part);
      v_made := v_made + 1;
    END IF;
  END LOOP;

  RAISE NOTICE 'Demo payouts created: %', v_made;
END $$;

-- Check the result
SELECT id, vendor_user_id, status, amount, method, reference, entry_count, created_at
  FROM public.vendor_payouts
 WHERE idempotency_key LIKE 'demo-payout-%'
 ORDER BY vendor_user_id, id;


-- =============================================================================
-- CLEANUP (optional) - removes only the demo payouts and makes those orders
-- payable again. Uncomment and run when you no longer want the demo data.
-- =============================================================================
-- UPDATE public.vendor_commission_ledger
--    SET payout_id = NULL, updated_at = NOW()
--  WHERE payout_id IN (SELECT id FROM public.vendor_payouts
--                       WHERE idempotency_key LIKE 'demo-payout-%');
-- DELETE FROM public.vendor_payouts WHERE idempotency_key LIKE 'demo-payout-%';
