-- NODE team leader: run once in the Supabase SQL Editor, after teams.sql
alter table teams add column if not exists leader_id bigint references bookings(id) on delete set null;

create or replace function team_action(p_ticket text, p_email text, p_action text, p_value text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare b bookings; e events; t teams; lead bigint;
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
    insert into teams (event_id, name, leader_id) values (e.id, trim(p_value), b.id) returning * into t;
    b.team_id := t.id;
  elsif p_action = 'join' then
    select * into t from teams where code = upper(trim(p_value)) and event_id = e.id for update;
    if not found then raise exception 'No team with that code for this event'; end if;
    if (select count(*) from bookings where team_id = t.id) >= e.team_size then raise exception 'That team is full'; end if;
    b.team_id := t.id;
  elsif p_action = 'leave' then
    update bookings set team_id = null where id = b.id;
    update teams set leader_id = null where id = b.team_id and leader_id = b.id;
    delete from teams where id = b.team_id and not exists (select 1 from bookings where team_id = b.team_id);
    b.team_id := null;
  elsif p_action = 'remove' then
    select * into t from teams where id = b.team_id for update;
    select coalesce(t.leader_id, min(id)) into lead from bookings where team_id = t.id;
    if lead is distinct from b.id then raise exception 'Only the team leader can remove members'; end if;
    if p_value::bigint = b.id then raise exception 'Use Leave team to remove yourself'; end if;
    update bookings set team_id = null where id = p_value::bigint and team_id = t.id;
  end if;

  if p_action in ('create','join') then update bookings set team_id = b.team_id where id = b.id; end if;

  select * into t from teams where id = b.team_id;
  select coalesce(t.leader_id, min(id)) into lead from bookings where team_id = t.id;
  return jsonb_build_object('is_leader', lead = b.id, 'event', e.name, 'size', e.team_size, 'rules', e.team_rules, 'team', t.name, 'code', t.code,
    'members', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'leader', id = lead) order by id), '[]'::jsonb) from bookings where team_id = t.id));
end $$;

grant execute on function team_action to anon, authenticated;
