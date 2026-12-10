\set ON_ERROR_STOP on
BEGIN;
SET LOCAL lock_timeout = '10s';
LOCK TABLE auth.users, public.users, public.companies, public.branches,
    public.products, public.expiration_records, public.user_branch_memberships
    IN ACCESS EXCLUSIVE MODE;

-- The Auth API creates the replacement first. Keeping a candidate lets the
-- database atomically swap identities and preserve the directory.
SELECT set_config('validade.reset_candidate', :'candidate', true);
SELECT set_config('validade.reset_email', :'master_email', true);
CREATE TEMP TABLE preserved_companies ON COMMIT DROP AS TABLE public.companies;
CREATE TEMP TABLE preserved_branches ON COMMIT DROP AS TABLE public.branches;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM auth.users u JOIN auth.identities i ON i.user_id = u.id
        WHERE u.id = current_setting('validade.reset_candidate')::uuid
            AND i.provider = 'email' AND u.email_confirmed_at IS NOT NULL
            AND u.email LIKE 'validade-reset-%@example.com'
            AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = u.id)
    ) THEN
        RAISE EXCEPTION 'Conta candidata inválida';
    END IF;
    IF EXISTS (SELECT 1 FROM storage.objects) THEN
        RAISE EXCEPTION 'Revisar e remover anexos pelo Storage antes de continuar';
    END IF;
END;
$$;

DELETE FROM public.expiration_records;
DELETE FROM public.notification_settings;
DELETE FROM public.products;
DELETE FROM public.sectors;
DELETE FROM public.alert_configurations;
DELETE FROM public.app_configurations;
DELETE FROM branch_auth_private.attempts;
DO $$
BEGIN
    IF to_regclass('public.company_registration_attempts') IS NOT NULL THEN
        DELETE FROM public.company_registration_attempts;
    END IF;
END;
$$;

ALTER TABLE public.users DISABLE TRIGGER protect_last_company_admin;
DELETE FROM public.users;
ALTER TABLE public.users ENABLE TRIGGER protect_last_company_admin;
DELETE FROM public.central_administrators;
DELETE FROM auth.users WHERE id <> :'candidate'::uuid;

UPDATE auth.users
SET email = :'master_email', updated_at = now()
WHERE id = :'candidate'::uuid;
UPDATE auth.identities
SET identity_data = jsonb_set(identity_data, '{email}', to_jsonb(:'master_email'::text)),
    updated_at = now()
WHERE user_id = :'candidate'::uuid AND provider = 'email';
INSERT INTO public.central_administrators (user_id) VALUES (:'candidate'::uuid);

DO $$
BEGIN
    IF (SELECT count(*) FROM auth.users) <> 1
        OR (SELECT count(*) FROM public.central_administrators) <> 1
        OR EXISTS (SELECT 1 FROM public.users)
        OR EXISTS (SELECT 1 FROM public.user_branch_memberships)
        OR EXISTS (SELECT 1 FROM branch_auth_private.session_branches)
        OR EXISTS (TABLE public.companies EXCEPT TABLE preserved_companies)
        OR EXISTS (TABLE preserved_companies EXCEPT TABLE public.companies)
        OR EXISTS (TABLE public.branches EXCEPT TABLE preserved_branches)
        OR EXISTS (TABLE preserved_branches EXCEPT TABLE public.branches) THEN
        RAISE EXCEPTION 'Falha nas verificações da virada';
    END IF;
END;
$$;
COMMIT;
