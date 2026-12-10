\set ON_ERROR_STOP on
BEGIN;
GRANT USAGE ON SCHEMA public, auth TO authenticated;

INSERT INTO public.companies (id, name, code)
VALUES ('20000000-0000-4000-8000-000000000001', 'Empresa de ensaio', 'ensaio-master');
INSERT INTO public.branches (id, company_id, name, code) VALUES
('20000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','Filial A','filial-a'),
('20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','Filial B','filial-b');
INSERT INTO auth.users (id, aud, role, email) VALUES
('20000000-0000-4000-8000-000000000004','authenticated','authenticated','ens-admin@example.com'),
('20000000-0000-4000-8000-000000000005','authenticated','authenticated','ens-operador@example.com'),
('20000000-0000-4000-8000-000000000006','authenticated','authenticated','ens-master@example.com');
INSERT INTO public.users (id,email,full_name,role,company_id,branch_id) VALUES
('20000000-0000-4000-8000-000000000004','ens-admin@example.com','Admin','admin',
 '20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002'),
('20000000-0000-4000-8000-000000000005','ens-operador@example.com','Operador','employee',
 '20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000003');
INSERT INTO public.central_administrators VALUES ('20000000-0000-4000-8000-000000000006');
INSERT INTO auth.sessions (id,user_id,created_at,updated_at) VALUES
('20000000-0000-4000-8000-000000000007','20000000-0000-4000-8000-000000000004',now(),now()),
('20000000-0000-4000-8000-000000000008','20000000-0000-4000-8000-000000000005',now(),now());

INSERT INTO auth.users (id,aud,role,email) VALUES
('20000000-0000-4000-8000-000000000009','authenticated','authenticated','ens-local@example.com');
INSERT INTO public.users (id,email,full_name,role,company_id,branch_id) VALUES
('20000000-0000-4000-8000-000000000009','ens-local@example.com','Local','employee',
 '20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002');
INSERT INTO auth.sessions (id,user_id,created_at,updated_at) VALUES
('20000000-0000-4000-8000-000000000010','20000000-0000-4000-8000-000000000009',now(),now());

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"20000000-0000-4000-8000-000000000004","session_id":"20000000-0000-4000-8000-000000000007"}',true);
DO $$
DECLARE
  own uuid := '20000000-0000-4000-8000-000000000002';
  other uuid := '20000000-0000-4000-8000-000000000003';
BEGIN
  IF public.current_branch_id() IS NOT NULL THEN RAISE EXCEPTION 'Sessão sem seleção recebeu filial'; END IF;
  PERFORM public.select_login_branch(own);
  BEGIN
    PERFORM public.central_search_staff();
    RAISE EXCEPTION 'Administrador da filial obteve consulta central';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  IF public.can_provision_branch(own,'employee') IS DISTINCT FROM true
      OR public.can_provision_branch(own,'admin') IS TRUE
      OR public.can_provision_branch(other,'employee') IS TRUE THEN
    RAISE EXCEPTION 'Permissão de cadastro incorreta';
  END IF;
  BEGIN
    PERFORM public.manage_branch_operator('ens-operador@example.com',true,other);
    RAISE EXCEPTION 'Permissão concedida fora da filial';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  IF (SELECT count(*) FROM public.current_branch_staff()) <> 2 OR
     EXISTS (SELECT 1 FROM public.current_branch_staff() WHERE email = 'ens-operador@example.com') THEN
    RAISE EXCEPTION 'A lista incluiu outra filial';
  END IF;
  IF NOT public.manage_branch_operator('ens-operador@example.com',true,own) THEN
    RAISE EXCEPTION 'Falha ao conceder vínculo adicional';
  END IF;
  BEGIN
    PERFORM public.edit_current_branch_staff('20000000-0000-4000-8000-000000000005', 'admin', 'SenhaEnsaio123');
    RAISE EXCEPTION 'Senha global alterada por administrador local' USING ERRCODE = 'XX000';
  EXCEPTION WHEN raise_exception THEN NULL;
  END;
  PERFORM public.edit_current_branch_staff('20000000-0000-4000-8000-000000000005', 'admin');
  PERFORM public.edit_current_branch_staff('20000000-0000-4000-8000-000000000005', 'employee');
  PERFORM public.edit_current_branch_staff('20000000-0000-4000-8000-000000000009', 'admin', 'SenhaEnsaio123');

END;
$$;

SELECT set_config('request.jwt.claims','{"sub":"20000000-0000-4000-8000-000000000005","session_id":"20000000-0000-4000-8000-000000000008"}',true);
DO $$
BEGIN
  IF (SELECT count(*) FROM public.login_branch_choices()) <> 2 THEN
    RAISE EXCEPTION 'Operador deveria ter duas filiais';
  END IF;
  PERFORM public.select_login_branch('20000000-0000-4000-8000-000000000002');
  BEGIN
    PERFORM public.current_branch_staff();
    RAISE EXCEPTION 'Operador obteve lista administrativa';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;

SELECT set_config('request.jwt.claims','{"sub":"20000000-0000-4000-8000-000000000004","session_id":"20000000-0000-4000-8000-000000000007"}',true);
SELECT public.manage_branch_operator('ens-operador@example.com',false,'20000000-0000-4000-8000-000000000002');
SELECT set_config('request.jwt.claims','{"sub":"20000000-0000-4000-8000-000000000005","session_id":"20000000-0000-4000-8000-000000000008"}',true);
DO $$
BEGIN
  IF public.current_branch_id() IS NOT NULL OR
     (SELECT count(*) FROM public.login_branch_choices()) <> 1 THEN
    RAISE EXCEPTION 'Revogação não invalidou a sessão ou preservou a outra filial';
  END IF;
END;
$$;
SELECT set_config('request.jwt.claims','{"sub":"20000000-0000-4000-8000-000000000006"}',true);
DO $$
BEGIN
  IF NOT public.is_central_administrator() OR public.current_branch_id() IS NOT NULL
    OR (SELECT count(*) FROM public.branches WHERE code IN ('filial-a','filial-b')) <> 2 THEN
    RAISE EXCEPTION 'Master sem filial não recebeu consulta global';
  END IF;
  IF (SELECT count(*) FROM public.central_search_staff(NULL, NULL, 'ENS-OPERADOR')) <> 2
     OR (SELECT count(*) FROM public.central_search_staff(
       '20000000-0000-4000-8000-000000000001',
       '20000000-0000-4000-8000-000000000003', 'Operador')) <> 1
     OR EXISTS (SELECT 1 FROM public.central_search_staff(gen_random_uuid(), NULL, '')) THEN
    RAISE EXCEPTION 'Filtros de usuários por vínculo incorretos';
  END IF;
  BEGIN
    INSERT INTO public.sectors (name,company_id,branch_id)
    VALUES ('Bloqueado','20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002');
    RAISE EXCEPTION 'Master escreveu em dados operacionais';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$$;
RESET ROLE;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u JOIN public.users p ON p.id = u.id
    WHERE u.id = '20000000-0000-4000-8000-000000000009'
      AND u.encrypted_password = extensions.crypt('SenhaEnsaio123', u.encrypted_password)
      AND p.role = 'admin'
  ) OR EXISTS (
    SELECT 1 FROM auth.sessions WHERE user_id = '20000000-0000-4000-8000-000000000009'
  ) THEN RAISE EXCEPTION 'Senha, papel ou revogação de sessões incorretos'; END IF;
END;
$$;
ROLLBACK;
