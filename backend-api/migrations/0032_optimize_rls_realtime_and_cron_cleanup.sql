-- ============================================================================
-- Migration 0032: Otimização de RLS (InitPlan + consolidação de policies),
-- correção de search_path, ativação do Supabase Realtime em appointments
-- e limpeza automática do histórico do pg_cron.
-- ============================================================================

-- 1. Otimizar função current_user_role() com InitPlan em auth.uid()
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT role FROM public.users
  WHERE auth_user_id = (select auth.uid()) OR id = ((select auth.uid()))::text
  LIMIT 1;
$function$;

-- 2. Fixar search_path em sync_barber_is_active_flag() (advisor 0011)
CREATE OR REPLACE FUNCTION public.sync_barber_is_active_flag()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
BEGIN
  NEW.active_desktop := COALESCE(NEW.active_desktop, true);
  NEW.active_mobile  := COALESCE(NEW.active_mobile, true);
  NEW.is_active      := (NEW.active_desktop OR NEW.active_mobile);
  RETURN NEW;
END;
$function$;

-- 3. Índice para filtro de período e ordenação em appointments
CREATE INDEX IF NOT EXISTS idx_appointments_time_desc
  ON public.appointments (appointment_time DESC);

-- 4. Consolidar e otimizar políticas RLS (eliminar auth_rls_initplan e multiple_permissive_policies)

-- 4.1 appointments
DROP POLICY IF EXISTS "Equipe gerencia agendamentos" ON public.appointments;
DROP POLICY IF EXISTS "Público pode criar agendamento" ON public.appointments;
DROP POLICY IF EXISTS "Público consulta horários ocupados" ON public.appointments;

CREATE POLICY "Agendamentos visiveis para autenticados ou horarios ocupados"
  ON public.appointments
  FOR SELECT
  TO anon, authenticated
  USING (
    status = ANY (ARRAY['confirmed'::text, 'pending'::text])
    OR (select auth.role()) = 'authenticated'::text
  );

CREATE POLICY "Publico e autenticados podem criar agendamento"
  ON public.appointments
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);

CREATE POLICY "Equipe atualiza agendamentos"
  ON public.appointments
  FOR UPDATE
  TO authenticated
  USING (
    (select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text])
    OR (
      (select public.current_user_role()) = 'barber'::text
      AND barber_id IN (
        SELECT barbers.id FROM public.barbers
        WHERE barbers.user_id = ((select auth.uid()))::text
      )
    )
  )
  WITH CHECK (
    (select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text])
    OR (
      (select public.current_user_role()) = 'barber'::text
      AND barber_id IN (
        SELECT barbers.id FROM public.barbers
        WHERE barbers.user_id = ((select auth.uid()))::text
      )
    )
  );

CREATE POLICY "Equipe exclui agendamentos"
  ON public.appointments
  FOR DELETE
  TO authenticated
  USING (
    (select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text])
    OR (
      (select public.current_user_role()) = 'barber'::text
      AND barber_id IN (
        SELECT barbers.id FROM public.barbers
        WHERE barbers.user_id = ((select auth.uid()))::text
      )
    )
  );

-- 4.2 barber_services
DROP POLICY IF EXISTS "Admin gerencia especialidades de barbeiros" ON public.barber_services;
DROP POLICY IF EXISTS "Especialidades de barbeiros visíveis para todos" ON public.barber_services;

CREATE POLICY "Especialidades de barbeiros visiveis para todos"
  ON public.barber_services
  FOR SELECT
  TO anon, authenticated
  USING (true);

CREATE POLICY "Admin insere especialidades de barbeiros"
  ON public.barber_services
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin atualiza especialidades de barbeiros"
  ON public.barber_services
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]))
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin exclui especialidades de barbeiros"
  ON public.barber_services
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.3 barbers
DROP POLICY IF EXISTS "Admin gerencia barbeiros" ON public.barbers;
DROP POLICY IF EXISTS "Barbeiros visíveis para todos" ON public.barbers;

CREATE POLICY "Barbeiros visiveis para todos"
  ON public.barbers
  FOR SELECT
  TO anon, authenticated
  USING (true);

CREATE POLICY "Admin insere barbeiros"
  ON public.barbers
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin atualiza barbeiros"
  ON public.barbers
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]))
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin exclui barbeiros"
  ON public.barbers
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.4 caixa
DROP POLICY IF EXISTS "Admin e Secretário acessam todo o caixa" ON public.caixa;
DROP POLICY IF EXISTS "Barbeiro consulta seus próprios lançamentos no caixa" ON public.caixa;

CREATE POLICY "Equipe consulta caixa"
  ON public.caixa
  FOR SELECT
  TO authenticated
  USING (
    (select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text])
    OR (
      (select public.current_user_role()) = 'barber'::text
      AND barber_id IN (
        SELECT barbers.id FROM public.barbers
        WHERE barbers.user_id = ((select auth.uid()))::text
      )
    )
  );

CREATE POLICY "Admin e Secretario inserem no caixa"
  ON public.caixa
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin e Secretario atualizam caixa"
  ON public.caixa
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]))
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

CREATE POLICY "Admin e Secretario excluem do caixa"
  ON public.caixa
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.5 customers
DROP POLICY IF EXISTS "Público e autenticado podem cadastrar cliente" ON public.customers;
DROP POLICY IF EXISTS "Equipe visualiza clientes" ON public.customers;
DROP POLICY IF EXISTS "Equipe gerencia clientes" ON public.customers;

CREATE POLICY "Publico e autenticado podem cadastrar cliente"
  ON public.customers
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);

CREATE POLICY "Equipe visualiza clientes"
  ON public.customers
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Equipe atualiza clientes"
  ON public.customers
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]))
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.6 notification_queue
DROP POLICY IF EXISTS "Service Role gerencia fila de notificações" ON public.notification_queue;
DROP POLICY IF EXISTS "Admin e Secretário consultam fila de notificações" ON public.notification_queue;

CREATE POLICY "Service Role gerencia fila de notificacoes"
  ON public.notification_queue
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Admin e Secretario consultam fila de notificacoes"
  ON public.notification_queue
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.7 products
DROP POLICY IF EXISTS "Admin gerencia produtos" ON public.products;
DROP POLICY IF EXISTS "Equipe visualiza produtos" ON public.products;

CREATE POLICY "Equipe visualiza produtos"
  ON public.products
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Admin insere produtos"
  ON public.products
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin atualiza produtos"
  ON public.products
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui produtos"
  ON public.products
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.8 sale_items
DROP POLICY IF EXISTS "Admin gerencia itens de venda" ON public.sale_items;
DROP POLICY IF EXISTS "Equipe insere itens de venda" ON public.sale_items;
DROP POLICY IF EXISTS "Equipe visualiza itens de venda" ON public.sale_items;

CREATE POLICY "Equipe visualiza itens de venda"
  ON public.sale_items
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Equipe insere itens de venda"
  ON public.sale_items
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Admin atualiza itens de venda"
  ON public.sale_items
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui itens de venda"
  ON public.sale_items
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.9 sales
DROP POLICY IF EXISTS "Admin gerencia vendas" ON public.sales;
DROP POLICY IF EXISTS "Equipe insere vendas" ON public.sales;
DROP POLICY IF EXISTS "Equipe visualiza e cria vendas" ON public.sales;

CREATE POLICY "Equipe visualiza vendas"
  ON public.sales
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Equipe insere vendas"
  ON public.sales
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text, 'barber'::text]));

CREATE POLICY "Admin atualiza vendas"
  ON public.sales
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui vendas"
  ON public.sales
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.10 services
DROP POLICY IF EXISTS "Admin gerencia serviços" ON public.services;
DROP POLICY IF EXISTS "Serviços públicos visíveis para todos" ON public.services;

CREATE POLICY "Servicos visiveis conforme acesso"
  ON public.services
  FOR SELECT
  TO anon, authenticated
  USING (
    restricted_access = false
    OR (select auth.role()) = 'authenticated'::text
  );

CREATE POLICY "Admin insere servicos"
  ON public.services
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin atualiza servicos"
  ON public.services
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui servicos"
  ON public.services
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.11 settings
DROP POLICY IF EXISTS "Admin atualiza configurações" ON public.settings;
DROP POLICY IF EXISTS "Configurações públicas para leitura" ON public.settings;

CREATE POLICY "Configuracoes publicas para leitura"
  ON public.settings
  FOR SELECT
  TO anon, authenticated
  USING (true);

CREATE POLICY "Admin insere configuracoes"
  ON public.settings
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin atualiza configuracoes"
  ON public.settings
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui configuracoes"
  ON public.settings
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.12 users
DROP POLICY IF EXISTS "Admin gerencia usuários" ON public.users;
DROP POLICY IF EXISTS "Usuário consulta seu próprio perfil" ON public.users;

CREATE POLICY "Usuario consulta proprio perfil ou admin consulta todos"
  ON public.users
  FOR SELECT
  TO authenticated
  USING (
    auth_user_id = (select auth.uid())
    OR (select public.current_user_role()) = 'admin'::text
  );

CREATE POLICY "Admin insere usuarios"
  ON public.users
  FOR INSERT
  TO authenticated
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin atualiza usuarios"
  ON public.users
  FOR UPDATE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

CREATE POLICY "Admin exclui usuarios"
  ON public.users
  FOR DELETE
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text);

-- 4.13 whatsapp_ai_config
DROP POLICY IF EXISTS "Admin gerencia configuracao do agente IA" ON public.whatsapp_ai_config;
DROP POLICY IF EXISTS "Service Role gerencia configuracao do agente IA" ON public.whatsapp_ai_config;

CREATE POLICY "Service Role gerencia configuracao do agente IA"
  ON public.whatsapp_ai_config
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Admin gerencia configuracao do agente IA"
  ON public.whatsapp_ai_config
  FOR ALL
  TO authenticated
  USING ((select public.current_user_role()) = 'admin'::text)
  WITH CHECK ((select public.current_user_role()) = 'admin'::text);

-- 4.14 whatsapp_ai_internal
DROP POLICY IF EXISTS "Apenas Service Role acessa whatsapp_ai_internal" ON public.whatsapp_ai_internal;

CREATE POLICY "Apenas Service Role acessa whatsapp_ai_internal"
  ON public.whatsapp_ai_internal
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- 4.15 whatsapp_ai_logs
DROP POLICY IF EXISTS "Service Role gerencia logs do agente IA" ON public.whatsapp_ai_logs;
DROP POLICY IF EXISTS "Admin e Secretario consultam logs do agente IA" ON public.whatsapp_ai_logs;

CREATE POLICY "Service Role gerencia logs do agente IA"
  ON public.whatsapp_ai_logs
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Admin e Secretario consultam logs do agente IA"
  ON public.whatsapp_ai_logs
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.16 whatsapp_ai_sessions
DROP POLICY IF EXISTS "Service Role gerencia sessoes do agente IA" ON public.whatsapp_ai_sessions;
DROP POLICY IF EXISTS "Admin e Secretario consultam sessoes do agente IA" ON public.whatsapp_ai_sessions;

CREATE POLICY "Service Role gerencia sessoes do agente IA"
  ON public.whatsapp_ai_sessions
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Admin e Secretario consultam sessoes do agente IA"
  ON public.whatsapp_ai_sessions
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 4.17 whatsapp_logs
DROP POLICY IF EXISTS "Admin e Secretário consultam logs de whatsapp" ON public.whatsapp_logs;

CREATE POLICY "Admin e Secretario consultam logs de whatsapp"
  ON public.whatsapp_logs
  FOR SELECT
  TO authenticated
  USING ((select public.current_user_role()) = ANY (ARRAY['admin'::text, 'secretario'::text]));

-- 5. Habilitar Supabase Realtime na tabela appointments
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'appointments'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.appointments;
  END IF;
END $$;

-- 6. Limpar histórico antigo do pg_cron (> 3 dias) e agendar limpeza diária
DELETE FROM cron.job_run_details
WHERE start_time < now() - interval '3 days';

DO $$
DECLARE
  v_existing_job_id bigint;
BEGIN
  SELECT jobid INTO v_existing_job_id
  FROM cron.job
  WHERE jobname = 'club01_cleanup_cron_history';

  IF v_existing_job_id IS NOT NULL THEN
    PERFORM cron.unschedule(v_existing_job_id);
  END IF;

  PERFORM cron.schedule(
    'club01_cleanup_cron_history',
    '30 3 * * *',
    $cron$DELETE FROM cron.job_run_details WHERE start_time < now() - interval '3 days';$cron$
  );
END $$;
