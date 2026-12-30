-- The cat's things (progress.cat: what dried fish bought, and where it was
-- put). Versions before 2.1.4 do not know the field and drop it when they
-- replace the progress document; a purchase must not be lost to that, even if
-- the phone it was made on is gone. Keep in step with CatKeeping.merge.
create or replace function word7000_private.keep_cat_things()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  kept jsonb;
  bought jsonb;
begin
  if jsonb_typeof(new.progress) is distinct from 'object'
     or jsonb_typeof(old.progress) is distinct from 'object'
     or jsonb_typeof(old.progress -> 'cat') is distinct from 'object' then
    return new;
  end if;
  kept := old.progress -> 'cat';
  if jsonb_typeof(new.progress -> 'cat') is distinct from 'object' then
    new.progress := jsonb_set(new.progress, '{cat}', kept);
    return new;
  end if;
  -- Both know the cat: a purchase only this copy has still counts. Where
  -- things stand is the newer document's to say.
  if jsonb_typeof(kept -> 'bought') = 'object' then
    bought := case when jsonb_typeof(new.progress #> '{cat,bought}') = 'object'
      then (new.progress #> '{cat,bought}') || (kept -> 'bought') else kept -> 'bought' end;
    if bought is distinct from new.progress #> '{cat,bought}' then
      new.progress := jsonb_set(new.progress, '{cat,bought}', bought);
    end if;
  end if;
  return new;
end;
$$;

revoke all on function word7000_private.keep_cat_things()
  from public, anon, authenticated, service_role;

drop trigger if exists profiles_keep_cat_things on public.profiles;
create trigger profiles_keep_cat_things
  before update of progress on public.profiles
  for each row execute function word7000_private.keep_cat_things();

-- The daily reminder speaks as the cat is that day. Optional: earlier
-- versions leave both empty and keep the usual title.
alter table public.live_activity_devices
  add column if not exists last_study_date date,
  add column if not exists cat_hungry boolean;
