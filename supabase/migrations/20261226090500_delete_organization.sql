create function public.delete_organization(org uuid, expected_name text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- Serialize with calendar writes and reject a stale confirmation after a rename.
  perform 1 from public.organizations o
    where o.id = org and o.created_by = auth.uid() and o.name = expected_name
      and public.org_role(o.id) is not null
    for update;
  if not found then raise exception 'Organization unavailable or renamed'; end if;

  delete from public.organization_events e using public.organization_weeks w
    where e.week_id = w.id and w.organization_id = org;
  delete from public.organization_weeks where organization_id = org;
  delete from public.template_fields f using public.calendar_templates t
    where f.template_id = t.id and t.organization_id = org;
  delete from public.calendar_templates where organization_id = org;
  delete from public.organization_resources where organization_id = org;
  delete from public.organization_members where organization_id = org;
  delete from public.organizations where id = org;
end $$;

revoke all on function public.delete_organization(uuid,text) from public,anon;
grant execute on function public.delete_organization(uuid,text) to authenticated;
