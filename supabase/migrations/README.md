# Supabase migrations — AJPLUS-CMS

Endesha faili hizi kwenye **Supabase SQL Editor** (project `veptsbhbvmxpefmivmqc`),
moja baada ya nyingine, kwa mpangilio huu. Kila faili ni transaction moja:
ikishindwa, hakuna kinachobadilika.

| # | Faili | Inafanya nini |
|---|---|---|
| 1 | `20261207_001_org_structure.sql` | Idara 3, nafasi 6, majedwali mapya (employees, user_profiles, employee_position_assignments, employment_history, permissions, role_permissions, audit_log), functions za ruhusa, RLS, audit |
| 2 | `20261207_002_employee_lifecycle.sql` | Functions: hire_employee, update_employee, assign_position, end_assignment, set_employment_status, terminate_employee, rehire_employee, set_my_language, create_position |
| 3 | `20261207_003_seed_initial_assignments.sql` | Uteuzi wa mwanzo wa watu 6 (data tu). Mwishoni inaonyesha jedwali la nafasi na waliopo |
| — | `20261207_rollback_phase1.sql` | Dharura tu: inarudisha database jinsi ilivyokuwa kabla ya 001 |

## Baada ya kuendesha

1. Ingia kwenye CMS kama MD, FAO na Supervisor; kurasa zote za zamani zinapaswa kufanya kazi kama kawaida.
2. Ripoti ya 003 inapaswa kuonyesha nafasi 6, kila moja na mtu wake. Mtu aliyeandikwa "Mpya" hakupatikana kwa jina kwenye `users`; ana rekodi ya mfanyakazi bila login.

## Sheria muhimu

- Hakuna jina la mfanyakazi ndani ya code au constraints. Majina yapo kwenye 003 kama data ya mwanzo tu.
- Wafanyakazi, nafasi, historia na audit vinaandikwa kupitia functions za 002 tu (RLS inazuia kuandika moja kwa moja).
- `current_user_role()` ina jina lilelile; policies zote za zamani zinaendelea kufanya kazi. Sasa inarudisha `null` kwa akaunti iliyosimamishwa au mfanyakazi aliyeondoka, kwa hiyo anazuiwa papo hapo.
- HR (kuajiri, kuhamisha, kusimamisha, kumaliza ajira): MD, DMD na admin. FAO na HR wanaona tu.
- DMD hawezi kumgusa MD wala kupanga nafasi za uongozi (MD, DMD, AFO). Hakuna anayeweza kubadilisha ajira yake mwenyewe.
