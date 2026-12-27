-- A workbook describes a new schedule. Save its template and events together.
create function public.org_activity_schedule(org uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = pg_catalog, public as $$
declare
  wid uuid;
  tid uuid;
  week_start date := (p->>'start_date')::date;
begin
  perform 1 from public.organizations where id=org for update;
  if public.org_role(org) is distinct from 'admin' then raise exception 'Forbidden'; end if;
  select id into wid from public.organization_weeks
    where organization_id=org and start_date=week_start;
  if exists(select from public.organization_events where week_id=wid) then
    raise exception 'Week already has events';
  end if;

  if jsonb_typeof(p->'rows') is distinct from 'array'
     or jsonb_array_length(p->'rows') not between 1 and 150 then
    raise exception 'Invalid activity count';
  end if;
  -- Concurrent activities must have distinct rooms and disjoint participant lists.
  if exists (
    with slots as (
      select ordinality as pos, (value->>'event_date')::date as day,
        (value->>'start_time')::time as starts, (value->>'end_time')::time as ends,
        value->'custom_fields' as fields, value->>'id' as event_id
      from jsonb_array_elements(p->'rows') with ordinality
    )
    select from slots a where a.event_id is not null or a.ends is null
      or nullif(trim(a.fields->>'location'),'') is null
      or (a.fields->>'headcount')::numeric > (a.fields->>'capacity')::numeric
      or exists (
        select from slots b where a.pos<b.pos and a.day=b.day
          and a.starts<b.ends and b.starts<a.ends and (
            lower(trim(a.fields->>'location'))=lower(trim(b.fields->>'location'))
            or string_to_array(a.fields->>'participants', ', ') &&
               string_to_array(b.fields->>'participants', ', ')
          )
      )
  ) then raise exception 'Activity conflict'; end if;

  tid := public.org_template(org, jsonb_build_object(
    'name',p->'template'->>'name','action','publish','fields',p->'template'->'fields'));
  if wid is not null then
    update public.organization_weeks set template_id=tid where id=wid;
  end if;
  return public.org_write_internal(org,'save',jsonb_build_object(
    'start_date',week_start,'template_id',tid,'rows',p->'rows'));
end $$;
revoke all on function public.org_activity_schedule(uuid,jsonb) from public, anon;
grant execute on function public.org_activity_schedule(uuid,jsonb) to authenticated;
