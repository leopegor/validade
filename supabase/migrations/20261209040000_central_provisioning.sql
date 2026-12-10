BEGIN;

CREATE FUNCTION public.central_create_company(
    company_name text,
    company_code text,
    branch_name text,
    branch_code text
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    company public.companies%ROWTYPE;
    branch public.branches%ROWTYPE;
BEGIN
    IF NOT public.is_central_administrator() THEN
        RAISE EXCEPTION 'Cadastro exclusivo da administração central' USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.companies(name, code)
    VALUES (btrim(company_name), lower(btrim(company_code))) RETURNING * INTO company;
    INSERT INTO public.branches(company_id, name, code)
    VALUES (company.id, btrim(branch_name), lower(btrim(branch_code))) RETURNING * INTO branch;

    RETURN jsonb_build_object('company_id', company.id, 'branch_id', branch.id);
END;
$$;

CREATE FUNCTION public.central_pending_provisioning(
    actor_id uuid, request_id uuid, account_email text, target_branch uuid
)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT a.id
    FROM auth.users a
    WHERE lower(a.email) = lower(btrim(account_email))
      AND a.raw_app_meta_data->'central_provisioning' = jsonb_build_object(
          'actor', actor_id, 'request', request_id, 'branch', target_branch)
      AND EXISTS (SELECT 1 FROM public.central_administrators c WHERE c.user_id = actor_id)
$$;

-- The Auth admin API creates the account. This transaction creates its profile
-- and its initial membership via the existing add_home_branch_membership trigger.
CREATE FUNCTION public.central_finish_provisioning(
    actor_id uuid, request_id uuid, account_email text, account_name text,
    target_company uuid, target_branch uuid, target_role public.user_role
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    profile_id uuid;
BEGIN
    profile_id := public.central_pending_provisioning(actor_id, request_id, account_email, target_branch);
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

REVOKE ALL ON FUNCTION public.central_create_company(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.central_create_company(text, text, text, text) TO authenticated;
REVOKE ALL ON FUNCTION public.central_pending_provisioning(uuid, uuid, text, uuid),
    public.central_finish_provisioning(uuid, uuid, text, text, uuid, uuid, public.user_role)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.central_pending_provisioning(uuid, uuid, text, uuid),
    public.central_finish_provisioning(uuid, uuid, text, text, uuid, uuid, public.user_role)
    TO service_role;

COMMIT;
