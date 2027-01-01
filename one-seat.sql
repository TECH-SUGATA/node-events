-- One seat per person. Run once in Supabase: SQL Editor > New query > paste > Run.
-- Blocks any new booking for more than 1 seat, even one sent around the website.
-- Bookings made earlier are not changed.
create or replace function one_seat_only() returns trigger language plpgsql as $$
begin
  if new.qty <> 1 then raise exception 'Only 1 seat per person'; end if;
  return new;
end $$;

drop trigger if exists bookings_one_seat on bookings;
create trigger bookings_one_seat before insert on bookings
  for each row execute function one_seat_only();
