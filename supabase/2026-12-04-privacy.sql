-- 개인정보 보호 강화. SQL Editor에서 한 번 실행한다.

-- 1) 이메일은 소유자에게만 보인다. 다른 참여자는 이름과 권한만 볼 수 있다
revoke select, update on public.members from authenticated;
grant select (plan_id, user_id, role, name, joined_at) on public.members to authenticated;
grant update (role) on public.members to authenticated;

create or replace function public.plan_members(p uuid)
returns table (user_id uuid, name text, email text, role text, joined_at timestamptz)
language sql stable security definer set search_path = public as $$
  select m.user_id, m.name,
         case when public.my_role(p) = 'owner' then m.email else '' end,
         m.role, m.joined_at
  from public.members m
  where m.plan_id = p and public.my_role(p) is not null
  order by m.joined_at
$$;
revoke all on function public.plan_members(uuid) from public, anon;
grant execute on function public.plan_members(uuid) to authenticated;

-- 2) 참여자 표는 실시간 방송에서 뺀다 (이메일이 실린 행이 전송되지 않게)
do $$ begin
  begin alter publication supabase_realtime drop table public.members; exception when undefined_object then null; end;
end $$;
alter table public.members replica identity default;

-- 3) "누가 보고 있는지" 채널은 그 계획표 참여자만 들어올 수 있다
drop policy if exists plan_presence_read on realtime.messages;
create policy plan_presence_read on realtime.messages for select to authenticated
  using (realtime.topic() ~ '^plan-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         and public.my_role(substring(realtime.topic() from 6)::uuid) is not null);
drop policy if exists plan_presence_write on realtime.messages;
create policy plan_presence_write on realtime.messages for insert to authenticated
  with check (realtime.topic() ~ '^plan-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         and public.my_role(substring(realtime.topic() from 6)::uuid) is not null);
