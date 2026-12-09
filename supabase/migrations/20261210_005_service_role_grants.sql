-- =====================================================================
-- AJPLUS-CMS · PHASE 2 · 005 · Ruhusa za service_role kwenye majedwali mapya
-- ---------------------------------------------------------------------
-- API za server (api/admin-accounts.js) zinatumia service_role. Kwenye project
-- hii service_role haipati ruhusa yenyewe kwa majedwali mapya, kwa hiyo
-- tunaipa wazi. Ni salama kuiendesha zaidi ya mara moja.
-- =====================================================================
begin;

grant select, insert, update on employees, user_profiles, employee_position_assignments,
  employment_history, permissions, role_permissions to service_role;
grant select, insert on audit_log to service_role;
grant select on v_position_occupancy, v_employee_directory, v_accounts to service_role;
grant usage, select on sequence employee_number_seq to service_role;

commit;

-- Ukaguzi: inapaswa kuonyesha "true" kwa kila mstari
select t as jedwali, has_table_privilege('service_role', 'public.' || t, 'select') as service_role_inasoma
from unnest(array['employees','user_profiles','employee_position_assignments',
                  'employment_history','audit_log','users']) t;
