-- 연수 차시 계획표: 표, 권한 규칙, 초대 함수
-- Supabase 대시보드의 SQL Editor에 통째로 붙여 넣고 한 번 실행합니다.

create table if not exists public.plans (
  id uuid primary key default gen_random_uuid(),
  title text not null default '',
  keywords jsonb not null default '[]'::jsonb,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.members (
  plan_id uuid not null references public.plans(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','editor','viewer')),
  name text not null default '',
  email text not null default '',
  joined_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
create table if not exists public.sessions (
  plan_id uuid not null references public.plans(id) on delete cascade,
  id text not null check (id ~ '^[a-z0-9]{1,40}$'),
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (plan_id, id)
);
create table if not exists public.invites (
  token uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans(id) on delete cascade,
  role text not null check (role in ('editor','viewer')),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  used_by uuid references auth.users(id) on delete set null,
  used_at timestamptz
);

alter table public.plans enable row level security;
alter table public.members enable row level security;
alter table public.sessions enable row level security;
alter table public.invites enable row level security;

-- 로그인한 사람이 이 계획표에서 가진 권한 (없으면 null)
create or replace function public.my_role(p uuid) returns text
language sql stable security definer set search_path = public as $$
  select role from public.members where plan_id = p and user_id = auth.uid()
$$;

-- 계획표: 참여자만 보고, 소유자와 편집자만 고친다
drop policy if exists plans_select on public.plans;
create policy plans_select on public.plans for select to authenticated using (public.my_role(id) is not null);
drop policy if exists plans_update on public.plans;
create policy plans_update on public.plans for update to authenticated
  using (public.my_role(id) in ('owner','editor')) with check (public.my_role(id) in ('owner','editor'));
drop policy if exists plans_delete on public.plans;
create policy plans_delete on public.plans for delete to authenticated using (public.my_role(id) = 'owner');

-- 회차: 참여자만 보고, 소유자와 편집자만 추가·수정·삭제한다
drop policy if exists sessions_select on public.sessions;
create policy sessions_select on public.sessions for select to authenticated using (public.my_role(plan_id) is not null);
drop policy if exists sessions_insert on public.sessions;
create policy sessions_insert on public.sessions for insert to authenticated with check (public.my_role(plan_id) in ('owner','editor'));
drop policy if exists sessions_update on public.sessions;
create policy sessions_update on public.sessions for update to authenticated
  using (public.my_role(plan_id) in ('owner','editor')) with check (public.my_role(plan_id) in ('owner','editor'));
drop policy if exists sessions_delete on public.sessions;
create policy sessions_delete on public.sessions for delete to authenticated using (public.my_role(plan_id) in ('owner','editor'));

-- 참여자: 서로 볼 수 있고, 소유자만 권한을 바꾸거나 내보낸다. 소유자 자신은 바꿀 수 없다
drop policy if exists members_select on public.members;
create policy members_select on public.members for select to authenticated using (public.my_role(plan_id) is not null);
drop policy if exists members_update on public.members;
create policy members_update on public.members for update to authenticated
  using (public.my_role(plan_id) = 'owner' and role <> 'owner')
  with check (public.my_role(plan_id) = 'owner' and role in ('editor','viewer'));
drop policy if exists members_delete on public.members;
create policy members_delete on public.members for delete to authenticated
  using (role <> 'owner' and (public.my_role(plan_id) = 'owner' or user_id = auth.uid()));

-- 초대: 소유자만 만들고 보고 지운다
drop policy if exists invites_select on public.invites;
create policy invites_select on public.invites for select to authenticated using (public.my_role(plan_id) = 'owner');
drop policy if exists invites_insert on public.invites;
create policy invites_insert on public.invites for insert to authenticated
  with check (public.my_role(plan_id) = 'owner' and created_by = auth.uid() and used_by is null);
drop policy if exists invites_delete on public.invites;
create policy invites_delete on public.invites for delete to authenticated using (public.my_role(plan_id) = 'owner');

revoke all on public.plans, public.members, public.sessions, public.invites from anon;
grant select, update, delete on public.plans to authenticated;
grant select, update, delete on public.members to authenticated;
grant select, insert, update, delete on public.sessions to authenticated;
grant select, insert, delete on public.invites to authenticated;

-- 새 계획표 만들기: 만든 사람이 소유자가 되고 10회차(대면 3시간)가 준비된다
create or replace function public.create_plan(p_title text, p_name text, p_keywords jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare pid uuid; i int;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  insert into public.plans (title, keywords, created_by)
    values (left(coalesce(p_title,''),200), coalesce(p_keywords,'[]'::jsonb), auth.uid()) returning id into pid;
  insert into public.members (plan_id, user_id, role, name, email)
    values (pid, auth.uid(), 'owner', left(coalesce(p_name,''),40), coalesce(auth.jwt()->>'email',''));
  for i in 1..10 loop
    insert into public.sessions (plan_id, id, data) values (pid, 's' || lpad(i::text, 2, '0'),
      jsonb_build_object('type','대면','hours',3,'date','','time','',
        'cells','[{"k":[],"t":""},{"k":[],"t":""},{"k":[],"t":""},{"k":[],"t":""}]'::jsonb,
        'hw','{"k":[],"t":""}'::jsonb,'created',i));
  end loop;
  return pid;
end $$;

-- 초대 링크 사용: 링크가 살아 있는 동안 여러 사람이 쓸 수 있다. 소유자가 링크를 지우면 더는 못 쓴다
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

revoke all on function public.my_role(uuid), public.create_plan(text,text,jsonb), public.redeem_invite(uuid,text) from public, anon;
grant execute on function public.my_role(uuid), public.create_plan(text,text,jsonb), public.redeem_invite(uuid,text) to authenticated;

-- 실시간 반영
alter table public.sessions replica identity full;
alter table public.members replica identity full;
do $$ begin
  begin alter publication supabase_realtime add table public.sessions; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.plans; exception when duplicate_object then null; end;
end $$;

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
