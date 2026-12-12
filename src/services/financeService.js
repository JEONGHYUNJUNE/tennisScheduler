import { supabase } from '../lib/supabase'

export const financeCategories = { income: ['회비', '기초잔액', '기타입금'], expense: ['코트비', '용품', '회식', '기타지출'] }
export const canManageFinance = profile => profile?.is_active !== false && (profile?.role === 'admin' || profile?.club_position === '총무')
const bucket = 'club-finance-receipts'

export function financeSummary(entries, month = '') {
  const live = entries.filter(item => !item.deleted_at)
  const selected = live.filter(item => !month || item.entry_date.startsWith(month))
  const sum = (rows, kind) => rows.filter(item => item.kind === kind).reduce((total, item) => total + Number(item.amount), 0)
  return { balance: sum(live, 'income') - sum(live, 'expense'), income: sum(selected, 'income'), expense: sum(selected, 'expense') }
}

export function validateFinanceEntry(form) {
  const amount = Number(form.amount)
  if (!Number.isSafeInteger(amount) || amount < 1 || amount > 1000000000) throw new Error('금액은 1원부터 10억원까지 정수로 입력해 주세요.')
  if (!financeCategories[form.kind]?.includes(form.category)) throw new Error('입출금 구분과 분류를 확인해 주세요.')
  if (!form.title?.trim() || form.title.trim().length > 150) throw new Error('내용을 150자 이내로 입력해 주세요.')
  if (!/^\d{4}-\d{2}-\d{2}$/.test(form.entry_date) || !Number.isFinite(Date.parse(`${form.entry_date}T00:00:00Z`)) || new Date(`${form.entry_date}T00:00:00Z`).toISOString().slice(0, 10) !== form.entry_date) throw new Error('날짜를 확인해 주세요.')
  if ((form.memo || '').length > 3000) throw new Error('메모는 3,000자 이내로 입력해 주세요.')
  if (form.dues_month && !/^\d{4}-(0[1-9]|1[0-2])$/.test(form.dues_month)) throw new Error('회비 대상 월을 확인해 주세요.')
  return { entry_date: form.entry_date, kind: form.kind, category: form.category, amount, title: form.title.trim(), memo: form.memo || '', member_id: form.category === '회비' ? form.member_id || null : null, dues_month: form.category === '회비' && form.dues_month ? `${form.dues_month}-01` : null }
}

export async function getFinanceEntries() {
  const entries = []
  for (let offset = 0; ; offset += 500) {
    const { data, error } = await supabase.from('club_finance_entries')
      .select('*, member:otmember!club_finance_entries_member_id_fkey(display_name,username)')
      .is('deleted_at', null).order('entry_date', { ascending: false }).order('created_at', { ascending: false }).order('id').range(offset, offset + 499)
    if (error) throw error
    entries.push(...data)
    if (data.length < 500) return entries
  }
}

export async function saveFinanceEntry(form, receiptFile, removeReceipt = false) {
  const payload = validateFinanceEntry(form)
  let uploadedPath
  if (receiptFile) {
    if (!['image/jpeg', 'image/png', 'image/webp', 'image/gif'].includes(receiptFile.type) || receiptFile.size > 12 * 1024 * 1024) throw new Error('영수증은 12MB 이하의 JPG·PNG·WebP·GIF 사진으로 첨부해 주세요.')
    const extension = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif' }[receiptFile.type]
    uploadedPath = `receipts/${crypto.randomUUID()}.${extension}`
    const { error } = await supabase.storage.from(bucket).upload(uploadedPath, receiptFile, { contentType: receiptFile.type })
    if (error) throw error
  }
  payload.receipt_path = uploadedPath || (removeReceipt ? null : form.receipt_path || null)
  try {
    const query = form.id ? supabase.from('club_finance_entries').update(payload).eq('id', form.id).eq('version', form.version).is('deleted_at', null) : supabase.from('club_finance_entries').insert(payload)
    const { data, error } = await query.select('id').maybeSingle()
    if (error) {
      if (error.code === '23505') throw new Error('기초잔액은 한 번만 등록할 수 있습니다. 기존 기초잔액을 수정해 주세요.')
      throw error
    }
    if (!data) throw new Error('다른 사람이 수정했거나 권한이 변경되었습니다. 새로고침 후 다시 시도해 주세요.')
  } catch (error) {
    if (uploadedPath) await supabase.storage.from(bucket).remove([uploadedPath])
    throw error
  }
}

export async function deleteFinanceEntry(entry) {
  const { data, error } = await supabase.from('club_finance_entries').update({ deleted_at: new Date().toISOString() })
    .eq('id', entry.id).eq('version', entry.version).is('deleted_at', null).select('id').maybeSingle()
  if (error) throw error
  if (!data) throw new Error('이미 수정·삭제되었거나 권한이 없습니다. 새로고침해 주세요.')
}

export async function getFinanceReceipt(path) {
  const { data, error } = await supabase.storage.from(bucket).createSignedUrl(path, 300)
  if (error) throw error
  return data.signedUrl
}
