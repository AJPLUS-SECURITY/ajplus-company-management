-- =====================================================================
-- AJPLUS-CMS · PHASE 2 · 004 · Akaunti binafsi
-- ---------------------------------------------------------------------
-- Endesha BAADA ya 001-003. Ni salama kuiendesha zaidi ya mara moja.
-- * role_for_auth(): role ya mtu yeyote kwa auth id (kwa API ya server)
-- * my_profile(): taarifa za aliyeingia (role, nafasi, lugha, lazima
--   kubadilisha password) kwa mfumo wa mbele (AuthContext)
-- * mark_password_changed(): baada ya mtu kubadilisha password ya muda
-- =====================================================================
begin;

-- Role ya akaunti yoyote (null kama imesimamishwa / mfanyakazi ameondoka)
create or replace function role_for_auth(p_auth uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(ro.name,
                  (select pr.name
                     from employee_position_assignments a
                     join positions p on p.id = a.position_id
                     join roles pr on pr.id = p.default_role_id
                    where a.employee_id = u.id and a.is_primary
                      and a.start_date <= current_date
                      and (a.end_date is null or a.end_date >= current_date)
                    order by a.start_date desc limit 1),
                  r.name)
  from users u
  left join roles r on r.id = u.role_id
  left join user_profiles up on up.id = u.id
  left join roles ro on ro.id = up.role_override_id
  left join employees e on e.id = u.id
  where u.auth_id = p_auth
    and coalesce(up.account_status, 'active') = 'active'
    and coalesce(e.employment_status, 'active') in ('active','on_leave')
  limit 1
$$;

-- current_user_role() sasa inatumia role_for_auth (tabia ileile)
create or replace function current_user_role() returns text
language sql stable security definer set search_path = public as $$
  select role_for_auth(auth.uid())
$$;

-- Ruhusa ya akaunti yoyote (kwa API ya server inayotumia service_role)
create or replace function auth_has_permission(p_auth uuid, p_code text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from role_permissions rp
    join roles r on r.id = rp.role_id
    join permissions p on p.id = rp.permission_id
    where r.name = role_for_auth(p_auth) and p.code = p_code)
$$;

-- Je, mfanyakazi huyu anashikilia nafasi ya uongozi leo?
create or replace function employee_is_executive(p_employee uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from employee_position_assignments a
    join positions p on p.id = a.position_id
    where a.employee_id = p_employee and p.is_executive
      and a.start_date <= current_date
      and (a.end_date is null or a.end_date >= current_date))
$$;

-- Taarifa za aliyeingia
create or replace function my_profile() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'employee_id', u.id,
    'employee_number', e.employee_number,
    'full_name', coalesce(e.full_name, u.full_name),
    'role', role_for_auth(auth.uid()),
    'account_status', coalesce(up.account_status, 'active'),
    'employment_status', coalesce(e.employment_status, 'active'),
    'preferred_language', coalesce(up.preferred_language, 'sw'),
    'must_change_password', coalesce(up.must_change_password, false),
    'position', (select jsonb_build_object('id', p.id, 'code', p.code, 'title', p.title,
                                           'title_sw', p.title_sw, 'title_en', p.title_en)
                   from employee_position_assignments a join positions p on p.id = a.position_id
                  where a.employee_id = u.id and a.is_primary
                    and a.start_date <= current_date
                    and (a.end_date is null or a.end_date >= current_date)
                  order by a.start_date desc limit 1),
    'department_ids', coalesce((select jsonb_agg(d) from current_user_department_ids() d), '[]'::jsonb),
    'service_line_ids', coalesce((select jsonb_agg(s) from current_user_service_line_ids() s), '[]'::jsonb)
  )
  from users u
  left join employees e on e.id = u.id
  left join user_profiles up on up.id = u.id
  where u.auth_id = auth.uid()
  limit 1
$$;

-- Baada ya kubadilisha password ya muda
create or replace function mark_password_changed() returns void
language sql security definer set search_path = public as $$
  update user_profiles set must_change_password = false, last_login_at = now()
  where auth_id = auth.uid()
$$;

-- Kumbukumbu ya mara ya mwisho kuingia
create or replace function touch_last_login() returns void
language sql security definer set search_path = public as $$
  update user_profiles set last_login_at = now() where auth_id = auth.uid()
$$;

-- Orodha ya akaunti kwa ukurasa wa Akaunti/Login (wenye accounts.manage)
create or replace view v_accounts as
select e.id as employee_id, e.employee_number, e.full_name, e.employment_status,
       u.email as login_email, up.auth_id is not null as has_login,
       coalesce(up.account_status, case when u.auth_id is null then null else 'active' end) as account_status,
       up.must_change_password, up.last_login_at,
       r.name as base_role,
       pos.code as position_code, pos.title as position_title,
       employee_is_executive(e.id) as is_executive
from employees e
join users u on u.id = e.id
left join user_profiles up on up.id = e.id
left join roles r on r.id = u.role_id
left join lateral (
  select p.code, p.title from employee_position_assignments a join positions p on p.id = a.position_id
  where a.employee_id = e.id and a.is_primary and a.start_date <= current_date
    and (a.end_date is null or a.end_date >= current_date)
  order by a.start_date desc limit 1) pos on true
where has_permission('accounts.manage');

grant select on v_accounts to authenticated;
revoke all on v_accounts from anon;
grant execute on function my_profile(), mark_password_changed(), touch_last_login() to authenticated;
revoke execute on function my_profile(), mark_password_changed(), touch_last_login() from anon;
revoke execute on function role_for_auth(uuid), auth_has_permission(uuid, text) from public, anon, authenticated;
grant execute on function role_for_auth(uuid), auth_has_permission(uuid, text), employee_is_executive(uuid) to service_role;
grant execute on function employee_is_executive(uuid) to authenticated;

commit;
