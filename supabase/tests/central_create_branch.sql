\set ON_ERROR_STOP on
BEGIN;
GRANT USAGE ON SCHEMA public, auth TO authenticated;
DO $setup$
DECLARE
    person uuid;
    company uuid;
BEGIN
    SELECT id INTO STRICT person FROM auth.users ORDER BY id LIMIT 1;
    SELECT id INTO STRICT company FROM public.companies WHERE code = 'minuano';
    DELETE FROM public.central_administrators WHERE user_id = person;
    PERFORM set_config('request.jwt.claim.sub', person::text, true);
    PERFORM set_config('test.branch_company', company::text, true);
    PERFORM set_config('test.branch_actor', person::text, true);
END
$setup$;
SET LOCAL ROLE authenticated;
DO $operator$
BEGIN
    BEGIN
        PERFORM public.central_create_branch(current_setting('test.branch_company')::uuid, 'Filial proibida', 'proibida');
        RAISE EXCEPTION 'Operador criou uma filial';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$operator$;
RESET ROLE;
INSERT INTO public.central_administrators(user_id) VALUES (current_setting('test.branch_actor')::uuid);
SET LOCAL ROLE authenticated;
DO $central$
DECLARE
    company uuid := current_setting('test.branch_company')::uuid;
    branch uuid;
BEGIN
    branch := public.central_create_branch(company, 'Filial de ensaio', 'ENSAIO-FILIAL');
    IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id = branch AND company_id = company AND code = 'ensaio-filial') THEN
        RAISE EXCEPTION 'Filial ausente no catálogo da empresa';
    END IF;
    BEGIN
        PERFORM public.central_create_branch(company, 'Filial duplicada', 'ensaio-filial');
        RAISE EXCEPTION 'Código duplicado na mesma empresa';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    RAISE NOTICE 'Criação de filial, permissão central e código único por empresa verificados';
END
$central$;
RESET ROLE;
ROLLBACK;
