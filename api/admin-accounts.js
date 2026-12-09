// =====================================================================
// /api/admin-accounts — akaunti binafsi za wafanyakazi (Phase 2)
// ---------------------------------------------------------------------
// POST { action, employee_id, password? }
//   create  : unda login kwa namba ya mfanyakazi (password ya muda)
//   reset   : weka password mpya ya muda (lazima aibadilishe akiingia)
//   suspend : simamisha login (hawezi kuingia; RLS inamzuia papo hapo)
//   enable  : rudisha login iliyosimamishwa
//
// Login = namba ya mfanyakazi. Anwani ya ndani: ajp-e-0003@staff.ajplus.co.tz
// (haitumi barua pepe yoyote; ni kitambulisho cha Supabase Auth tu).
//
// Ruhusa: accounts.manage (MD, DMD, admin). Kumgusa MD/DMD/AFO kunahitaji
// assignments.manage_executive (MD, admin). Huwezi kujigusa mwenyewe.
// =====================================================================
/* global process */
import { createClient } from '@supabase/supabase-js'
import crypto from 'node:crypto'

const supabaseAdmin = createClient(
  process.env.SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY,
  { auth: { persistSession: false, autoRefreshToken: false } }
)

const STAFF_DOMAIN = 'staff.ajplus.co.tz'
const BAN_FOREVER = '876000h' // miaka 100

export function staffEmail(employeeNumber) {
  return `${String(employeeNumber).trim().toLowerCase()}@${STAFF_DOMAIN}`
}

// Password ya muda inayosomeka: herufi 4 + tarakimu 4 + herufi 2, bila herufi zinazochanganya
function tempPassword() {
  const letters = 'abcdefghjkmnpqrstuvwxyz'
  const upper = 'ABCDEFGHJKMNPQRSTUVWXYZ'
  const pick = (set, n) => Array.from(crypto.randomBytes(n), (b) => set[b % set.length]).join('')
  const digits = String(crypto.randomInt(1000, 10000))
  return pick(upper, 1) + pick(letters, 3) + '-' + digits + '-' + pick(letters, 2)
}

async function hasPermission(authId, code) {
  const { data, error } = await supabaseAdmin.rpc('auth_has_permission', { p_auth: authId, p_code: code })
  if (error) throw new Error(error.message)
  return data === true
}

async function audit(actorAuthId, action, employeeId, details) {
  // Kumbukumbu ya ziada ya kitendo cha akaunti (mabadiliko ya jedwali tayari yanarekodiwa na triggers)
  await supabaseAdmin.from('audit_log').insert({
    actor_auth_id: actorAuthId,
    action: `account.${action}`,
    table_name: 'auth.users',
    row_id: employeeId,
    new_data: details,
  })
}

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ error: 'Method not allowed' })

  const token = (req.headers.authorization || '').replace('Bearer ', '')
  if (!token) return res.status(401).json({ error: 'Hauna ruhusa' })

  const { data: caller, error: callerError } = await supabaseAdmin.auth.getUser(token)
  if (callerError || !caller?.user) return res.status(401).json({ error: 'Token si sahihi' })
  const callerAuthId = caller.user.id

  const { action, employee_id: employeeId, password } = req.body || {}
  if (!['create', 'reset', 'suspend', 'enable'].includes(action)) {
    return res.status(400).json({ error: 'Kitendo si sahihi' })
  }
  if (!employeeId) return res.status(400).json({ error: 'employee_id inahitajika' })

  try {
    const permCode = action === 'reset' ? 'accounts.reset_password' : 'accounts.manage'
    if (!(await hasPermission(callerAuthId, permCode))) {
      return res.status(403).json({ error: 'Huna ruhusa ya kusimamia akaunti' })
    }

    const { data: target, error: targetError } = await supabaseAdmin
      .from('users')
      .select('id, auth_id, full_name')
      .eq('id', employeeId)
      .single()
    const { data: emp, error: empError } = await supabaseAdmin
      .from('employees')
      .select('employee_number, employment_status')
      .eq('id', employeeId)
      .single()
    if (targetError || empError) {
      // Onyesha sababu halisi (mf. ruhusa ya service_role kwenye jedwali)
      const reason = (targetError || empError).message
      return res.status(500).json({ error: `Imeshindwa kusoma rekodi ya mfanyakazi: ${reason}` })
    }
    if (!target || !emp) {
      return res.status(404).json({ error: 'Mfanyakazi hajapatikana' })
    }

    if (target.auth_id === callerAuthId) {
      return res.status(403).json({ error: 'Huwezi kubadilisha akaunti yako mwenyewe hapa' })
    }

    const { data: isExec } = await supabaseAdmin.rpc('employee_is_executive', { p_employee: employeeId })
    if (isExec && !(await hasPermission(callerAuthId, 'assignments.manage_executive'))) {
      return res.status(403).json({ error: 'Akaunti za MD, DMD na Admin & FAO zinasimamiwa na MD tu' })
    }

    // ------------------------------------------------------------- create
    if (action === 'create') {
      if (target.auth_id) return res.status(409).json({ error: `${target.full_name} tayari ana akaunti` })
      if (!['active', 'on_leave'].includes(emp.employment_status)) {
        return res.status(409).json({ error: 'Akaunti inaundwa kwa mfanyakazi aliye kazini tu' })
      }
      const pass = typeof password === 'string' && password.length >= 8 ? password : tempPassword()
      const { data: created, error: createError } = await supabaseAdmin.auth.admin.createUser({
        email: staffEmail(emp.employee_number),
        password: pass,
        email_confirm: true,
        user_metadata: { employee_number: emp.employee_number, full_name: target.full_name },
      })
      if (createError) return res.status(500).json({ error: createError.message })

      const authId = created.user.id
      const { error: linkError } = await supabaseAdmin.from('users').update({ auth_id: authId }).eq('id', employeeId)
      if (linkError) {
        await supabaseAdmin.auth.admin.deleteUser(authId) // usiache akaunti isiyounganishwa
        return res.status(500).json({ error: linkError.message })
      }
      await supabaseAdmin.from('user_profiles').upsert({
        id: employeeId, auth_id: authId, account_status: 'active', must_change_password: true,
      })
      await audit(callerAuthId, 'create', employeeId, { employee_number: emp.employee_number })
      return res.status(200).json({
        success: true,
        login: emp.employee_number,
        temp_password: pass,
        message: `Akaunti ya ${target.full_name} imeundwa`,
      })
    }

    if (!target.auth_id) return res.status(409).json({ error: `${target.full_name} hana akaunti bado` })

    // -------------------------------------------------------------- reset
    if (action === 'reset') {
      const pass = typeof password === 'string' && password.length >= 8 ? password : tempPassword()
      const { error } = await supabaseAdmin.auth.admin.updateUserById(target.auth_id, { password: pass })
      if (error) return res.status(500).json({ error: error.message })
      await supabaseAdmin.from('user_profiles').update({ must_change_password: true }).eq('id', employeeId)
      await audit(callerAuthId, 'reset', employeeId, {})
      return res.status(200).json({
        success: true,
        login: emp.employee_number,
        temp_password: pass,
        message: `Password ya ${target.full_name} imewekwa upya`,
      })
    }

    // ---------------------------------------------------- suspend / enable
    const suspend = action === 'suspend'
    if (!suspend && !['active', 'on_leave'].includes(emp.employment_status)) {
      return res.status(409).json({ error: 'Mfanyakazi huyu hayuko kazini; mrudishe kazini kwanza' })
    }
    const { error: banError } = await supabaseAdmin.auth.admin.updateUserById(target.auth_id, {
      ban_duration: suspend ? BAN_FOREVER : 'none',
    })
    if (banError) return res.status(500).json({ error: banError.message })
    await supabaseAdmin.from('user_profiles').update({
      account_status: suspend ? 'disabled' : 'active',
      disabled_at: suspend ? new Date().toISOString() : null,
    }).eq('id', employeeId)
    await audit(callerAuthId, action, employeeId, {})
    return res.status(200).json({
      success: true,
      message: suspend ? `Login ya ${target.full_name} imezimwa` : `Login ya ${target.full_name} imerudishwa`,
    })
  } catch (err) {
    return res.status(500).json({ error: err.message || 'Tatizo la server' })
  }
}
