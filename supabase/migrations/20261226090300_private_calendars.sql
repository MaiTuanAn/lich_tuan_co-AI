-- Existing calendars belong to their creator. Retain historical event references.
create or replace function public.org_role(org uuid) returns text
language sql stable security definer set search_path='' as $$
 select 'admin'::text from public.organizations o join auth.users u on u.id=o.created_by
 where o.id=org and o.created_by=auth.uid() and u.is_anonymous is false
$$;

alter function public.org_write(uuid,text,jsonb) rename to org_write_internal;
revoke all on function public.org_write_internal(uuid,text,jsonb) from public,anon,authenticated;
create function public.org_write(org uuid, op text, p jsonb) returns jsonb
language plpgsql security definer set search_path=public,pg_temp as $$
declare result jsonb;
begin
 if op='plan' then
   perform 1 from public.organizations where id=org and created_by=auth.uid() for update;
   if not found then raise exception 'Forbidden'; end if;
   if jsonb_array_length(p->'rows')>150 then raise exception 'Too many rows'; end if;
   if exists (
     with proposed as (
       select ordinality, (value->>'event_date')::date as day,
         (value->>'start_time')::time as starts, (value->>'end_time')::time as ends,
         value->>'id' as event_id
       from jsonb_array_elements(p->'rows') with ordinality
     )
     select from proposed a where a.ends is null or a.event_id is not null
       or exists (select from proposed b where a.ordinality<b.ordinality and a.day=b.day
         and a.starts<b.ends and b.starts<a.ends)
       or exists (select from public.organization_events e
         join public.organization_weeks w on e.week_id=w.id
         where w.organization_id=org and e.event_date=a.day
           and e.start_time<a.ends and (e.end_time is null or a.starts<e.end_time))
   ) then raise exception 'Schedule conflict'; end if;
   return public.org_write_internal(org,'save',p);
 end if;
 if op in ('member','leave') then raise exception 'Forbidden'; end if;
 result := public.org_write_internal(org,op,p);
 if op='create' then
   update public.organizations set allow_ai=coalesce((p->>'allow_ai')::boolean,false)
     where id=(result #>> '{}')::uuid;
   if p ? 'template' then
     perform public.org_template((result #>> '{}')::uuid,p->'template');
   end if;
 end if;
 return result;
end $$;
revoke all on function public.org_write(uuid,text,jsonb) from public,anon;
grant execute on function public.org_write(uuid,text,jsonb) to authenticated;
