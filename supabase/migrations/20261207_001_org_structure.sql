-- =====================================================================
-- AJPLUS-CMS · PHASE 1 · 001 · Muundo wa kampuni (idara, nafasi, wafanyakazi)
-- ---------------------------------------------------------------------
-- Endesha kwenye Supabase SQL Editor (project: veptsbhbvmxpefmivmqc).
-- * Ni salama kuiendesha zaidi ya mara moja (if not exists / on conflict).
-- * Inaendeshwa ndani ya transaction moja: ikishindwa popote, HAKUNA
--   kinachobadilika.
-- * HAIFUTI data yoyote na haibadilishi skrini yoyote ya mfumo.
-- * Hakuna jina la mfanyakazi ndani ya faili hii. Majina yako kwenye
--   seed (003) tu, kama data.
-- =====================================================================
begin;

-- ---------------------------------------------------------------------
-- 0) UKAGUZI WA AWALI: hakikisha majedwali tunayoyategemea yapo
-- ---------------------------------------------------------------------
do $$
declare missing text;
begin
  select string_agg(t, ', ') into missing
  from unnest(array['users','roles','departments','positions','service_lines']) t
  where to_regclass('public.' || t) is null;
  if missing is not null then
    raise exception 'Migration imesimama: majedwali haya hayapo: %', missing;
  end if;

  select string_agg(c, ', ') into missing
  from unnest(array['auth_id','full_name','email','role_id','status','department_id','position_id','hire_date']) c
  where not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'users' and column_name = c);
  if missing is not null then
    raise exception 'Migration imesimama: users haina safu hizi: %', missing;
  end if;

  if to_regprocedure('public.current_user_role()') is null then
    raise exception 'Migration imesimama: function current_user_role() haipo';
  end if;
end $$;

-- Hifadhi nakala ya current_user_role() ya sasa kwa ajili ya rollback
create table if not exists _migration_backup (
  name text primary key,
  definition text not null,
  saved_at timestamptz not null default now()
);
insert into _migration_backup (name, definition)
select 'current_user_role', pg_get_functiondef('public.current_user_role()'::regprocedure)
on conflict (name) do nothing;
-- Kumbuka kama RLS ilikuwa imewashwa kwenye departments/positions kabla
insert into _migration_backup (name, definition)
select 'rls_' || c.relname, c.relrowsecurity::text
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relname in ('departments','positions')
on conflict (name) do nothing;
alter table _migration_backup enable row level security;
revoke all on _migration_backup from authenticated, anon;

-- ---------------------------------------------------------------------
-- 1) IDARA (departments) — zipo, tunaongeza safu
-- ---------------------------------------------------------------------
alter table departments add column if not exists code text;
alter table departments add column if not exists name_sw text;
alter table departments add column if not exists name_en text;
alter table departments add column if not exists is_core boolean not null default false;
alter table departments add column if not exists is_active boolean not null default true;
alter table departments add column if not exists created_at timestamptz not null default now();
create unique index if not exists departments_code_uniq on departments (code) where code is not null;

-- Idara 3 za kudumu. Kama idara yenye jina hilo tayari ipo, tunaitumia.
update departments set code = 'DC' where code is null and name ilike 'deep clean%'
  and not exists (select 1 from departments where code = 'DC');
update departments set code = 'MT' where code is null and (name ilike 'media%tech%' or name ilike 'media & technology')
  and not exists (select 1 from departments where code = 'MT');
update departments set code = 'SS' where code is null and name ilike 'security%'
  and not exists (select 1 from departments where code = 'SS');

insert into departments (name, code, name_sw, name_en, is_core)
select v.name, v.code, v.name_sw, v.name_en, true
from (values
  ('Deep Cleaning',      'DC', 'Usafi wa Kina',        'Deep Cleaning'),
  ('Media & Technology', 'MT', 'Media na Teknolojia',  'Media & Technology'),
  ('Security Services',  'SS', 'Huduma za Ulinzi',     'Security Services')
) as v(name, code, name_sw, name_en)
where not exists (select 1 from departments d where d.code = v.code);

update departments set
  is_core = true,
  name_sw = coalesce(name_sw, case code when 'DC' then 'Usafi wa Kina' when 'MT' then 'Media na Teknolojia' else 'Huduma za Ulinzi' end),
  name_en = coalesce(name_en, case code when 'DC' then 'Deep Cleaning' when 'MT' then 'Media & Technology' else 'Security Services' end)
where code in ('DC','MT','SS');

-- ---------------------------------------------------------------------
-- 2) HUDUMA (service_lines) → kila moja ni ya idara moja
-- ---------------------------------------------------------------------
alter table service_lines add column if not exists department_id uuid references departments(id);
update service_lines set department_id = (select id from departments where code = 'SS')
  where department_id is null and name ilike '%secur%';
update service_lines set department_id = (select id from departments where code = 'DC')
  where department_id is null and name ilike '%clean%';
update service_lines set department_id = (select id from departments where code = 'MT')
  where department_id is null and (name ilike '%visual%' or name ilike '%media%' or name ilike '%tech%');

-- ---------------------------------------------------------------------
-- 3) ROLES — zipo; tunaongeza DMD na viwango vya kuidhinisha fedha
-- ---------------------------------------------------------------------
alter table roles add column if not exists name_sw text;
alter table roles add column if not exists name_en text;
alter table roles add column if not exists rank integer;
alter table roles add column if not exists is_system boolean not null default true;
-- null = hakuna kikomo (kiasi chochote)
alter table roles add column if not exists expense_approval_max numeric(14,2);

insert into roles (name) select 'dmd' where not exists (select 1 from roles where name = 'dmd');

update roles r set
  name_sw = v.name_sw, name_en = v.name_en, rank = v.rank, expense_approval_max = v.lim
from (values
  ('md',         'Mkurugenzi Mtendaji',              'Managing Director',                 100, null::numeric),
  ('admin',      'Msimamizi wa Mfumo',               'System Administrator',               95, null),
  ('dmd',        'Naibu Mkurugenzi Mtendaji',        'Deputy Managing Director',           90, 1000000),
  ('fao',        'Afisa Utawala na Fedha',           'Administration & Finance Officer',   80, 1000000),
  ('hr',         'Rasilimali Watu',                  'Human Resources',                    70, 0),
  ('supervisor', 'Msimamizi wa Idara',               'Department Supervisor',              60, 99999.99),
  ('employee',   'Mfanyakazi',                       'Employee',                           10, 0)
) as v(name, name_sw, name_en, rank, lim)
where r.name = v.name;

-- ---------------------------------------------------------------------
-- 4) NAFASI (positions) — zipo; tunaongeza safu
-- ---------------------------------------------------------------------
alter table positions add column if not exists code text;
alter table positions add column if not exists title_sw text;
alter table positions add column if not exists title_en text;
alter table positions add column if not exists reports_to_position_id uuid references positions(id);
alter table positions add column if not exists default_role_id uuid references roles(id);
alter table positions add column if not exists max_occupants integer not null default 1;
alter table positions add column if not exists is_executive boolean not null default false;
alter table positions add column if not exists is_active boolean not null default true;
alter table positions add column if not exists created_at timestamptz not null default now();
create unique index if not exists positions_code_uniq on positions (code) where code is not null;
alter table positions drop constraint if exists positions_max_occupants_chk;
alter table positions add constraint positions_max_occupants_chk check (max_occupants >= 1);

-- Nafasi zilizopo zenye watu wengi (mf. "Supervisor" ya zamani) zisivunje sheria mpya
update positions p set max_occupants = greatest(p.max_occupants, x.n)
from (select position_id, count(*)::int n from users where position_id is not null group by position_id) x
where x.position_id = p.id;

-- Nafasi 6 za msingi (za kudumu)
insert into positions (title, code, title_sw, title_en, department_id, default_role_id, is_executive, base_salary)
select v.title, v.code, v.title_sw, v.title_en,
       (select id from departments where code = v.dept),
       (select id from roles where name = v.role),
       v.exec, 0
from (values
  ('Managing Director',                'MD',     'Mkurugenzi Mtendaji',          'Managing Director',                null, 'md',         true),
  ('Deputy Managing Director',         'DMD',    'Naibu Mkurugenzi Mtendaji',    'Deputy Managing Director',         null, 'dmd',        true),
  ('Administration & Finance Officer', 'AFO',    'Afisa Utawala na Fedha',       'Administration & Finance Officer', null, 'fao',        true),
  ('Deep Cleaning Supervisor',         'SUP-DC', 'Msimamizi wa Usafi wa Kina',   'Deep Cleaning Supervisor',         'DC', 'supervisor', false),
  ('Media & Technology Supervisor',    'SUP-MT', 'Msimamizi wa Media na Teknolojia', 'Media & Technology Supervisor', 'MT', 'supervisor', false),
  ('Security Supervisor',              'SUP-SS', 'Msimamizi wa Ulinzi',          'Security Supervisor',              'SS', 'supervisor', false)
) as v(title, code, title_sw, title_en, dept, role, exec)
where not exists (select 1 from positions p where p.code = v.code);

update positions set reports_to_position_id = (select id from positions where code = 'MD')
  where code in ('DMD','AFO') and reports_to_position_id is null;
update positions set reports_to_position_id = (select id from positions where code = 'DMD')
  where code in ('SUP-DC','SUP-MT','SUP-SS') and reports_to_position_id is null;

-- ---------------------------------------------------------------------
-- 5) WAFANYAKAZI (employees) — jipya. id = users.id kwa waliopo
-- ---------------------------------------------------------------------
create sequence if not exists employee_number_seq;

create table if not exists employees (
  id uuid primary key default gen_random_uuid(),
  employee_number text not null unique
    default ('AJP-E-' || lpad(nextval('employee_number_seq')::text, 4, '0')),
  full_name text not null,
  email text,
  phone text,
  national_id text,
  date_of_birth date,
  gender text check (gender in ('M','F')),
  address text,
  emergency_contact_name text,
  emergency_contact_phone text,
  bank_name text,
  bank_account_number text,
  nssf_number text,
  tin_number text,
  employment_status text not null default 'active'
    check (employment_status in ('active','suspended','on_leave','terminated')),
  hire_date date,
  end_date date,
  end_reason text,
  notes text,
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint employees_dates_chk check (end_date is null or hire_date is null or end_date >= hire_date)
);
create unique index if not exists employees_national_id_uniq on employees (national_id)
  where national_id is not null and national_id <> '';
create index if not exists employees_status_idx on employees (employment_status);

-- Nakili kila mtu aliyepo kwenye users (id ileile, ili payroll na historia viendelee)
insert into employees (id, full_name, email, phone, national_id, hire_date, end_date,
                       bank_name, bank_account_number, nssf_number, tin_number, employment_status)
select u.id, u.full_name, u.email, u.phone, u.national_id, u.hire_date, u.termination_date,
       u.bank_name, u.bank_account_number, u.nssf_number, u.tin_number,
       case when coalesce(u.status, 'active') = 'active' then 'active'
            when u.status in ('terminated','inactive','deactivated','former') then 'terminated'
            else 'suspended' end
from users u
where not exists (select 1 from employees e where e.id = u.id);

-- ---------------------------------------------------------------------
-- 6) AKAUNTI ZA LOGIN (user_profiles) — jipya. id = employees.id
-- ---------------------------------------------------------------------
create table if not exists user_profiles (
  id uuid primary key references employees(id),
  auth_id uuid unique,
  account_status text not null default 'active'
    check (account_status in ('active','suspended','disabled')),
  preferred_language text not null default 'sw' check (preferred_language in ('sw','en')),
  role_override_id uuid references roles(id),
  must_change_password boolean not null default false,
  last_login_at timestamptz,
  disabled_at timestamptz,
  disabled_by uuid references employees(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into user_profiles (id, auth_id, account_status)
select u.id, u.auth_id,
       case when coalesce(u.status, 'active') = 'active' then 'active' else 'suspended' end
from users u
where u.auth_id is not null
  and not exists (select 1 from user_profiles p where p.id = u.id);

-- ---------------------------------------------------------------------
-- 7) NANI YUKO NAFASI GANI (employee_position_assignments)
-- ---------------------------------------------------------------------
create table if not exists employee_position_assignments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references employees(id),
  position_id uuid not null references positions(id),
  start_date date not null default current_date,
  end_date date,
  is_primary boolean not null default true,
  is_acting boolean not null default false,
  assignment_type text not null default 'hire'
    check (assignment_type in ('initial','hire','transfer','promotion','acting','replacement','rehire','demotion')),
  reason text,
  end_reason text,
  approved_by uuid references employees(id),
  created_by uuid references employees(id),
  ended_by uuid references employees(id),
  created_at timestamptz not null default now(),
  -- end_date = siku ya mwisho kazini. end_date = start_date - 1 maana yake uteuzi
  -- ulifutwa kabla haujaanza (unabaki kwenye historia).
  constraint epa_dates_chk check (end_date is null or end_date >= start_date - 1)
);
alter table employee_position_assignments drop constraint if exists epa_dates_chk;
alter table employee_position_assignments add constraint epa_dates_chk
  check (end_date is null or end_date >= start_date - 1);
create index if not exists epa_employee_idx on employee_position_assignments (employee_id);
create index if not exists epa_position_idx on employee_position_assignments (position_id);
-- Mtu ana nafasi kuu (primary) moja tu isiyo na tarehe ya mwisho
create unique index if not exists epa_one_open_primary
  on employee_position_assignments (employee_id) where is_primary and end_date is null;

-- Nafasi isizidi idadi ya watu inayoruhusiwa kwa tarehe zinazopishana
create or replace function epa_check_occupancy() returns trigger
language plpgsql security definer set search_path = public as $$
declare cap int; taken int; pos_active boolean;
begin
  select max_occupants, is_active into cap, pos_active from positions where id = new.position_id;
  if not pos_active and tg_op = 'INSERT' then
    raise exception 'Nafasi hii imezimwa; haiwezi kupangiwa mtu';
  end if;
  select count(*) into taken
  from employee_position_assignments a
  where a.position_id = new.position_id
    and a.id <> new.id
    and daterange(a.start_date, case when a.end_date is null then 'infinity'::date else a.end_date + 1 end, '[)')
        && daterange(new.start_date, case when new.end_date is null then 'infinity'::date else new.end_date + 1 end, '[)');
  if taken >= cap then
    raise exception 'Nafasi hii tayari ina mtu kwa tarehe hizo (kikomo ni %). Funga nafasi ya aliyepo kwanza.', cap
      using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists epa_check_occupancy_trg on employee_position_assignments;
create trigger epa_check_occupancy_trg before insert or update of position_id, start_date, end_date
  on employee_position_assignments for each row execute function epa_check_occupancy();

-- Nafasi za watu waliopo (kutoka users.position_id)
insert into employee_position_assignments (employee_id, position_id, start_date, assignment_type, reason)
select u.id, u.position_id, coalesce(u.hire_date, current_date), 'initial', 'Imehamishwa kutoka users.position_id'
from users u
join employees e on e.id = u.id and e.employment_status <> 'terminated'
where u.position_id is not null
  and not exists (select 1 from employee_position_assignments a where a.employee_id = u.id);

-- ---------------------------------------------------------------------
-- 8) HISTORIA YA AJIRA (employment_history) — kuongeza tu
-- ---------------------------------------------------------------------
create table if not exists employment_history (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references employees(id),
  event_type text not null check (event_type in
    ('hired','suspended','reinstated','on_leave','returned','resigned','terminated','rehired','profile_migrated')),
  effective_date date not null default current_date,
  reason text,
  recorded_by uuid references employees(id),
  created_at timestamptz not null default now()
);
create index if not exists eh_employee_idx on employment_history (employee_id);

insert into employment_history (employee_id, event_type, effective_date, reason)
select e.id, 'profile_migrated', current_date, 'Rekodi ilihamishwa kutoka users (Phase 1)'
from employees e
where not exists (select 1 from employment_history h where h.employee_id = e.id);

-- ---------------------------------------------------------------------
-- 9) RUHUSA (permissions + role_permissions)
-- ---------------------------------------------------------------------
create table if not exists permissions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  module text not null,
  description_sw text,
  description_en text
);

create table if not exists role_permissions (
  role_id uuid not null references roles(id),
  permission_id uuid not null references permissions(id),
  scope text not null default 'all' check (scope in ('all','department','own')),
  primary key (role_id, permission_id)
);

insert into permissions (code, module, description_sw, description_en) values
  ('org.view',                     'org',        'Kuona org chart na nafasi zilizo wazi', 'View org chart and vacancies'),
  ('employees.view',               'employees',  'Kuona orodha ya wafanyakazi',           'View employee directory'),
  ('employees.view_sensitive',     'employees',  'Kuona NIDA, benki, NSSF, TIN',          'View sensitive employee data'),
  ('employees.manage',             'employees',  'Kuongeza na kuhariri wafanyakazi',      'Add and edit employees'),
  ('assignments.manage',           'employees',  'Kupanga na kuhamisha nafasi',           'Assign and transfer positions'),
  ('assignments.manage_executive', 'employees',  'Kupanga MD, DMD na Admin & FAO',        'Assign executive positions'),
  ('employment.suspend',           'employees',  'Kusimamisha na kurudisha kazini',       'Suspend and reinstate'),
  ('employment.terminate',         'employees',  'Kumaliza ajira',                        'End employment'),
  ('employment.rehire',            'employees',  'Kumrudisha aliyeondoka',                'Rehire former employees'),
  ('positions.manage',             'org',        'Kuunda na kuzima nafasi',               'Create and deactivate positions'),
  ('departments.manage',           'org',        'Kusimamia idara',                       'Manage departments'),
  ('accounts.manage',              'accounts',   'Kuunda na kuzima akaunti za login',     'Create and disable login accounts'),
  ('accounts.reset_password',      'accounts',   'Kubadilisha password ya mwingine',      'Reset other users'' passwords'),
  ('roles.manage',                 'accounts',   'Kubadilisha roles na ruhusa',           'Change roles and permissions'),
  ('audit.view',                   'audit',      'Kuona audit log',                       'View audit log')
on conflict (code) do nothing;

-- Matrix ya ruhusa (maamuzi ya 7 Des 2026):
-- * HR (kuajiri, kuhamisha, kusimamisha): MD na DMD tu.
-- * admin ana mamlaka kama MD.
-- * fao na hr wanaona tu.
insert into role_permissions (role_id, permission_id, scope)
select r.id, p.id, v.scope
from (values
  ('md','org.view','all'), ('md','employees.view','all'), ('md','employees.view_sensitive','all'),
  ('md','employees.manage','all'), ('md','assignments.manage','all'), ('md','assignments.manage_executive','all'),
  ('md','employment.suspend','all'), ('md','employment.terminate','all'), ('md','employment.rehire','all'),
  ('md','positions.manage','all'), ('md','departments.manage','all'), ('md','accounts.manage','all'),
  ('md','accounts.reset_password','all'), ('md','roles.manage','all'), ('md','audit.view','all'),

  ('admin','org.view','all'), ('admin','employees.view','all'), ('admin','employees.view_sensitive','all'),
  ('admin','employees.manage','all'), ('admin','assignments.manage','all'), ('admin','assignments.manage_executive','all'),
  ('admin','employment.suspend','all'), ('admin','employment.terminate','all'), ('admin','employment.rehire','all'),
  ('admin','positions.manage','all'), ('admin','departments.manage','all'), ('admin','accounts.manage','all'),
  ('admin','accounts.reset_password','all'), ('admin','roles.manage','all'), ('admin','audit.view','all'),

  ('dmd','org.view','all'), ('dmd','employees.view','all'), ('dmd','employees.view_sensitive','all'),
  ('dmd','employees.manage','all'), ('dmd','assignments.manage','all'),
  ('dmd','employment.suspend','all'), ('dmd','employment.terminate','all'), ('dmd','employment.rehire','all'),
  ('dmd','accounts.manage','all'), ('dmd','accounts.reset_password','all'), ('dmd','audit.view','all'),

  ('fao','org.view','all'), ('fao','employees.view','all'), ('fao','employees.view_sensitive','all'),
  ('hr','org.view','all'), ('hr','employees.view','all'), ('hr','employees.view_sensitive','all'),
  ('supervisor','org.view','all'), ('supervisor','employees.view','department'),
  ('employee','org.view','all'), ('employee','employees.view','own')
) as v(role, perm, scope)
join roles r on r.name = v.role
join permissions p on p.code = v.perm
on conflict (role_id, permission_id) do nothing;

-- ---------------------------------------------------------------------
-- 10) AUDIT LOG
-- ---------------------------------------------------------------------
create table if not exists audit_log (
  id bigint generated always as identity primary key,
  occurred_at timestamptz not null default now(),
  actor_auth_id uuid,
  actor_employee_id uuid,
  action text not null,
  table_name text not null,
  row_id text,
  old_data jsonb,
  new_data jsonb
);
create index if not exists audit_log_table_row_idx on audit_log (table_name, row_id);
create index if not exists audit_log_occurred_idx on audit_log (occurred_at desc);

-- ---------------------------------------------------------------------
-- 11) FUNCTIONS ZA RUHUSA
-- ---------------------------------------------------------------------
-- Mfanyakazi wa akaunti iliyoingia (null kama akaunti au ajira imesimamishwa)
create or replace function current_employee_id() returns uuid
language sql stable security definer set search_path = public as $$
  select u.id
  from users u
  left join user_profiles up on up.id = u.id
  left join employees e on e.id = u.id
  where u.auth_id = auth.uid()
    and coalesce(up.account_status, 'active') = 'active'
    and coalesce(e.employment_status, 'active') in ('active','on_leave')
  limit 1
$$;

-- Jina lilelile ili policies zote zilizopo ziendelee kufanya kazi.
-- Sasa inarudisha null kwa akaunti iliyosimamishwa, kwa hiyo inazuiwa papo hapo.
-- Role inatoka (kwa mpangilio): role_override -> nafasi kuu iliyo hai leo -> users.role_id.
-- Kwa hiyo uteuzi wenye tarehe ya baadaye unaanza kufanya kazi siku yake bila kusubiri.
create or replace function current_user_role() returns text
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
  where u.auth_id = auth.uid()
    and coalesce(up.account_status, 'active') = 'active'
    and coalesce(e.employment_status, 'active') in ('active','on_leave')
  limit 1
$$;

create or replace function permission_scope(p_code text) returns text
language sql stable security definer set search_path = public as $$
  select case max(case rp.scope when 'all' then 3 when 'department' then 2 else 1 end)
           when 3 then 'all' when 2 then 'department' when 1 then 'own' end
  from role_permissions rp
  join roles r on r.id = rp.role_id
  join permissions p on p.id = rp.permission_id
  where r.name = current_user_role() and p.code = p_code
$$;

create or replace function has_permission(p_code text) returns boolean
language sql stable security definer set search_path = public as $$
  select permission_scope(p_code) is not null
$$;

-- Idara za nafasi anazoshikilia mtu leo
create or replace function current_user_department_ids() returns setof uuid
language sql stable security definer set search_path = public as $$
  select distinct p.department_id
  from employee_position_assignments a
  join positions p on p.id = a.position_id
  where a.employee_id = current_employee_id()
    and a.start_date <= current_date
    and (a.end_date is null or a.end_date >= current_date)
    and p.department_id is not null
$$;

-- Huduma (service_lines) za idara za mtu — kwa moduli za fedha/stock baadaye
create or replace function current_user_service_line_ids() returns setof uuid
language sql stable security definer set search_path = public as $$
  select sl.id from service_lines sl
  where sl.department_id in (select current_user_department_ids())
$$;

-- Je, mfanyakazi huyu yuko ndani ya wigo wa ruhusa yangu?
create or replace function can_see_employee(p_employee uuid, p_code text default 'employees.view') returns boolean
language sql stable security definer set search_path = public as $$
  select case permission_scope(p_code)
    when 'all' then true
    when 'department' then p_employee = current_employee_id() or exists (
      select 1 from employee_position_assignments a
      join positions p on p.id = a.position_id
      where a.employee_id = p_employee
        and (a.end_date is null or a.end_date >= current_date)
        and p.department_id in (select current_user_department_ids()))
    when 'own' then p_employee = current_employee_id()
    else false end
$$;

-- ---------------------------------------------------------------------
-- 12) AUDIT TRIGGER
-- ---------------------------------------------------------------------
create or replace function audit_row() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid text;
begin
  rid := coalesce(
    (case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end) ->> 'id',
    (case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end) ->> 'role_id');
  insert into audit_log (actor_auth_id, actor_employee_id, action, table_name, row_id, old_data, new_data)
  values (auth.uid(),
          (select u.id from users u where u.auth_id = auth.uid() limit 1),
          lower(tg_op), tg_table_name, rid,
          case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) end,
          case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) end);
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['users','employees','user_profiles','employee_position_assignments',
                           'employment_history','positions','departments','roles',
                           'permissions','role_permissions']
  loop
    execute format('drop trigger if exists audit_%1$s on %1$I', t);
    execute format('create trigger audit_%1$s after insert or update or delete on %1$I
                    for each row execute function audit_row()', t);
  end loop;
end $$;

create or replace function touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists employees_touch on employees;
create trigger employees_touch before update on employees for each row execute function touch_updated_at();
drop trigger if exists user_profiles_touch on user_profiles;
create trigger user_profiles_touch before update on user_profiles for each row execute function touch_updated_at();

-- ---------------------------------------------------------------------
-- 13) USAWAZISHAJI: users ifuate nafasi kuu ya mtu (wakati wa mpito)
-- ---------------------------------------------------------------------
-- Dashboard, menyu na moduli zote za sasa zinasoma users.role_id,
-- department_id na position_id. Trigger hii inazifanya zifuate nafasi.
create or replace function sync_user_from_assignments(p_employee uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cur record; emp_status text;
begin
  select employment_status into emp_status from employees where id = p_employee;

  select a.position_id, p.department_id, p.default_role_id into cur
  from employee_position_assignments a
  join positions p on p.id = a.position_id
  where a.employee_id = p_employee and a.is_primary
    and a.start_date <= current_date
    and (a.end_date is null or a.end_date >= current_date)
  order by a.start_date desc
  limit 1;

  if found then
    update users set
      position_id = cur.position_id,
      department_id = cur.department_id,
      role_id = coalesce(cur.default_role_id, role_id)
    where id = p_employee;
  elsif emp_status in ('terminated') then
    update users set position_id = null where id = p_employee;
  else
    -- Hana nafasi kuu leo: anabaki na role yake isipokuwa role ilitokana na nafasi
    update users set position_id = null,
      role_id = case when role_id in (select default_role_id from positions where default_role_id is not null)
                     and (select name from roles where id = role_id) not in ('md','admin')
                     then (select id from roles where name = 'employee') else role_id end
    where id = p_employee;
  end if;
end $$;

create or replace function epa_after_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform sync_user_from_assignments(coalesce(new.employee_id, old.employee_id));
  return null;
end $$;
drop trigger if exists epa_sync_users on employee_position_assignments;
create trigger epa_sync_users after insert or update on employee_position_assignments
  for each row execute function epa_after_change();

-- Kinyume chake: mabadiliko yanayofanywa moja kwa moja kwenye users (ukurasa wa
-- zamani wa Wafanyakazi, au akaunti mpya iliyoundwa kwa mkono Supabase) yaingie
-- kwenye employees na user_profiles pia.
create or replace function users_to_employees() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into employees (id, full_name, email, phone, national_id, hire_date,
                           bank_name, bank_account_number, nssf_number, tin_number)
    values (new.id, new.full_name, new.email, new.phone, new.national_id, new.hire_date,
            new.bank_name, new.bank_account_number, new.nssf_number, new.tin_number)
    on conflict (id) do nothing;
  else
    update employees e set
      full_name = new.full_name, email = new.email, phone = new.phone,
      national_id = new.national_id, hire_date = new.hire_date, bank_name = new.bank_name,
      bank_account_number = new.bank_account_number, nssf_number = new.nssf_number,
      tin_number = new.tin_number
    where e.id = new.id
      and (e.full_name, e.email, e.phone, e.national_id, e.hire_date, e.bank_name,
           e.bank_account_number, e.nssf_number, e.tin_number)
          is distinct from
          (new.full_name, new.email, new.phone, new.national_id, new.hire_date, new.bank_name,
           new.bank_account_number, new.nssf_number, new.tin_number);
  end if;
  if new.auth_id is not null then
    insert into user_profiles (id, auth_id) values (new.id, new.auth_id)
    on conflict (id) do update set auth_id = excluded.auth_id
      where user_profiles.auth_id is distinct from excluded.auth_id;
  end if;
  return null;
end $$;
drop trigger if exists users_to_employees_trg on users;
create trigger users_to_employees_trg after insert or update on users
  for each row execute function users_to_employees();

-- Usawazishaji wa kila siku (kwa uteuzi wenye tarehe ya baadaye na waliomaliza muda)
create or replace function sync_all_users_from_assignments() returns integer
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from employees loop
    perform sync_user_from_assignments(r.id); n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function sync_all_users_from_assignments() from public, authenticated, anon;

-- Kama pg_cron imewashwa kwenye Supabase, panga usawazishaji kila siku saa 6 usiku (EAT)
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'ajplus_sync_users_daily';
    perform cron.schedule('ajplus_sync_users_daily', '5 21 * * *', 'select public.sync_all_users_from_assignments()');
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 14) WALINZI: kiungo cha hiari na mfanyakazi (hakuna kinachobadilika leo)
-- ---------------------------------------------------------------------
do $$ begin
  if to_regclass('public.guards') is not null then
    execute 'alter table guards add column if not exists employee_id uuid references employees(id)';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 15) VIEWS
-- ---------------------------------------------------------------------
create or replace view v_position_occupancy with (security_invoker = true) as
select p.id as position_id, p.code, p.title, p.title_sw, p.title_en,
       p.department_id, d.name as department_name, d.code as department_code,
       p.reports_to_position_id, p.is_executive, p.max_occupants, p.is_active,
       a.id as assignment_id, a.employee_id, e.full_name as employee_name,
       e.employee_number, a.start_date, a.is_acting,
       (a.id is null) as is_vacant
from positions p
left join departments d on d.id = p.department_id
left join employee_position_assignments a on a.position_id = p.id
  and a.start_date <= current_date and (a.end_date is null or a.end_date >= current_date)
left join employees e on e.id = a.employee_id
where p.is_active;

-- Orodha ya wafanyakazi bila taarifa nyeti; inachuja kwa wigo wa mtazamaji
create or replace view v_employee_directory as
select e.id, e.employee_number, e.full_name, e.email, e.phone, e.employment_status,
       e.hire_date, e.end_date,
       a.position_id, p.title as position_title, p.title_sw, p.title_en,
       p.department_id, d.name as department_name, d.code as department_code,
       up.auth_id is not null as has_login, up.account_status
from employees e
left join lateral (
  select x.position_id from employee_position_assignments x
  where x.employee_id = e.id and x.is_primary
    and x.start_date <= current_date and (x.end_date is null or x.end_date >= current_date)
  order by x.start_date desc limit 1) a on true
left join positions p on p.id = a.position_id
left join departments d on d.id = p.department_id
left join user_profiles up on up.id = e.id
where can_see_employee(e.id);

-- ---------------------------------------------------------------------
-- 16) RLS
-- ---------------------------------------------------------------------
alter table employees enable row level security;
alter table user_profiles enable row level security;
alter table employee_position_assignments enable row level security;
alter table employment_history enable row level security;
alter table permissions enable row level security;
alter table role_permissions enable row level security;
alter table audit_log enable row level security;
alter table departments enable row level security;
alter table positions enable row level security;

-- Kusoma
drop policy if exists employees_select on employees;
create policy employees_select on employees for select to authenticated
  using (id = current_employee_id() or can_see_employee(id, 'employees.view_sensitive'));

drop policy if exists user_profiles_select on user_profiles;
create policy user_profiles_select on user_profiles for select to authenticated
  using (id = current_employee_id() or has_permission('accounts.manage'));

drop policy if exists epa_select on employee_position_assignments;
create policy epa_select on employee_position_assignments for select to authenticated
  using (can_see_employee(employee_id));

drop policy if exists eh_select on employment_history;
create policy eh_select on employment_history for select to authenticated
  using (employee_id = current_employee_id() or can_see_employee(employee_id, 'employees.view_sensitive'));

drop policy if exists permissions_select on permissions;
create policy permissions_select on permissions for select to authenticated using (current_user_role() is not null);
drop policy if exists role_permissions_select on role_permissions;
create policy role_permissions_select on role_permissions for select to authenticated using (current_user_role() is not null);
drop policy if exists audit_log_select on audit_log;
create policy audit_log_select on audit_log for select to authenticated using (has_permission('audit.view'));

drop policy if exists departments_select_org on departments;
create policy departments_select_org on departments for select to authenticated using (current_user_role() is not null);
drop policy if exists positions_select_org on positions;
create policy positions_select_org on positions for select to authenticated using (current_user_role() is not null);

-- Kuandika idara na nafasi: kwa ruhusa tu (Employees.jsx ya sasa inaendelea kufanya kazi kwa MD/admin)
drop policy if exists departments_write_org on departments;
create policy departments_write_org on departments for all to authenticated
  using (has_permission('departments.manage')) with check (has_permission('departments.manage'));
drop policy if exists positions_write_org on positions;
create policy positions_write_org on positions for all to authenticated
  using (has_permission('positions.manage')) with check (has_permission('positions.manage'));

-- Wafanyakazi, nafasi, historia na audit vinaandikwa kupitia functions (002) tu.
grant select on employees, user_profiles, employee_position_assignments, employment_history,
  permissions, role_permissions, audit_log, v_position_occupancy, v_employee_directory to authenticated;
revoke insert, update, delete on employees, user_profiles, employee_position_assignments,
  employment_history, permissions, role_permissions, audit_log from authenticated, anon;
revoke all on employees, user_profiles, employee_position_assignments, employment_history,
  permissions, role_permissions, audit_log, v_position_occupancy, v_employee_directory from anon;

grant execute on function current_employee_id(), current_user_role(), permission_scope(text),
  has_permission(text), current_user_department_ids(), current_user_service_line_ids(),
  can_see_employee(uuid, text) to authenticated;
revoke execute on function sync_user_from_assignments(uuid) from public, authenticated, anon;

commit;
