// Roles na msaada wa ruhusa za kurasa.
// DMD anaruhusiwa kila ukurasa wa MD, isipokuwa vile vilivyoorodheshwa hapa.
const MD_ONLY_PATHS = new Set(['/settings'])

export const ROLE_LABELS = {
  md: 'Managing Director',
  dmd: 'Deputy Managing Director',
  admin: 'Administrator',
  fao: 'Administration & Finance Officer',
  hr: 'Human Resource',
  supervisor: 'Supervisor',
  employee: 'Mfanyakazi',
}

// allow: orodha ya roles zilizoruhusiwa, kama ilivyoandikwa kwenye App.jsx
export function roleAllowed(role, allow, path) {
  if (!allow) return true
  if (!role) return false
  if (allow.includes(role)) return true
  if (role === 'dmd' && allow.includes('md') && !MD_ONLY_PATHS.has(path)) return true
  return false
}

// "Kama MD" kwa vitufe vya ndani ya kurasa (kuhariri, kufuta n.k.)
export function isLeadership(role) {
  return role === 'md' || role === 'admin' || role === 'dmd'
}

// Login kwa namba ya mfanyakazi: AJP-E-0003 -> ajp-e-0003@staff.ajplus.co.tz
export const STAFF_DOMAIN = 'staff.ajplus.co.tz'
export function loginToEmail(login) {
  const v = String(login || '').trim()
  if (v.includes('@')) return v.toLowerCase()
  return `${v.toLowerCase()}@${STAFF_DOMAIN}`
}
