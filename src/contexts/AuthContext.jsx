import { createContext, useContext, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { loginToEmail } from '../lib/roles'

const AuthContext = createContext(null)

export function AuthProvider({ children }) {
  const [session, setSession] = useState(null)
  const [profile, setProfile] = useState(null)
  // me = my_profile(): role inayotokana na nafasi, lugha, lazima kubadilisha password
  const [me, setMe] = useState(null)
  const [loading, setLoading] = useState(true)

  async function loadProfile(authId) {
    const [{ data, error }, meRes] = await Promise.all([
      supabase
        .from('users')
        .select('id, full_name, email, status, service_line_id, role:roles(name), service_line:service_lines(id, name, code)')
        .eq('auth_id', authId)
        .single(),
      supabase.rpc('my_profile'),
    ])

    if (error) {
      console.error('Imeshindwa kupata profile:', error.message)
      setProfile(null)
      setMe(null)
      return
    }
    setProfile(data)
    // Kama 004 bado haijaendeshwa, my_profile haipo: tunaendelea na users.role kama zamani
    setMe(meRes.error ? null : meRes.data)
  }

  async function refreshProfile() {
    if (session?.user) await loadProfile(session.user.id)
  }

  useEffect(() => {
    supabase.auth.getSession().then(({ data: { session } }) => {
      setSession(session)
      if (session?.user) {
        loadProfile(session.user.id).finally(() => setLoading(false))
      } else {
        setLoading(false)
      }
    })

    const { data: listener } = supabase.auth.onAuthStateChange((_event, session) => {
      setSession(session)
      if (session?.user) {
        loadProfile(session.user.id)
      } else {
        setProfile(null)
        setMe(null)
      }
    })

    return () => listener.subscription.unsubscribe()
  }, [])

  // login = namba ya mfanyakazi (AJP-E-0003) au email
  async function login(loginId, password) {
    const { error } = await supabase.auth.signInWithPassword({ email: loginToEmail(loginId), password })
    if (error) throw error
    supabase.rpc('touch_last_login').then(() => {}, () => {})
  }

  async function logout() {
    await supabase.auth.signOut()
  }

  // Role: kutoka my_profile (inafuata nafasi, null kama akaunti imesimamishwa);
  // kama my_profile haipo bado, kutoka users.role kama zamani.
  const role = me ? me.role ?? null : profile?.role?.name ?? null
  const suspended = !!me && (me.account_status !== 'active' || !['active', 'on_leave'].includes(me.employment_status))

  const value = {
    session,
    profile,
    me,
    role,
    suspended,
    mustChangePassword: !!me?.must_change_password,
    language: me?.preferred_language ?? 'sw',
    loading,
    login,
    logout,
    refreshProfile,
  }

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth() {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth lazima itumike ndani ya AuthProvider')
  return ctx
}
