BEGIN;

-- Auth remains the identity authority. Existing password hashes stay in auth.users.
CREATE TABLE public.user_branch_memberships (
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
    role public.user_role NOT NULL DEFAULT 'employee',
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, branch_id)
);
INSERT INTO public.user_branch_memberships (user_id, branch_id, role)
SELECT id, branch_id, role FROM public.users;
CREATE UNIQUE INDEX users_identity_email_idx ON public.users (lower(btrim(email)));
CREATE TRIGGER trg_branch_memberships_updated_at
BEFORE UPDATE ON public.user_branch_memberships
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX ON public.user_branch_memberships (branch_id, user_id);
ALTER TABLE public.user_branch_memberships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_branch_memberships FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_branch_memberships TO service_role;

CREATE TABLE branch_auth_private.session_branches (
    session_id uuid PRIMARY KEY REFERENCES auth.sessions(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
    FOREIGN KEY (user_id, branch_id)
        REFERENCES public.user_branch_memberships (user_id, branch_id) ON DELETE CASCADE
);

CREATE OR REPLACE FUNCTION public.current_branch_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT m.branch_id
    FROM public.users u
    LEFT JOIN branch_auth_private.session_branches s
        ON s.user_id = u.id AND s.session_id = nullif(auth.jwt()->>'session_id', '')::uuid
    JOIN public.user_branch_memberships m ON m.user_id = u.id
        AND m.branch_id = coalesce(s.branch_id, u.branch_id)
    WHERE u.id = auth.uid() AND u.is_active
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.user_branch_memberships
        WHERE user_id = auth.uid() AND branch_id = public.current_branch_id()
            AND role = 'admin'
    )
$$;

CREATE FUNCTION public.login_branch_choices()
RETURNS TABLE (id uuid, company_name text, company_code text, branch_name text, branch_code text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT b.id, c.name, c.code, b.name, b.code
    FROM public.users u
    JOIN public.user_branch_memberships m ON m.user_id = u.id
    JOIN public.branches b ON b.id = m.branch_id
    JOIN public.companies c ON c.id = b.company_id
    WHERE u.id = auth.uid() AND u.is_active
    ORDER BY c.name, b.name, b.id
$$;

CREATE FUNCTION public.select_login_branch(target_branch uuid)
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
        'accepts_legacy_database', c.code = 'minuano' AND b.code = 'tronca'
    ) INTO response
    FROM public.users u
    JOIN public.user_branch_memberships m ON m.user_id = u.id
    JOIN public.branches b ON b.id = m.branch_id
    JOIN public.companies c ON c.id = b.company_id
    WHERE u.id = identity_id AND u.is_active AND m.branch_id = target_branch;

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

CREATE FUNCTION public.current_login_branch()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT jsonb_build_object('company_id', b.company_id, 'branch_id', b.id)
    FROM public.branches b WHERE b.id = public.current_branch_id()
$$;

CREATE FUNCTION public.current_branch_profiles()
RETURNS TABLE (id uuid, email text, full_name text, role public.user_role,
    is_active boolean, created_at timestamptz, updated_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT u.id, u.email, u.full_name, m.role, u.is_active,
           u.created_at, greatest(u.updated_at, m.updated_at)
    FROM public.user_branch_memberships m
    JOIN public.users u ON u.id = m.user_id
    WHERE m.branch_id = public.current_branch_id()
$$;

CREATE FUNCTION public.branch_has_member(profile_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.user_branch_memberships
        WHERE user_id = profile_id AND branch_id = public.current_branch_id()
    )
$$;

REVOKE ALL ON FUNCTION public.login_branch_choices(), public.select_login_branch(uuid),
    public.current_login_branch(), public.current_branch_profiles(), public.branch_has_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.login_branch_choices(), public.select_login_branch(uuid),
    public.current_login_branch(), public.current_branch_profiles(), public.branch_has_member(uuid) TO authenticated;

DROP POLICY branch_read_scope ON public.users;
CREATE POLICY branch_read_scope ON public.users AS RESTRICTIVE FOR SELECT TO authenticated
    USING (public.branch_has_member(id) OR (SELECT public.is_central_administrator()));

ALTER TABLE public.expiration_records
    DROP CONSTRAINT IF EXISTS expiration_records_company_id_user_id_fkey,
    DROP CONSTRAINT expiration_records_branch_id_user_id_fkey,
    ADD FOREIGN KEY (user_id, branch_id) REFERENCES public.user_branch_memberships(user_id, branch_id);
ALTER TABLE public.notification_settings
    DROP CONSTRAINT IF EXISTS notification_settings_company_id_user_id_fkey,
    DROP CONSTRAINT notification_settings_branch_id_user_id_fkey,
    DROP CONSTRAINT notification_settings_user_id_key,
    ADD UNIQUE (user_id, branch_id),
    ADD FOREIGN KEY (user_id, branch_id) REFERENCES public.user_branch_memberships(user_id, branch_id);

-- Keep new profiles compatible with the existing account provisioning path.
CREATE FUNCTION public.add_home_branch_membership()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.user_branch_memberships(user_id, branch_id, role)
    VALUES (NEW.id, NEW.branch_id, NEW.role)
    ON CONFLICT (user_id, branch_id) DO UPDATE SET role = EXCLUDED.role;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.add_home_branch_membership() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER add_home_branch_membership
AFTER INSERT OR UPDATE OF role ON public.users
FOR EACH ROW EXECUTE FUNCTION public.add_home_branch_membership();

COMMIT;
