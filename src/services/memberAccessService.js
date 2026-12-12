import { supabase } from '../lib/supabase'

export async function recordMyAppOpen() {
  const { error } = await supabase.rpc('record_my_app_open')
  if (error) throw error
}

export async function getMemberLastAccess() {
  const { data, error } = await supabase.from('ot_member_last_access').select('member_id,last_opened_at')
  if (error) throw error
  return Object.fromEntries(data.map(item => [item.member_id, item.last_opened_at]))
}
