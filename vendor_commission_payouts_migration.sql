-- ============================================================================
-- TezRider: Vendor Commission, Earnings Ledger & Payout Management
-- ----------------------------------------------------------------------------
-- Run AFTER commission_fees_stats_migration.sql (already applied in prod).
-- Safe & idempotent: can be executed multiple times without data loss.
--
-- What it does (additive only):
--   * Adds ONE platform setting:  app_settings.vendor_commission_percent (seed 0)
--   * New table  vendor_commission_overrides   (per-vendor rate, admin-only write)
--   * New table  vendor_commission_ledger      (one immutable row per vendor_order
--                                               that reached "delivered"; UNIQUE on
--                                               vendor_order_id => commission can
--                                               never be deducted twice)
--   * Extends the EXISTING table vendor_payouts with status / audit columns.
--     Existing rows are kept and marked source='manual', status='completed'.
--   * AFTER triggers on orders / vendor_orders keep the ledger in sync.
--     They never block an order update: on error they only raise a WARNING
--     (the admin "Reconcile" button repairs anything missed).
--   * SECURITY DEFINER RPCs for every admin write, with validation + audit log.
--
-- It does NOT change: existing columns, existing triggers/functions, the rider
-- commission (company/rider split), order workflow, or any existing RLS policy
-- on users / orders / vendor_orders / app_settings.
--
-- No money is moved by this migration. A payout marked "completed" means an
-- admin confirmed a transfer and recorded its bank / wallet reference.
-- ============================================================================


-- ---------------------------------------------------------------------------
-- 0. Identity helpers (same email-based identity the existing RPCs use)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tz_is_active_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u
     WHERE lower(u.email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
       AND u.role = 'admin'
       AND COALESCE(u.account_status, 'active') = 'active'
  );
$$;

CREATE OR REPLACE FUNCTION public.tz_my_user_ids()
RETURNS SETOF BIGINT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.id FROM public.users u
   WHERE lower(u.email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
     AND COALESCE(u.account_status, 'active') = 'active';
$$;

REVOKE ALL ON FUNCTION public.tz_is_active_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.tz_my_user_ids() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.tz_is_active_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.tz_my_user_ids() TO authenticated;


-- ---------------------------------------------------------------------------
-- 1. Platform default vendor commission (admin-configurable, seeded at 0 so
--    no vendor is charged anything until an admin sets a rate)
-- ---------------------------------------------------------------------------
INSERT INTO public.app_settings (setting_key, setting_value)
SELECT 'vendor_commission_percent', '0'
WHERE NOT EXISTS (
  SELECT 1 FROM public.app_settings WHERE setting_key = 'vendor_commission_percent'
);

CREATE OR REPLACE FUNCTION public.tz_vendor_default_commission()
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v NUMERIC := 0;
BEGIN
  BEGIN
    SELECT NULLIF(btrim(setting_value), '')::NUMERIC
      INTO v
      FROM public.app_settings
     WHERE setting_key = 'vendor_commission_percent'
     LIMIT 1;
  EXCEPTION WHEN others THEN
    v := 0;
  END;
  v := COALESCE(v, 0);
  IF v < 0 OR v > 100 THEN v := 0; END IF;
  RETURN ROUND(v, 2);
END;
$$;

REVOKE ALL ON FUNCTION public.tz_vendor_default_commission() FROM PUBLIC;


-- ---------------------------------------------------------------------------
-- 2. Per-vendor commission overrides (separate table so a vendor can never
--    edit their own rate through the vendors / users rows they can update)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.vendor_commission_overrides (
  vendor_user_id     BIGINT PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  commission_percent NUMERIC(5,2) NOT NULL
                     CHECK (commission_percent >= 0 AND commission_percent <= 100),
  note               TEXT,
  updated_by_email   TEXT,
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.vendor_commission_overrides ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.vendor_commission_overrides FROM anon, authenticated;
GRANT SELECT ON public.vendor_commission_overrides TO authenticated;

DROP POLICY IF EXISTS "vco_admin_read" ON public.vendor_commission_overrides;
CREATE POLICY "vco_admin_read" ON public.vendor_commission_overrides
  FOR SELECT TO authenticated
  USING (public.tz_is_active_admin());

DROP POLICY IF EXISTS "vco_vendor_read_own" ON public.vendor_commission_overrides;
CREATE POLICY "vco_vendor_read_own" ON public.vendor_commission_overrides
  FOR SELECT TO authenticated
  USING (vendor_user_id IN (SELECT public.tz_my_user_ids()));


-- ---------------------------------------------------------------------------
-- 3. Extend the EXISTING vendor_payouts table (backward compatible)
--    Existing columns: id, vendor_user_id, amount, method, reference, note,
--                      recorded_by, created_at
-- ---------------------------------------------------------------------------
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS status            TEXT;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS source            TEXT;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS gross_amount      NUMERIC(12,2);
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS commission_amount NUMERIC(12,2);
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS entry_count       INTEGER;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS period_start      TIMESTAMPTZ;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS period_end        TIMESTAMPTZ;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS ledger_entry_ids  BIGINT[];
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS idempotency_key   TEXT;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS processed_at      TIMESTAMPTZ;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS completed_at      TIMESTAMPTZ;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS failed_at         TIMESTAMPTZ;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS failure_reason    TEXT;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS updated_by        BIGINT;
ALTER TABLE public.vendor_payouts ADD COLUMN IF NOT EXISTS updated_at        TIMESTAMPTZ;

-- Rows recorded before this migration were manual payment records.
UPDATE public.vendor_payouts SET source = 'manual'    WHERE source IS NULL;
UPDATE public.vendor_payouts SET status = 'completed' WHERE status IS NULL;

ALTER TABLE public.vendor_payouts ALTER COLUMN source SET DEFAULT 'manual';
ALTER TABLE public.vendor_payouts ALTER COLUMN status SET DEFAULT 'pending';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                  WHERE conrelid = 'public.vendor_payouts'::regclass
                    AND conname = 'vendor_payouts_status_chk') THEN
    ALTER TABLE public.vendor_payouts ADD CONSTRAINT vendor_payouts_status_chk
      CHECK (status IN ('pending', 'processing', 'completed', 'failed', 'cancelled'));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                  WHERE conrelid = 'public.vendor_payouts'::regclass
                    AND conname = 'vendor_payouts_source_chk') THEN
    ALTER TABLE public.vendor_payouts ADD CONSTRAINT vendor_payouts_source_chk
      CHECK (source IN ('manual', 'ledger'));
  END IF;
END $$;

-- Double-click / retry protection for payout creation
CREATE UNIQUE INDEX IF NOT EXISTS ux_vendor_payouts_idempotency
  ON public.vendor_payouts (idempotency_key)
  WHERE idempotency_key IS NOT NULL;

-- A bank / wallet transaction reference can confirm only ONE ledger payout
CREATE UNIQUE INDEX IF NOT EXISTS ux_vendor_payouts_completed_reference
  ON public.vendor_payouts (lower(btrim(reference)))
  WHERE source = 'ledger' AND status = 'completed' AND COALESCE(btrim(reference), '') <> '';

CREATE INDEX IF NOT EXISTS idx_vendor_payouts_vendor_status
  ON public.vendor_payouts (vendor_user_id, status);

-- Write guard: clients may never write payouts, except an active admin doing a
-- direct manual record (keeps any existing admin tooling working). Ledger-linked
-- payouts can only change through the RPCs below. SECURITY INVOKER on purpose:
-- inside SECURITY DEFINER RPCs current_user is the owner, not a client role.
CREATE OR REPLACE FUNCTION public.tz_vendor_payouts_guard()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF current_user NOT IN ('anon', 'authenticated') THEN
    RETURN COALESCE(NEW, OLD);              -- server-side code / service role
  END IF;

  IF NOT public.tz_is_active_admin() THEN
    RAISE EXCEPTION 'Vendor payouts can only be changed by an administrator.'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.source := 'manual';
    NEW.status := COALESCE(NULLIF(NEW.status, ''), 'completed');
    NEW.ledger_entry_ids := NULL;
    RETURN NEW;
  END IF;

  IF OLD.source = 'ledger' THEN
    RAISE EXCEPTION 'This payout is linked to order earnings. Use the payout workflow to change it.'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'UPDATE' THEN
    NEW.source := 'manual';
    NEW.ledger_entry_ids := NULL;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_vendor_payouts_guard ON public.vendor_payouts;
CREATE TRIGGER trg_vendor_payouts_guard
  BEFORE INSERT OR UPDATE OR DELETE ON public.vendor_payouts
  FOR EACH ROW EXECUTE FUNCTION public.tz_vendor_payouts_guard();

ALTER TABLE public.vendor_payouts ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.vendor_payouts TO authenticated;

DROP POLICY IF EXISTS "vp_admin_read" ON public.vendor_payouts;
CREATE POLICY "vp_admin_read" ON public.vendor_payouts
  FOR SELECT TO authenticated
  USING (public.tz_is_active_admin());

DROP POLICY IF EXISTS "vp_vendor_read_own" ON public.vendor_payouts;
CREATE POLICY "vp_vendor_read_own" ON public.vendor_payouts
  FOR SELECT TO authenticated
  USING (vendor_user_id IN (SELECT public.tz_my_user_ids()));

DROP POLICY IF EXISTS "vp_admin_manual_write" ON public.vendor_payouts;
CREATE POLICY "vp_admin_manual_write" ON public.vendor_payouts
  FOR ALL TO authenticated
  USING (public.tz_is_active_admin())
  WITH CHECK (public.tz_is_active_admin());


-- ---------------------------------------------------------------------------
-- 4. Vendor commission ledger (immutable earnings snapshot per vendor_order)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.vendor_commission_ledger (
  id                BIGSERIAL PRIMARY KEY,
  vendor_order_id   BIGINT NOT NULL,
  order_id          BIGINT NOT NULL,
  vendor_user_id    BIGINT NOT NULL,
  gross_amount      NUMERIC(12,2) NOT NULL CHECK (gross_amount >= 0),
  commission_rate   NUMERIC(5,2)  NOT NULL CHECK (commission_rate >= 0 AND commission_rate <= 100),
  commission_amount NUMERIC(12,2) NOT NULL CHECK (commission_amount >= 0),
  net_amount        NUMERIC(12,2) NOT NULL CHECK (net_amount >= 0),
  rate_source       TEXT NOT NULL DEFAULT 'platform_default'
                    CHECK (rate_source IN ('platform_default', 'vendor_override')),
  status            TEXT NOT NULL DEFAULT 'earned'
                    CHECK (status IN ('earned', 'reversed')),
  reversal_reason   TEXT,
  payout_id         BIGINT,
  earned_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reversed_at       TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT vcl_unique_vendor_order UNIQUE (vendor_order_id),
  CONSTRAINT vcl_amounts_balance CHECK (commission_amount + net_amount = gross_amount)
);

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                  WHERE conrelid = 'public.vendor_commission_ledger'::regclass
                    AND conname = 'vcl_payout_fk') THEN
    BEGIN
      ALTER TABLE public.vendor_commission_ledger
        ADD CONSTRAINT vcl_payout_fk FOREIGN KEY (payout_id)
        REFERENCES public.vendor_payouts(id) ON DELETE RESTRICT;
    EXCEPTION WHEN others THEN
      RAISE NOTICE 'vcl_payout_fk not added (vendor_payouts.id has no unique key): %', SQLERRM;
    END;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_vcl_vendor     ON public.vendor_commission_ledger (vendor_user_id, status);
CREATE INDEX IF NOT EXISTS idx_vcl_payout     ON public.vendor_commission_ledger (payout_id);
CREATE INDEX IF NOT EXISTS idx_vcl_order      ON public.vendor_commission_ledger (order_id);
CREATE INDEX IF NOT EXISTS idx_vcl_earned_at  ON public.vendor_commission_ledger (earned_at);

ALTER TABLE public.vendor_commission_ledger ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.vendor_commission_ledger FROM anon, authenticated;
GRANT SELECT ON public.vendor_commission_ledger TO authenticated;

DROP POLICY IF EXISTS "vcl_admin_read" ON public.vendor_commission_ledger;
CREATE POLICY "vcl_admin_read" ON public.vendor_commission_ledger
  FOR SELECT TO authenticated
  USING (public.tz_is_active_admin());

DROP POLICY IF EXISTS "vcl_vendor_read_own" ON public.vendor_commission_ledger;
CREATE POLICY "vcl_vendor_read_own" ON public.vendor_commission_ledger
  FOR SELECT TO authenticated
  USING (vendor_user_id IN (SELECT public.tz_my_user_ids()));


-- ---------------------------------------------------------------------------
-- 5. Ledger sync for one order (idempotent)
--    Eligible = master order delivered, payment not failed/refunded, and this
--    vendor's part not cancelled / rejected, with a positive sub_total.
--    * Eligible & no row        -> insert snapshot at the CURRENT rate
--    * Eligible & row reversed  -> reinstate (same snapshot, no recalculation)
--    * Not eligible & earned    -> mark reversed (row kept for audit)
--    An existing earned row is never recalculated => no double deduction.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tz_sync_vendor_ledger(p_order_id BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_os       TEXT;
  v_ps       TEXT;
  v_vo       RECORD;
  v_eligible BOOLEAN;
  v_rate     NUMERIC;
  v_src      TEXT;
  v_default  NUMERIC;
  v_gross    NUMERIC;
  v_comm     NUMERIC;
  v_reason   TEXT;
  v_n        INTEGER;
  v_changed  INTEGER := 0;
BEGIN
  SELECT lower(COALESCE(order_status, '')), lower(COALESCE(payment_status, 'pending'))
    INTO v_os, v_ps
    FROM public.orders
   WHERE id = p_order_id;
  IF NOT FOUND THEN
    RETURN 0;
  END IF;

  v_default := public.tz_vendor_default_commission();

  FOR v_vo IN
    SELECT id, vendor_id, COALESCE(sub_total, 0)::NUMERIC AS sub_total,
           lower(COALESCE(status, '')) AS vs
      FROM public.vendor_orders
     WHERE order_id = p_order_id
  LOOP
    v_eligible := v_os = 'delivered'
              AND v_ps NOT IN ('failed', 'refunded')
              AND v_vo.vs NOT IN ('cancelled', 'prescription_rejected', 'refunded', 'failed')
              AND v_vo.vendor_id IS NOT NULL
              AND v_vo.sub_total > 0;

    IF v_eligible THEN
      SELECT commission_percent INTO v_rate
        FROM public.vendor_commission_overrides
       WHERE vendor_user_id = v_vo.vendor_id;
      IF FOUND THEN
        v_src := 'vendor_override';
      ELSE
        v_rate := v_default;
        v_src := 'platform_default';
      END IF;
      v_rate  := ROUND(COALESCE(v_rate, 0), 2);
      v_gross := ROUND(v_vo.sub_total, 2);
      v_comm  := ROUND(v_gross * v_rate / 100.0, 2);
      IF v_comm > v_gross THEN v_comm := v_gross; END IF;

      INSERT INTO public.vendor_commission_ledger (
        vendor_order_id, order_id, vendor_user_id, gross_amount,
        commission_rate, commission_amount, net_amount, rate_source
      ) VALUES (
        v_vo.id, p_order_id, v_vo.vendor_id, v_gross,
        v_rate, v_comm, v_gross - v_comm, v_src
      )
      ON CONFLICT (vendor_order_id) DO NOTHING;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_changed := v_changed + v_n;

      UPDATE public.vendor_commission_ledger
         SET status = 'earned', reversal_reason = NULL, reversed_at = NULL, updated_at = NOW()
       WHERE vendor_order_id = v_vo.id
         AND status = 'reversed';
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_changed := v_changed + v_n;
    ELSE
      v_reason := CASE
        WHEN v_ps IN ('failed', 'refunded') THEN 'payment_' || v_ps
        WHEN v_os <> 'delivered'            THEN 'order_' || COALESCE(NULLIF(v_os, ''), 'unknown')
        WHEN v_vo.sub_total <= 0            THEN 'zero_amount'
        ELSE 'vendor_order_' || COALESCE(NULLIF(v_vo.vs, ''), 'unknown')
      END;
      UPDATE public.vendor_commission_ledger
         SET status = 'reversed', reversal_reason = v_reason,
             reversed_at = NOW(), updated_at = NOW()
       WHERE vendor_order_id = v_vo.id
         AND status = 'earned';
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_changed := v_changed + v_n;
    END IF;
  END LOOP;

  RETURN v_changed;
END;
$$;

REVOKE ALL ON FUNCTION public.tz_sync_vendor_ledger(BIGINT) FROM PUBLIC;


-- ---------------------------------------------------------------------------
-- 6. Triggers (AFTER, non-blocking). Existing BEFORE trigger
--    trg_sync_order_financials is untouched.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tz_trg_orders_vendor_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'UPDATE'
     AND NEW.order_status IS NOT DISTINCT FROM OLD.order_status
     AND NEW.payment_status IS NOT DISTINCT FROM OLD.payment_status THEN
    RETURN NULL;
  END IF;
  BEGIN
    PERFORM public.tz_sync_vendor_ledger(NEW.id);
  EXCEPTION WHEN others THEN
    RAISE WARNING 'vendor ledger sync failed for order %: %', NEW.id, SQLERRM;
  END;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_vendor_ledger ON public.orders;
CREATE TRIGGER trg_orders_vendor_ledger
  AFTER INSERT OR UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.tz_trg_orders_vendor_ledger();

CREATE OR REPLACE FUNCTION public.tz_trg_vendor_orders_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'UPDATE'
     AND NEW.status IS NOT DISTINCT FROM OLD.status
     AND NEW.sub_total IS NOT DISTINCT FROM OLD.sub_total
     AND NEW.order_id IS NOT DISTINCT FROM OLD.order_id THEN
    RETURN NULL;
  END IF;
  IF NEW.order_id IS NULL THEN
    RETURN NULL;
  END IF;
  BEGIN
    PERFORM public.tz_sync_vendor_ledger(NEW.order_id);
  EXCEPTION WHEN others THEN
    RAISE WARNING 'vendor ledger sync failed for vendor_order %: %', NEW.id, SQLERRM;
  END;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_vendor_orders_ledger ON public.vendor_orders;
CREATE TRIGGER trg_vendor_orders_ledger
  AFTER INSERT OR UPDATE ON public.vendor_orders
  FOR EACH ROW EXECUTE FUNCTION public.tz_trg_vendor_orders_ledger();


-- ---------------------------------------------------------------------------
-- 7. Small audit helper (admin_audit_log already exists; never fails the caller)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tz_vendor_finance_audit(
  p_target_type TEXT, p_target_id TEXT, p_action TEXT,
  p_old TEXT, p_new TEXT, p_reason TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  BEGIN
    INSERT INTO public.admin_audit_log (target_type, target_id, action, old_value, new_value, reason, admin_email)
    VALUES (p_target_type, p_target_id, p_action, p_old, p_new, p_reason,
            lower(COALESCE(auth.jwt() ->> 'email', '')));
  EXCEPTION WHEN others THEN
    RAISE WARNING 'admin_audit_log insert skipped: %', SQLERRM;
  END;
END;
$$;

REVOKE ALL ON FUNCTION public.tz_vendor_finance_audit(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC;


-- ---------------------------------------------------------------------------
-- 8. Commission configuration RPCs
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_vendor_commission_default(p_percent NUMERIC)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old NUMERIC;
BEGIN
  IF NOT public.tz_is_active_admin() THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;
  IF p_percent IS NULL OR p_percent < 0 OR p_percent > 100 THEN
    RETURN jsonb_build_object('success', false, 'message', 'Commission must be between 0% and 100%.');
  END IF;

  v_old := public.tz_vendor_default_commission();
  INSERT INTO public.app_settings (setting_key, setting_value)
  VALUES ('vendor_commission_percent', ROUND(p_percent, 2)::TEXT)
  ON CONFLICT (setting_key) DO UPDATE SET setting_value = EXCLUDED.setting_value;

  PERFORM public.tz_vendor_finance_audit('platform_settings', 'vendor_commission_percent',
    'update_vendor_commission_default', v_old::TEXT, ROUND(p_percent, 2)::TEXT, NULL);

  RETURN jsonb_build_object('success', true,
    'message', format('Default vendor commission set to %s%%. Applies to orders delivered from now on.', ROUND(p_percent, 2)));
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_set_vendor_commission_override(
  p_vendor_user_id BIGINT, p_percent NUMERIC, p_note TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old NUMERIC;
BEGIN
  IF NOT public.tz_is_active_admin() THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_vendor_user_id AND role = 'vendor') THEN
    RETURN jsonb_build_object('success', false, 'message', 'Vendor not found.');
  END IF;

  SELECT commission_percent INTO v_old
    FROM public.vendor_commission_overrides WHERE vendor_user_id = p_vendor_user_id;

  IF p_percent IS NULL THEN
    DELETE FROM public.vendor_commission_overrides WHERE vendor_user_id = p_vendor_user_id;
    PERFORM public.tz_vendor_finance_audit('vendor', p_vendor_user_id::TEXT,
      'clear_vendor_commission_override', v_old::TEXT, 'platform_default', p_note);
    RETURN jsonb_build_object('success', true, 'message', 'Vendor now uses the platform default rate.');
  END IF;

  IF p_percent < 0 OR p_percent > 100 THEN
    RETURN jsonb_build_object('success', false, 'message', 'Commission must be between 0% and 100%.');
  END IF;

  INSERT INTO public.vendor_commission_overrides (vendor_user_id, commission_percent, note, updated_by_email, updated_at)
  VALUES (p_vendor_user_id, ROUND(p_percent, 2), NULLIF(btrim(COALESCE(p_note, '')), ''),
          lower(COALESCE(auth.jwt() ->> 'email', '')), NOW())
  ON CONFLICT (vendor_user_id) DO UPDATE
    SET commission_percent = EXCLUDED.commission_percent,
        note = EXCLUDED.note,
        updated_by_email = EXCLUDED.updated_by_email,
        updated_at = NOW();

  PERFORM public.tz_vendor_finance_audit('vendor', p_vendor_user_id::TEXT,
    'set_vendor_commission_override', v_old::TEXT, ROUND(p_percent, 2)::TEXT, p_note);

  RETURN jsonb_build_object('success', true,
    'message', format('Vendor commission set to %s%% for orders delivered from now on.', ROUND(p_percent, 2)));
END;
$$;

-- Vendor (or admin) reads the rate that applies to the signed-in vendor.
CREATE OR REPLACE FUNCTION public.get_my_vendor_commission()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_id   BIGINT;
  v_rate NUMERIC;
BEGIN
  SELECT u.id INTO v_id
    FROM public.users u
   WHERE lower(u.email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
     AND u.role = 'vendor'
   ORDER BY u.id
   LIMIT 1;
  IF v_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Vendor account not found.');
  END IF;
  SELECT commission_percent INTO v_rate FROM public.vendor_commission_overrides WHERE vendor_user_id = v_id;
  IF FOUND THEN
    RETURN jsonb_build_object('success', true, 'rate', v_rate, 'source', 'vendor_override');
  END IF;
  RETURN jsonb_build_object('success', true, 'rate', public.tz_vendor_default_commission(), 'source', 'platform_default');
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_get_vendor_commission_config()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.tz_is_active_admin() THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;
  RETURN jsonb_build_object(
    'success', true,
    'default_percent', public.tz_vendor_default_commission(),
    'overrides', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
               'vendor_user_id', o.vendor_user_id,
               'commission_percent', o.commission_percent,
               'note', o.note,
               'updated_by_email', o.updated_by_email,
               'updated_at', o.updated_at) ORDER BY o.vendor_user_id)
        FROM public.vendor_commission_overrides o), '[]'::jsonb)
  );
END;
$$;


-- ---------------------------------------------------------------------------
-- 9. Reconcile / backfill (admin). Creates ledger rows for delivered orders
--    that have none yet, at the CURRENT rate, and reverses void ones.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_reconcile_vendor_ledger()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_oid     BIGINT;
  v_orders  INTEGER := 0;
  v_changed INTEGER := 0;
  v_before  BIGINT;
  v_after   BIGINT;
BEGIN
  IF NOT public.tz_is_active_admin() THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;

  SELECT COUNT(*) INTO v_before FROM public.vendor_commission_ledger;

  FOR v_oid IN
    SELECT DISTINCT o.id
      FROM public.orders o
      JOIN public.vendor_orders vo ON vo.order_id = o.id
     WHERE lower(COALESCE(o.order_status, '')) IN ('delivered', 'cancelled', 'refunded', 'failed', 'payment_failed')
        OR lower(COALESCE(o.payment_status, '')) IN ('failed', 'refunded')
        OR o.id IN (SELECT order_id FROM public.vendor_commission_ledger)
  LOOP
    v_changed := v_changed + public.tz_sync_vendor_ledger(v_oid);
    v_orders := v_orders + 1;
  END LOOP;

  SELECT COUNT(*) INTO v_after FROM public.vendor_commission_ledger;

  PERFORM public.tz_vendor_finance_audit('vendor_ledger', 'all', 'reconcile_vendor_ledger',
    v_before::TEXT, v_after::TEXT, format('%s order(s) checked, %s change(s)', v_orders, v_changed));

  RETURN jsonb_build_object(
    'success', true,
    'orders_checked', v_orders,
    'changes', v_changed,
    'new_entries', v_after - v_before,
    'message', format('Checked %s order(s): %s new earning record(s), %s change(s) total.',
                      v_orders, v_after - v_before, v_changed)
  );
END;
$$;


-- ---------------------------------------------------------------------------
-- 10. Payout workflow
--     pending -> processing -> completed            (completed needs a reference)
--     pending | processing -> failed | cancelled    (earnings become payable again)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_create_vendor_payout(
  p_vendor_user_id  BIGINT,
  p_method          TEXT,
  p_note            TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL,
  p_up_to           TIMESTAMPTZ DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id BIGINT;
  v_existing RECORD;
  v_ids      BIGINT[];
  v_gross    NUMERIC := 0;
  v_comm     NUMERIC := 0;
  v_net      NUMERIC := 0;
  v_first    TIMESTAMPTZ;
  v_last     TIMESTAMPTZ;
  v_payout   BIGINT;
  v_method   TEXT := NULLIF(btrim(COALESCE(p_method, '')), '');
  v_key      TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
BEGIN
  SELECT id INTO v_admin_id
    FROM public.users
   WHERE lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
     AND role = 'admin' AND COALESCE(account_status, 'active') = 'active'
   ORDER BY id LIMIT 1;
  IF v_admin_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;
  IF v_method IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Payment method is required.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_vendor_user_id AND role = 'vendor') THEN
    RETURN jsonb_build_object('success', false, 'message', 'Vendor not found.');
  END IF;

  IF v_key IS NOT NULL THEN
    SELECT id, amount INTO v_existing FROM public.vendor_payouts WHERE idempotency_key = v_key;
    IF FOUND THEN
      RETURN jsonb_build_object('success', true, 'duplicate', true, 'payout_id', v_existing.id,
        'amount', v_existing.amount, 'message', 'This payout was already created.');
    END IF;
  END IF;

  -- Lock the vendor's unpaid earnings so two admins can't batch them twice.
  WITH locked AS (
    SELECT id, gross_amount, commission_amount, net_amount, earned_at
      FROM public.vendor_commission_ledger
     WHERE vendor_user_id = p_vendor_user_id
       AND status = 'earned'
       AND payout_id IS NULL
       AND (p_up_to IS NULL OR earned_at <= p_up_to)
     ORDER BY id
     FOR UPDATE
  )
  SELECT array_agg(id ORDER BY id), COALESCE(SUM(gross_amount), 0), COALESCE(SUM(commission_amount), 0),
         COALESCE(SUM(net_amount), 0), MIN(earned_at), MAX(earned_at)
    INTO v_ids, v_gross, v_comm, v_net, v_first, v_last
    FROM locked;

  IF v_ids IS NULL OR array_length(v_ids, 1) IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'This vendor has no unpaid earnings.');
  END IF;
  IF v_net <= 0 THEN
    RETURN jsonb_build_object('success', false, 'message', 'Payable amount is zero.');
  END IF;

  INSERT INTO public.vendor_payouts (
    vendor_user_id, amount, method, note, recorded_by, created_at,
    status, source, gross_amount, commission_amount, entry_count,
    period_start, period_end, ledger_entry_ids, idempotency_key, updated_by, updated_at
  ) VALUES (
    p_vendor_user_id, v_net, v_method, NULLIF(btrim(COALESCE(p_note, '')), ''), v_admin_id, NOW(),
    'pending', 'ledger', v_gross, v_comm, array_length(v_ids, 1),
    v_first, v_last, v_ids, v_key, v_admin_id, NOW()
  ) RETURNING id INTO v_payout;

  UPDATE public.vendor_commission_ledger
     SET payout_id = v_payout, updated_at = NOW()
   WHERE id = ANY(v_ids);

  PERFORM public.tz_vendor_finance_audit('vendor_payout', v_payout::TEXT, 'create_vendor_payout',
    NULL, jsonb_build_object('vendor_user_id', p_vendor_user_id, 'amount', v_net,
      'entries', array_length(v_ids, 1), 'method', v_method)::TEXT, p_note);

  RETURN jsonb_build_object('success', true, 'duplicate', false, 'payout_id', v_payout,
    'amount', v_net, 'entries', array_length(v_ids, 1),
    'message', format('Payout #%s created for Rs. %s (%s order(s)). Status: pending.',
                      v_payout, v_net, array_length(v_ids, 1)));
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('success', false, 'message', 'This payout was already submitted. Refresh and try again.');
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_update_vendor_payout_status(
  p_payout_id BIGINT,
  p_status    TEXT,
  p_reference TEXT DEFAULT NULL,
  p_note      TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id BIGINT;
  v_p        RECORD;
  v_new      TEXT := lower(btrim(COALESCE(p_status, '')));
  v_ref      TEXT := NULLIF(btrim(COALESCE(p_reference, '')), '');
  v_note     TEXT := NULLIF(btrim(COALESCE(p_note, '')), '');
  v_bad      INTEGER;
  v_sum      NUMERIC;
BEGIN
  SELECT id INTO v_admin_id
    FROM public.users
   WHERE lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
     AND role = 'admin' AND COALESCE(account_status, 'active') = 'active'
   ORDER BY id LIMIT 1;
  IF v_admin_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;

  SELECT * INTO v_p FROM public.vendor_payouts WHERE id = p_payout_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'message', 'Payout not found.');
  END IF;
  IF COALESCE(v_p.source, 'manual') <> 'ledger' THEN
    RETURN jsonb_build_object('success', false, 'message', 'Manual (legacy) payout records cannot be changed here.');
  END IF;
  IF v_new NOT IN ('processing', 'completed', 'failed', 'cancelled') THEN
    RETURN jsonb_build_object('success', false, 'message', 'Invalid payout status.');
  END IF;
  IF v_p.status = v_new THEN
    RETURN jsonb_build_object('success', true, 'message', 'Payout is already ' || v_new || '.');
  END IF;
  IF v_p.status IN ('completed', 'failed', 'cancelled') THEN
    RETURN jsonb_build_object('success', false,
      'message', format('Payout is already %s and cannot be changed.', v_p.status));
  END IF;
  IF v_p.status = 'processing' AND v_new = 'processing' THEN
    RETURN jsonb_build_object('success', true, 'message', 'Payout is already processing.');
  END IF;

  IF v_new = 'completed' THEN
    IF v_ref IS NULL OR length(v_ref) < 3 THEN
      RETURN jsonb_build_object('success', false,
        'message', 'Enter the bank / wallet transaction reference to confirm this payout.');
    END IF;
    SELECT COUNT(*) FILTER (WHERE status <> 'earned'), COALESCE(SUM(net_amount), 0)
      INTO v_bad, v_sum
      FROM public.vendor_commission_ledger
     WHERE payout_id = p_payout_id;
    IF v_bad > 0 THEN
      RETURN jsonb_build_object('success', false,
        'message', format('%s order(s) in this payout were cancelled/refunded after it was created. Cancel this payout and create a new one.', v_bad));
    END IF;
    IF ROUND(v_sum, 2) <> ROUND(v_p.amount, 2) THEN
      RETURN jsonb_build_object('success', false,
        'message', 'Payout amount no longer matches its orders. Cancel and recreate it.');
    END IF;

    UPDATE public.vendor_payouts
       SET status = 'completed', reference = v_ref, completed_at = NOW(),
           processed_at = COALESCE(processed_at, NOW()),
           note = COALESCE(v_note, note), updated_by = v_admin_id, updated_at = NOW()
     WHERE id = p_payout_id;

  ELSIF v_new = 'processing' THEN
    UPDATE public.vendor_payouts
       SET status = 'processing', processed_at = NOW(),
           reference = COALESCE(v_ref, reference),
           note = COALESCE(v_note, note), updated_by = v_admin_id, updated_at = NOW()
     WHERE id = p_payout_id;

  ELSE  -- failed / cancelled: release the earnings so they can be paid again
    IF v_note IS NULL THEN
      RETURN jsonb_build_object('success', false, 'message', 'A reason is required.');
    END IF;
    UPDATE public.vendor_commission_ledger
       SET payout_id = NULL, updated_at = NOW()
     WHERE payout_id = p_payout_id;
    UPDATE public.vendor_payouts
       SET status = v_new, failure_reason = v_note,
           failed_at = CASE WHEN v_new = 'failed' THEN NOW() ELSE failed_at END,
           reference = COALESCE(v_ref, reference),
           updated_by = v_admin_id, updated_at = NOW()
     WHERE id = p_payout_id;
  END IF;

  PERFORM public.tz_vendor_finance_audit('vendor_payout', p_payout_id::TEXT, 'update_vendor_payout_status',
    v_p.status, v_new, COALESCE(v_note, v_ref));

  RETURN jsonb_build_object('success', true, 'message', format('Payout #%s marked %s.', p_payout_id, v_new));
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('success', false,
    'message', 'This transaction reference is already used by another completed payout.');
END;
$$;


-- ---------------------------------------------------------------------------
-- 11. Server-calculated summaries
-- ---------------------------------------------------------------------------
-- Per-vendor totals for the admin (optional date range on earned_at).
CREATE OR REPLACE FUNCTION public.admin_vendor_finance_summary(
  p_from TIMESTAMPTZ DEFAULT NULL,
  p_to   TIMESTAMPTZ DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rows JSONB;
BEGIN
  IF NOT public.tz_is_active_admin() THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;

  WITH l AS (
    SELECT l.*, p.status AS payout_status
      FROM public.vendor_commission_ledger l
      LEFT JOIN public.vendor_payouts p ON p.id = l.payout_id
     WHERE (p_from IS NULL OR l.earned_at >= p_from)
       AND (p_to   IS NULL OR l.earned_at <  p_to)
  ),
  agg AS (
    SELECT vendor_user_id,
      COUNT(*) FILTER (WHERE status = 'earned')                                           AS orders,
      COALESCE(SUM(gross_amount)      FILTER (WHERE status = 'earned'), 0)                AS gross,
      COALESCE(SUM(commission_amount) FILTER (WHERE status = 'earned'), 0)                AS commission,
      COALESCE(SUM(net_amount)        FILTER (WHERE status = 'earned'), 0)                AS net,
      COALESCE(SUM(net_amount) FILTER (WHERE status = 'earned' AND payout_id IS NULL), 0) AS unpaid,
      COALESCE(SUM(net_amount) FILTER (WHERE status = 'earned'
                                         AND payout_status IN ('pending', 'processing')), 0) AS in_process,
      COALESCE(SUM(net_amount) FILTER (WHERE status = 'earned' AND payout_status = 'completed'), 0) AS paid,
      COUNT(*) FILTER (WHERE status = 'reversed')                                         AS reversed_orders,
      COALESCE(SUM(net_amount) FILTER (WHERE status = 'reversed' AND payout_status = 'completed'), 0) AS reversed_after_paid
      FROM l
     GROUP BY vendor_user_id
  ),
  manual AS (
    SELECT vendor_user_id, COALESCE(SUM(amount), 0) AS manual_paid, COUNT(*) AS manual_count
      FROM public.vendor_payouts
     WHERE COALESCE(source, 'manual') = 'manual'
       AND (p_from IS NULL OR created_at >= p_from)
       AND (p_to   IS NULL OR created_at <  p_to)
     GROUP BY vendor_user_id
  ),
  ids AS (
    SELECT vendor_user_id FROM agg
    UNION
    SELECT vendor_user_id FROM manual WHERE vendor_user_id IS NOT NULL
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'vendor_user_id', i.vendor_user_id,
           'vendor_name', u.name,
           'store_name', COALESCE(v.store_name, u.store_name),
           'commission_rate', COALESCE(o.commission_percent, public.tz_vendor_default_commission()),
           'rate_source', CASE WHEN o.vendor_user_id IS NULL THEN 'platform_default' ELSE 'vendor_override' END,
           'orders', COALESCE(a.orders, 0),
           'gross', COALESCE(a.gross, 0),
           'commission', COALESCE(a.commission, 0),
           'net', COALESCE(a.net, 0),
           'unpaid', COALESCE(a.unpaid, 0),
           'in_process', COALESCE(a.in_process, 0),
           'paid', COALESCE(a.paid, 0),
           'reversed_orders', COALESCE(a.reversed_orders, 0),
           'reversed_after_paid', COALESCE(a.reversed_after_paid, 0),
           'manual_paid', COALESCE(m.manual_paid, 0),
           'manual_count', COALESCE(m.manual_count, 0)
         ) ORDER BY COALESCE(a.unpaid, 0) DESC, i.vendor_user_id), '[]'::jsonb)
    INTO v_rows
    FROM ids i
    LEFT JOIN agg a ON a.vendor_user_id = i.vendor_user_id
    LEFT JOIN manual m ON m.vendor_user_id = i.vendor_user_id
    LEFT JOIN public.users u ON u.id = i.vendor_user_id
    LEFT JOIN LATERAL (SELECT store_name FROM public.vendors WHERE user_id = i.vendor_user_id LIMIT 1) v ON TRUE
    LEFT JOIN public.vendor_commission_overrides o ON o.vendor_user_id = i.vendor_user_id;

  RETURN jsonb_build_object('success', true,
    'default_percent', public.tz_vendor_default_commission(),
    'vendors', v_rows);
END;
$$;

-- The signed-in vendor's own totals (+ an estimate for orders still in progress).
CREATE OR REPLACE FUNCTION public.get_my_vendor_finance_summary()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_id    BIGINT;
  v_cfg   JSONB;
  v_rate  NUMERIC;
  v_res   JSONB;
  v_prog  NUMERIC := 0;
  v_progn INTEGER := 0;
BEGIN
  SELECT u.id INTO v_id
    FROM public.users u
   WHERE lower(u.email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
     AND u.role = 'vendor'
     AND COALESCE(u.account_status, 'active') = 'active'
   ORDER BY u.id LIMIT 1;
  IF v_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Vendor account not found.');
  END IF;

  v_cfg := public.get_my_vendor_commission();
  v_rate := COALESCE((v_cfg ->> 'rate')::NUMERIC, 0);

  SELECT COALESCE(SUM(vo.sub_total), 0), COUNT(*)
    INTO v_prog, v_progn
    FROM public.vendor_orders vo
    JOIN public.orders o ON o.id = vo.order_id
   WHERE vo.vendor_id = v_id
     AND lower(COALESCE(o.order_status, '')) NOT IN ('delivered', 'cancelled', 'refunded', 'failed', 'payment_failed')
     AND lower(COALESCE(o.payment_status, 'pending')) NOT IN ('failed', 'refunded')
     AND lower(COALESCE(vo.status, '')) NOT IN ('cancelled', 'prescription_rejected', 'delivered');

  SELECT jsonb_build_object(
      'success', true,
      'vendor_user_id', v_id,
      'commission_rate', v_rate,
      'rate_source', v_cfg ->> 'source',
      'orders',      COUNT(*) FILTER (WHERE l.status = 'earned'),
      'gross',       COALESCE(SUM(l.gross_amount)      FILTER (WHERE l.status = 'earned'), 0),
      'commission',  COALESCE(SUM(l.commission_amount) FILTER (WHERE l.status = 'earned'), 0),
      'net',         COALESCE(SUM(l.net_amount)        FILTER (WHERE l.status = 'earned'), 0),
      'unpaid',      COALESCE(SUM(l.net_amount) FILTER (WHERE l.status = 'earned' AND l.payout_id IS NULL), 0),
      'in_process',  COALESCE(SUM(l.net_amount) FILTER (WHERE l.status = 'earned' AND p.status IN ('pending', 'processing')), 0),
      'paid',        COALESCE(SUM(l.net_amount) FILTER (WHERE l.status = 'earned' AND p.status = 'completed'), 0),
      'reversed_orders', COUNT(*) FILTER (WHERE l.status = 'reversed'),
      'in_progress_gross', ROUND(v_prog, 2),
      'in_progress_orders', v_progn,
      'in_progress_est_net', ROUND(v_prog - ROUND(v_prog * v_rate / 100.0, 2), 2),
      'manual_paid', (SELECT COALESCE(SUM(amount), 0) FROM public.vendor_payouts
                       WHERE vendor_user_id = v_id AND COALESCE(source, 'manual') = 'manual')
    )
    INTO v_res
    FROM public.vendor_commission_ledger l
    LEFT JOIN public.vendor_payouts p ON p.id = l.payout_id
   WHERE l.vendor_user_id = v_id;

  RETURN v_res;
END;
$$;


-- ---------------------------------------------------------------------------
-- 12. Grants
-- ---------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.admin_set_vendor_commission_default(NUMERIC) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_set_vendor_commission_override(BIGINT, NUMERIC, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_vendor_commission() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_get_vendor_commission_config() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_reconcile_vendor_ledger() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_vendor_payout(BIGINT, TEXT, TEXT, TEXT, TIMESTAMPTZ) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_vendor_payout_status(BIGINT, TEXT, TEXT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_vendor_finance_summary(TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_vendor_finance_summary() FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_set_vendor_commission_default(NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_vendor_commission_override(BIGINT, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_vendor_commission() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_get_vendor_commission_config() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reconcile_vendor_ledger() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_vendor_payout(BIGINT, TEXT, TEXT, TEXT, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_vendor_payout_status(BIGINT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_vendor_finance_summary(TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_vendor_finance_summary() TO authenticated;

-- Internal helpers stay server-only.
REVOKE ALL ON FUNCTION public.tz_sync_vendor_ledger(BIGINT) FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.tz_vendor_finance_audit(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.tz_vendor_default_commission() FROM anon, authenticated;

-- Ask PostgREST to pick up the new tables / functions.
NOTIFY pgrst, 'reload schema';

-- ============================================================================
-- After running: open Admin > Finance, set the vendor commission %, then press
-- "Reconcile" once to create earning records for orders delivered before today.
-- ============================================================================
