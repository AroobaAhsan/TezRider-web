-- =============================================================================
-- Realtime for vendor commission & payouts
-- Admin changes (payout created / processing / paid, commission % changed)
-- appear instantly on the vendor's Payment & Earnings screen in the mobile app
-- AND the web portal, and on Admin > Finance in other open admin sessions.
--
-- Run once in Supabase -> SQL Editor. Safe to re-run.
-- (Without this the screens still refresh on their own every ~45 seconds.)
-- RLS still applies: a vendor only receives events for their own rows.
-- =============================================================================
DO $$
DECLARE
  t TEXT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    CREATE PUBLICATION supabase_realtime;
  END IF;

  FOREACH t IN ARRAY ARRAY['vendor_payouts', 'vendor_commission_ledger',
                           'vendor_commission_overrides', 'app_settings']
  LOOP
    IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE n.nspname = 'public' AND c.relname = t AND c.relkind = 'r')
       AND NOT EXISTS (SELECT 1 FROM pg_publication_tables
                        WHERE pubname = 'supabase_realtime'
                          AND schemaname = 'public' AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
      RAISE NOTICE 'Realtime enabled for %', t;
    END IF;
  END LOOP;
END $$;
