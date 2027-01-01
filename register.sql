-- NODE registration details + one seat per person.
-- Run once in Supabase: SQL Editor > New query > paste everything > Run.
alter table bookings add column if not exists details jsonb;

-- books one seat and saves the registration answers in one step
create or replace function register_event(p_event bigint, p_name text, p_phone text, p_email text, p_details jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare new_code text;
begin
  if p_details is null or jsonb_typeof(p_details) <> 'object' or length(p_details::text) > 3000 then
    raise exception 'Please check your registration details';
  end if;
  if coalesce(trim(p_details->>'college'), '') = '' then
    raise exception 'Enter your college or organisation';
  end if;
  new_code := book_event(p_event, p_name, p_phone, p_email, 1);
  update bookings set details = p_details where code = new_code;
  return new_code;
end $$;

-- the website asks this to know that this file has been run
create or replace function registration_ready() returns boolean language sql as $$ select true $$;

grant execute on function register_event, registration_ready to anon, authenticated;

-- blocks any new booking for more than 1 seat, even one sent around the website
create or replace function one_seat_only() returns trigger language plpgsql as $$
begin
  if new.qty <> 1 then raise exception 'Only 1 seat per person'; end if;
  return new;
end $$;
drop trigger if exists bookings_one_seat on bookings;
create trigger bookings_one_seat before insert on bookings
  for each row execute function one_seat_only();
