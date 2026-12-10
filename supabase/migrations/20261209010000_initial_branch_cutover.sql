BEGIN;

-- Normalize installations created from the original single-company migrations.
-- The deployed company-scoped schema already has these columns and skips this block.
DO $legacy$
DECLARE
    legacy_company uuid;
    table_name text;
BEGIN
    IF to_regclass('public.companies') IS NOT NULL THEN RETURN; END IF;

    CREATE TABLE public.companies (
        id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 120),
        code text NOT NULL UNIQUE CHECK (code ~ '^[a-z0-9][a-z0-9-]{1,34}[a-z0-9]$')
    );
    ALTER TABLE public.companies ENABLE ROW LEVEL SECURITY;
    INSERT INTO public.companies(name, code) VALUES ('Instalação anterior', 'legado')
        RETURNING id INTO legacy_company;

    FOREACH table_name IN ARRAY ARRAY[
        'users', 'sectors', 'products', 'expiration_records',
        'alert_configurations', 'notification_settings', 'app_configurations'
    ] LOOP
        EXECUTE format('ALTER TABLE public.%I ADD COLUMN company_id uuid REFERENCES public.companies(id)', table_name);
        EXECUTE format('UPDATE public.%I SET company_id = $1', table_name) USING legacy_company;
        EXECUTE format('ALTER TABLE public.%I ALTER COLUMN company_id SET NOT NULL', table_name);
    END LOOP;
    ALTER TABLE public.products DROP CONSTRAINT products_gtin_key;
    ALTER TABLE public.app_configurations DROP CONSTRAINT app_configurations_pkey,
        ADD PRIMARY KEY (company_id, key);
END;
$legacy$;

LOCK TABLE public.companies, public.users, public.sectors, public.products,
    public.expiration_records, public.alert_configurations,
    public.notification_settings, public.app_configurations IN ACCESS EXCLUSIVE MODE;

CREATE TABLE public.branches (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    company_id uuid NOT NULL REFERENCES public.companies(id),
    code text NOT NULL CHECK (code ~ '^[a-z0-9][a-z0-9-]{1,34}[a-z0-9]$'),
    name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 120),
    UNIQUE (company_id, code),
    UNIQUE (company_id, id)
);

CREATE TABLE public.central_administrators (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE
);
ALTER TABLE public.central_administrators ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.central_administrators FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.central_administrators TO service_role;

DO $cutover$
DECLARE
    initial_company uuid;
    initial_branch uuid;
    table_name text;
    constraint_row record;
BEGIN
    IF EXISTS (SELECT 1 FROM public.companies WHERE lower(code) = 'minuano') THEN
        RAISE EXCEPTION 'O código MINUANO já está em uso';
    END IF;
    IF EXISTS (SELECT 1 FROM public.app_configurations GROUP BY key HAVING count(DISTINCT value) > 1) THEN
        RAISE EXCEPTION 'Há configurações legadas divergentes para a mesma chave';
    END IF;
    IF EXISTS (SELECT 1 FROM public.users GROUP BY lower(email) HAVING count(*) > 1)
        OR EXISTS (SELECT 1 FROM public.products GROUP BY gtin HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'Há e-mails ou GTINs duplicados no destino inicial';
    END IF;

    INSERT INTO public.companies (name, code)
    VALUES ('Sacolão Minuano', 'minuano') RETURNING id INTO initial_company;
    INSERT INTO public.branches (company_id, code, name)
    VALUES (initial_company, 'tronca', 'Tronca') RETURNING id INTO initial_branch;

    FOR constraint_row IN
        SELECT conrelid::regclass AS relation_name, conname
        FROM pg_constraint
        WHERE connamespace = 'public'::regnamespace AND contype = 'f'
          AND conname IN ('expiration_records_company_id_product_id_fkey',
                          'expiration_records_company_id_sector_id_fkey',
                          'expiration_records_company_id_user_id_fkey',
                          'notification_settings_company_id_user_id_fkey',
                          'products_company_id_primary_sector_id_fkey')
    LOOP
        EXECUTE format('ALTER TABLE %s ALTER CONSTRAINT %I DEFERRABLE INITIALLY DEFERRED',
            constraint_row.relation_name, constraint_row.conname);
    END LOOP;

    ALTER TABLE public.app_configurations ADD COLUMN branch_id uuid;
    INSERT INTO public.app_configurations (company_id, branch_id, key, value, updated_at)
    SELECT initial_company, initial_branch, key, value, max(updated_at)
    FROM public.app_configurations GROUP BY key, value;
    DELETE FROM public.app_configurations WHERE company_id <> initial_company;

    IF EXISTS (
        SELECT 1 FROM pg_trigger WHERE tgrelid = 'public.users'::regclass
            AND tgname = 'protect_last_company_admin'
    ) THEN
        ALTER TABLE public.users DISABLE TRIGGER protect_last_company_admin;
    END IF;
    FOREACH table_name IN ARRAY ARRAY[
        'users', 'sectors', 'products', 'expiration_records',
        'alert_configurations', 'notification_settings'
    ] LOOP
        EXECUTE format('ALTER TABLE public.%I ADD COLUMN branch_id uuid', table_name);
        EXECUTE format('UPDATE public.%I SET company_id = $1, branch_id = $2', table_name)
            USING initial_company, initial_branch;
    END LOOP;

    SET CONSTRAINTS ALL IMMEDIATE;


    FOR constraint_row IN
        SELECT conrelid::regclass AS relation_name, conname
        FROM pg_constraint
        WHERE connamespace = 'public'::regnamespace AND contype = 'f'
          AND conname IN ('expiration_records_company_id_product_id_fkey',
                          'expiration_records_company_id_sector_id_fkey',
                          'expiration_records_company_id_user_id_fkey',
                          'notification_settings_company_id_user_id_fkey',
                          'products_company_id_primary_sector_id_fkey')
    LOOP
        EXECUTE format('ALTER TABLE %s ALTER CONSTRAINT %I NOT DEFERRABLE',
            constraint_row.relation_name, constraint_row.conname);
    END LOOP;

    FOREACH table_name IN ARRAY ARRAY[
        'users', 'sectors', 'products', 'expiration_records',
        'alert_configurations', 'notification_settings', 'app_configurations'
    ] LOOP
        EXECUTE format('ALTER TABLE public.%I ALTER COLUMN branch_id SET NOT NULL', table_name);
        EXECUTE format('ALTER TABLE public.%I ADD FOREIGN KEY (company_id, branch_id) REFERENCES public.branches(company_id, id)', table_name);
        EXECUTE format('CREATE INDEX ON public.%I (branch_id, updated_at)', table_name);
    END LOOP;
    DELETE FROM public.companies WHERE id <> initial_company;
END
$cutover$;

ALTER TABLE public.users DROP CONSTRAINT users_email_key,
    ADD UNIQUE (branch_id, id);
CREATE UNIQUE INDEX users_branch_email_idx ON public.users (branch_id, lower(email));
ALTER TABLE public.sectors ADD UNIQUE (branch_id, id);
ALTER TABLE public.products DROP CONSTRAINT IF EXISTS products_company_id_gtin_key,
    ADD UNIQUE (branch_id, gtin), ADD UNIQUE (branch_id, id),
    ADD FOREIGN KEY (branch_id, primary_sector_id) REFERENCES public.sectors (branch_id, id)
        ON DELETE SET NULL (primary_sector_id);
ALTER TABLE public.expiration_records
    ADD FOREIGN KEY (branch_id, product_id) REFERENCES public.products (branch_id, id) ON DELETE CASCADE,
    ADD FOREIGN KEY (branch_id, sector_id) REFERENCES public.sectors (branch_id, id),
    ADD FOREIGN KEY (branch_id, user_id) REFERENCES public.users (branch_id, id);
ALTER TABLE public.notification_settings
    ADD FOREIGN KEY (branch_id, user_id) REFERENCES public.users (branch_id, id) ON DELETE CASCADE;
ALTER TABLE public.app_configurations DROP CONSTRAINT app_configurations_pkey,
    ADD PRIMARY KEY (branch_id, key);

CREATE FUNCTION public.is_central_administrator()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT EXISTS (SELECT 1 FROM public.central_administrators WHERE user_id = auth.uid())
$$;

CREATE FUNCTION public.current_branch_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT branch_id FROM public.users WHERE id = auth.uid() AND is_active
$$;

REVOKE ALL ON FUNCTION public.is_central_administrator(), public.current_branch_id()
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_central_administrator(), public.current_branch_id()
    TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.protect_last_company_admin()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    IF OLD.role = 'admin' AND OLD.is_active
        AND NOT EXISTS (
            SELECT 1 FROM public.users
            WHERE branch_id = OLD.branch_id AND id <> OLD.id AND role = 'admin' AND is_active
        ) THEN
        IF TG_OP = 'DELETE' THEN
            RAISE EXCEPTION 'A filial precisa manter um administrador ativo';
        ELSIF NEW.role <> 'admin' OR NOT NEW.is_active OR NEW.branch_id <> OLD.branch_id THEN
            RAISE EXCEPTION 'A filial precisa manter um administrador ativo';
        END IF;
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_last_company_admin ON public.users;
CREATE TRIGGER protect_last_company_admin
    BEFORE UPDATE OR DELETE ON public.users
    FOR EACH ROW EXECUTE FUNCTION public.protect_last_company_admin();

-- The legacy public provisioning RPCs could create profiles without a branch.
DO $disable_legacy$
DECLARE
    signature text;
BEGIN
    FOREACH signature IN ARRAY ARRAY[
        'public.provision_company(uuid,text,text)',
        'public.provision_company_with_code(uuid,text,text,text)'
    ] LOOP
        IF to_regprocedure(signature) IS NOT NULL THEN
            EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', signature);
        END IF;
    END LOOP;
END;
$disable_legacy$;

ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.branches FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.branches TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.branches TO service_role;
CREATE POLICY branch_directory_read ON public.branches FOR SELECT TO authenticated
    USING (id = (SELECT public.current_branch_id()) OR (SELECT public.is_central_administrator()));
GRANT SELECT ON public.companies TO authenticated;
CREATE POLICY central_company_read ON public.companies FOR SELECT TO authenticated
    USING ((SELECT public.is_central_administrator()));
CREATE POLICY branch_company_read ON public.companies FOR SELECT TO authenticated
    USING (EXISTS (
        SELECT 1 FROM public.branches
        WHERE company_id = companies.id AND id = (SELECT public.current_branch_id())
    ));

DO $policies$
DECLARE
    table_name text;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'users', 'sectors', 'products', 'expiration_records',
        'alert_configurations', 'notification_settings', 'app_configurations'
    ] LOOP
        EXECUTE format('DROP POLICY IF EXISTS company_scope ON public.%I', table_name);
        EXECUTE format('CREATE POLICY central_branch_read ON public.%I FOR SELECT TO authenticated
            USING ((SELECT public.is_central_administrator()))', table_name);
        EXECUTE format('CREATE POLICY branch_read_scope ON public.%I AS RESTRICTIVE FOR SELECT TO authenticated
            USING (branch_id = (SELECT public.current_branch_id()) OR (SELECT public.is_central_administrator()))', table_name);
        EXECUTE format('CREATE POLICY branch_insert_scope ON public.%I AS RESTRICTIVE FOR INSERT TO authenticated
            WITH CHECK (branch_id = (SELECT public.current_branch_id()) AND NOT (SELECT public.is_central_administrator()))', table_name);
        EXECUTE format('CREATE POLICY branch_update_scope ON public.%I AS RESTRICTIVE FOR UPDATE TO authenticated
            USING (branch_id = (SELECT public.current_branch_id()) AND NOT (SELECT public.is_central_administrator()))
            WITH CHECK (branch_id = (SELECT public.current_branch_id()) AND NOT (SELECT public.is_central_administrator()))', table_name);
        EXECUTE format('CREATE POLICY branch_delete_scope ON public.%I AS RESTRICTIVE FOR DELETE TO authenticated
            USING (branch_id = (SELECT public.current_branch_id()) AND NOT (SELECT public.is_central_administrator()))', table_name);
    END LOOP;
END
$policies$;

COMMIT;
