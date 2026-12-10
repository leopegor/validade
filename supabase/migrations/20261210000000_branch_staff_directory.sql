BEGIN;

CREATE FUNCTION public.current_branch_staff()
RETURNS TABLE (id uuid, email text, full_name text, role public.user_role, is_active boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    selected_branch uuid := public.current_branch_id();
BEGIN
    IF selected_branch IS NULL OR NOT public.is_admin() THEN
        RAISE EXCEPTION 'Consulta exclusiva da administração da filial' USING ERRCODE = '42501';
    END IF;
    RETURN QUERY
    SELECT u.id, u.email, u.full_name, m.role, u.is_active AND m.access_enabled
    FROM public.user_branch_memberships m
    JOIN public.users u ON u.id = m.user_id
    WHERE m.branch_id = selected_branch
    ORDER BY u.full_name, u.id;
END;
$$;

REVOKE ALL ON FUNCTION public.current_branch_staff() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_branch_staff() TO authenticated;
COMMIT;
