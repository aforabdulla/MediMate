-- =====================================================================
-- MediMate: real-time medication monitoring for patients and guardians
-- Schema, Row Level Security, RPC functions, triggers and scheduled jobs
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_cron;

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

-- 1.2 Profile: one row per auth user, created automatically on sign up.
create table public.profiles (
  id                uuid primary key references auth.users (id) on delete cascade,
  full_name         text not null default '',
  phone             text,
  emergency_contact text,
  role              text not null check (role in ('guardian', 'patient')),
  created_at        timestamptz not null default now()
);

-- 1.3 Care group: created by a guardian, joined by one patient with the code.
create table public.care_groups (
  id          uuid primary key default gen_random_uuid(),
  name        text not null default 'My Care Group',
  guardian_id uuid not null references public.profiles (id) on delete cascade,
  patient_id  uuid unique references public.profiles (id) on delete set null,
  join_code   text not null unique check (join_code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  timezone    text not null default 'UTC',
  created_at  timestamptz not null default now()
);
create index care_groups_guardian_idx on public.care_groups (guardian_id);

-- 2.1 Medicines with multiple timings per day, 2.7 stock tracking.
create table public.medicines (
  id             uuid primary key default gen_random_uuid(),
  group_id       uuid not null references public.care_groups (id) on delete cascade,
  name           text not null check (length(trim(name)) > 0),
  dose           text not null default '',
  form           text not null default 'Tablet',
  instructions   text,
  start_date     date not null default current_date,
  end_date       date,
  times          time[] not null check (cardinality(times) > 0),
  stock_count    integer check (stock_count is null or stock_count >= 0),
  stock_alert    boolean not null default false,
  low_stock_days integer not null default 7 check (low_stock_days > 0),
  is_active      boolean not null default true,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (end_date is null or end_date >= start_date)
);
create index medicines_group_idx on public.medicines (group_id);

-- 3.2 / 2.5 Dose logs: one row per scheduled dose that was taken or missed.
-- Doses with no row are "pending" (upcoming or due now).
create table public.dose_logs (
  id             uuid primary key default gen_random_uuid(),
  group_id       uuid not null references public.care_groups (id) on delete cascade,
  medicine_id    uuid not null references public.medicines (id) on delete cascade,
  scheduled_date date not null,
  scheduled_time time not null,
  status         text not null check (status in ('taken', 'missed')),
  taken_at       timestamptz,
  note           text,
  updated_by     uuid references public.profiles (id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (medicine_id, scheduled_date, scheduled_time)
);
create index dose_logs_group_date_idx on public.dose_logs (group_id, scheduled_date);

-- 2.3 reminders, 2.4 emergencies, 3.4 SOS, 4.2 missed doses, 2.7 low stock.
create table public.alerts (
  id              uuid primary key default gen_random_uuid(),
  group_id        uuid not null references public.care_groups (id) on delete cascade,
  type            text not null check (type in ('reminder', 'emergency', 'sos', 'missed', 'low_stock')),
  sender_id       uuid references public.profiles (id) on delete set null,
  medicine_id     uuid references public.medicines (id) on delete cascade,
  message         text not null default '',
  created_at      timestamptz not null default now(),
  acknowledged_at timestamptz
);
create index alerts_group_created_idx on public.alerts (group_id, created_at desc);

-- ---------------------------------------------------------------------
-- Helper functions (security definer so they can be used inside RLS)
-- ---------------------------------------------------------------------

create or replace function public.is_group_member(gid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from care_groups
    where id = gid and (guardian_id = auth.uid() or patient_id = auth.uid())
  );
$$;

create or replace function public.is_group_guardian(gid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from care_groups where id = gid and guardian_id = auth.uid());
$$;

create or replace function public.shares_group_with(other uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from care_groups
    where (guardian_id = auth.uid() and patient_id = other)
       or (patient_id = auth.uid() and guardian_id = other)
  );
$$;

-- 6 characters, no confusing characters (0/O, 1/I). 32 symbols, unbiased.
create or replace function public.generate_join_code()
returns text language plpgsql volatile set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  bytes bytea;
  code  text;
begin
  loop
    bytes := gen_random_bytes(6);
    code := '';
    for i in 0..5 loop
      code := code || substr(alphabet, 1 + (get_byte(bytes, i) % 32), 1);
    end loop;
    exit when not exists (select 1 from care_groups where join_code = code);
  end loop;
  return code;
end;
$$;

-- ---------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------

-- Create the profile from the sign-up metadata (full_name, phone, role).
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name, phone, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'phone', ''),
    case when new.raw_user_meta_data ->> 'role' = 'guardian' then 'guardian' else 'patient' end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger medicines_touch before update on public.medicines
  for each row execute function public.touch_updated_at();
create trigger dose_logs_touch before update on public.dose_logs
  for each row execute function public.touch_updated_at();

-- A dose log must belong to a medicine of the same group.
create or replace function public.check_dose_log_group()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from medicines where id = new.medicine_id and group_id = new.group_id) then
    raise exception 'Medicine does not belong to this care group';
  end if;
  return new;
end;
$$;

create trigger dose_logs_check_group before insert or update on public.dose_logs
  for each row execute function public.check_dose_log_group();

-- 2.7 Stock tracker: taking a dose uses one unit; un-ticking gives it back.
-- When stock falls to "low_stock_days" worth of doses the guardian is alerted.
create or replace function public.update_stock_on_dose()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  delta int := 0;
  med   medicines%rowtype;
begin
  if tg_op = 'INSERT' and new.status = 'taken' then
    delta := -1;
  elsif tg_op = 'UPDATE' and new.status = 'taken' and old.status <> 'taken' then
    delta := -1;
  elsif tg_op = 'UPDATE' and new.status <> 'taken' and old.status = 'taken' then
    delta := 1;
  elsif tg_op = 'DELETE' and old.status = 'taken' then
    delta := 1;
  end if;

  if delta <> 0 then
    update medicines
       set stock_count = greatest(stock_count + delta, 0)
     where id = coalesce(new.medicine_id, old.medicine_id)
       and stock_count is not null
    returning * into med;

    if delta < 0 and med.id is not null and med.stock_alert
       and med.stock_count <= med.low_stock_days * cardinality(med.times)
       and not exists (
         select 1 from alerts
         where medicine_id = med.id and type = 'low_stock' and acknowledged_at is null
       ) then
      insert into alerts (group_id, type, medicine_id, message)
      values (med.group_id, 'low_stock', med.id,
              med.name || ' is running low: ' || med.stock_count || ' left.');
    end if;
  end if;

  return coalesce(new, old);
end;
$$;

create trigger dose_logs_stock after insert or update or delete on public.dose_logs
  for each row execute function public.update_stock_on_dose();

-- ---------------------------------------------------------------------
-- RPC functions called by the app
-- ---------------------------------------------------------------------

-- 1.3 Guardian creates a care group; a unique join code is generated.
create or replace function public.create_care_group(p_name text default null, p_timezone text default 'UTC')
returns public.care_groups language plpgsql security definer set search_path = public as $$
declare
  grp care_groups;
begin
  if not exists (select 1 from profiles where id = auth.uid() and role = 'guardian') then
    raise exception 'Only guardians can create a care group';
  end if;

  insert into care_groups (name, guardian_id, join_code, timezone)
  values (coalesce(nullif(trim(p_name), ''), 'My Care Group'), auth.uid(), generate_join_code(),
          coalesce(nullif(p_timezone, ''), 'UTC'))
  returning * into grp;
  return grp;
end;
$$;

-- 1.4 Patient joins with the code.
create or replace function public.join_care_group(p_code text)
returns public.care_groups language plpgsql security definer set search_path = public as $$
declare
  grp care_groups;
begin
  if not exists (select 1 from profiles where id = auth.uid() and role = 'patient') then
    raise exception 'Only patients can join a care group';
  end if;
  if exists (select 1 from care_groups where patient_id = auth.uid()) then
    raise exception 'You are already in a care group';
  end if;

  select * into grp from care_groups where join_code = upper(trim(p_code)) for update;
  if grp.id is null then
    raise exception 'Invalid join code';
  end if;
  if grp.patient_id is not null then
    raise exception 'This care group already has a patient';
  end if;

  update care_groups set patient_id = auth.uid() where id = grp.id returning * into grp;
  return grp;
end;
$$;

-- 1.4 The code can be regenerated to keep the group private.
create or replace function public.regenerate_join_code(p_group uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  code text;
begin
  if not is_group_guardian(p_group) then
    raise exception 'Only the guardian can change the join code';
  end if;
  code := generate_join_code();
  update care_groups set join_code = code where id = p_group;
  return code;
end;
$$;

create or replace function public.leave_care_group()
returns void language sql security definer set search_path = public as $$
  update care_groups set patient_id = null where patient_id = auth.uid();
$$;

create or replace function public.remove_patient(p_group uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_group_guardian(p_group) then
    raise exception 'Only the guardian can remove the patient';
  end if;
  update care_groups set patient_id = null where id = p_group;
end;
$$;

-- 4.2 Missed-dose detection: a dose still untaken 30 minutes after its time
-- is marked Missed and the guardian is alerted.
-- Run every minute by pg_cron for all groups; the app may also call it for
-- its own group (p_group) as a fallback.
create or replace function public.mark_missed_doses(p_group uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
declare
  n integer;
begin
  if auth.uid() is not null and (p_group is null or not is_group_member(p_group)) then
    raise exception 'Not a member of this care group';
  end if;

  with local_now as (
    select g.id as group_id, (now() at time zone g.timezone) as ts
    from care_groups g
    where g.patient_id is not null and (p_group is null or g.id = p_group)
  ),
  due as (
    select m.id as medicine_id, m.group_id, d.day as sdate, t.t as stime
    from medicines m
    join local_now ln on ln.group_id = m.group_id
    join care_groups g on g.id = m.group_id
    cross join lateral unnest(array[ln.ts::date - 1, ln.ts::date]) as d(day)
    cross join lateral unnest(m.times) as t(t)
    where m.is_active
      and d.day >= m.start_date
      and (m.end_date is null or d.day <= m.end_date)
      and d.day + t.t + interval '30 minutes' <= ln.ts
      and d.day + t.t >= (m.created_at at time zone g.timezone)
  ),
  ins as (
    insert into dose_logs (group_id, medicine_id, scheduled_date, scheduled_time, status)
    select group_id, medicine_id, sdate, stime, 'missed' from due
    on conflict (medicine_id, scheduled_date, scheduled_time) do nothing
    returning group_id, medicine_id, scheduled_time
  )
  insert into alerts (group_id, type, medicine_id, message)
  select i.group_id, 'missed', i.medicine_id,
         m.name || ' ' || m.dose || ' (' || to_char(i.scheduled_time, 'FMHH12:MI AM') || ') was missed.'
  from ins i join medicines m on m.id = i.medicine_id;

  get diagnostics n = row_count;
  return n;
end;
$$;

revoke execute on function public.generate_join_code() from public, anon, authenticated;
revoke execute on function public.mark_missed_doses(uuid) from public, anon;
grant execute on function public.mark_missed_doses(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Row Level Security: each user can only access their own group's data
-- ---------------------------------------------------------------------

alter table public.profiles    enable row level security;
alter table public.care_groups enable row level security;
alter table public.medicines   enable row level security;
alter table public.dose_logs   enable row level security;
alter table public.alerts      enable row level security;

-- profiles
create policy "read own or group member profile" on public.profiles
  for select to authenticated using (id = auth.uid() or shares_group_with(id));
create policy "update own profile" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Role is chosen at sign up and cannot be changed afterwards.
create or replace function public.keep_role()
returns trigger language plpgsql as $$
begin
  new.role := old.role;
  return new;
end;
$$;
create trigger profiles_keep_role before update on public.profiles
  for each row execute function public.keep_role();

-- care_groups (inserted only through create_care_group)
create policy "members read group" on public.care_groups
  for select to authenticated using (guardian_id = auth.uid() or patient_id = auth.uid());
create policy "guardian renames group" on public.care_groups
  for update to authenticated using (guardian_id = auth.uid()) with check (guardian_id = auth.uid());
create policy "guardian deletes group" on public.care_groups
  for delete to authenticated using (guardian_id = auth.uid());

-- Only name and timezone may be edited directly; code and members use RPCs.
revoke update on public.care_groups from authenticated;
grant update (name, timezone) on public.care_groups to authenticated;

-- medicines
create policy "members read medicines" on public.medicines
  for select to authenticated using (is_group_member(group_id));
create policy "guardian adds medicines" on public.medicines
  for insert to authenticated with check (is_group_guardian(group_id));
create policy "guardian edits medicines" on public.medicines
  for update to authenticated using (is_group_guardian(group_id)) with check (is_group_guardian(group_id));
create policy "guardian deletes medicines" on public.medicines
  for delete to authenticated using (is_group_guardian(group_id));

-- dose_logs
create policy "members read logs" on public.dose_logs
  for select to authenticated using (is_group_member(group_id));
create policy "members add logs" on public.dose_logs
  for insert to authenticated with check (is_group_member(group_id));
create policy "members edit logs" on public.dose_logs
  for update to authenticated using (is_group_member(group_id)) with check (is_group_member(group_id));
create policy "members delete logs" on public.dose_logs
  for delete to authenticated using (is_group_member(group_id));

-- alerts
create policy "members read alerts" on public.alerts
  for select to authenticated using (is_group_member(group_id));
create policy "members send alerts" on public.alerts
  for insert to authenticated
  with check (is_group_member(group_id) and sender_id = auth.uid()
              and type in ('reminder', 'emergency', 'sos'));
create policy "members acknowledge alerts" on public.alerts
  for update to authenticated using (is_group_member(group_id)) with check (is_group_member(group_id));
revoke update on public.alerts from authenticated;
grant update (acknowledged_at) on public.alerts to authenticated;

-- ---------------------------------------------------------------------
-- 4.1 Real-time sync
-- ---------------------------------------------------------------------

alter table public.dose_logs replica identity full;
alter table public.medicines replica identity full;

alter publication supabase_realtime add table
  public.care_groups, public.medicines, public.dose_logs, public.alerts, public.profiles;

-- ---------------------------------------------------------------------
-- 4.2 Scheduled job: check for missed doses every minute
-- ---------------------------------------------------------------------

select cron.schedule('medimate-mark-missed-doses', '* * * * *', $$select public.mark_missed_doses()$$);
