-- =====================================================================
-- AJPLUS-CMS · PHASE 1 · 002 · Functions za mzunguko wa maisha ya mfanyakazi
-- ---------------------------------------------------------------------
-- Endesha BAADA ya 001. Ni salama kuiendesha zaidi ya mara moja.
-- Kila function:
--   * inakagua ruhusa ya anayeiita (has_permission),
--   * inafanya hatua zote kwa pamoja (ikishindwa moja, hakuna kinachobadilika),
--   * inaandika employment_history; audit_log inaandikwa na triggers.
-- Hakuna function inayofuta mfanyakazi.
-- =====================================================================
begin;

-- Msaidizi: kataa kama huna ruhusa
create or replace function _require(p_code text) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not has_permission(p_code) then
    raise exception 'Huna ruhusa (%)', p_code using errcode = '42501';
  end if;
end $$;

-- Msaidizi: nafasi za uongozi (MD, DMD, AFO) zinahitaji ruhusa ya ziada
create or replace function _require_position_authority(p_position uuid) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from positions where id = p_position and is_executive) then
    perform _require('assignments.manage_executive');
  end if;
end $$;

-- Msaidizi: kumgusa mtu anayeshikilia nafasi ya uongozi kunahitaji ruhusa ya ziada
create or replace function _require_employee_authority(p_employee uuid) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if p_employee = current_employee_id() then
    raise exception 'Huwezi kubadilisha ajira au nafasi yako mwenyewe' using errcode = '42501';
  end if;
  if exists (select 1 from employee_position_assignments a join positions p on p.id = a.position_id
             where a.employee_id = p_employee and p.is_executive
               and (a.end_date is null or a.end_date >= current_date)) then
    perform _require('assignments.manage_executive');
  end if;
end $$;

-- ---------------------------------------------------------------------
-- KUAJIRI: hire_employee(jsonb) → id ya mfanyakazi mpya
-- p: full_name*, email, phone, national_id, date_of_birth, gender, address,
--    emergency_contact_name, emergency_contact_phone, bank_name,
--    bank_account_number, nssf_number, tin_number, hire_date, position_id, notes
-- ---------------------------------------------------------------------
create or replace function hire_employee(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid := gen_random_uuid(); v_hire date; v_pos uuid; v_role uuid;
begin
  perform _require('employees.manage');
  if coalesce(trim(p->>'full_name'), '') = '' then
    raise exception 'Jina kamili linahitajika';
  end if;
  v_hire := coalesce((p->>'hire_date')::date, current_date);
  v_pos := nullif(p->>'position_id', '')::uuid;
  if v_pos is not null then perform _require_position_authority(v_pos); end if;

  insert into employees (id, full_name, email, phone, national_id, date_of_birth, gender, address,
    emergency_contact_name, emergency_contact_phone, bank_name, bank_account_number,
    nssf_number, tin_number, hire_date, notes, created_by)
  values (new_id, trim(p->>'full_name'), nullif(lower(trim(p->>'email')), ''), nullif(p->>'phone',''),
    nullif(p->>'national_id',''), nullif(p->>'date_of_birth','')::date, nullif(p->>'gender',''),
    nullif(p->>'address',''), nullif(p->>'emergency_contact_name',''), nullif(p->>'emergency_contact_phone',''),
    nullif(p->>'bank_name',''), nullif(p->>'bank_account_number',''), nullif(p->>'nssf_number',''),
    nullif(p->>'tin_number',''), v_hire, nullif(p->>'notes',''), current_employee_id());

  -- Rekodi ya users (moduli za sasa kama payroll zinaitegemea). Bila login bado.
  select id into v_role from roles where name = 'employee';
  insert into users (id, full_name, email, role_id, status, phone, national_id, hire_date,
                     bank_name, bank_account_number, nssf_number, tin_number)
  values (new_id, trim(p->>'full_name'), nullif(lower(trim(p->>'email')), ''), v_role, 'active',
          nullif(p->>'phone',''), nullif(p->>'national_id',''), v_hire, nullif(p->>'bank_name',''),
          nullif(p->>'bank_account_number',''), nullif(p->>'nssf_number',''), nullif(p->>'tin_number',''));

  insert into employment_history (employee_id, event_type, effective_date, reason, recorded_by)
  values (new_id, 'hired', v_hire, nullif(p->>'reason',''), current_employee_id());

  if v_pos is not null then
    insert into employee_position_assignments (employee_id, position_id, start_date, assignment_type, created_by, approved_by)
    values (new_id, v_pos, v_hire, 'hire', current_employee_id(), current_employee_id());
  end if;
  return new_id;
end $$;

-- ---------------------------------------------------------------------
-- KUHARIRI PROFILE: update_employee(id, jsonb) — sehemu zilizotumwa tu
-- ---------------------------------------------------------------------
create or replace function update_employee(p_id uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _require('employees.manage');
  if not exists (select 1 from employees where id = p_id) then raise exception 'Mfanyakazi hajapatikana'; end if;
  if p_id <> coalesce(current_employee_id(), gen_random_uuid()) then
    perform _require_employee_authority(p_id);
  end if;

  update employees set
    full_name = coalesce(nullif(trim(p->>'full_name'), ''), full_name),
    email = case when p ? 'email' then nullif(lower(trim(p->>'email')), '') else email end,
    phone = case when p ? 'phone' then nullif(p->>'phone','') else phone end,
    national_id = case when p ? 'national_id' then nullif(p->>'national_id','') else national_id end,
    date_of_birth = case when p ? 'date_of_birth' then nullif(p->>'date_of_birth','')::date else date_of_birth end,
    gender = case when p ? 'gender' then nullif(p->>'gender','') else gender end,
    address = case when p ? 'address' then nullif(p->>'address','') else address end,
    emergency_contact_name = case when p ? 'emergency_contact_name' then nullif(p->>'emergency_contact_name','') else emergency_contact_name end,
    emergency_contact_phone = case when p ? 'emergency_contact_phone' then nullif(p->>'emergency_contact_phone','') else emergency_contact_phone end,
    bank_name = case when p ? 'bank_name' then nullif(p->>'bank_name','') else bank_name end,
    bank_account_number = case when p ? 'bank_account_number' then nullif(p->>'bank_account_number','') else bank_account_number end,
    nssf_number = case when p ? 'nssf_number' then nullif(p->>'nssf_number','') else nssf_number end,
    tin_number = case when p ? 'tin_number' then nullif(p->>'tin_number','') else tin_number end,
    hire_date = case when p ? 'hire_date' then nullif(p->>'hire_date','')::date else hire_date end,
    notes = case when p ? 'notes' then nullif(p->>'notes','') else notes end
  where id = p_id;

  -- Weka users sawa (moduli za sasa zinasoma huko)
  update users u set full_name = e.full_name, email = e.email, phone = e.phone,
    national_id = e.national_id, hire_date = e.hire_date, bank_name = e.bank_name,
    bank_account_number = e.bank_account_number, nssf_number = e.nssf_number, tin_number = e.tin_number
  from employees e where e.id = p_id and u.id = p_id;
end $$;

-- ---------------------------------------------------------------------
-- KUPANGA / KUHAMISHA / KUPANDISHA / KUKAIMU: assign_position(...)
-- p_type: hire | transfer | promotion | demotion | replacement | acting | rehire
-- Isipokuwa kukaimu, nafasi kuu ya sasa inafungwa siku moja kabla.
-- ---------------------------------------------------------------------
create or replace function assign_position(
  p_employee uuid, p_position uuid, p_start date default current_date,
  p_type text default 'transfer', p_reason text default null, p_end date default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid; v_status text; v_acting boolean := (p_type = 'acting');
begin
  perform _require('assignments.manage');
  perform _require_employee_authority(p_employee);
  perform _require_position_authority(p_position);

  select employment_status into v_status from employees where id = p_employee;
  if v_status is null then raise exception 'Mfanyakazi hajapatikana'; end if;
  if v_status = 'terminated' then raise exception 'Mfanyakazi huyu ameondoka. Tumia rehire_employee kwanza.'; end if;
  if v_acting and p_end is null then raise exception 'Kukaimu kunahitaji tarehe ya mwisho'; end if;

  if not v_acting then
    update employee_position_assignments
       set end_date = greatest(start_date - 1, p_start - 1), ended_by = current_employee_id(),
           end_reason = coalesce(p_reason, p_type)
     where employee_id = p_employee and is_primary and end_date is null;
  end if;

  insert into employee_position_assignments
    (employee_id, position_id, start_date, end_date, is_primary, is_acting, assignment_type, reason, created_by, approved_by)
  values (p_employee, p_position, p_start, p_end, not v_acting, v_acting, p_type, p_reason,
          current_employee_id(), current_employee_id())
  returning id into new_id;
  return new_id;
end $$;

-- KUFUNGA NAFASI moja (mf. kumtoa Supervisor bila mbadala; nafasi inakuwa WAZI)
create or replace function end_assignment(p_assignment uuid, p_end date default current_date, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare a record;
begin
  perform _require('assignments.manage');
  select * into a from employee_position_assignments where id = p_assignment;
  if not found then raise exception 'Nafasi hiyo haijapatikana'; end if;
  perform _require_employee_authority(a.employee_id);
  perform _require_position_authority(a.position_id);
  update employee_position_assignments
     set end_date = greatest(start_date - 1, p_end), end_reason = p_reason, ended_by = current_employee_id()
   where id = p_assignment;
end $$;

-- ---------------------------------------------------------------------
-- KUSIMAMISHA / KURUDISHA / LIKIZO: set_employment_status(...)
-- p_status: suspended | active | on_leave
-- ---------------------------------------------------------------------
create or replace function set_employment_status(
  p_employee uuid, p_status text, p_effective date default current_date, p_reason text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare v_old text; v_event text;
begin
  perform _require('employment.suspend');
  perform _require_employee_authority(p_employee);
  if p_status not in ('suspended','active','on_leave') then raise exception 'Status si sahihi: %', p_status; end if;
  select employment_status into v_old from employees where id = p_employee;
  if v_old is null then raise exception 'Mfanyakazi hajapatikana'; end if;
  if v_old = 'terminated' then raise exception 'Mfanyakazi ameondoka. Tumia rehire_employee.'; end if;
  if v_old = p_status then return; end if;

  v_event := case p_status when 'suspended' then 'suspended'
                           when 'on_leave' then 'on_leave'
                           else case v_old when 'on_leave' then 'returned' else 'reinstated' end end;

  update employees set employment_status = p_status where id = p_employee;
  update users set status = case p_status when 'suspended' then 'suspended' else 'active' end where id = p_employee;
  update user_profiles set
    account_status = case p_status when 'suspended' then 'suspended' else 'active' end,
    disabled_at = case p_status when 'suspended' then now() else null end,
    disabled_by = case p_status when 'suspended' then current_employee_id() else null end
  where id = p_employee;

  insert into employment_history (employee_id, event_type, effective_date, reason, recorded_by)
  values (p_employee, v_event, p_effective, p_reason, current_employee_id());
end $$;

-- ---------------------------------------------------------------------
-- KUMALIZA AJIRA: terminate_employee(...)  p_type: terminated | resigned
-- Nafasi zote zinafungwa (zinakuwa WAZI), akaunti inazimwa.
-- ---------------------------------------------------------------------
create or replace function terminate_employee(
  p_employee uuid, p_end date default current_date, p_type text default 'terminated', p_reason text default null
) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _require('employment.terminate');
  perform _require_employee_authority(p_employee);
  if p_type not in ('terminated','resigned') then raise exception 'Aina si sahihi: %', p_type; end if;
  if not exists (select 1 from employees where id = p_employee and employment_status <> 'terminated') then
    raise exception 'Mfanyakazi hajapatikana au tayari ameondoka';
  end if;

  update employee_position_assignments
     set end_date = greatest(start_date - 1, p_end), end_reason = coalesce(p_reason, p_type), ended_by = current_employee_id()
   where employee_id = p_employee and (end_date is null or end_date > p_end);

  update employees set employment_status = 'terminated', end_date = p_end, end_reason = p_reason where id = p_employee;
  update users set status = 'inactive', termination_date = p_end where id = p_employee;
  update user_profiles set account_status = 'disabled', disabled_at = now(), disabled_by = current_employee_id()
   where id = p_employee;

  insert into employment_history (employee_id, event_type, effective_date, reason, recorded_by)
  values (p_employee, p_type, p_end, p_reason, current_employee_id());

  perform sync_user_from_assignments(p_employee);
end $$;

-- ---------------------------------------------------------------------
-- KUMRUDISHA ALIYEONDOKA: rehire_employee(...)
-- Rekodi ileile; historia ya zamani inabaki.
-- ---------------------------------------------------------------------
create or replace function rehire_employee(
  p_employee uuid, p_start date default current_date, p_position uuid default null, p_reason text default null
) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _require('employment.rehire');
  perform _require_employee_authority(p_employee);
  if not exists (select 1 from employees where id = p_employee and employment_status = 'terminated') then
    raise exception 'Anayerudishwa lazima awe ameondoka (terminated)';
  end if;

  update employees set employment_status = 'active', hire_date = p_start, end_date = null, end_reason = null
   where id = p_employee;
  update users set status = 'active', termination_date = null, hire_date = p_start where id = p_employee;
  -- Akaunti inabaki imezimwa hadi MD/DMD aifungue tena kwa password mpya (Phase 2)

  insert into employment_history (employee_id, event_type, effective_date, reason, recorded_by)
  values (p_employee, 'rehired', p_start, p_reason, current_employee_id());

  if p_position is not null then
    perform _require_position_authority(p_position);
    insert into employee_position_assignments (employee_id, position_id, start_date, assignment_type, reason, created_by, approved_by)
    values (p_employee, p_position, p_start, 'rehire', p_reason, current_employee_id(), current_employee_id());
  end if;
end $$;

-- ---------------------------------------------------------------------
-- LUGHA: kila mtu anachagua lugha yake
-- ---------------------------------------------------------------------
create or replace function set_my_language(p_lang text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_lang not in ('sw','en') then raise exception 'Lugha si sahihi'; end if;
  update user_profiles set preferred_language = p_lang where id = current_employee_id();
end $$;

-- ---------------------------------------------------------------------
-- NAFASI MPYA (mf. Msaidizi wa HR) — kwa wenye positions.manage
-- ---------------------------------------------------------------------
create or replace function create_position(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  perform _require('positions.manage');
  if coalesce(trim(p->>'title'), '') = '' then raise exception 'Jina la nafasi linahitajika'; end if;
  insert into positions (title, code, title_sw, title_en, department_id, reports_to_position_id,
                         default_role_id, max_occupants, base_salary)
  values (trim(p->>'title'), nullif(upper(trim(p->>'code')), ''), nullif(p->>'title_sw',''), nullif(p->>'title_en',''),
          nullif(p->>'department_id','')::uuid, nullif(p->>'reports_to_position_id','')::uuid,
          coalesce(nullif(p->>'default_role_id','')::uuid, (select id from roles where name = 'employee')),
          coalesce(nullif(p->>'max_occupants','')::int, 1), coalesce(nullif(p->>'base_salary','')::numeric, 0))
  returning id into new_id;
  return new_id;
end $$;

-- Haki za kuita functions
revoke execute on function _require(text), _require_position_authority(uuid), _require_employee_authority(uuid)
  from public, anon;
grant execute on function hire_employee(jsonb), update_employee(uuid, jsonb),
  assign_position(uuid, uuid, date, text, text, date), end_assignment(uuid, date, text),
  set_employment_status(uuid, text, date, text), terminate_employee(uuid, date, text, text),
  rehire_employee(uuid, date, uuid, text), set_my_language(text), create_position(jsonb)
  to authenticated;
revoke execute on function hire_employee(jsonb), update_employee(uuid, jsonb),
  assign_position(uuid, uuid, date, text, text, date), end_assignment(uuid, date, text),
  set_employment_status(uuid, text, date, text), terminate_employee(uuid, date, text, text),
  rehire_employee(uuid, date, uuid, text), set_my_language(text), create_position(jsonb)
  from anon, public;
grant execute on function hire_employee(jsonb), update_employee(uuid, jsonb),
  assign_position(uuid, uuid, date, text, text, date), end_assignment(uuid, date, text),
  set_employment_status(uuid, text, date, text), terminate_employee(uuid, date, text, text),
  rehire_employee(uuid, date, uuid, text), set_my_language(text), create_position(jsonb)
  to authenticated;

commit;
