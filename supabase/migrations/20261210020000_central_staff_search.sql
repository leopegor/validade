BEGIN;
CREATE FUNCTION public.central_search_staff(
    target_company uuid DEFAULT NULL,
    target_branch uuid DEFAULT NULL,
    search_text text DEFAULT ''
)
RETURNS TABLE (id uuid, company_id uuid, branch_id uuid, full_name text,
    email text, role public.user_role, is_active boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    term text := lower(btrim(coalesce(search_text, '')));
BEGIN
    IF NOT public.is_central_administrator() THEN
        RAISE EXCEPTION 'Consulta exclusiva da administração central' USING ERRCODE = '42501';
    END IF;
    RETURN QUERY
    SELECT u.id, b.company_id, b.id, u.full_name, u.email, m.role,
        u.is_active AND m.access_enabled
    FROM public.user_branch_memberships m
    JOIN public.users u ON u.id = m.user_id
    JOIN public.branches b ON b.id = m.branch_id
    WHERE (target_company IS NULL OR b.company_id = target_company)
      AND (target_branch IS NULL OR b.id = target_branch)
      AND (term = '' OR strpos(lower(u.full_name), term) > 0 OR strpos(lower(u.email), term) > 0);
END;
$$;
REVOKE ALL ON FUNCTION public.central_search_staff(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.central_search_staff(uuid, uuid, text) TO authenticated;
COMMIT;
