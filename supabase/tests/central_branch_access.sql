\set ON_ERROR_STOP on
BEGIN;
GRANT USAGE ON SCHEMA public, auth TO authenticated;

DO $setup$
DECLARE
    actor uuid;
    target public.users%ROWTYPE;
    new_branch uuid;
    initial_password text;
BEGIN
    SELECT u.* INTO STRICT target
    FROM public.users u JOIN auth.users a ON a.id=u.id
    WHERE u.is_active AND nullif(a.encrypted_password, '') IS NOT NULL
    ORDER BY u.id LIMIT 1;
    SELECT encrypted_password INTO initial_password FROM auth.users WHERE id=target.id;
    SELECT id INTO STRICT actor FROM auth.users WHERE id <> target.id ORDER BY id LIMIT 1;
    INSERT INTO public.branches(company_id, code, name)
    VALUES (target.company_id, 'vinculo-ensaio', 'Filial de ensaio do vínculo') RETURNING id INTO new_branch;
    DELETE FROM public.central_administrators WHERE user_id=actor;

    PERFORM set_config('test.central_actor', actor::text, true);
    PERFORM set_config('test.target_user', target.id::text, true);
    PERFORM set_config('test.target_email', target.email, true);
    PERFORM set_config('test.home_branch', target.branch_id::text, true);
    PERFORM set_config('test.home_role', target.role::text, true);
    PERFORM set_config('test.company', target.company_id::text, true);
    PERFORM set_config('test.branch', new_branch::text, true);
    CREATE TEMP TABLE initial_auth ON COMMIT DROP AS SELECT target.id AS id, initial_password AS password;
    PERFORM set_config('request.jwt.claim.sub', actor::text, true);
    PERFORM set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
END
$setup$;

SET LOCAL ROLE authenticated;
DO $operator$
BEGIN
    BEGIN
        PERFORM public.central_find_branch_access(current_setting('test.target_email'));
        RAISE EXCEPTION 'Conta operacional consultou os vínculos de outra pessoa';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.central_set_branch_access(current_setting('test.target_user')::uuid,
            current_setting('test.company')::uuid, current_setting('test.branch')::uuid, 'admin');
        RAISE EXCEPTION 'Conta operacional concedeu um vínculo';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$operator$;
RESET ROLE;

INSERT INTO public.central_administrators(user_id) VALUES (current_setting('test.central_actor')::uuid);
SET LOCAL ROLE authenticated;
DO $grant_test$
DECLARE
    target_user uuid := current_setting('test.target_user')::uuid;
    company uuid := current_setting('test.company')::uuid;
    branch uuid := current_setting('test.branch')::uuid;
    data jsonb;
BEGIN
    BEGIN
        PERFORM public.central_set_branch_access(target_user, gen_random_uuid(), branch, 'admin');
        RAISE EXCEPTION 'Filial foi aceita na empresa incorreta';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    PERFORM public.central_set_branch_access(target_user, company, branch, 'employee');
    PERFORM public.central_set_branch_access(target_user, company, branch, 'admin');
    data := public.central_find_branch_access(upper(current_setting('test.target_email')));
    IF data->>'id' IS DISTINCT FROM target_user::text
        OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(data->'memberships') x
            WHERE x->>'branch_id'=branch::text AND x->>'role'='admin')
        OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(data->'memberships') x
            WHERE x->>'branch_id'=current_setting('test.home_branch')
                AND x->>'role'=current_setting('test.home_role')) THEN
        RAISE EXCEPTION 'O vínculo adicional ou o papel original não conferiu';
    END IF;
    BEGIN
        PERFORM public.central_set_branch_access(target_user, company, branch, 'employee');
        RAISE EXCEPTION 'Foi possível remover o papel do último administrador';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
END
$grant_test$;
RESET ROLE;

DO $verify_identity$
BEGIN
    IF EXISTS (SELECT 1 FROM initial_auth i LEFT JOIN auth.users a ON a.id=i.id
        WHERE a.id IS NULL OR i.password IS DISTINCT FROM a.encrypted_password)
    THEN RAISE EXCEPTION 'A identidade ou a senha foi alterada'; END IF;
    RAISE NOTICE 'Vínculo adicional, papéis independentes e mesma identidade verificados';
END
$verify_identity$;
ROLLBACK;
