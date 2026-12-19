begin;

-- Keep birth dates out of the publicly readable profiles table.
create table if not exists public.profile_private_details (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  date_of_birth date not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profile_private_details_birth_date_range
    check (date_of_birth >= date '1900-01-01')
);

alter table public.profile_private_details enable row level security;
revoke all on table public.profile_private_details from anon, authenticated;
grant select, insert, update on table public.profile_private_details to authenticated;

drop policy if exists "Users can read their own private profile details"
  on public.profile_private_details;
create policy "Users can read their own private profile details"
  on public.profile_private_details for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Users can create their own private profile details"
  on public.profile_private_details;
create policy "Users can create their own private profile details"
  on public.profile_private_details for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "Users can update their own private profile details"
  on public.profile_private_details;
create policy "Users can update their own private profile details"
  on public.profile_private_details for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function public.validate_profile_private_birth_date()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.date_of_birth > (current_date - interval '13 years')::date then
    raise exception 'You must be at least 13 years old to create a HelloDev account.'
      using errcode = 'check_violation';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

revoke all on function public.validate_profile_private_birth_date()
  from public, anon, authenticated;

drop trigger if exists validate_profile_private_birth_date
  on public.profile_private_details;
create trigger validate_profile_private_birth_date
  before insert or update on public.profile_private_details
  for each row execute function public.validate_profile_private_birth_date();

-- New users must finish the account setup flow. Existing accounts are preserved
-- as complete so this rollout does not interrupt established users.
update public.profiles
set onboarding_completed = true
where onboarding_completed = false;

grant update (username, display_name, onboarding_completed)
  on table public.profiles to authenticated;

-- OAuth providers use different metadata keys for the display name.
-- Keep a stable private fallback handle until the user chooses their own ID.
create or replace function public.handle_new_user_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_username text;
  requested_display_name text;
begin
  requested_username := lower(
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'username'), ''),
      'dev_' || substr(replace(new.id::text, '-', ''), 1, 12)
    )
  );

  if requested_username !~ '^[a-z0-9_]{3,20}$' then
    requested_username := 'dev_' || substr(replace(new.id::text, '-', ''), 1, 12);
  end if;

  requested_display_name := coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'user_name'), ''),
    nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
    'Developer'
  );

  insert into public.profiles (id, username, display_name)
  values (new.id, requested_username, requested_display_name)
  on conflict (id) do nothing;

  return new;
end;
$$;

revoke all on function public.handle_new_user_profile()
  from public, anon, authenticated;

commit;
