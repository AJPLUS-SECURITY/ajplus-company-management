import { useEffect, useMemo, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../contexts/AuthContext'
import './UserManagement.css'

// Akaunti/Login: kila mfanyakazi na hali ya login yake (Phase 2).
// Login ni namba ya mfanyakazi; password ya muda inaonyeshwa MARA MOJA tu.

const STATUS_LABEL = {
  active: 'Hai',
  suspended: 'Imesimamishwa',
  disabled: 'Imezimwa',
}

async function callAccounts(action, employeeId) {
  const { data: sessionData } = await supabase.auth.getSession()
  const token = sessionData?.session?.access_token
  const res = await fetch('/api/admin-accounts', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ action, employee_id: employeeId }),
  })
  let data = {}
  try { data = await res.json() } catch { /* jibu si JSON */ }
  if (!res.ok) throw new Error(data.error || 'Imeshindwa')
  return data
}

function fetchAccounts() {
  return supabase.from('v_accounts').select('*').order('full_name', { ascending: true })
}

function formatDate(v) {
  if (!v) return '—'
  return new Date(v).toLocaleString('sw-TZ', { dateStyle: 'medium', timeStyle: 'short' })
}

export default function UserManagement() {
  const { me } = useAuth()
  const [rows, setRows] = useState([])
  const [loading, setLoading] = useState(true)
  const [busyId, setBusyId] = useState(null)
  const [message, setMessage] = useState(null)
  const [secret, setSecret] = useState(null) // { name, login, temp_password }
  const [filter, setFilter] = useState('all')
  const [q, setQ] = useState('')
  const [confirm, setConfirm] = useState(null) // { action, row }

  function applyResult({ data, error }) {
    if (error) {
      setMessage({ type: 'error', text: `Imeshindwa kupakia akaunti: ${error.message}. Hakikisha SQL ya 004 imeendeshwa.` })
      setRows([])
    } else {
      setRows(data ?? [])
    }
    setLoading(false)
  }

  async function load() {
    applyResult(await fetchAccounts())
  }

  useEffect(() => {
    let alive = true
    fetchAccounts().then((res) => { if (alive) applyResult(res) })
    return () => { alive = false }
  }, [])

  const visible = useMemo(() => {
    const term = q.trim().toLowerCase()
    return rows.filter((r) => {
      if (r.employment_status === 'terminated' && filter !== 'former') return false
      if (filter === 'no_login' && r.has_login) return false
      if (filter === 'login' && !r.has_login) return false
      if (filter === 'former' && r.employment_status !== 'terminated') return false
      if (!term) return true
      return [r.full_name, r.employee_number, r.position_title, r.login_email]
        .filter(Boolean).some((v) => v.toLowerCase().includes(term))
    })
  }, [rows, filter, q])

  const counts = useMemo(() => ({
    noLogin: rows.filter((r) => !r.has_login && r.employment_status !== 'terminated').length,
    login: rows.filter((r) => r.has_login && r.employment_status !== 'terminated').length,
  }), [rows])

  async function run(action, row) {
    setConfirm(null)
    setBusyId(row.employee_id)
    setMessage(null)
    try {
      const data = await callAccounts(action, row.employee_id)
      if (data.temp_password) {
        setSecret({ name: row.full_name, login: data.login, temp_password: data.temp_password })
      }
      setMessage({ type: 'success', text: data.message })
      await load()
    } catch (err) {
      setMessage({ type: 'error', text: err.message })
    } finally {
      setBusyId(null)
    }
  }

  async function copySecret() {
    if (!secret) return
    const text = `AJ PLUS CMS\nNamba ya kuingia: ${secret.login}\nPassword ya muda: ${secret.temp_password}\nUtaombwa kuweka password yako mwenyewe ukiingia mara ya kwanza.`
    try { await navigator.clipboard.writeText(text) } catch { /* mtumiaji anaweza kunakili kwa mkono */ }
  }

  if (loading) return <div className="page-loading">Inapakia akaunti...</div>

  return (
    <div className="acc">
      <div className="panel">
        <div className="panel-header-row">
          <p className="panel-title">Akaunti za login</p>
          <span className="acc-counts">{counts.login} wana login · {counts.noLogin} hawana</span>
        </div>
        <p className="acc-help">
          Kila mfanyakazi anaingia kwa <b>namba yake ya mfanyakazi</b> na password yake mwenyewe.
          Ukiunda akaunti, utaona password ya muda mara moja tu; mpe mhusika, naye ataibadilisha akiingia.
        </p>

        {message && (
          <p className={message.type === 'error' ? 'login-error' : 'reset-success'} role="status">{message.text}</p>
        )}

        {secret && (
          <div className="acc-secret" role="alert">
            <p className="acc-secret-title">Mpe {secret.name} taarifa hizi (zinaonekana mara moja tu)</p>
            <dl>
              <dt>Namba ya kuingia</dt><dd>{secret.login}</dd>
              <dt>Password ya muda</dt><dd className="acc-mono">{secret.temp_password}</dd>
            </dl>
            <div className="acc-actions">
              <button className="btn-approve" onClick={copySecret}>Nakili</button>
              <button className="btn-cancel" onClick={() => setSecret(null)}>Nimeshampa, funga</button>
            </div>
          </div>
        )}

        <div className="acc-tools">
          <input
            type="search"
            placeholder="Tafuta jina, namba au nafasi"
            value={q}
            onChange={(e) => setQ(e.target.value)}
          />
          <div className="acc-filters" role="tablist">
            {[
              ['all', 'Wote'],
              ['no_login', 'Hawana login'],
              ['login', 'Wana login'],
              ['former', 'Walioondoka'],
            ].map(([key, label]) => (
              <button
                key={key}
                className={filter === key ? 'acc-chip on' : 'acc-chip'}
                onClick={() => setFilter(key)}
                role="tab"
                aria-selected={filter === key}
              >
                {label}
              </button>
            ))}
          </div>
        </div>

        <div className="row-list">
          {visible.length === 0 && <p className="panel-empty">Hakuna akaunti kwenye kundi hili.</p>}
          {visible.map((r) => {
            const self = r.employee_id === me?.employee_id
            const busy = busyId === r.employee_id
            const status = r.has_login ? (r.account_status || 'active') : null
            return (
              <div key={r.employee_id} className="row-item acc-row">
                <div className="acc-who">
                  <p className="row-title">
                    {r.full_name}
                    {r.is_executive && <span className="acc-badge exec">Uongozi</span>}
                  </p>
                  <p className="row-sub">
                    {r.employee_number} · {r.position_title || 'Hana nafasi'}
                    {r.login_email && !r.login_email.endsWith('@staff.ajplus.co.tz') ? ` · ${r.login_email}` : ''}
                  </p>
                  <p className="row-sub">
                    {status
                      ? <span className={`acc-badge ${status}`}>{STATUS_LABEL[status] ?? status}</span>
                      : <span className="acc-badge none">Hana login</span>}
                    {r.must_change_password && <span className="acc-badge warn">Bado hajabadilisha password</span>}
                    {r.has_login && <span className="acc-last">Mara ya mwisho: {formatDate(r.last_login_at)}</span>}
                  </p>
                </div>

                <div className="acc-actions">
                  {self ? (
                    <span className="acc-last">Akaunti yako</span>
                  ) : confirm?.row.employee_id === r.employee_id ? (
                    <>
                      <span className="acc-confirm">
                        {confirm.action === 'suspend' ? `Zima login ya ${r.full_name}?` : `Weka password mpya ya muda kwa ${r.full_name}?`}
                      </span>
                      <button className="btn-approve" disabled={busy} onClick={() => run(confirm.action, r)}>Ndiyo</button>
                      <button className="btn-cancel" onClick={() => setConfirm(null)}>Hapana</button>
                    </>
                  ) : r.employment_status === 'terminated' ? (
                    <span className="acc-last">Ameondoka kazini</span>
                  ) : !r.has_login ? (
                    <button className="btn-approve" disabled={busy} onClick={() => run('create', r)}>
                      {busy ? 'Inaunda...' : 'Unda akaunti'}
                    </button>
                  ) : status === 'active' ? (
                    <>
                      <button className="btn-cancel" disabled={busy} onClick={() => setConfirm({ action: 'reset', row: r })}>Password mpya</button>
                      <button className="btn-reject" disabled={busy} onClick={() => setConfirm({ action: 'suspend', row: r })}>Zima login</button>
                    </>
                  ) : (
                    <button className="btn-approve" disabled={busy} onClick={() => run('enable', r)}>
                      {busy ? '...' : 'Rudisha login'}
                    </button>
                  )}
                </div>
              </div>
            )
          })}
        </div>
      </div>
    </div>
  )
}
