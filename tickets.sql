-- NODE "My ticket": tickets saved to the participant's account, with cancel.
-- Run once in Supabase: SQL Editor > New query > paste everything > Run.
-- Also needed: Authentication > Sign In / Providers > Third Party Auth > Firebase, project id node-events
alter table bookings add column if not exists owner_uid text;

-- the logged-in Firebase user of this request (only tokens from the node-events project count)
create or replace function firebase_uid() returns text language sql stable as $$
  select case when auth.jwt()->>'iss' = 'https://securetoken.google.com/node-events' then auth.jwt()->>'sub' end
$$;

-- every new booking remembers who made it; the website cannot choose this value
create or replace function set_booking_owner() returns trigger language plpgsql set search_path = public as $$
begin new.owner_uid := firebase_uid(); return new; end $$;
drop trigger if exists bookings_owner on bookings;
create trigger bookings_owner before insert on bookings for each row execute function set_booking_owner();

-- is this booking mine? Older bookings (no owner) match a VERIFIED login email
create or replace function is_my_booking(b bookings) returns boolean language sql stable set search_path = public as $$
  select coalesce(b.owner_uid = firebase_uid()
    or (b.owner_uid is null and firebase_uid() is not null and auth.jwt()->>'email_verified' = 'true'
        and lower(trim(b.email)) = lower(auth.jwt()->>'email')), false)
$$;

create or replace function my_tickets()
returns table (code text, name text, event_name text, date date, "time" time, end_time time, venue text, can_cancel boolean)
language plpgsql security definer set search_path = public as $$
begin
  if firebase_uid() is null then raise exception 'Please log in'; end if;
  return query
    select b.code, b.name, e.name, e.date, e.time, e.end_time, e.venue,
           not b.checked_in and (e.date + e.time) > (now() at time zone 'Asia/Kolkata')
      from bookings b join events e on e.id = b.event_id
     where is_my_booking(b) order by e.date, e.time;
end $$;

-- removes the booking (so it leaves the organiser panel) and frees the seat
create or replace function cancel_ticket(p_code text) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from bookings b using events e
   where b.code = p_code and e.id = b.event_id and is_my_booking(b)
     and not b.checked_in and (e.date + e.time) > (now() at time zone 'Asia/Kolkata');
  if not found then raise exception 'This ticket cannot be cancelled'; end if;
end $$;

grant execute on function my_tickets, cancel_ticket, firebase_uid to anon, authenticated;
