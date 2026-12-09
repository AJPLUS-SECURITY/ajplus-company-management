-- =====================================================================
-- AJPLUS-CMS · PHASE 1 · ROLLBACK (dharura tu)
-- ---------------------------------------------------------------------
-- Inarudisha database jinsi ilivyokuwa kabla ya 001/002/003:
--   * inarudisha current_user_role() ya zamani (nakala iliyohifadhiwa na 001),
--   * inaondoa majedwali, functions, views, triggers na safu mpya.
-- TAHADHARI: historia ya ajira na audit log zilizoandikwa baada ya Phase 1
-- zitapotea. Mabadiliko ya role/nafasi kwenye users yanabaki kama yalivyo.
-- =====================================================================
begin;

-- 1) Rudisha current_user_role() ya zamani
do $$
declare def text;
begin
  select definition into def from _migration_backup where name = 'current_user_role';
  if def is null then raise exception 'Nakala ya current_user_role() haipo; rollback imesimama'; end if;
  execute def;
end $$;

-- 1b) Vitu vya Phase 2 (004), kama vipo
drop view if exists v_accounts;
drop function if exists my_profile();
drop function if exists mark_password_changed();
drop function if exists touch_last_login();
drop function if exists auth_has_permission(uuid, text);
drop function if exists employee_is_executive(uuid);
drop function if exists role_for_auth(uuid);

-- 2) Functions za 002
drop function if exists create_position(jsonb);
drop function if exists set_my_language(text);
drop function if exists rehire_employee(uuid, date, uuid, text);
drop function if exists terminate_employee(uuid, date, text, text);
drop function if exists set_employment_status(uuid, text, date, text);
drop function if exists end_assignment(uuid, date, text);
drop function if exists assign_position(uuid, uuid, date, text, text, date);
drop function if exists update_employee(uuid, jsonb);
drop function if exists hire_employee(jsonb);
drop function if exists _require_employee_authority(uuid);
drop function if exists _require_position_authority(uuid);
drop function if exists _require(text);

-- 3) Triggers za audit na usawazishaji
do $$
declare t text;
begin
  foreach t in array array['users','employees','user_profiles','employee_position_assignments',
                           'employment_history','positions','departments','roles',
                           'permissions','role_permissions']
  loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists audit_%1$s on %1$I', t);
    end if;
  end loop;
end $$;

-- 4) Views, policies na majedwali mapya
drop view if exists v_employee_directory;
drop view if exists v_position_occupancy;
drop policy if exists departments_select_org on departments;
drop policy if exists departments_write_org on departments;
drop policy if exists positions_select_org on positions;
drop policy if exists positions_write_org on positions;

do $$ begin
  if to_regclass('public.guards') is not null then
    execute 'alter table guards drop column if exists employee_id';
  end if;
end $$;

drop table if exists audit_log;
drop table if exists role_permissions;
drop table if exists permissions;
drop table if exists employment_history;
drop table if exists employee_position_assignments;
drop table if exists user_profiles;
drop table if exists employees;
drop sequence if exists employee_number_seq;

-- 5) Functions za 001
drop function if exists can_see_employee(uuid, text);
drop function if exists current_user_service_line_ids();
drop function if exists current_user_department_ids();
drop function if exists has_permission(text);
drop function if exists permission_scope(text);
drop function if exists current_employee_id();
drop function if exists epa_after_change();
drop trigger if exists users_to_employees_trg on users;
drop function if exists users_to_employees();
drop function if exists sync_all_users_from_assignments();
drop function if exists sync_user_from_assignments(uuid);
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'ajplus_sync_users_daily';
  end if;
end $$;
drop function if exists epa_check_occupancy();
drop function if exists audit_row();
drop function if exists touch_updated_at();

-- 6) Safu mpya kwenye majedwali yaliyokuwepo (data ya zamani haiguswi).
--    Nafasi 6 mpya, idara 3 na role ya dmd zinabaki; hazidhuru kitu.
alter table service_lines drop column if exists department_id;

-- RLS ya departments/positions: irudi jinsi ilivyokuwa kabla
do $$
begin
  if (select definition from _migration_backup where name = 'rls_departments') = 'false' then
    alter table departments disable row level security;
  end if;
  if (select definition from _migration_backup where name = 'rls_positions') = 'false' then
    alter table positions disable row level security;
  end if;
end $$;

drop table if exists _migration_backup;
commit;
