\set ON_ERROR_STOP on
BEGIN;
GRANT USAGE ON SCHEMA public, auth TO authenticated, service_role;

DO $setup$
DECLARE
  actor uuid;
BEGIN
  SELECT id INTO STRICT actor FROM auth.users ORDER BY id LIMIT 1;
  PERFORM set_config('test.actor', actor::text, true);
  PERFORM set_config('request.jwt.claim.sub', actor::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
END
$setup$;

SET LOCAL ROLE authenticated;
DO $denied$
BEGIN
  BEGIN
    PERFORM public.central_create_company('Empresa proibida', 'proibida', 'Filial', 'centro');
    RAISE EXCEPTION 'Conta operacional cadastrou empresa';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$denied$;
RESET ROLE;

INSERT INTO public.central_administrators(user_id)
VALUES (current_setting('test.actor')::uuid)
ON CONFLICT DO NOTHING;

SET LOCAL ROLE authenticated;
DO $company$
DECLARE
  result jsonb;
BEGIN
  result := public.central_create_company('Empresa de teste', 'CADASTRO-TESTE', 'Primeira filial', 'SONDA');
  PERFORM set_config('test.company', result->>'company_id', true);
  PERFORM set_config('test.branch', result->>'branch_id', true);
  BEGIN
    PERFORM public.central_create_company('Empresa incompleta', 'incompleta', 'Filial inválida', '*');
    RAISE EXCEPTION 'Cadastro aceitou código de filial inválido';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END
$company$;
RESET ROLE;

DO $identity$
DECLARE
  account uuid := gen_random_uuid();
  request_id uuid := gen_random_uuid();
  actor uuid := current_setting('test.actor')::uuid;
  branch uuid := current_setting('test.branch')::uuid;
BEGIN
  IF EXISTS (SELECT 1 FROM public.companies WHERE code = 'incompleta') THEN
    RAISE EXCEPTION 'Filial inválida deixou empresa órfã';
  END IF;
  INSERT INTO auth.users(id,email,aud,role,raw_app_meta_data)
  VALUES (account, 'central-provision-fixture@example.invalid', 'authenticated','authenticated',
    jsonb_build_object('central_provisioning', jsonb_build_object('actor', actor, 'request', request_id, 'branch', branch)));
  PERFORM set_config('test.request', request_id::text, true);
  PERFORM set_config('test.account', account::text, true);
END
$identity$;

SET LOCAL ROLE service_role;
DO $enroll$
DECLARE
  actor uuid := current_setting('test.actor')::uuid;
  request_id uuid := current_setting('test.request')::uuid;
  company uuid := current_setting('test.company')::uuid;
  branch uuid := current_setting('test.branch')::uuid;
  account uuid := current_setting('test.account')::uuid;
BEGIN
  IF public.central_pending_provisioning(actor, request_id, 'central-provision-fixture@example.invalid', branch)
      IS DISTINCT FROM account THEN RAISE EXCEPTION 'Solicitação não recuperada'; END IF;
  IF public.central_finish_provisioning(actor, request_id, 'central-provision-fixture@example.invalid',
      'Primeiro administrador', company, branch, 'admin') IS DISTINCT FROM account
    OR public.central_finish_provisioning(actor, request_id, 'central-provision-fixture@example.invalid',
      'Primeiro administrador', company, branch, 'admin') IS DISTINCT FROM account
  THEN RAISE EXCEPTION 'Cadastro ou repetição da solicitação falhou'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_branch_memberships
    WHERE user_id = account AND branch_id = branch AND role = 'admin'
  ) THEN RAISE EXCEPTION 'Vínculo administrativo inicial ausente'; END IF;
  RAISE NOTICE 'Acesso central, empresa com filial e vínculo inicial verificados';
END
$enroll$;
RESET ROLE;
ROLLBACK;
