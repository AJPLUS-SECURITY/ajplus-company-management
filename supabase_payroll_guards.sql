-- =========================================================
-- Walinzi kwenye Payroll
-- Endesha MARA MOJA kwenye Supabase SQL Editor (project: veptsbhbvmxpefmivmqc)
-- Ni salama kuiendesha tena (if not exists / drop if exists).
-- Haifuti wala haibadilishi payroll iliyopo.
-- =========================================================

-- 1) Rekodi ya payroll inaweza kuwa ya mfanyakazi (user_id) AU ya mlinzi (guard_id)
alter table payroll_records add column if not exists guard_id uuid references guards(id);
alter table payroll_records alter column user_id drop not null;

alter table payroll_records drop constraint if exists payroll_records_person_chk;
alter table payroll_records add constraint payroll_records_person_chk
  check (user_id is not null or guard_id is not null);

-- 2) Mlinzi mmoja = rekodi moja kwa mwezi
create unique index if not exists payroll_records_guard_month_uniq
  on payroll_records (guard_id, month) where guard_id is not null;

create index if not exists payroll_records_guard_idx on payroll_records (guard_id);
