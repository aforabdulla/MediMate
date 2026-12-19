-- =====================================================================
-- MediMate: table privileges for signed-in users
-- Newer Supabase projects do not grant table access to the API roles by
-- default. Row Level Security (first migration) still decides which rows
-- each user can see; these grants only allow the app to reach the tables.
-- Safe to run more than once.
-- =====================================================================

grant usage on schema public to authenticated;

-- profiles: read group members, edit own (role is locked by a trigger)
grant select, update on public.profiles to authenticated;

-- care_groups: created/joined through RPCs; only name and timezone editable
grant select, delete on public.care_groups to authenticated;
grant update (name, timezone) on public.care_groups to authenticated;

-- medicines and dose logs: full access, limited by RLS
grant select, insert, update, delete on public.medicines to authenticated;
grant select, insert, update, delete on public.dose_logs to authenticated;

-- alerts: read, send, and mark as seen
grant select, insert on public.alerts to authenticated;
grant update (acknowledged_at) on public.alerts to authenticated;

-- RPC functions used by the app
grant execute on function public.create_care_group(text, text) to authenticated;
grant execute on function public.join_care_group(text) to authenticated;
grant execute on function public.regenerate_join_code(uuid) to authenticated;
grant execute on function public.leave_care_group() to authenticated;
grant execute on function public.remove_patient(uuid) to authenticated;
grant execute on function public.mark_missed_doses(uuid) to authenticated;
