begin;
do $$
declare ids uuid[];
begin
 select array_agg(id) into ids from (select id from public.otmember where role='member' and coalesce(is_active,true) limit 2) m;
 if coalesce(array_length(ids,1),0)<2 then raise exception 'Need two member fixtures';end if;
 perform set_config('test.treasurer',ids[1]::text,true);perform set_config('test.member',ids[2]::text,true);
 update public.otmember set club_position='총무' where id=ids[1];
 update public.otmember set club_position='' where id=ids[2];
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.treasurer'),true) is not null as identity_set;
do $$
declare row_id uuid;
begin
 if not public.can_manage_club_finance() then raise exception 'Treasurer denied finance access';end if;
 if public.is_active_admin(public.current_otmember_id()) then raise exception 'Treasurer gained admin';end if;
 if exists(select 1 from public.ot_member_last_access) then raise exception 'Treasurer can read admin-only access records';end if;
 insert into public.club_finance_entries(entry_date,kind,category,amount,title) values(current_date,'income','회비',20000,'권한 검증용') returning id into row_id;
 perform set_config('test.entry',row_id::text,true);
 update public.club_finance_entries set amount=25000 where id=row_id;
 if not exists(select 1 from public.club_finance_entries where id=row_id and version=2 and amount=25000) then raise exception 'Treasurer update/version failed';end if;
end $$;
select set_config('request.jwt.claim.sub',current_setting('test.member'),true) is not null as member_identity_set;
do $$
begin
 if public.can_manage_club_finance() then raise exception 'Ordinary member can manage';end if;
 begin
  update public.otmember set club_position='총무' where id=current_setting('test.member')::uuid;
  raise exception 'Member self-assigned treasurer';
 exception when insufficient_privilege then null;end;
 begin
  update public.otmember set role='admin' where id=current_setting('test.member')::uuid;
  raise exception 'Member self-assigned admin';
 exception when insufficient_privilege then null;end;

 if not exists(select 1 from public.club_finance_entries where id=current_setting('test.entry')::uuid) then raise exception 'Member cannot read ledger';end if;
 update public.club_finance_entries set amount=1 where id=current_setting('test.entry')::uuid;
 if found then raise exception 'Member modified ledger';end if;
 begin
  insert into public.club_finance_entries(entry_date,kind,category,amount,title) values(current_date,'expense','코트비',1,'권한 검증');
  raise exception 'Member inserted ledger';
 exception when insufficient_privilege then null;end;
 begin
  delete from public.club_finance_entries where id=current_setting('test.entry')::uuid;
  raise exception 'Member deleted ledger';
 exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
begin
 if exists(select 1 from storage.buckets where id='club-finance-receipts' and public) then raise exception 'Receipts bucket is public';end if;
end $$;
rollback;
