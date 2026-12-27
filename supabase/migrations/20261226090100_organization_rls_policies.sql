create function public.org_role(org uuid) returns text
language sql stable security definer set search_path='' as $$
 select m.role from public.organization_members m join auth.users u on u.id=m.user_id
 where m.organization_id=org and m.user_id=auth.uid() and u.is_anonymous is false
$$;
revoke all on function public.org_role(uuid) from public,anon;
grant execute on function public.org_role(uuid) to authenticated;
-- Client writes only through validated, scoped RPCs. No direct write policies.
alter table public.organizations enable row level security;
revoke all on public.organizations from public,anon,authenticated;
grant select on public.organizations to authenticated;
create policy org_read on public.organizations for select to authenticated using (
 public.org_role(id) is not null);
alter table public.organization_members enable row level security;
revoke all on public.organization_members from public,anon,authenticated;
grant select on public.organization_members to authenticated;
create policy org_read on public.organization_members for select to authenticated using (
 public.org_role(organization_id) is not null);
alter table public.calendar_templates enable row level security;
revoke all on public.calendar_templates from public,anon,authenticated;
grant select on public.calendar_templates to authenticated;
create policy org_read on public.calendar_templates for select to authenticated using (
 public.org_role(organization_id) is not null and (status<>'draft' or public.org_role(organization_id)='admin'));
alter table public.template_fields enable row level security;
revoke all on public.template_fields from public,anon,authenticated;
grant select on public.template_fields to authenticated;
create policy org_read on public.template_fields for select to authenticated using (
 exists(select 1 from public.calendar_templates t where t.id=template_id));
alter table public.organization_resources enable row level security;
revoke all on public.organization_resources from public,anon,authenticated;
grant select on public.organization_resources to authenticated;
create policy org_read on public.organization_resources for select to authenticated using (
 public.org_role(organization_id) is not null);
alter table public.organization_weeks enable row level security;
revoke all on public.organization_weeks from public,anon,authenticated;
grant select on public.organization_weeks to authenticated;
create policy org_read on public.organization_weeks for select to authenticated using (
 public.org_role(organization_id) is not null);
alter table public.organization_events enable row level security;
revoke all on public.organization_events from public,anon,authenticated;
grant select on public.organization_events to authenticated;
create policy org_read on public.organization_events for select to authenticated using (
 exists(select 1 from public.organization_weeks w where w.id=week_id));
