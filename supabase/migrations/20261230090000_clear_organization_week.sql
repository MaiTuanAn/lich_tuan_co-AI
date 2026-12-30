create function public.clear_organization_week(org uuid, p jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  target_week uuid;
  expected uuid[];
  removed integer;
begin
  -- Use the same lock as org_write so the confirmed set cannot change during deletion.
  perform 1 from public.organizations o
    where o.id = org and public.org_role(o.id) in ('admin','editor') for update;
  if not found then raise exception 'Forbidden'; end if;

  select w.id into target_week from public.organization_weeks w
    where w.organization_id = org and w.id = (p->>'week_id')::uuid
      and w.start_date = (p->>'start_date')::date
      and w.template_id = (p->>'template_id')::uuid;
  if not found then raise exception 'Week changed'; end if;

  select array_agg(value::uuid order by value::uuid) into expected
    from jsonb_array_elements_text(p->'event_ids');
  if expected is null or expected is distinct from (
    select array_agg(e.id order by e.id) from public.organization_events e
      where e.week_id = target_week
  ) then raise exception 'Week changed'; end if;

  delete from public.organization_events where week_id = target_week;
  get diagnostics removed = row_count;
  return removed;
end $$;

revoke all on function public.clear_organization_week(uuid,jsonb) from public,anon;
grant execute on function public.clear_organization_week(uuid,jsonb) to authenticated;
