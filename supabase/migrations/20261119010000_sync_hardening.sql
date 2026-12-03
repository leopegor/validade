-- =============================================================================
-- Sync hardening: updated_at triggers, RBAC tightening, shared app settings
-- =============================================================================

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = timezone('utc'::text, now());
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_users_updated_at ON public.users;
CREATE TRIGGER trg_users_updated_at BEFORE UPDATE ON public.users
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_sectors_updated_at ON public.sectors;
CREATE TRIGGER trg_sectors_updated_at BEFORE UPDATE ON public.sectors
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_products_updated_at ON public.products;
CREATE TRIGGER trg_products_updated_at BEFORE UPDATE ON public.products
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_expiration_records_updated_at ON public.expiration_records;
CREATE TRIGGER trg_expiration_records_updated_at BEFORE UPDATE ON public.expiration_records
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_alert_configurations_updated_at ON public.alert_configurations;
CREATE TRIGGER trg_alert_configurations_updated_at BEFORE UPDATE ON public.alert_configurations
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_notification_settings_updated_at ON public.notification_settings;
CREATE TRIGGER trg_notification_settings_updated_at BEFORE UPDATE ON public.notification_settings
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX IF NOT EXISTS idx_expiration_duplicate_check
    ON public.expiration_records(product_id, sector_id, batch_number, expiration_date);
CREATE INDEX IF NOT EXISTS idx_notification_settings_updated
    ON public.notification_settings(updated_at);
CREATE INDEX IF NOT EXISTS idx_alert_configurations_updated
    ON public.alert_configurations(updated_at);
CREATE INDEX IF NOT EXISTS idx_sectors_updated ON public.sectors(updated_at);

ALTER TABLE public.expiration_records DROP CONSTRAINT IF EXISTS expiration_records_status_check;
ALTER TABLE public.expiration_records ADD CONSTRAINT expiration_records_status_check
    CHECK (status IN ('active', 'closed', 'deleted'));

CREATE TABLE IF NOT EXISTS public.app_configurations (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);
ALTER TABLE public.app_configurations ENABLE ROW LEVEL SECURITY;
DROP TRIGGER IF EXISTS trg_app_configurations_updated_at ON public.app_configurations;
CREATE TRIGGER trg_app_configurations_updated_at BEFORE UPDATE ON public.app_configurations
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.is_active_user()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.users
        WHERE id = auth.uid() AND is_active = true
    );
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.users
        WHERE id = auth.uid() AND role = 'admin' AND is_active = true
    );
$$;

DROP POLICY IF EXISTS "Users can read all active users" ON public.users;
DROP POLICY IF EXISTS "Admins can manage users" ON public.users;
CREATE POLICY "Active users can read users" ON public.users FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Admins can insert users" ON public.users FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "Admins can update users" ON public.users FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "All authenticated users can read sectors" ON public.sectors;
DROP POLICY IF EXISTS "Only admins can insert or update sectors" ON public.sectors;
CREATE POLICY "Active users can read sectors" ON public.sectors FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Admins can insert sectors" ON public.sectors FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "Admins can update sectors" ON public.sectors FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "All authenticated users can read products" ON public.products;
DROP POLICY IF EXISTS "All authenticated users can create or update products" ON public.products;
CREATE POLICY "Active users can read products" ON public.products FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Active users can insert products" ON public.products FOR INSERT TO authenticated
    WITH CHECK (public.is_active_user());
CREATE POLICY "Active users can update products" ON public.products FOR UPDATE TO authenticated
    USING (public.is_active_user()) WITH CHECK (public.is_active_user());

DROP POLICY IF EXISTS "All authenticated users can view expiration records" ON public.expiration_records;
DROP POLICY IF EXISTS "Employees can insert expiration records" ON public.expiration_records;
DROP POLICY IF EXISTS "Employees can update their own records or admins can update any" ON public.expiration_records;
DROP POLICY IF EXISTS "Employees can delete their own records or admins can delete any" ON public.expiration_records;
CREATE POLICY "Active users can view expiration records" ON public.expiration_records FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Users can insert own expiration records" ON public.expiration_records FOR INSERT TO authenticated
    WITH CHECK (public.is_active_user() AND (auth.uid() = user_id OR public.is_admin()));
CREATE POLICY "Users can update own expiration records" ON public.expiration_records FOR UPDATE TO authenticated
    USING (public.is_active_user() AND (auth.uid() = user_id OR public.is_admin()))
    WITH CHECK (public.is_active_user() AND (auth.uid() = user_id OR public.is_admin()));
CREATE POLICY "Users can soft delete own expiration records" ON public.expiration_records FOR DELETE TO authenticated
    USING (public.is_active_user() AND (auth.uid() = user_id OR public.is_admin()));

DROP POLICY IF EXISTS "All authenticated users can view alert configs" ON public.alert_configurations;
DROP POLICY IF EXISTS "Only admins can edit alert configs" ON public.alert_configurations;
CREATE POLICY "Active users can view alert configs" ON public.alert_configurations FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Admins can insert alert configs" ON public.alert_configurations FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "Admins can update alert configs" ON public.alert_configurations FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "Admins can delete alert configs" ON public.alert_configurations FOR DELETE TO authenticated
    USING (public.is_admin());

DROP POLICY IF EXISTS "Users can view and edit their own notification settings" ON public.notification_settings;
CREATE POLICY "Users can view own notification settings" ON public.notification_settings FOR SELECT TO authenticated
    USING (public.is_active_user() AND auth.uid() = user_id);
CREATE POLICY "Users can insert own notification settings" ON public.notification_settings FOR INSERT TO authenticated
    WITH CHECK (public.is_active_user() AND auth.uid() = user_id);
CREATE POLICY "Users can update own notification settings" ON public.notification_settings FOR UPDATE TO authenticated
    USING (public.is_active_user() AND auth.uid() = user_id)
    WITH CHECK (public.is_active_user() AND auth.uid() = user_id);

CREATE POLICY "Active users can read app configurations" ON public.app_configurations FOR SELECT TO authenticated
    USING (public.is_active_user());
CREATE POLICY "Admins can manage app configurations" ON public.app_configurations FOR ALL TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());

INSERT INTO public.app_configurations (key, value)
VALUES ('notification_frequency', 'band_entry'), ('digest_preferred_hour', '08:00')
ON CONFLICT (key) DO NOTHING;
