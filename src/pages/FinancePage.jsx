import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from '../contexts/AuthContext'
import LoadingState from '../components/LoadingState'
import EmptyState from '../components/EmptyState'
import { getMembers } from '../services/memberService'
import { canManageFinance, deleteFinanceEntry, financeCategories, financeSummary, getFinanceEntries, getFinanceReceipt, saveFinanceEntry } from '../services/financeService'

const today = () => new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 10)
const won = value => `${Number(value).toLocaleString('ko-KR')}원`
const blank = () => ({ entry_date: today(), kind: 'income', category: '회비', amount: '', title: '', memo: '', member_id: '', dues_month: today().slice(0, 7) })

export default function FinancePage() {
  const { profile } = useAuth()
  const manager = canManageFinance(profile)
  const [entries, setEntries] = useState([])
  const [members, setMembers] = useState([])
  const [month, setMonth] = useState(today().slice(0, 7))
  const [kind, setKind] = useState('all')
  const [query, setQuery] = useState('')
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [form, setForm] = useState(null)
  const [formError, setFormError] = useState('')
  const [receipt, setReceipt] = useState(null)
  const [removeReceipt, setRemoveReceipt] = useState(false)
  const [saving, setSaving] = useState(false)
  const [busyId, setBusyId] = useState('')
  const [receiptUrl, setReceiptUrl] = useState('')
  const titleRef = useRef(null)
  const load = useCallback(async () => {
    setLoading(true); setError('')
    try { setEntries(await getFinanceEntries()) }
    catch { setError('회비 내역을 불러오지 못했습니다. 새로고침해 주세요.') }
    finally { setLoading(false) }
  }, [])
  useEffect(() => { load() }, [load])
  useEffect(() => {
    if (!manager) return undefined
    let active = true
    getMembers().then(data => { if (active) setMembers(data) }).catch(() => { if (active) setError('납부 회원 목록을 불러오지 못했습니다. 새로고침해 주세요.') })
    return () => { active = false }
  }, [manager])
  useEffect(() => { if (form) titleRef.current?.focus() }, [form?.id, Boolean(form)]) // eslint-disable-line react-hooks/exhaustive-deps
  const summary = useMemo(() => financeSummary(entries, month), [entries, month])
  const rows = useMemo(() => entries.filter(entry => (!month || entry.entry_date.startsWith(month)) && (kind === 'all' || entry.kind === kind)
    && [entry.title, entry.memo, entry.category, entry.member?.display_name, entry.member?.username, entry.dues_month?.slice(0, 7)].filter(Boolean).join(' ').toLowerCase().includes(query.trim().toLowerCase())), [entries, month, kind, query])
  const edit = entry => {
    setForm(entry ? { ...entry, dues_month: entry.dues_month?.slice(0, 7) || '' } : blank())
    setReceipt(null); setRemoveReceipt(false); setFormError(''); setNotice('')
  }
  const change = key => event => setForm(current => ({ ...current, [key]: event.target.value }))
  const submit = async event => {
    event.preventDefault(); setSaving(true); setFormError('')
    try {
      await saveFinanceEntry(form, receipt, removeReceipt)
      setForm(null); setNotice('회비 내역을 저장했습니다.'); await load()
    } catch (err) { setFormError(err.message || '저장하지 못했습니다.') }
    finally { setSaving(false) }
  }
  const remove = async entry => {
    if (!confirm(`${entry.title} (${won(entry.amount)}) 내역을 삭제할까요? 잔액에도 반영됩니다.`)) return
    setBusyId(entry.id); setError('')
    try { await deleteFinanceEntry(entry); setNotice('내역을 삭제했습니다.'); await load() }
    catch (err) { setError(err.message || '삭제하지 못했습니다.') }
    finally { setBusyId('') }
  }
  const viewReceipt = async entry => {
    setBusyId(entry.id)
    try { setReceiptUrl(await getFinanceReceipt(entry.receipt_path)) }
    catch { setError('영수증을 불러오지 못했습니다. 다시 시도해 주세요.') }
    finally { setBusyId('') }
  }
  return <>
    <div className="page-heading main-heading finance-heading">
      <div><p className="eyebrow">CLUB FINANCE</p><h1>회비</h1><p className="heading-copy">회비 입금과 사용내역을 확인하세요. {manager ? '관리자·총무는 내역을 관리할 수 있습니다.' : '회원은 내역 조회만 가능합니다.'}</p></div>
      {manager && <button className="primary-button" onClick={() => edit(null)} disabled={saving}>입금·지출 등록</button>}
    </div>
    {error && <p className="error" role="alert">{error}</p>}
    {notice && <p className="finance-notice" role="status">{notice}</p>}
    <section className="finance-summary" aria-label="회비 요약">
      <article><span>현재 잔액 · 전체 기간</span><strong>{loading || error ? '—' : won(summary.balance)}</strong><small>기초잔액 + 총입금 − 총지출</small></article>
      <article><span>{month || '전체 기간'} 입금</span><strong>{loading || error ? '—' : won(summary.income)}</strong></article>
      <article><span>{month || '전체 기간'} 지출</span><strong>{loading || error ? '—' : won(summary.expense)}</strong></article>
    </section>
    {manager && !loading && !error && !entries.length && <p className="finance-help">기존 회비가 있다면 ‘입금·지출 등록’에서 ‘기초잔액’으로 한 번 등록해 주세요.</p>}
    {manager && form && <section className="finance-form-card">
      <h2>{form.id ? '내역 수정' : '입금·지출 등록'}</h2>
      <form onSubmit={submit}>
        <fieldset disabled={saving}>
          <label className="finance-wide">내용<input ref={titleRef} required maxLength={150} value={form.title} onChange={change('title')} placeholder="예: 12월 회비 / 관악구민 코트 대관료" /></label>
          <label>거래일<input type="date" required value={form.entry_date} onChange={change('entry_date')} /></label>
          <label>구분<select value={form.kind} onChange={event => setForm(current => ({ ...current, kind: event.target.value, category: financeCategories[event.target.value][0] }))}><option value="income">입금</option><option value="expense">지출</option></select></label>
          <label>분류<select value={form.category} onChange={change('category')}>{financeCategories[form.kind].map(value => <option key={value}>{value}</option>)}</select></label>
          <label>금액 (원)<input type="number" min="1" max="1000000000" step="1" required inputMode="numeric" value={form.amount} onChange={change('amount')} /></label>
          {form.category === '회비' && <>
            <label>납부 회원 (선택)<select value={form.member_id || ''} onChange={change('member_id')}><option value="">미지정</option>{members.map(member => <option key={member.id} value={member.id}>{member.name || member.user_id}</option>)}</select></label>
            <label>회비 대상 월 (선택)<input type="month" value={form.dues_month} onChange={change('dues_month')} /></label>
          </>}
          <label className="finance-wide">메모<textarea rows="3" maxLength={3000} value={form.memo} onChange={change('memo')} /></label>
          <label className="finance-wide">영수증 사진 (선택, 12MB 이하)<input type="file" accept="image/jpeg,image/png,image/webp,image/gif" onChange={event => { setReceipt(event.target.files?.[0] || null); setRemoveReceipt(false) }} /></label>
          {form.receipt_path && <label className="finance-receipt-remove"><input type="checkbox" checked={removeReceipt} onChange={event => setRemoveReceipt(event.target.checked)} />기존 영수증 제거</label>}
        </fieldset>
        {form.category === '기초잔액' && <p className="finance-help">기록을 시작하기 전 보유한 회비 잔액입니다. 중복 합산을 막기 위해 한 번만 등록할 수 있습니다.</p>}
        {formError && <p className="error" role="alert">{formError}</p>}
        <div className="finance-form-actions"><button className="secondary-button" type="button" disabled={saving} onClick={() => setForm(null)}>취소</button><button className="primary-button" disabled={saving}>{saving ? '저장 중…' : '저장'}</button></div>
      </form>
    </section>}
    <section className="finance-filters" aria-label="회비 내역 필터">
      <label>조회 월<input type="month" value={month} onChange={event => setMonth(event.target.value)} /></label>
      <button className="secondary-button" onClick={() => setMonth('')}>전체 기간</button>
      <label>구분<select value={kind} onChange={event => setKind(event.target.value)}><option value="all">전체</option><option value="income">입금</option><option value="expense">지출</option></select></label>
      <label className="finance-filter-search">내역 검색<input type="search" value={query} onChange={event => setQuery(event.target.value)} placeholder="내용, 메모, 회원, 대상 월" /></label>
      <button className="secondary-button" onClick={load} disabled={loading}>새로고침</button>
    </section>
    {loading && <LoadingState message="회비 내역을 불러오는 중입니다." />}
    {!loading && !error && !rows.length && <EmptyState title="조회된 회비 내역이 없습니다." description="조회 월과 검색 조건을 확인해 주세요." />}
    {!loading && !error && <div className="finance-entry-list">{rows.map(entry => <article className="finance-entry" key={entry.id}>
      <div className="finance-entry-copy"><div className="finance-entry-meta"><time>{entry.entry_date}</time><span>{entry.category}</span>{entry.member && <span>{entry.member.display_name || entry.member.username}</span>}{entry.dues_month && <span>{entry.dues_month.slice(0, 7)}분</span>}</div><h2>{entry.title}</h2>{entry.memo && <p>{entry.memo}</p>}</div>
      <strong className={`finance-amount ${entry.kind}`}>{entry.kind === 'income' ? '+' : '−'}{won(entry.amount)}</strong>
      <div className="finance-entry-actions">{entry.receipt_path && <button className="secondary-button" onClick={() => viewReceipt(entry)} disabled={busyId === entry.id}>영수증 보기</button>}{manager && <><button className="secondary-button" onClick={() => edit(entry)} disabled={saving || Boolean(busyId)}>수정</button><button className="danger-button" onClick={() => remove(entry)} disabled={saving || Boolean(busyId)}>삭제</button></>}</div>
    </article>)}</div>}
    {receiptUrl && <div className="finance-receipt-overlay" role="dialog" aria-modal="true" aria-label="영수증 사진" onClick={() => setReceiptUrl('')}><div onClick={event => event.stopPropagation()}><button className="secondary-button" onClick={() => setReceiptUrl('')} autoFocus>닫기</button><img src={receiptUrl} alt="회비 사용내역 영수증" /></div></div>}
  </>
}
