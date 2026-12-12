begin;
create table public.ot_member_last_access (
  member_id uuid primary key references public.otmember(id) on delete cascade,
  last_opened_at timestamptz not null default now()
);
alter table public.ot_member_last_access enable row level security;
revoke all on public.ot_member_last_access from public, anon, authenticated;
grant select on public.ot_member_last_access to authenticated;
create policy "only active admins read last access" on public.ot_member_last_access
for select to authenticated using (public.is_active_admin(public.current_otmember_id()));

-- No member ID or client timestamp is accepted; clients can only record themselves.
create function public.record_my_app_open()
returns void language plpgsql security definer set search_path = '' as $$
declare target uuid := public.current_otmember_id();
begin
  if target is null then raise exception 'Active member required' using errcode = '42501'; end if;
  insert into public.ot_member_last_access(member_id,last_opened_at) values(target,clock_timestamp())
  on conflict(member_id) do update set last_opened_at=excluded.last_opened_at;
end;
$$;
revoke all on function public.record_my_app_open() from public, anon;
grant execute on function public.record_my_app_open() to authenticated;
commit;
