-- NODE update: run once in the Supabase SQL Editor
-- allows one booking per email or phone number for each event
create or replace function block_repeat_booking() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (
    select 1 from bookings where event_id = new.event_id and (
      lower(trim(email)) = lower(trim(new.email))
      or right(regexp_replace(phone, '\D', '', 'g'), 10) = right(regexp_replace(new.phone, '\D', '', 'g'), 10))
  ) then raise exception 'This email or phone number already has a booking for this event';
  end if;
  if length(regexp_replace(new.phone, '\D', '', 'g')) < 10 or new.email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid phone number and email';
  end if;
  return new;
end $$;
drop trigger if exists one_booking_each on bookings;
create trigger one_booking_each before insert on bookings for each row execute function block_repeat_booking();
