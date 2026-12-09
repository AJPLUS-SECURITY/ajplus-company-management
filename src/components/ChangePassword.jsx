import { useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../contexts/AuthContext'
import '../pages/Login.css'

// Inaonekana mara ya kwanza mtu anapoingia kwa password ya muda.
export default function ChangePassword() {
  const { me, refreshProfile, logout } = useAuth()
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    if (password.length < 8) return setError('Password lazima iwe na herufi 8 au zaidi.')
    if (password !== confirm) return setError('Password mbili hazifanani.')
    setBusy(true)
    try {
      const { error: upErr } = await supabase.auth.updateUser({ password })
      if (upErr) throw upErr
      const { error: rpcErr } = await supabase.rpc('mark_password_changed')
      if (rpcErr) throw rpcErr
      await refreshProfile()
    } catch (err) {
      setError(err.message || 'Imeshindwa kubadilisha password.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="login-page">
      <div className="login-card">
        <div className="login-logo">
          <img src="/logo.png" alt="AJ PLUS Company Limited" />
        </div>
        <h1 className="login-title">Karibu{me?.full_name ? `, ${me.full_name.split(' ')[0]}` : ''}</h1>
        <p className="login-subtitle">
          Weka password yako mwenyewe ili kuendelea. Usimpe mtu yeyote.
          {me?.employee_number ? ` Namba yako ya kuingia ni ${me.employee_number}.` : ''}
        </p>
        <form className="login-form" onSubmit={handleSubmit}>
          <input
            type="password"
            placeholder="Password mpya (herufi 8+)"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            required
            autoComplete="new-password"
            autoFocus
          />
          <input
            type="password"
            placeholder="Rudia password mpya"
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            required
            autoComplete="new-password"
          />
          {error && <p className="login-error">{error}</p>}
          <button type="submit" disabled={busy}>
            {busy ? 'Inahifadhi...' : 'Hifadhi password'}
          </button>
          <button type="button" className="btn-cancel" onClick={logout} style={{ marginTop: 8 }}>
            Toka
          </button>
        </form>
      </div>
    </div>
  )
}
