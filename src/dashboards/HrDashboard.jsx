import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import MetricCard from '../components/MetricCard'

// Dashboard ya HR: inasoma payroll_records (ile ile ya ukurasa wa Payroll)
function thisMonth() {
  const d = new Date()
  return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0')
}

function monthLabel(m) {
  const names = ['Januari', 'Februari', 'Machi', 'Aprili', 'Mei', 'Juni', 'Julai', 'Agosti', 'Septemba', 'Oktoba', 'Novemba', 'Desemba']
  const [y, mm] = m.split('-')
  return (names[Number(mm) - 1] || mm) + ' ' + y
}

const STATUS_BADGE = { pending: 'badge-pending', paid: 'badge-paid' }
const STATUS_LABEL = { pending: 'Inasubiri', paid: 'Imelipwa' }

export default function HrDashboard() {
  const [employeeCount, setEmployeeCount] = useState(0)
  const [guardCount, setGuardCount] = useState(0)
  const [rows, setRows] = useState([])
  const [loading, setLoading] = useState(true)
  const month = thisMonth()

  useEffect(() => {
    async function load() {
      const [usersRes, guardsRes] = await Promise.all([
        supabase.from('users').select('id', { count: 'exact', head: true }).eq('status', 'active'),
        supabase.from('guards').select('id', { count: 'exact', head: true }).neq('status', 'amesimamishwa'),
      ])
      setEmployeeCount(usersRes.count ?? 0)
      setGuardCount(guardsRes.count ?? 0)

      const base = 'id, net_salary, status, user:users(full_name)'
      let res = await supabase.from('payroll_records').select(base + ', guard:guards(code, full_name)').eq('month', month).order('net_salary', { ascending: false })
      if (res.error) res = await supabase.from('payroll_records').select(base).eq('month', month).order('net_salary', { ascending: false })
      setRows(res.data ?? [])
      setLoading(false)
    }
    load()
  }, [month])

  if (loading) return <div className="page-loading">Inapakia takwimu...</div>

  const totalNet = rows.reduce((sum, e) => sum + Number(e.net_salary || 0), 0)
  const paid = rows.filter((r) => r.status === 'paid').length

  return (
    <div>
      <div className="metric-grid">
        <MetricCard label="Wafanyakazi hai" value={employeeCount} prefix="" />
        <MetricCard label="Walinzi" value={guardCount} prefix="" />
        <MetricCard label={'Jumla ya mishahara · ' + monthLabel(month)} value={totalNet} />
        <MetricCard label={'Wamelipwa (kati ya ' + rows.length + ')'} value={paid} prefix="" />
      </div>

      <div className="panel">
        <p className="panel-title">Payroll ya {monthLabel(month)}</p>
        {rows.length === 0 ? (
          <p className="panel-empty">Payroll ya mwezi huu bado haijaandaliwa. Nenda "Payroll" kuiandaa.</p>
        ) : (
          <div className="row-list">
            {rows.slice(0, 12).map((e) => (
              <div className="row-item" key={e.id}>
                <p className="row-title">
                  {e.guard ? (e.guard.code ? e.guard.code + ' · ' : '') + e.guard.full_name : e.user?.full_name || '—'}
                </p>
                <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                  <span className="row-amount">{Number(e.net_salary || 0).toLocaleString()} TZS</span>
                  <span className={'badge ' + (STATUS_BADGE[e.status] ?? 'badge-pending')}>{STATUS_LABEL[e.status] || e.status}</span>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  )
}
