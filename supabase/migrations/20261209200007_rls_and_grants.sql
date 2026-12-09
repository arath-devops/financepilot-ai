-- =====================================================================
-- Privilegios y Row Level Security
--   Leer: miembro del hogar (y la cuenta / deuda / meta no es privada de otro).
--   Escribir: owner, admin y member. Viewer (p. ej. hijos) sólo lee.
--   Gestionar hogar e invitaciones: owner y admin.
--   Datos calculados (alertas, score, forecast, insights, ai_usage, auditoría): sólo service_role escribe.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Privilegios: nada para anon; authenticated sólo lo necesario.
-- (config.jsonc: auto_expose_new_tables = false)
-- ---------------------------------------------------------------------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon;
revoke all on all functions in schema private from public, anon;

grant select, insert, update, delete on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

grant select on public.fx_rates, public.institutions, public.merchants to authenticated;
grant select, insert, update, delete on
  public.households, public.household_members, public.household_invitations,
  public.accounts, public.categories, public.import_jobs, public.subscriptions, public.transactions,
  public.categorization_rules, public.budgets, public.debts, public.goals, public.goal_contributions,
  public.investments, public.user_devices, public.notification_preferences,
  public.chat_conversations, public.chat_messages, public.reports
  to authenticated;
grant select on public.profiles, public.alerts to authenticated;
-- role y deleted_at no son editables por el usuario.
grant update (first_name, last_name, second_last_name, avatar_url, locale, timezone, base_currency, default_household_id)
  on public.profiles to authenticated;
grant select, insert on public.consents to authenticated;
grant select on public.insights, public.financial_scores, public.forecasts, public.ai_usage, public.audit_log
  to authenticated;
grant select, insert on public.activity_log to authenticated;
grant usage on sequence public.activity_log_id_seq to authenticated;

grant execute on function
  private.is_member(uuid), private.can_write(uuid), private.can_manage(uuid),
  private.is_admin(), private.my_households(), private.can_view_account(uuid)
  to authenticated, service_role;
grant execute on function
  public.normalize_merchant(text),
  public.fx_rate(public.currency_code, public.currency_code, date),
  public.create_household_invitation(uuid, text, public.household_role, public.member_relationship),
  public.accept_household_invitation(text),
  public.admin_stats()
  to authenticated, service_role;

-- ---------------------------------------------------------------------
-- RLS en todas las tablas
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- Perfiles: el propio, los de mi familia y admins. El rol no es editable (grant por columna).
create policy profiles_select on public.profiles for select to authenticated using (
  id = (select auth.uid())
  or exists (
    select 1 from public.household_members m
    where m.user_id = profiles.id and m.household_id in (select private.my_households())
  )
  or (select private.is_admin())
);
create policy profiles_update_self on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (
    id = (select auth.uid())
    and (default_household_id is null or (select private.is_member(default_household_id)))
  );

-- Hogares
create policy households_select on public.households for select to authenticated
  using ((select private.is_member(id)) or (select private.is_admin()));
create policy households_insert on public.households for insert to authenticated
  with check (owner_id = (select auth.uid()));
create policy households_update on public.households for update to authenticated
  using ((select private.can_manage(id)))
  with check ((select private.can_manage(id)) and owner_id = (select h.owner_id from public.households h where h.id = households.id));
create policy households_delete on public.households for delete to authenticated
  using (owner_id = (select auth.uid()));

-- Miembros: entran sólo por trigger (owner) o RPC de invitación. Nadie toca al owner.
create policy members_select on public.household_members for select to authenticated
  using ((select private.is_member(household_id)));
create policy members_update on public.household_members for update to authenticated
  using ((select private.can_manage(household_id)) and role <> 'owner')
  with check ((select private.can_manage(household_id)) and role <> 'owner');
create policy members_delete on public.household_members for delete to authenticated
  using (role <> 'owner' and ((select private.can_manage(household_id)) or user_id = (select auth.uid())));

-- Invitaciones: se crean por RPC (token con hash); owner/admin las ven y revocan.
create policy invitations_select on public.household_invitations for select to authenticated
  using ((select private.can_manage(household_id)));
create policy invitations_delete on public.household_invitations for delete to authenticated
  using ((select private.can_manage(household_id)));

-- Catálogos de sólo lectura
create policy fx_rates_read on public.fx_rates for select to authenticated using (true);
create policy institutions_read on public.institutions for select to authenticated using (true);
create policy merchants_read on public.merchants for select to authenticated using (true);

-- Categorías: las del sistema para todos; las propias por hogar.
create policy categories_select on public.categories for select to authenticated
  using (household_id is null or (select private.is_member(household_id)));
create policy categories_insert on public.categories for insert to authenticated
  with check (household_id is not null and (select private.can_write(household_id)));
create policy categories_update on public.categories for update to authenticated
  using (household_id is not null and (select private.can_write(household_id)))
  with check (household_id is not null and (select private.can_write(household_id)));
create policy categories_delete on public.categories for delete to authenticated
  using (household_id is not null and (select private.can_write(household_id)));

-- Cuentas (respetan visibilidad privada)
create policy accounts_select on public.accounts for select to authenticated using (
  (select private.is_member(household_id)) and (visibility = 'household' or owner_id = (select auth.uid()))
);
create policy accounts_insert on public.accounts for insert to authenticated
  with check ((select private.can_write(household_id)) and owner_id = (select auth.uid()));
create policy accounts_update on public.accounts for update to authenticated
  using ((select private.can_write(household_id)) and (visibility = 'household' or owner_id = (select auth.uid())))
  with check ((select private.can_write(household_id)) and (visibility = 'household' or owner_id = (select auth.uid())));
create policy accounts_delete on public.accounts for delete to authenticated
  using (owner_id = (select auth.uid()) or (select private.can_manage(household_id)));

-- Importaciones
create policy import_jobs_select on public.import_jobs for select to authenticated using (
  (select private.is_member(household_id)) and (account_id is null or (select private.can_view_account(account_id)))
);
create policy import_jobs_insert on public.import_jobs for insert to authenticated
  with check ((select private.can_write(household_id)) and uploaded_by = (select auth.uid())
              and status = 'queued'
              and (account_id is null or (select private.can_view_account(account_id))));
create policy import_jobs_delete on public.import_jobs for delete to authenticated
  using (uploaded_by = (select auth.uid()) or (select private.can_manage(household_id)));

-- Movimientos (respetan cuentas privadas)
create policy transactions_select on public.transactions for select to authenticated using (
  household_id in (select private.my_households()) and (select private.can_view_account(account_id))
);
create policy transactions_insert on public.transactions for insert to authenticated
  with check ((select private.can_write(household_id)) and (select private.can_view_account(account_id))
              and created_by = (select auth.uid()));
create policy transactions_update on public.transactions for update to authenticated
  using ((select private.can_write(household_id)) and (select private.can_view_account(account_id)))
  with check ((select private.can_write(household_id)) and (select private.can_view_account(account_id)));
create policy transactions_delete on public.transactions for delete to authenticated
  using ((select private.can_write(household_id)) and (select private.can_view_account(account_id)));

-- Tablas del hogar con el mismo patrón (miembro lee, rol de escritura escribe)
do $$
declare t text;
begin
  foreach t in array array['subscriptions', 'categorization_rules', 'budgets'] loop
    execute format('create policy %1$s_select on public.%1$s for select to authenticated
      using ((select private.is_member(household_id)))', t);
    execute format('create policy %1$s_insert on public.%1$s for insert to authenticated
      with check ((select private.can_write(household_id)))', t);
    execute format('create policy %1$s_update on public.%1$s for update to authenticated
      using ((select private.can_write(household_id))) with check ((select private.can_write(household_id)))', t);
    execute format('create policy %1$s_delete on public.%1$s for delete to authenticated
      using ((select private.can_write(household_id)))', t);
  end loop;
end $$;

-- Deudas, metas e inversiones: visibilidad privada u hogar
do $$
declare t text;
begin
  foreach t in array array['debts', 'goals', 'investments'] loop
    execute format($f$create policy %1$s_select on public.%1$s for select to authenticated using (
      (select private.is_member(household_id)) and (visibility = 'household' or owner_id = (select auth.uid())))$f$, t);
    execute format($f$create policy %1$s_insert on public.%1$s for insert to authenticated with check (
      (select private.can_write(household_id)) and owner_id = (select auth.uid()))$f$, t);
    execute format($f$create policy %1$s_update on public.%1$s for update to authenticated
      using (owner_id = (select auth.uid()) or ((select private.can_manage(household_id)) and visibility = 'household'))
      with check ((select private.can_write(household_id)))$f$, t);
    execute format($f$create policy %1$s_delete on public.%1$s for delete to authenticated using (
      owner_id = (select auth.uid()) or ((select private.can_manage(household_id)) and visibility = 'household'))$f$, t);
  end loop;
end $$;

-- Aportaciones: visibles y editables si la meta lo es (la subconsulta aplica la RLS de goals).
create policy goal_contributions_select on public.goal_contributions for select to authenticated
  using (exists (select 1 from public.goals g where g.id = goal_id));
create policy goal_contributions_insert on public.goal_contributions for insert to authenticated
  with check ((select private.can_write(household_id)) and created_by = (select auth.uid())
              and exists (select 1 from public.goals g where g.id = goal_id and g.household_id = goal_contributions.household_id));
create policy goal_contributions_delete on public.goal_contributions for delete to authenticated
  using ((select private.can_write(household_id)) and exists (select 1 from public.goals g where g.id = goal_id));

-- Alertas: las del hogar (user_id null) o las mías; sólo se marcan como leídas.
create policy alerts_select on public.alerts for select to authenticated using (
  (select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid()))
);
create policy alerts_update on public.alerts for update to authenticated
  using ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())))
  with check ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())));
grant update (read_at) on public.alerts to authenticated;

-- Resultados de workers: sólo lectura para miembros
create policy insights_select on public.insights for select to authenticated
  using ((select private.is_member(household_id)));
create policy forecasts_select on public.forecasts for select to authenticated
  using ((select private.is_member(household_id)));
create policy financial_scores_select on public.financial_scores for select to authenticated
  using ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())));

-- Preferencias, dispositivos y consentimientos: cada quien los suyos
create policy user_devices_own on public.user_devices for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy notification_preferences_own on public.notification_preferences for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy consents_select on public.consents for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy consents_insert on public.consents for insert to authenticated
  with check (user_id = (select auth.uid()));

-- Copiloto: privado por usuario, nunca compartido
create policy chat_conversations_own on public.chat_conversations for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and (select private.is_member(household_id)));
create policy chat_messages_own on public.chat_messages for all to authenticated
  using (exists (select 1 from public.chat_conversations c where c.id = conversation_id and c.user_id = (select auth.uid())))
  with check (exists (select 1 from public.chat_conversations c where c.id = conversation_id and c.user_id = (select auth.uid())));

-- Reportes
create policy reports_select on public.reports for select to authenticated
  using ((select private.is_member(household_id)));
create policy reports_insert on public.reports for insert to authenticated
  with check ((select private.is_member(household_id)) and created_by = (select auth.uid()) and status = 'queued');
create policy reports_delete on public.reports for delete to authenticated
  using (created_by = (select auth.uid()));

-- Operación: admin lee; escriben triggers y service_role. ai_usage también lo ve su usuario.
create policy audit_log_admin_read on public.audit_log for select to authenticated
  using ((select private.is_admin()));
create policy ai_usage_read on public.ai_usage for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy activity_log_admin_read on public.activity_log for select to authenticated
  using ((select private.is_admin()));
create policy activity_log_insert_own on public.activity_log for insert to authenticated
  with check (user_id = (select auth.uid()) and (household_id is null or (select private.is_member(household_id))));

-- ---------------------------------------------------------------------
-- Storage: buckets privados; ruta <household_id>/<archivo>
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('statements', 'statements', false, 20971520, array[
    'application/pdf', 'text/csv', 'text/plain', 'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'image/png', 'image/jpeg', 'image/heic']),
  ('reports', 'reports', false, 20971520, array[
    'application/pdf', 'text/csv',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict (id) do nothing;

create or replace function private.storage_household(name text)
returns uuid language sql immutable set search_path = '' as $$
  select case when split_part(name, '/', 1) ~ '^[0-9a-f-]{36}$' then split_part(name, '/', 1)::uuid end;
$$;
grant execute on function private.storage_household(text) to authenticated, service_role;

create policy storage_household_read on storage.objects for select to authenticated using (
  bucket_id in ('statements', 'reports') and (select private.is_member(private.storage_household(name)))
);
create policy storage_statements_insert on storage.objects for insert to authenticated with check (
  bucket_id = 'statements' and (select private.can_write(private.storage_household(name)))
);
create policy storage_household_delete on storage.objects for delete to authenticated using (
  bucket_id in ('statements', 'reports') and (select private.can_manage(private.storage_household(name)))
);
