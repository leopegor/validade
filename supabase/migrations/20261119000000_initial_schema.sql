-- =============================================================================
-- Migration: Initial Schema for Supermarket Expiry Monitor
-- Database: PostgreSQL 15+ (Supabase)
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. ENUMS & DOMAINS
DO $$ BEGIN
    CREATE TYPE user_role AS ENUM ('admin', 'employee');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE urgency_level AS ENUM ('normal', 'near', 'warning', 'critical', 'expired');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- 2. USERS (Profile synchronized with auth.users)
CREATE TABLE IF NOT EXISTS public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    role user_role NOT NULL DEFAULT 'employee',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 3. SECTORS
CREATE TABLE IF NOT EXISTS public.sectors (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    description TEXT,
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 4. PRODUCTS
CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    gtin TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    brand TEXT,
    category TEXT,
    description TEXT,
    unit TEXT NOT NULL DEFAULT 'UN',
    net_content TEXT,
    primary_sector_id UUID REFERENCES public.sectors(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    source TEXT NOT NULL DEFAULT 'manual',
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 5. EXPIRATION RECORDS
CREATE TABLE IF NOT EXISTS public.expiration_records (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    sector_id UUID NOT NULL REFERENCES public.sectors(id) ON DELETE RESTRICT,
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
    batch_number TEXT,
    quantity NUMERIC(10,2) NOT NULL,
    is_approximate_qty BOOLEAN NOT NULL DEFAULT false,
    expiration_date DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'active',
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 6. ALERT CONFIGURATIONS
CREATE TABLE IF NOT EXISTS public.alert_configurations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    days_threshold INTEGER NOT NULL,
    urgency_level urgency_level NOT NULL,
    color_hex TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 7. NOTIFICATION SETTINGS
CREATE TABLE IF NOT EXISTS public.notification_settings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID UNIQUE NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    push_enabled BOOLEAN NOT NULL DEFAULT true,
    daily_digest BOOLEAN NOT NULL DEFAULT true,
    preferred_hour TEXT NOT NULL DEFAULT '08:00',
    notify_on_critical BOOLEAN NOT NULL DEFAULT true,
    notify_on_warning BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- =============================================================================
-- INDEXES FOR HIGH QUERY PERFORMANCE
-- =============================================================================
CREATE INDEX IF NOT EXISTS idx_products_gtin ON public.products(gtin);
CREATE INDEX IF NOT EXISTS idx_products_sector ON public.products(primary_sector_id);
CREATE INDEX IF NOT EXISTS idx_expiration_records_date ON public.expiration_records(expiration_date);
CREATE INDEX IF NOT EXISTS idx_expiration_records_product ON public.expiration_records(product_id);
CREATE INDEX IF NOT EXISTS idx_expiration_records_sector ON public.expiration_records(sector_id);
CREATE INDEX IF NOT EXISTS idx_expiration_records_user ON public.expiration_records(user_id);
CREATE INDEX IF NOT EXISTS idx_expiration_records_updated ON public.expiration_records(updated_at);
CREATE INDEX IF NOT EXISTS idx_products_updated ON public.products(updated_at);

-- =============================================================================
-- SEED INITIAL DATA
-- =============================================================================
INSERT INTO public.sectors (id, name, description, display_order, is_active)
VALUES
    ('10000000-0000-0000-0000-000000000001', 'Laticínios', 'Leites, queijos, iogurtes e derivados', 1, true),
    ('10000000-0000-0000-0000-000000000002', 'Mercearia', 'Alimentos secos, grãos, massas e enlatados', 2, true),
    ('10000000-0000-0000-0000-000000000003', 'Padaria & Confeitaria', 'Pães frescos, bolos e massas prontas', 3, true),
    ('10000000-0000-0000-0000-000000000004', 'Açougue & Carnes', 'Carnes bovinas, suínas e aves', 4, true),
    ('10000000-0000-0000-0000-000000000005', 'Hortifrúti', 'Frutas, legumes e verduras', 5, true),
    ('10000000-0000-0000-0000-000000000006', 'Bebidas', 'Sucos, refrigerantes, águas e alcoólicos', 6, true),
    ('10000000-0000-0000-0000-000000000007', 'Congelados', 'Pratos prontos, sorvetes e polpas', 7, true),
    ('10000000-0000-0000-0000-000000000008', 'Higiene & Limpeza', 'Produtos de limpeza e higiene pessoal', 8, true),
    ('10000000-0000-0000-0000-000000000009', 'Perfumaria', 'Cosméticos e cuidados corporais', 9, true),
    ('10000000-0000-0000-0000-000000000010', 'Outros', 'Artigos gerais e bazar', 10, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.alert_configurations (id, name, days_threshold, urgency_level, color_hex, is_active)
VALUES
    ('20000000-0000-0000-0000-000000000001', 'Atenção 30 dias', 30, 'near', '#3B82F6', true),
    ('20000000-0000-0000-0000-000000000002', 'Alerta 15 dias', 15, 'warning', '#F59E0B', true),
    ('20000000-0000-0000-0000-000000000003', 'Crítico 7 dias', 7, 'warning', '#F97316', true),
    ('20000000-0000-0000-0000-000000000004', 'Urgente 3 dias', 3, 'critical', '#EF4444', true),
    ('20000000-0000-0000-0000-000000000005', 'Vence Hoje', 0, 'critical', '#DC2626', true)
ON CONFLICT (id) DO NOTHING;

-- =============================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- =============================================================================
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sectors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expiration_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.alert_configurations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_settings ENABLE ROW LEVEL SECURITY;

-- Helper function to check if current authenticated user is an admin
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.users
        WHERE id = auth.uid() AND role = 'admin' AND is_active = true
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- USERS POLICIES
CREATE POLICY "Users can read all active users"
    ON public.users FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Admins can manage users"
    ON public.users FOR ALL
    TO authenticated
    USING (public.is_admin());

-- SECTORS POLICIES
CREATE POLICY "All authenticated users can read sectors"
    ON public.sectors FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Only admins can insert or update sectors"
    ON public.sectors FOR ALL
    TO authenticated
    USING (public.is_admin());

-- PRODUCTS POLICIES
CREATE POLICY "All authenticated users can read products"
    ON public.products FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "All authenticated users can create or update products"
    ON public.products FOR ALL
    TO authenticated
    USING (true);

-- EXPIRATION RECORDS POLICIES
CREATE POLICY "All authenticated users can view expiration records"
    ON public.expiration_records FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Employees can insert expiration records"
    ON public.expiration_records FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id OR public.is_admin());

CREATE POLICY "Employees can update their own records or admins can update any"
    ON public.expiration_records FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id OR public.is_admin());

CREATE POLICY "Employees can delete their own records or admins can delete any"
    ON public.expiration_records FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id OR public.is_admin());

-- ALERT CONFIGURATIONS POLICIES
CREATE POLICY "All authenticated users can view alert configs"
    ON public.alert_configurations FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Only admins can edit alert configs"
    ON public.alert_configurations FOR ALL
    TO authenticated
    USING (public.is_admin());

-- NOTIFICATION SETTINGS POLICIES
CREATE POLICY "Users can view and edit their own notification settings"
    ON public.notification_settings FOR ALL
    TO authenticated
    USING (auth.uid() = user_id);
