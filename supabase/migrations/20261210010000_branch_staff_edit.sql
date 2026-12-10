BEGIN;

CREATE FUNCTION public.edit_current_branch_staff(
    target_user uuid,
    target_role public.user_role,
    new_password text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    selected_branch uuid := public.current_branch_id();
    account public.users%ROWTYPE;
    previous_role public.user_role;
BEGIN
    IF selected_branch IS NULL OR NOT public.is_admin()
        OR target_user = auth.uid() OR target_role IS NULL THEN
        RAISE EXCEPTION 'Edição não autorizada' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO account FROM public.users u
    WHERE u.id = target_user AND u.is_active FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Edição não autorizada' USING ERRCODE = '42501';
    END IF;

    PERFORM 1 FROM public.branches WHERE id = selected_branch FOR UPDATE;
    SELECT m.role INTO previous_role FROM public.user_branch_memberships m
    WHERE m.user_id = target_user AND m.branch_id = selected_branch AND m.access_enabled;
    IF previous_role IS NULL OR public.current_branch_id() IS DISTINCT FROM selected_branch
        OR NOT public.is_admin()
        OR EXISTS (SELECT 1 FROM public.central_administrators WHERE user_id = target_user) THEN
        RAISE EXCEPTION 'Edição não autorizada' USING ERRCODE = '42501';
    END IF;

    IF previous_role = 'admin' AND target_role <> 'admin' AND NOT EXISTS (
        SELECT 1 FROM public.user_branch_memberships m
        JOIN public.users u ON u.id = m.user_id
        WHERE m.branch_id = selected_branch AND m.user_id <> target_user
          AND m.role = 'admin' AND m.access_enabled AND u.is_active
    ) THEN
        RAISE EXCEPTION 'A filial precisa manter um administrador ativo' USING ERRCODE = '23514';
    END IF;

    IF new_password IS NOT NULL THEN
        IF EXISTS (
            SELECT 1 FROM public.user_branch_memberships m
            WHERE m.user_id = target_user AND m.branch_id <> selected_branch AND m.access_enabled
        ) THEN
            RAISE EXCEPTION 'A conta tem acesso a outras filiais' USING ERRCODE = 'P0001';
        END IF;
        IF char_length(new_password) < 8 OR octet_length(new_password) > 72 THEN
            RAISE EXCEPTION 'Senha inválida' USING ERRCODE = '22023';
        END IF;
        UPDATE auth.users
        SET encrypted_password = extensions.crypt(new_password, extensions.gen_salt('bf', 10)),
            updated_at = now()
        WHERE id = target_user;
        DELETE FROM auth.sessions WHERE user_id = target_user;
    END IF;

    IF previous_role <> target_role THEN
        IF account.branch_id = selected_branch AND account.role <> target_role THEN
            UPDATE public.users SET role = target_role WHERE id = target_user;
        END IF;
        UPDATE public.user_branch_memberships SET role = target_role
        WHERE user_id = target_user AND branch_id = selected_branch AND role <> target_role;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.edit_current_branch_staff(uuid, public.user_role, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edit_current_branch_staff(uuid, public.user_role, text) TO authenticated;
COMMIT;
