-- One speaking check without Plus per account, so a learner can see what the
-- coach does before subscribing. Claimed by the ai edge function before Claude
-- is asked, given back when no answer comes (at most five times, so failures
-- a learner could provoke cannot become unlimited free requests).

create table if not exists word7000_private.free_coach_checks (
  user_id uuid primary key references auth.users(id) on delete cascade,
  used boolean not null default true,
  returned integer not null default 0,
  claimed_at timestamptz not null default now()
);

alter table word7000_private.free_coach_checks enable row level security;
revoke all on table word7000_private.free_coach_checks from public, anon, authenticated;

-- True exactly once per account (again only after the check was given back).
create or replace function public.claim_free_coach_check(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = word7000_private, pg_catalog
as $$
begin
  if p_user is null then return false; end if;
  insert into word7000_private.free_coach_checks as checks (user_id) values (p_user)
  on conflict (user_id) do update set used = true, claimed_at = now() where not checks.used;
  return found;
end;
$$;

revoke all on function public.claim_free_coach_check(uuid) from public, anon, authenticated;
grant execute on function public.claim_free_coach_check(uuid) to service_role;

create or replace function public.return_free_coach_check(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = word7000_private, pg_catalog
as $$
begin
  update word7000_private.free_coach_checks
  set used = false, returned = returned + 1
  where user_id = p_user and used and returned < 5;
  return found;
end;
$$;

revoke all on function public.return_free_coach_check(uuid) from public, anon, authenticated;
grant execute on function public.return_free_coach_check(uuid) to service_role;
