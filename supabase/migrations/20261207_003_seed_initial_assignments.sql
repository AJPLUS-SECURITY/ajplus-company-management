-- =====================================================================
-- AJPLUS-CMS · PHASE 1 · 003 · Nafasi za mwanzo (DATA, si code)
-- ---------------------------------------------------------------------
-- Endesha BAADA ya 001 na 002. Ni salama kuiendesha zaidi ya mara moja.
-- Hapa ndipo PEKEE majina ya watu yanapoandikwa. Ni data ya mwanzo tu;
-- baadaye mabadiliko yote yanafanywa kwenye ukurasa wa Wafanyakazi.
--
-- Jinsi mtu anavyopatikana kwenye rekodi zilizopo:
--   1) kwa email (kama umeijaza hapa chini), au
--   2) kwa jina kamili linalofanana kabisa (herufi kubwa/ndogo hazijalishi).
-- Asipopatikana, rekodi mpya ya mfanyakazi inaundwa (bila login).
-- =====================================================================
begin;

do $$
declare
  v_start date := date '2026-12-07';   -- tarehe ya muundo mpya kuanza
  r record; v_emp uuid; v_pos uuid; v_role uuid;
begin
  for r in
    select * from (values
      -- jina kamili,                   email (hiari),  nafasi
      ('John Fabian Mfoi',               null::text,     'MD'),
      ('Jalina Seif Mtauka',             null,           'DMD'),
      ('Beatrice Fabian Mfoy',           null,           'AFO'),
      ('Cornel Leonard Mjinga Leo',      null,           'SUP-DC'),
      ('Mekalius Martin Mligo',          null,           'SUP-MT'),
      ('John Nathan George',             null,           'SUP-SS')
    ) as t(full_name, email, position_code)
  loop
    select id into v_pos from positions where code = r.position_code;
    if v_pos is null then raise exception 'Nafasi % haipo. Endesha 001 kwanza.', r.position_code; end if;

    v_emp := null;
    if r.email is not null then
      select id into v_emp from users where lower(email) = lower(r.email) limit 1;
    end if;
    if v_emp is null then
      select id into v_emp from users where lower(trim(full_name)) = lower(trim(r.full_name)) limit 1;
    end if;

    if v_emp is null then
      v_emp := gen_random_uuid();
      select default_role_id into v_role from positions where id = v_pos;
      insert into employees (id, full_name, email, hire_date) values (v_emp, r.full_name, lower(r.email), v_start);
      insert into users (id, full_name, email, role_id, status, hire_date)
      values (v_emp, r.full_name, lower(r.email), v_role, 'active', v_start);
      insert into employment_history (employee_id, event_type, effective_date, reason)
      values (v_emp, 'hired', v_start, 'Seed ya muundo mpya wa kampuni');
      raise notice 'Mpya: % (hana login bado)', r.full_name;
    else
      raise notice 'Amepatikana: %', r.full_name;
    end if;

    -- Tayari yuko kwenye nafasi hii? Ruka.
    if exists (select 1 from employee_position_assignments
               where employee_id = v_emp and position_id = v_pos and end_date is null) then
      continue;
    end if;

    -- Nafasi ina mtu mwingine? Usiguse; ripoti tu.
    if exists (select 1 from employee_position_assignments
               where position_id = v_pos and employee_id <> v_emp and end_date is null) then
      raise notice 'Nafasi % tayari ina mtu mwingine; % hajapangiwa', r.position_code, r.full_name;
      continue;
    end if;

    -- Funga nafasi kuu ya zamani (mf. "Supervisor" ya huduma moja)
    update employee_position_assignments
       set end_date = greatest(start_date - 1, v_start - 1), end_reason = 'Muundo mpya wa idara 3'
     where employee_id = v_emp and is_primary and end_date is null;

    insert into employee_position_assignments (employee_id, position_id, start_date, assignment_type, reason)
    values (v_emp, v_pos, v_start, 'initial', 'Uteuzi wa mwanzo wa muundo mpya');
  end loop;
end $$;

-- Ripoti: nafasi 6 za msingi na waliopo
select code, title, coalesce(employee_name, '— WAZI —') as aliyepo, start_date
from v_position_occupancy
where code in ('MD','DMD','AFO','SUP-DC','SUP-MT','SUP-SS')
order by array_position(array['MD','DMD','AFO','SUP-DC','SUP-MT','SUP-SS'], code);

commit;
