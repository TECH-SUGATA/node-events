-- NODE teams: run once in the Supabase SQL Editor, after extras.sql
alter table events add column if not exists team_size int not null default 1 check (team_size between 1 and 10),
  add column if not exists team_rules text;

create table teams (
  id bigint generated always as identity primary key,
  event_id bigint not null references events(id) on delete cascade,
  name text not null check (length(name) between 2 and 40),
  code text not null unique default upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))
);
alter table bookings add column team_id bigint references teams(id) on delete set null;

alter table teams enable row level security;
create policy "organiser manages teams" on teams for all to authenticated using (is_admin()) with check (is_admin());
grant select on teams to authenticated;

create function team_action(p_ticket text, p_email text, p_action text, p_value text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare b bookings; e events; t teams;
begin
  select * into b from bookings where code = upper(trim(p_ticket)) and lower(trim(email)) = lower(trim(p_email)) for update;
  if not found then raise exception 'Ticket code and email do not match'; end if;
  select * into e from events where id = b.event_id;
  if e.team_size < 2 then raise exception 'This event does not use teams'; end if;

  if p_action <> 'view' and (e.date + e.time) <= (now() at time zone 'Asia/Kolkata') then
    raise exception 'Team changes are closed for this event';
  end if;

  if p_action in ('create','join') and b.team_id is not null then raise exception 'Leave your current team first'; end if;

  if p_action = 'create' then
    if coalesce(length(trim(p_value)),0) not between 2 and 40 then raise exception 'Enter a team name of 2 to 40 characters'; end if;
    insert into teams (event_id, name) values (e.id, trim(p_value)) returning * into t;
    b.team_id := t.id;
  elsif p_action = 'join' then
    select * into t from teams where code = upper(trim(p_value)) and event_id = e.id for update;
    if not found then raise exception 'No team with that code for this event'; end if;
    if (select count(*) from bookings where team_id = t.id) >= e.team_size then raise exception 'That team is full'; end if;
    b.team_id := t.id;
  elsif p_action = 'leave' then
    update bookings set team_id = null where id = b.id;
    delete from teams where id = b.team_id and not exists (select 1 from bookings where team_id = b.team_id);
    b.team_id := null;
  end if;

  if p_action in ('create','join') then update bookings set team_id = b.team_id where id = b.id; end if;

  select * into t from teams where id = b.team_id;
  return jsonb_build_object('event', e.name, 'size', e.team_size, 'rules', e.team_rules, 'team', t.name, 'code', t.code,
    'members', (select coalesce(jsonb_agg(name order by id), '[]'::jsonb) from bookings where team_id = t.id));
end $$;

grant execute on function team_action to anon, authenticated;
