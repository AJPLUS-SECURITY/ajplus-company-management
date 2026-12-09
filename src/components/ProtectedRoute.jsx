import { Navigate, useLocation } from 'react-router-dom'
import { useAuth } from '../contexts/AuthContext'
import { roleAllowed } from '../lib/roles'
import ChangePassword from './ChangePassword'

export default function ProtectedRoute({ children, allow }) {
  const { session, profile, role, suspended, mustChangePassword, loading, logout } = useAuth()
  const location = useLocation()

  if (loading) {
    return <div className="page-loading">Inapakia...</div>
  }

  if (!session) {
    const next = location.pathname + location.search
    return <Navigate to={"/login?next=" + encodeURIComponent(next)} replace />
  }

  if (!profile) {
    return <div className="page-loading">Tatizo: profile haipo. Wasiliana na Admin.</div>
  }

  if (suspended) {
    return (
      <div className="page-loading">
        <p>Akaunti yako imesimamishwa. Wasiliana na MD au DMD.</p>
        <button className="btn-cancel" onClick={logout}>Toka</button>
      </div>
    )
  }

  // Password ya muda: lazima aibadilishe kabla ya kuendelea
  if (mustChangePassword) {
    return <ChangePassword />
  }

  if (!roleAllowed(role, allow, location.pathname)) {
    return <div className="page-loading">Huna ruhusa ya kuona ukurasa huu.</div>
  }

  return children
}
