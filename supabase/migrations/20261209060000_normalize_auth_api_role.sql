BEGIN;

-- Profiles created through the admin API need a PostgREST role even when
-- the Auth service supplies an empty default. Domain roles remain per branch.
UPDATE auth.users AS account
SET role = 'authenticated'
FROM public.users AS profile
WHERE account.id = profile.id
    AND nullif(btrim(account.role), '') IS NULL;

CREATE FUNCTION public.ensure_account_api_role()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    UPDATE auth.users
    SET role = 'authenticated'
    WHERE id = NEW.id AND nullif(btrim(role), '') IS NULL;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.ensure_account_api_role() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER ensure_account_api_role
AFTER INSERT ON public.users
FOR EACH ROW EXECUTE FUNCTION public.ensure_account_api_role();

COMMIT;
