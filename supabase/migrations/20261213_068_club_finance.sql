begin;
create function public.can_manage_club_finance()
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.otmember where id=public.current_otmember_id()
   and coalesce(is_active,true) and (role='admin' or club_position='총무'));
$$;
revoke all on function public.can_manage_club_finance() from public,anon;
grant execute on function public.can_manage_club_finance() to authenticated;
create table public.club_finance_entries (
 id uuid primary key default gen_random_uuid(),
 entry_date date not null,
 kind text not null check(kind in ('income','expense')),
 category text not null,
 amount bigint not null check(amount between 1 and 1000000000),
 title text not null check(length(btrim(title)) between 1 and 150),
 memo text not null default '' check(length(memo)<=3000),
 member_id uuid references public.otmember(id) on delete set null,
 dues_month date check(dues_month is null or extract(day from dues_month)=1),
 receipt_path text check(receipt_path is null or receipt_path like 'receipts/%'),
 created_by uuid not null default public.current_otmember_id() references public.otmember(id),
 updated_by uuid default public.current_otmember_id() references public.otmember(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 version integer not null default 1,
 check((kind='income' and category in ('회비','기초잔액','기타입금')) or (kind='expense' and category in ('코트비','용품','회식','기타지출')))
);
create unique index club_finance_one_opening_balance on public.club_finance_entries(category) where category='기초잔액' and deleted_at is null;
create index club_finance_date on public.club_finance_entries(entry_date desc,id);
alter table public.club_finance_entries enable row level security;
revoke all on public.club_finance_entries from public,anon,authenticated;
grant select,insert,update on public.club_finance_entries to authenticated;
create policy "active members view finance" on public.club_finance_entries for select to authenticated
 using(public.current_otmember_id() is not null);
create policy "finance managers insert" on public.club_finance_entries for insert to authenticated
 with check(public.can_manage_club_finance() and created_by=public.current_otmember_id());
create policy "finance managers update" on public.club_finance_entries for update to authenticated
 using(public.can_manage_club_finance()) with check(public.can_manage_club_finance());
create function public.stamp_club_finance_entry() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_OP='UPDATE' then
  new.created_by=old.created_by; new.created_at=old.created_at; new.version=old.version+1;
 else new.created_by=public.current_otmember_id();new.created_at=now();new.version=1;end if;
 new.updated_by=public.current_otmember_id();new.updated_at=clock_timestamp();return new;
end $$;
create trigger stamp_club_finance_entry before insert or update on public.club_finance_entries
 for each row execute function public.stamp_club_finance_entry();
-- Keep receipts private to signed-in club members.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('club-finance-receipts','club-finance-receipts',false,12582912,array['image/jpeg','image/png','image/webp','image/gif']);
create policy "members view finance receipts" on storage.objects for select to authenticated
 using(bucket_id='club-finance-receipts' and public.current_otmember_id() is not null);
create policy "managers upload finance receipts" on storage.objects for insert to authenticated
 with check(bucket_id='club-finance-receipts' and public.can_manage_club_finance());
create policy "managers remove finance receipts" on storage.objects for delete to authenticated
 using(bucket_id='club-finance-receipts' and public.can_manage_club_finance());
commit;
