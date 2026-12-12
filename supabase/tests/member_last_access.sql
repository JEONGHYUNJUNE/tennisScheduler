begin;
do $$
declare member uuid; admin uuid;
begin
 select id into member from public.otmember where role='member' and coalesce(is_active,true) limit 1;
 select id into admin from public.otmember where role='admin' and coalesce(is_active,true) limit 1;
 if member is null or admin is null then raise exception 'Need member/admin fixtures'; end if;
 perform set_config('test.member',member::text,true);perform set_config('test.admin',admin::text,true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('test.member'),true) is not null as identity_set;
select public.record_my_app_open();
do $$
begin
 if exists(select 1 from public.ot_member_last_access) then raise exception 'Ordinary member can read access records';end if;
 begin
  update public.ot_member_last_access set last_opened_at=now();
  raise exception 'Direct timestamp update allowed';
 exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub',current_setting('test.admin'),true) is not null as admin_identity_set;
do $$
begin
 if not exists(select 1 from public.ot_member_last_access where member_id=current_setting('test.member')::uuid and last_opened_at>=transaction_timestamp()) then raise exception 'Admin cannot read recorded access';end if;
end $$;
rollback;
