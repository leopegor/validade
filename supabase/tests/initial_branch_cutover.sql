-- Run against the isolated copy after applying initial_branch_cutover.sql.
\set ON_ERROR_STOP on
BEGIN;

-- The logical backup omits the original platform grants.
GRANT USAGE ON SCHEMA public, auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
GRANT SELECT ON public.companies, public.users, public.sectors, public.products,
    public.expiration_records, public.notification_settings, public.alert_configurations,
    public.app_configurations TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.products TO authenticated;

DO $fixture$
DECLARE
    tronca public.branches%ROWTYPE;
    other_branch uuid;
    other_user uuid := gen_random_uuid();
    central_user uuid := gen_random_uuid();
    operations_user uuid;
    other_sector uuid;
    other_product uuid;
BEGIN
    SELECT * INTO STRICT tronca FROM public.branches WHERE code = 'tronca';
    SELECT id INTO STRICT operations_user FROM public.users
    WHERE branch_id = tronca.id AND role = 'admin' AND is_active
    ORDER BY id LIMIT 1;
    INSERT INTO public.branches(company_id, code, name)
    VALUES (tronca.company_id, 'ensaio-segunda', 'Segunda filial de ensaio')
    RETURNING id INTO other_branch;

    INSERT INTO auth.users(id, email, aud, role) VALUES
        (other_user, 'fixture-filial@example.test', 'authenticated', 'authenticated'),
        (central_user, 'fixture-central@example.test', 'authenticated', 'authenticated');
    INSERT INTO public.central_administrators VALUES (central_user);
    INSERT INTO public.users(id, email, full_name, role, company_id, branch_id)
    SELECT other_user, email, 'Operador de outra filial', 'employee', tronca.company_id, other_branch
    FROM public.users WHERE id = operations_user;
    INSERT INTO public.products(company_id, branch_id, gtin, name)
    SELECT company_id, other_branch, gtin, 'Produto da segunda filial'
    FROM public.products WHERE branch_id = tronca.id ORDER BY id LIMIT 1 RETURNING id INTO other_product;
    INSERT INTO public.sectors(name, company_id, branch_id)
    VALUES ('Setor de ensaio', tronca.company_id, other_branch) RETURNING id INTO other_sector;
    INSERT INTO public.expiration_records(company_id, branch_id, product_id, sector_id, user_id, quantity, expiration_date)
    VALUES (tronca.company_id, other_branch, other_product, other_sector, other_user, 1, current_date);
    INSERT INTO public.notification_settings(company_id, branch_id, user_id)
    VALUES (tronca.company_id, other_branch, other_user);
    INSERT INTO public.alert_configurations(company_id, branch_id, name, days_threshold, urgency_level, color_hex)
    VALUES (tronca.company_id, other_branch, 'Alerta de ensaio', 7, 'near', '#123456');
    INSERT INTO public.app_configurations(company_id, branch_id, key, value)
    SELECT tronca.company_id, other_branch, key, value
    FROM public.app_configurations WHERE branch_id = tronca.id;

    BEGIN
        UPDATE public.expiration_records SET sector_id = other_sector
        WHERE branch_id = tronca.id AND id = (SELECT id FROM public.expiration_records WHERE branch_id = tronca.id LIMIT 1);
        IF FOUND THEN RAISE EXCEPTION 'A referência cruzada foi aceita'; END IF;
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;

    PERFORM set_config('request.jwt.claim.sub', operations_user::text, true);
    PERFORM set_config('request.jwt.claims', json_build_object('sub', operations_user, 'role', 'authenticated')::text, true);
    PERFORM set_config('rehearsal.central', central_user::text, true);
    PERFORM set_config('rehearsal.other_branch', other_branch::text, true);
    PERFORM set_config('rehearsal.company', tronca.company_id::text, true);
END
$fixture$;

SET LOCAL ROLE authenticated;
DO $operations$
DECLARE
    name text;
    leaked bigint;
    other_branch uuid := current_setting('rehearsal.other_branch')::uuid;
BEGIN
    IF public.current_branch_id() IS NULL OR (SELECT count(*) FROM public.products) = 0 THEN
        RAISE EXCEPTION 'A conta de operação não enxerga a própria filial';
    END IF;
    FOREACH name IN ARRAY ARRAY['users','sectors','products','expiration_records',
        'notification_settings','alert_configurations','app_configurations']
    LOOP
        EXECUTE format('SELECT count(*) FROM public.%I WHERE branch_id IS DISTINCT FROM public.current_branch_id()', name)
            INTO leaked;
        IF leaked <> 0 THEN RAISE EXCEPTION 'Leitura cruzada em %', name; END IF;
    END LOOP;
    UPDATE public.products SET name = 'alteração indevida' WHERE branch_id = other_branch;
    IF FOUND THEN RAISE EXCEPTION 'Edição de produto em outra filial'; END IF;
    BEGIN
        INSERT INTO public.products(company_id, branch_id, gtin, name)
        VALUES (current_setting('rehearsal.company')::uuid, other_branch, 'teste-rls', 'operação indevida');
        RAISE EXCEPTION 'Inserção de produto em outra filial';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$operations$;

SELECT set_config('request.jwt.claim.sub', current_setting('rehearsal.central'), true) IS NOT NULL;
SELECT set_config('request.jwt.claims',
    json_build_object('sub', current_setting('rehearsal.central'), 'role', 'authenticated')::text, true) IS NOT NULL;

DO $central$
DECLARE
    name text;
    found_other bigint;
    other_branch uuid := current_setting('rehearsal.other_branch')::uuid;
BEGIN
    IF NOT public.is_central_administrator() OR (SELECT count(*) FROM public.branches) <> 2 THEN
        RAISE EXCEPTION 'A conta central não consegue listar as duas filiais';
    END IF;
    FOREACH name IN ARRAY ARRAY['users','sectors','products','expiration_records',
        'notification_settings','alert_configurations','app_configurations']
    LOOP
        EXECUTE format('SELECT count(*) FROM public.%I WHERE branch_id = $1', name)
            INTO found_other USING other_branch;
        IF found_other = 0 THEN RAISE EXCEPTION 'Consulta central ausente em %', name; END IF;
    END LOOP;
    UPDATE public.products SET name = 'alteração indevida' WHERE branch_id = other_branch;
    IF FOUND THEN RAISE EXCEPTION 'A conta central alterou um produto'; END IF;
    DELETE FROM public.products WHERE branch_id = other_branch;
    IF FOUND THEN RAISE EXCEPTION 'A conta central excluiu um produto'; END IF;
    BEGIN
        INSERT INTO public.products(company_id, branch_id, gtin, name)
        VALUES (current_setting('rehearsal.company')::uuid, other_branch, 'teste-central', 'operação indevida');
        RAISE EXCEPTION 'A conta central inseriu um produto';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    RAISE NOTICE 'Isolamento operacional e consulta central validados nas sete tabelas';
END
$central$;
RESET ROLE;
ROLLBACK;
