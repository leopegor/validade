BEGIN;

CREATE FUNCTION public.central_create_branch(
    target_company uuid,
    branch_name text,
    branch_code text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    result uuid;
BEGIN
    IF NOT public.is_central_administrator() THEN
        RAISE EXCEPTION 'Cadastro exclusivo da administração central' USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.branches(company_id, name, code)
    VALUES (target_company, btrim(branch_name), lower(btrim(branch_code)))
    RETURNING id INTO result;
    RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.central_create_branch(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.central_create_branch(uuid, text, text) TO authenticated;

COMMIT;
