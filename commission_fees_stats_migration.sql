-- ============================================================================
-- TezRider: Dynamic Statistics, Automatic Commission & Submission Fee Migration
-- Safe & idempotent: can be executed multiple times without data loss.
-- Preserves all existing tables, columns, workflows, and RLS rules.
-- ============================================================================

-- 1. Ensure app_settings unique key constraint & seed default fee settings
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.app_settings'::regclass
      AND conname = 'app_settings_setting_key_key'
  ) THEN
    BEGIN
      ALTER TABLE public.app_settings ADD CONSTRAINT app_settings_setting_key_key UNIQUE (setting_key);
    EXCEPTION WHEN duplicate_table OR others THEN NULL;
    END;
  END IF;
END $$;

INSERT INTO public.app_settings (setting_key, setting_value)
SELECT k, v
FROM (VALUES
  ('company_commission_percent', '10'),
  ('rider_share_percent', '90'),
  ('submission_fee_mode', 'percentage'),
  ('submission_fee_value', '2')
) AS defaults(k, v)
WHERE NOT EXISTS (
  SELECT 1 FROM public.app_settings a WHERE a.setting_key = defaults.k
);

-- Allow authenticated users to read non-secret platform fee settings cleanly
ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "authenticated_read_fee_settings" ON public.app_settings;
CREATE POLICY "authenticated_read_fee_settings" ON public.app_settings
  FOR SELECT TO authenticated
  USING (
    setting_key IN (
      'company_commission_percent',
      'rider_share_percent',
      'submission_fee_mode',
      'submission_fee_value',
      'email_notifications_enabled'
    )
  );

DROP POLICY IF EXISTS "admin_manage_fee_settings" ON public.app_settings;
CREATE POLICY "admin_manage_fee_settings" ON public.app_settings
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE lower(u.email) = lower(auth.jwt() ->> 'email')
        AND u.role = 'admin'
        AND COALESCE(u.account_status, 'active') = 'active'
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE lower(u.email) = lower(auth.jwt() ->> 'email')
        AND u.role = 'admin'
        AND COALESCE(u.account_status, 'active') = 'active'
    )
  );

-- 2. Extend public.orders with backward-compatible financial & commission columns
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS subtotal_amount NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS delivery_fee NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS submission_fee NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS submission_fee_type TEXT NOT NULL DEFAULT 'percentage';
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS submission_fee_rate NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS coupon_discount NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS company_commission NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS rider_earning NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS commission_rate_company NUMERIC(6,2) NOT NULL DEFAULT 10;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS commission_rate_rider NUMERIC(6,2) NOT NULL DEFAULT 90;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS commission_status TEXT NOT NULL DEFAULT 'pending';
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS commission_calculated_at TIMESTAMPTZ;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_status TEXT NOT NULL DEFAULT 'pending';

CREATE INDEX IF NOT EXISTS idx_orders_financial_status
  ON public.orders (order_status, payment_status, commission_status);

-- 3. Secure helper to read current fee configuration
CREATE OR REPLACE FUNCTION public.get_platform_fee_config()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_company NUMERIC := 10;
  v_rider   NUMERIC := 90;
  v_mode    TEXT := 'percentage';
  v_fee_val NUMERIC := 2;
BEGIN
  SELECT COALESCE(NULLIF(setting_value, '')::NUMERIC, 10)
    INTO v_company
    FROM public.app_settings
   WHERE setting_key = 'company_commission_percent'
   LIMIT 1;

  SELECT COALESCE(NULLIF(setting_value, '')::NUMERIC, 90)
    INTO v_rider
    FROM public.app_settings
   WHERE setting_key = 'rider_share_percent'
   LIMIT 1;

  SELECT COALESCE(NULLIF(setting_value, ''), 'percentage')
    INTO v_mode
    FROM public.app_settings
   WHERE setting_key = 'submission_fee_mode'
   LIMIT 1;

  SELECT COALESCE(NULLIF(setting_value, '')::NUMERIC, 2)
    INTO v_fee_val
    FROM public.app_settings
   WHERE setting_key = 'submission_fee_value'
   LIMIT 1;

  IF v_company < 0 OR v_company > 100 THEN v_company := 10; END IF;
  v_rider := ROUND((100 - v_company)::NUMERIC, 2);
  IF v_mode NOT IN ('percentage', 'fixed') THEN v_mode := 'percentage'; END IF;
  IF v_fee_val < 0 THEN v_fee_val := 0; END IF;

  RETURN jsonb_build_object(
    'company_commission_percent', v_company,
    'rider_share_percent', v_rider,
    'submission_fee_mode', v_mode,
    'submission_fee_value', v_fee_val
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_platform_fee_config() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_platform_fee_config() TO authenticated;

-- 4. Admin-only configuration update RPC with validation & audit trail
CREATE OR REPLACE FUNCTION public.admin_update_fee_config(
  p_company_percent NUMERIC,
  p_rider_percent NUMERIC,
  p_submission_mode TEXT,
  p_submission_value NUMERIC
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_email TEXT := lower(COALESCE(auth.jwt() ->> 'email', ''));
  v_admin_id BIGINT;
  v_mode TEXT := lower(trim(COALESCE(p_submission_mode, 'percentage')));
BEGIN
  SELECT id INTO v_admin_id
    FROM public.users
   WHERE lower(email) = v_email
     AND role = 'admin'
     AND COALESCE(account_status, 'active') = 'active'
   LIMIT 1;

  IF v_admin_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;

  IF p_company_percent < 0 OR p_company_percent > 100
     OR p_rider_percent < 0 OR p_rider_percent > 100
     OR ABS((p_company_percent + p_rider_percent) - 100) > 0.01 THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Company commission + Rider share must equal 100%.'
    );
  END IF;

  IF v_mode NOT IN ('percentage', 'fixed') THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Submission fee mode must be percentage or fixed.'
    );
  END IF;

  IF p_submission_value < 0 OR (v_mode = 'percentage' AND p_submission_value > 100) THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Invalid submission fee value.'
    );
  END IF;

  INSERT INTO public.app_settings (setting_key, setting_value)
  VALUES
    ('company_commission_percent', ROUND(p_company_percent, 2)::TEXT),
    ('rider_share_percent', ROUND(p_rider_percent, 2)::TEXT),
    ('submission_fee_mode', v_mode),
    ('submission_fee_value', ROUND(p_submission_value, 2)::TEXT)
  ON CONFLICT (setting_key) DO UPDATE SET setting_value = EXCLUDED.setting_value;

  BEGIN
    INSERT INTO public.admin_audit_log (target_type, target_id, action, new_value, admin_email)
    VALUES (
      'platform_settings',
      'fee_config',
      'update_commission_and_fees',
      jsonb_build_object(
        'company_commission_percent', ROUND(p_company_percent, 2),
        'rider_share_percent', ROUND(p_rider_percent, 2),
        'submission_fee_mode', v_mode,
        'submission_fee_value', ROUND(p_submission_value, 2)
      )::TEXT,
      v_email
    );
  EXCEPTION WHEN undefined_table THEN NULL;
  END;

  RETURN jsonb_build_object('success', true, 'message', 'Commission and fee configuration updated.');
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_fee_config(NUMERIC, NUMERIC, TEXT, NUMERIC) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_update_fee_config(NUMERIC, NUMERIC, TEXT, NUMERIC) TO authenticated;

-- 5. Automatic & Idempotent Trigger for Order Commission, Rider Share & Edge-Cases
CREATE OR REPLACE FUNCTION public.sync_order_financials()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_cfg JSONB := public.get_platform_fee_config();
  v_company_pct NUMERIC := COALESCE((v_cfg ->> 'company_commission_percent')::NUMERIC, 10);
  v_rider_pct   NUMERIC := COALESCE((v_cfg ->> 'rider_share_percent')::NUMERIC, 90);
  v_fee_mode    TEXT    := COALESCE(v_cfg ->> 'submission_fee_mode', 'percentage');
  v_fee_val     NUMERIC := COALESCE((v_cfg ->> 'submission_fee_value')::NUMERIC, 0);
  v_delivery    NUMERIC := 0;
  v_status      TEXT    := lower(COALESCE(NEW.order_status, 'placed'));
  v_pay         TEXT    := lower(COALESCE(NEW.payment_status, 'pending'));
  v_sub         NUMERIC := 0;
  v_calc_fee    NUMERIC := 0;
BEGIN
  -- Keep delivery_fee and fare synchronized
  v_delivery := COALESCE(NULLIF(NEW.fare, 0), NULLIF(NEW.delivery_fee, 0), 0);
  IF COALESCE(NEW.delivery_fee, 0) = 0 AND v_delivery > 0 THEN
    NEW.delivery_fee := v_delivery;
  END IF;
  IF COALESCE(NEW.fare, 0) = 0 AND v_delivery > 0 THEN
    NEW.fare := v_delivery;
  END IF;

  -- Server-side submission fee enforcement on INSERT (never duplicates)
  IF TG_OP = 'INSERT' THEN
    v_sub := GREATEST(COALESCE(NEW.subtotal_amount, 0), 0);
    IF v_sub > 0 AND COALESCE(NEW.submission_fee, 0) = 0 AND v_fee_val > 0 THEN
      IF v_fee_mode = 'fixed' THEN
        v_calc_fee := ROUND(v_fee_val, 2);
      ELSE
        v_calc_fee := ROUND((v_sub * v_fee_val / 100.0), 2);
      END IF;
      NEW.submission_fee := v_calc_fee;
      NEW.submission_fee_type := v_fee_mode;
      NEW.submission_fee_rate := v_fee_val;
    END IF;
    IF COALESCE(NEW.commission_rate_company, 0) = 0 AND COALESCE(NEW.commission_rate_rider, 0) = 0 THEN
      NEW.commission_rate_company := v_company_pct;
      NEW.commission_rate_rider := v_rider_pct;
    END IF;
  END IF;

  -- Void / reset payouts on cancelled, refunded, or failed-payment orders
  IF v_status IN ('cancelled', 'refunded', 'failed', 'payment_failed')
     OR v_pay IN ('failed', 'refunded') THEN
    NEW.company_commission := 0;
    NEW.rider_earning := 0;
    NEW.commission_calculated_at := NULL;
    IF v_status = 'refunded' OR v_pay = 'refunded' THEN
      NEW.commission_status := 'refunded';
      NEW.payment_status := 'refunded';
    ELSIF v_status IN ('failed', 'payment_failed') OR v_pay = 'failed' THEN
      NEW.commission_status := 'failed';
      NEW.payment_status := 'failed';
    ELSE
      NEW.commission_status := 'voided';
    END IF;
    RETURN NEW;
  END IF;

  -- Eligible completed delivery: calculate commission ONCE (idempotent guard)
  IF v_status = 'delivered' THEN
    IF COALESCE(NEW.commission_status, 'pending') <> 'calculated'
       OR NEW.commission_calculated_at IS NULL THEN
      NEW.commission_rate_company := v_company_pct;
      NEW.commission_rate_rider := v_rider_pct;
      NEW.company_commission := ROUND((v_delivery * v_company_pct / 100.0), 2);
      NEW.rider_earning := ROUND((v_delivery - NEW.company_commission), 2);
      NEW.commission_status := 'calculated';
      NEW.commission_calculated_at := NOW();
    END IF;
    IF v_pay = 'pending' THEN
      NEW.payment_status := 'paid';
    END IF;
  ELSE
    -- Still in progress / placed / accepted / on_the_way
    IF COALESCE(NEW.commission_status, '') NOT IN ('pending', 'calculated') THEN
      NEW.commission_status := 'pending';
    END IF;
  END IF;

  -- Keep vendor_orders.status synchronized with master orders.order_status (bypasses rider RLS limits)
  IF TG_OP = 'UPDATE' AND v_status IN ('accepted', 'on_the_way', 'delivered', 'cancelled') THEN
    BEGIN
      UPDATE public.vendor_orders
         SET status = v_status
       WHERE order_id = NEW.id
         AND lower(COALESCE(status, '')) NOT IN ('delivered', 'cancelled', 'prescription_rejected')
         AND lower(COALESCE(status, '')) <> v_status;
    EXCEPTION WHEN undefined_table THEN NULL;
    END;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_order_financials ON public.orders;
CREATE TRIGGER trg_sync_order_financials
  BEFORE INSERT OR UPDATE ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_order_financials();

-- 6. Admin backfill / idempotent sync RPC for existing orders
CREATE OR REPLACE FUNCTION public.recalculate_eligible_order_commissions()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_email TEXT := lower(COALESCE(auth.jwt() ->> 'email', ''));
  v_is_admin BOOLEAN := false;
  v_updated INT := 0;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM public.users
     WHERE lower(email) = v_email
       AND role = 'admin'
       AND COALESCE(account_status, 'active') = 'active'
  ) INTO v_is_admin;

  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'message', 'Admin authentication required.');
  END IF;

  -- Re-touch only rows not yet finalized so the BEFORE UPDATE trigger populates them once
  UPDATE public.orders
     SET fare = COALESCE(fare, delivery_fee, 0)
   WHERE (lower(order_status) = 'delivered' AND COALESCE(commission_status, 'pending') <> 'calculated')
      OR (lower(order_status) IN ('cancelled', 'refunded', 'failed', 'payment_failed')
          AND COALESCE(commission_status, 'pending') NOT IN ('voided', 'refunded', 'failed'));

  GET DIAGNOSTICS v_updated = ROW_COUNT;

  -- Backfill stale vendor_orders rows whose master order is already delivered or cancelled
  BEGIN
    UPDATE public.vendor_orders vo
       SET status = CASE
                      WHEN lower(o.order_status) = 'delivered' THEN 'delivered'
                      ELSE 'cancelled'
                    END
      FROM public.orders o
     WHERE vo.order_id = o.id
       AND lower(COALESCE(o.order_status, '')) IN ('delivered', 'cancelled', 'refunded', 'failed', 'payment_failed')
       AND lower(COALESCE(vo.status, '')) NOT IN ('delivered', 'cancelled', 'prescription_rejected');
  EXCEPTION WHEN undefined_table THEN NULL;
  END;
  RETURN jsonb_build_object(
    'success', true,
    'updated_count', v_updated,
    'message', format('Synchronized %s eligible order(s).', v_updated)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.recalculate_eligible_order_commissions() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.recalculate_eligible_order_commissions() TO authenticated;

-- 7. Public aggregate-only landing statistics RPC (no PII exposed)
CREATE OR REPLACE FUNCTION public.get_public_landing_stats()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_monthly_deliveries BIGINT := 0;
  v_total_eligible     BIGINT := 0;
  v_delivered_count    BIGINT := 0;
  v_fulfillment_rate   NUMERIC := NULL;
  v_avg_minutes        NUMERIC := NULL;
  v_partner_stores     BIGINT := 0;
  v_food_stores        BIGINT := 0;
  v_active_riders      BIGINT := 0;
  v_has_delivered_at   BOOLEAN := false;
BEGIN
  SELECT COUNT(*)
    INTO v_monthly_deliveries
    FROM public.orders
   WHERE created_at >= NOW() - INTERVAL '30 days'
     AND lower(COALESCE(order_status, '')) NOT IN ('cancelled', 'refunded', 'failed', 'payment_failed');

  SELECT COUNT(*) FILTER (WHERE lower(COALESCE(order_status, '')) NOT IN ('cancelled', 'refunded', 'failed', 'payment_failed')),
         COUNT(*) FILTER (WHERE lower(COALESCE(order_status, '')) = 'delivered')
    INTO v_total_eligible, v_delivered_count
    FROM public.orders;

  IF v_total_eligible > 0 THEN
    v_fulfillment_rate := ROUND((v_delivered_count::NUMERIC / v_total_eligible::NUMERIC) * 100.0, 1);
  END IF;

  SELECT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'orders'
       AND column_name = 'delivered_at'
  ) INTO v_has_delivered_at;

  IF v_has_delivered_at THEN
    EXECUTE $q$
      SELECT ROUND(AVG(EXTRACT(EPOCH FROM (delivered_at - created_at)) / 60.0))
        FROM public.orders
       WHERE lower(COALESCE(order_status, '')) = 'delivered'
         AND delivered_at IS NOT NULL
         AND created_at IS NOT NULL
         AND delivered_at > created_at
         AND EXTRACT(EPOCH FROM (delivered_at - created_at)) BETWEEN 60 AND 18000
    $q$ INTO v_avg_minutes;
  END IF;

  SELECT COUNT(*)
    INTO v_partner_stores
    FROM public.vendors
   WHERE COALESCE(is_active, true) = true;

  SELECT COUNT(DISTINCT vendor_id)
    INTO v_food_stores
    FROM public.products
   WHERE lower(COALESCE(category, '')) LIKE '%food%';

  SELECT COUNT(*)
    INTO v_active_riders
    FROM public.riders
   WHERE COALESCE(is_online, false) = true;

  RETURN jsonb_build_object(
    'monthly_deliveries', v_monthly_deliveries,
    'delivered_count', v_delivered_count,
    'fulfillment_rate', v_fulfillment_rate,
    'avg_delivery_minutes', v_avg_minutes,
    'partner_stores', v_partner_stores,
    'food_stores', v_food_stores,
    'active_riders', v_active_riders
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_landing_stats() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_landing_stats() TO anon, authenticated;
