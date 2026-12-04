-- 초대 링크를 여러 사람이 쓸 수 있게 바꾼다. SQL Editor에서 한 번 실행한다.
create or replace function public.redeem_invite(p_token uuid, p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare inv public.invites%rowtype;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  select * into inv from public.invites where token = p_token;
  if not found then raise exception 'invalid_invite'; end if;
  insert into public.members (plan_id, user_id, role, name, email)
    values (inv.plan_id, auth.uid(), inv.role, left(coalesce(p_name,''),40), coalesce(auth.jwt()->>'email',''))
  on conflict (plan_id, user_id) do update
    set role = case when public.members.role = 'owner' then 'owner'
                    when excluded.role = 'editor' then 'editor' else public.members.role end;
  return inv.plan_id;
end $$;

