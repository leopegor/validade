\set ON_ERROR_STOP on
BEGIN;

GRANT USAGE ON SCHEMA public, auth TO authenticated;
GRANT SELECT ON public.products TO authenticated;
GRANT INSERT ON public.expiration_records TO authenticated;

DO $fixture$
DECLARE
    account public.users%ROWTYPE;
    first_branch uuid;
    second_branch uuid;
    forbidden_branch uuid;
    first_session uuid := gen_random_uuid();
    second_session uuid := gen_random_uuid();
    second_product uuid;
    second_sector uuid;
BEGIN
    SELECT u.* INTO STRICT account
    FROM public.users u WHERE u.is_active AND u.role = 'admin'
        AND NOT EXISTS (SELECT 1 FROM public.central_administrators a WHERE a.user_id = u.id)
    ORDER BY u.id LIMIT 1;
    first_branch := account.branch_id;
    INSERT INTO public.branches(company_id, code, name)
    VALUES (account.company_id, 'login-ensaio', 'Filial para teste do login')
    RETURNING id INTO second_branch;
    INSERT INTO public.branches(company_id, code, name)
    VALUES (account.company_id, 'login-restrito', 'Filial sem autorização')
    RETURNING id INTO forbidden_branch;
    INSERT INTO public.user_branch_memberships(user_id, branch_id, role)
    VALUES (account.id, second_branch, 'employee');
    INSERT INTO auth.sessions(id, user_id) VALUES (first_session, account.id), (second_session, account.id);

    INSERT INTO public.products(company_id, branch_id, gtin, name)
    VALUES (account.company_id, second_branch, 'TESTE-LOGIN', 'Produto de ensaio')
    RETURNING id INTO second_product;
    INSERT INTO public.sectors(company_id, branch_id, name)
    VALUES (account.company_id, second_branch, 'Setor de ensaio')
    RETURNING id INTO second_sector;

    PERFORM set_config('request.jwt.claim.sub', account.id::text, true);
    PERFORM set_config('request.jwt.claims',
        json_build_object('sub', account.id, 'role', 'authenticated', 'session_id', first_session)::text, true);
    PERFORM set_config('test.first', first_branch::text, true);
    PERFORM set_config('test.second', second_branch::text, true);
    PERFORM set_config('test.forbidden', forbidden_branch::text, true);
    PERFORM set_config('test.second_session', second_session::text, true);
    PERFORM set_config('test.product', second_product::text, true);
    PERFORM set_config('test.sector', second_sector::text, true);
    PERFORM set_config('test.company', account.company_id::text, true);
END
$fixture$;

SET LOCAL ROLE authenticated;
DO $assertions$
DECLARE
    second_branch uuid := current_setting('test.second')::uuid;
BEGIN
    IF (SELECT count(*) FROM public.login_branch_choices()) <> 2 THEN
        RAISE EXCEPTION 'O seletor não retornou exatamente os vínculos da conta';
    END IF;
    BEGIN
        PERFORM public.select_login_branch(current_setting('test.forbidden')::uuid);
        RAISE EXCEPTION 'Seleção de filial não autorizada';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM public.select_login_branch(second_branch);
    IF public.current_branch_id() IS DISTINCT FROM second_branch OR public.is_admin() THEN
        RAISE EXCEPTION 'A filial ou o papel selecionado não foi respeitado';
    END IF;
    IF (SELECT count(*) FROM public.products) <> 1
        OR EXISTS (SELECT 1 FROM public.products WHERE branch_id <> second_branch) THEN
        RAISE EXCEPTION 'Produtos da primeira filial vazaram na segunda';
    END IF;
    IF EXISTS (SELECT 1 FROM public.current_branch_profiles() WHERE id = auth.uid() AND role <> 'employee')
        OR NOT EXISTS (SELECT 1 FROM public.current_branch_profiles() WHERE id = auth.uid()) THEN
        RAISE EXCEPTION 'Perfil de sincronização não corresponde ao papel da filial';
    END IF;
    INSERT INTO public.expiration_records
        (company_id, branch_id, product_id, sector_id, user_id, quantity, expiration_date)
    VALUES (current_setting('test.company')::uuid, second_branch,
        current_setting('test.product')::uuid, current_setting('test.sector')::uuid,
        auth.uid(), 1, current_date);

    PERFORM set_config('request.jwt.claims', json_build_object('sub', auth.uid(),
        'role', 'authenticated', 'session_id', current_setting('test.second_session'))::text, true);
    IF public.current_branch_id() IS NOT NULL OR public.is_admin() THEN
        RAISE EXCEPTION 'Uma sessão sem seleção herdou a filial de outra';
    END IF;
    PERFORM public.select_login_branch(current_setting('test.first')::uuid);
    IF public.current_branch_id() IS DISTINCT FROM current_setting('test.first')::uuid
        OR NOT public.is_admin() THEN
        RAISE EXCEPTION 'A segunda sessão não pôde selecionar a própria filial e papel';
    END IF;
    RAISE NOTICE 'Dois vínculos, seleção negada sem acesso, papéis por filial e sessões independentes verificados';
END
$assertions$;
RESET ROLE;
ROLLBACK;
