begin;
-- Self-profile edits must never grant admin/treasurer privileges.
create function public.protect_member_privileges()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 -- Trusted server maintenance (SQL/service role) and existing admins can manage privileges.
 if auth.uid() is null or auth.role()='service_role' or public.is_active_admin(auth.uid()) then return new;end if;
 if TG_OP='INSERT' then
  if new.role is distinct from 'member' or coalesce(new.club_position,'')<>'' then
   raise exception 'Only admins can assign member privileges' using errcode='42501';
  end if;
 elsif new.role is distinct from old.role or new.club_position is distinct from old.club_position
   or new.is_active is distinct from old.is_active or new.id is distinct from old.id then
  raise exception 'Only admins can change member privileges' using errcode='42501';
 end if;
 return new;
end;
$$;
revoke all on function public.protect_member_privileges() from public,anon,authenticated;
create trigger protect_member_privileges before insert or update on public.otmember
for each row execute function public.protect_member_privileges();
commit;
