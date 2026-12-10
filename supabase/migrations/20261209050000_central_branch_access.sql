BEGIN;

CREATE FUNCTION public.central_find_branch_access(account_email text)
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
            WHERE m.user_id = u.id
        ), '[]'::jsonb)
    ) INTO result
    FROM public.users u WHERE lower(btrim(u.email)) = lower(btrim(account_email));

    RETURN result;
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
            WHERE m.user_id = OLD.id AND m.role = 'admin'
                AND (requires_all_branches OR m.branch_id = OLD.branch_id)
            ORDER BY m.branch_id
        LOOP
            PERFORM 1 FROM public.branches WHERE id = affected_branch FOR UPDATE;
            IF NOT EXISTS (
                SELECT 1 FROM public.user_branch_memberships m
                JOIN public.users u ON u.id = m.user_id
                WHERE m.branch_id = affected_branch AND m.user_id <> OLD.id
                    AND m.role = 'admin' AND u.is_active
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

CREATE FUNCTION public.central_set_branch_access(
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
            AND m.role = 'admin' AND u.is_active
    ) THEN
        RAISE EXCEPTION 'A filial precisa manter um administrador ativo' USING ERRCODE = '23514';
    END IF;

    IF account.branch_id = target_branch AND account.role IS DISTINCT FROM target_role THEN
        UPDATE public.users SET role = target_role WHERE id = target_user;
    END IF;
    INSERT INTO public.user_branch_memberships (user_id, branch_id, role)
    VALUES (target_user, target_branch, target_role)
    ON CONFLICT (user_id, branch_id) DO UPDATE SET role = EXCLUDED.role
        WHERE user_branch_memberships.role IS DISTINCT FROM EXCLUDED.role;
END;
$$;

REVOKE ALL ON FUNCTION public.central_find_branch_access(text),
    public.central_set_branch_access(uuid, uuid, uuid, public.user_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.central_find_branch_access(text),
    public.central_set_branch_access(uuid, uuid, uuid, public.user_role) TO authenticated;

COMMIT;
