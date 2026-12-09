import { useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { useAuth } from '../contexts/AuthContext'
import './Login.css'

export default function Login() {
  const [loginId, setLoginId] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { login } = useAuth()
  const navigate = useNavigate()
  const [params] = useSearchParams()

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    setBusy(true)
    try {
      await login(loginId, password)
      const next = params.get('next') || '/'
      // Ruhusu njia za ndani tu (sio link ya nje)
      navigate(next.startsWith('/') && !next.startsWith('//') ? next : '/', { replace: true })
    } catch (err) {
      setError('Namba ya mfanyakazi/email au password sio sahihi. Tafadhali jaribu tena.')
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
        <h1 className="login-title">AJ PLUS Company Limited</h1>
        <p className="login-subtitle">Mfumo wa Uendeshaji wa Kampuni</p>

        <form className="login-form" onSubmit={handleSubmit}>
          <input
            type="text"
            placeholder="Namba ya mfanyakazi (AJP-E-0001) au email"
            value={loginId}
            onChange={(e) => setLoginId(e.target.value)}
            required
            autoComplete="username"
            autoCapitalize="characters"
            spellCheck={false}
          />
          <input
            type="password"
            placeholder="Password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            required
            autoComplete="current-password"
          />
          {error && <p className="login-error">{error}</p>}
          <button type="submit" disabled={busy}>
            {busy ? 'Inaingia...' : 'Ingia'}
          </button>
        </form>
      </div>
    </div>
  )
}
