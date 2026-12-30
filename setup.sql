-- NODE events: run this once in the Supabase SQL Editor

create table events (
  id bigint generated always as identity primary key,
  name text not null,
  date date not null,
  time time not null,
  venue text not null,
  seats int not null check (seats > 0),
  booked int not null default 0
);

create table bookings (
  id bigint generated always as identity primary key,
  code text not null unique default 'ND-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  event_id bigint not null references events(id) on delete cascade,
  name text not null check (length(name) between 1 and 100),
  phone text not null check (length(phone) between 10 and 15),
  email text not null check (length(email) between 5 and 200),
  qty int not null check (qty between 1 and 10),
  checked_in boolean not null default false,
  created_at timestamptz not null default now()
);

-- only people listed here are organisers
create table admins (user_id uuid primary key references auth.users(id) on delete cascade);

create function is_admin() returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from admins where user_id = auth.uid()) $$;

alter table events enable row level security;
alter table bookings enable row level security;
alter table admins enable row level security;

create policy "anyone can see events" on events for select using (true);
create policy "organiser manages events" on events for all to authenticated using (is_admin()) with check (is_admin());
create policy "organiser manages bookings" on bookings for all to authenticated using (is_admin()) with check (is_admin());

grant select on events to anon, authenticated;
grant insert, update, delete on events to authenticated;
grant select, update, delete on bookings to authenticated;

-- books seats in one step, so two people cannot take the last seat
create function book_event(p_event bigint, p_name text, p_phone text, p_email text, p_qty int)
returns text language plpgsql security definer set search_path = public as $$
declare new_code text;
begin
  if p_qty is null or p_qty < 1 or p_qty > 10 then raise exception 'Choose 1 to 10 seats'; end if;
  update events set booked = booked + p_qty
   where id = p_event and booked + p_qty <= seats
     and (date + time) > (now() at time zone 'Asia/Kolkata');
  if not found then raise exception 'Not enough seats, or the event is closed'; end if;
  insert into bookings (event_id, name, phone, email, qty)
  values (p_event, p_name, p_phone, p_email, p_qty) returning code into new_code;
  return new_code;
end $$;

grant execute on function book_event, is_admin to anon, authenticated;

-- free the seats if a booking is deleted
create function free_seats() returns trigger language plpgsql security definer set search_path = public
as $$ begin update events set booked = booked - old.qty where id = old.event_id; return old; end $$;
create trigger booking_deleted after delete on bookings for each row execute function free_seats();
