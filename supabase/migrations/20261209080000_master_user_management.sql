BEGIN;

ALTER TABLE public.user_branch_memberships
    ADD COLUMN access_enabled boolean NOT NULL DEFAULT true;

CREATE OR REPLACE FUNCTION public.current_branch_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT m.branch_id
    FROM public.users u
    JOIN branch_auth_private.session_branches s
        ON s.user_id = u.id AND s.session_id = nullif(auth.jwt()->>'session_id', '')::uuid
    JOIN public.user_branch_memberships m ON m.user_id = u.id
        AND m.branch_id = s.branch_id AND m.access_enabled
    WHERE u.id = auth.uid() AND u.is_active
      AND EXISTS (SELECT 1 FROM auth.sessions a WHERE a.id = s.session_id AND a.user_id = u.id)
$$;
CREATE OR REPLACE FUNCTION public.login_branch_choices()
RETURNS TABLE (id uuid, company_name text, company_code text, branch_name text, branch_code text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT b.id, c.name, c.code, b.name, b.code
    FROM public.users u
    JOIN public.user_branch_memberships m ON m.user_id = u.id
    JOIN public.branches b ON b.id = m.branch_id
    JOIN public.companies c ON c.id = b.company_id
    WHERE u.id = auth.uid() AND u.is_active AND m.access_enabled
    ORDER BY c.name, b.name, b.id
$$;
CREATE OR REPLACE FUNCTION public.select_login_branch(target_branch uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    identity_id uuid := auth.uid();
    login_session uuid := nullif(auth.jwt()->>'session_id', '')::uuid;
    response jsonb;
BEGIN
    SELECT jsonb_build_object(
        'profile', jsonb_build_object('id', u.id, 'email', u.email, 'full_name', u.full_name,
            'role', m.role, 'is_active', u.is_active, 'created_at', u.created_at, 'updated_at', greatest(u.updated_at, m.updated_at)),
        'company_id', b.company_id, 'branch_id', b.id,
        'accepts_legacy_database', false
    ) INTO response
    FROM public.users u
    JOIN public.user_branch_memberships m ON m.user_id = u.id
    JOIN public.branches b ON b.id = m.branch_id
    JOIN public.companies c ON c.id = b.company_id
    WHERE u.id = identity_id AND u.is_active AND m.branch_id = target_branch AND m.access_enabled;

    IF response IS NULL OR NOT EXISTS (
        SELECT 1 FROM auth.sessions WHERE id = login_session AND user_id = identity_id
    ) THEN
        RAISE EXCEPTION 'Filial indisponível para esta sessão' USING ERRCODE = '42501';
    END IF;
    INSERT INTO branch_auth_private.session_branches (session_id, user_id, branch_id)
    VALUES (login_session, identity_id, target_branch)
    ON CONFLICT (session_id) DO UPDATE SET branch_id = EXCLUDED.branch_id;
    RETURN response;
END;
$$;

CREATE FUNCTION branch_auth_private.can_manage_operator(actor_id uuid, target_branch uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.user_branch_memberships m
        JOIN public.users u ON u.id = m.user_id
        WHERE m.user_id = actor_id AND m.branch_id = target_branch
          AND m.role = 'admin' AND m.access_enabled AND u.is_active
    )
$$;

CREATE FUNCTION public.can_provision_branch(target_branch uuid, target_role public.user_role)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT public.is_central_administrator() OR (
        target_role = 'employee' AND target_branch = public.current_branch_id()
        AND branch_auth_private.can_manage_operator(auth.uid(), target_branch)
    )
$$;

CREATE FUNCTION public.manage_branch_operator(account_email text, enable_access boolean, target_branch uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    account_id uuid;
    central boolean := public.is_central_administrator();
    existing_role public.user_role;
BEGIN
    IF NOT central AND NOT coalesce(public.can_provision_branch(target_branch, 'employee'), false) THEN
        RAISE EXCEPTION 'Gestão fora da filial autorizada' USING ERRCODE = '42501';
    END IF;
    SELECT u.id INTO account_id FROM public.users u
    WHERE lower(btrim(u.email)) = lower(btrim(account_email)) AND u.is_active FOR UPDATE;
    IF account_id IS NULL THEN RETURN false; END IF;

    PERFORM 1 FROM public.branches WHERE id = target_branch FOR UPDATE;
    IF NOT FOUND THEN RETURN false; END IF;
    SELECT m.role INTO existing_role FROM public.user_branch_memberships m
    WHERE m.user_id = account_id AND m.branch_id = target_branch AND m.access_enabled;

    IF EXISTS (SELECT 1 FROM public.central_administrators WHERE user_id = account_id)
        OR (existing_role = 'admin' AND (NOT central OR enable_access)) THEN
        RAISE EXCEPTION 'A operação exige um vínculo de operador' USING ERRCODE = '42501';
    END IF;
    IF existing_role = 'admin' AND NOT EXISTS (
        SELECT 1 FROM public.user_branch_memberships m
        JOIN public.users u ON u.id = m.user_id
        WHERE m.branch_id = target_branch AND m.user_id <> account_id
          AND m.role = 'admin' AND m.access_enabled AND u.is_active
    ) THEN
        RAISE EXCEPTION 'A filial precisa manter um administrador ativo' USING ERRCODE = '23514';
    END IF;

    IF enable_access THEN
        INSERT INTO public.user_branch_memberships(user_id, branch_id, role)
        VALUES (account_id, target_branch, 'employee')
        ON CONFLICT (user_id, branch_id) DO UPDATE SET access_enabled = true
            WHERE user_branch_memberships.role = 'employee';
    ELSE
        UPDATE public.user_branch_memberships SET access_enabled = false
        WHERE user_id = account_id AND branch_id = target_branch AND access_enabled;
        IF NOT FOUND THEN RETURN false; END IF;
        DELETE FROM branch_auth_private.session_branches
        WHERE user_id = account_id AND branch_id = target_branch;
    END IF;
    RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION branch_auth_private.can_manage_operator(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.can_provision_branch(uuid, public.user_role),
    public.manage_branch_operator(text, boolean, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_provision_branch(uuid, public.user_role),
    public.manage_branch_operator(text, boolean, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.central_pending_provisioning(
    actor_id uuid, request_id uuid, account_email text, target_branch uuid
)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT a.id
    FROM auth.users a
    WHERE lower(a.email) = lower(btrim(account_email))
      AND a.raw_app_meta_data->'central_provisioning' = jsonb_build_object(
          'actor', actor_id, 'request', request_id, 'branch', target_branch)
      AND (EXISTS (SELECT 1 FROM public.central_administrators c WHERE c.user_id = actor_id)
        OR branch_auth_private.can_manage_operator(actor_id, target_branch))
$$;
CREATE OR REPLACE FUNCTION public.central_finish_provisioning(
    actor_id uuid, request_id uuid, account_email text, account_name text,
    target_company uuid, target_branch uuid, target_role public.user_role
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    profile_id uuid;
BEGIN
    profile_id := public.central_pending_provisioning(actor_id, request_id, account_email, target_branch);
    IF NOT EXISTS (SELECT 1 FROM public.central_administrators c WHERE c.user_id = actor_id)
        AND (target_role IS DISTINCT FROM 'employee'::public.user_role
            OR NOT branch_auth_private.can_manage_operator(actor_id, target_branch)) THEN
        RAISE EXCEPTION 'Cadastro não autorizado' USING ERRCODE = '42501';
    END IF;
    IF profile_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.branches WHERE id = target_branch AND company_id = target_company
    ) THEN
        RAISE EXCEPTION 'Cadastro não autorizado para esta empresa e filial' USING ERRCODE = '42501';
    END IF;
    IF btrim(account_name) = '' OR char_length(btrim(account_name)) > 120 OR target_role IS NULL THEN
        RAISE EXCEPTION 'Nome ou papel inválido' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.users (id, email, full_name, role, company_id, branch_id)
    VALUES (profile_id, lower(btrim(account_email)), btrim(account_name),
            target_role, target_company, target_branch)
    ON CONFLICT (id) DO NOTHING;

    IF NOT EXISTS (
        SELECT 1 FROM public.users WHERE id = profile_id AND branch_id = target_branch
            AND company_id = target_company
    ) THEN
        RAISE EXCEPTION 'A conta já possui outro perfil' USING ERRCODE = '23505';
    END IF;
    RETURN profile_id;
END;
$$;
CREATE OR REPLACE FUNCTION public.central_find_branch_access(account_email text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    result jsonb;
BEGIN
    IF NOT public.is_central_administrator() THEN
        RAISE EXCEPTION 'Consulta exclusiva da administração central' USING ERRCODE = '42501';
    END IF;

    SELECT jsonb_build_object(
        'id', u.id,
        'name', u.full_name,
        'email', u.email,
        'active', u.is_active,
        'memberships', coalesce((
            SELECT jsonb_agg(jsonb_build_object(
                'company_id', c.id, 'company_name', c.name,
                'branch_id', b.id, 'branch_name', b.name,
                'role', m.role
            ) ORDER BY c.name, b.name, b.id)
            FROM public.user_branch_memberships m
            JOIN public.branches b ON b.id = m.branch_id
            JOIN public.companies c ON c.id = b.company_id
            WHERE m.user_id = u.id AND m.access_enabled
        ), '[]'::jsonb)
    ) INTO result
    FROM public.users u WHERE lower(btrim(u.email)) = lower(btrim(account_email));

    RETURN result;
END;
$$;
CREATE OR REPLACE FUNCTION public.central_set_branch_access(
    target_user uuid, target_company uuid, target_branch uuid, target_role public.user_role
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    account public.users%ROWTYPE;
BEGIN
    IF NOT public.is_central_administrator() THEN
        RAISE EXCEPTION 'Cadastro exclusivo da administração central' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO account FROM public.users WHERE id = target_user AND is_active FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Conta ativa não encontrada' USING ERRCODE = '22023';
    END IF;

    PERFORM 1 FROM public.branches WHERE id = target_branch AND company_id = target_company FOR UPDATE;
    IF NOT FOUND OR target_role IS NULL THEN
        RAISE EXCEPTION 'Filial ou papel inválido' USING ERRCODE = '22023';
    END IF;

    IF target_role <> 'admin' AND EXISTS (
        SELECT 1 FROM public.user_branch_memberships m
        WHERE m.user_id = target_user AND m.branch_id = target_branch AND m.role = 'admin'
    ) AND NOT EXISTS (
        SELECT 1 FROM public.user_branch_memberships m
        JOIN public.users u ON u.id = m.user_id
        WHERE m.branch_id = target_branch AND m.user_id <> target_user
            AND m.role = 'admin' AND m.access_enabled AND u.is_active
    ) THEN
        RAISE EXCEPTION 'A filial precisa manter um administrador ativo' USING ERRCODE = '23514';
    END IF;

    IF account.branch_id = target_branch AND account.role IS DISTINCT FROM target_role THEN
        UPDATE public.users SET role = target_role WHERE id = target_user;
    END IF;
    INSERT INTO public.user_branch_memberships (user_id, branch_id, role)
    VALUES (target_user, target_branch, target_role)
    ON CONFLICT (user_id, branch_id) DO UPDATE SET role = EXCLUDED.role, access_enabled = true
        WHERE user_branch_memberships.role IS DISTINCT FROM EXCLUDED.role
           OR NOT user_branch_memberships.access_enabled;
END;
$$;

CREATE OR REPLACE FUNCTION public.protect_last_company_admin()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    requires_all_branches boolean;
    affected_branch uuid;
BEGIN
    IF TG_OP = 'DELETE' THEN
        requires_all_branches := true;
    ELSE
        requires_all_branches := OLD.is_active AND NOT NEW.is_active;
        IF NOT requires_all_branches AND NEW.role = OLD.role AND NEW.branch_id = OLD.branch_id THEN
            RETURN NEW;
        END IF;
    END IF;

    IF OLD.is_active THEN
        FOR affected_branch IN
            SELECT m.branch_id FROM public.user_branch_memberships m
            WHERE m.user_id = OLD.id AND m.role = 'admin' AND m.access_enabled
                AND (requires_all_branches OR m.branch_id = OLD.branch_id)
            ORDER BY m.branch_id
        LOOP
            PERFORM 1 FROM public.branches WHERE id = affected_branch FOR UPDATE;
            IF NOT EXISTS (
                SELECT 1 FROM public.user_branch_memberships m
                JOIN public.users u ON u.id = m.user_id
                WHERE m.branch_id = affected_branch AND m.user_id <> OLD.id
                    AND m.role = 'admin' AND m.access_enabled AND u.is_active
            ) THEN
                RAISE EXCEPTION 'A filial precisa manter um administrador ativo'
                    USING ERRCODE = '23514';
            END IF;
        END LOOP;
    END IF;

    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END;
$$;

-- User profile writes must go through the controlled administration functions.
REVOKE INSERT, UPDATE, DELETE ON public.users FROM authenticated;
COMMIT;
