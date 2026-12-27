-- Template versions are immutable after publication.
create function public.org_template(org uuid, p jsonb) returns uuid
language plpgsql security definer set search_path=pg_catalog,public as $$
declare
 base calendar_templates; tid uuid; fam uuid; ver int; f jsonb; pos int:=0;
 k text; typ text; opts jsonb; rules jsonb; aliases jsonb;
begin
 perform 1 from organizations where id=org for update;
 if org_role(org) is distinct from 'admin' then raise exception 'Forbidden'; end if;
 if p->>'id' is not null then
  select * into strict base from calendar_templates where id=(p->>'id')::uuid and organization_id=org;
 end if;
 if p->>'action'='archive' then
  update calendar_templates set is_default=false,status='archived' where id=base.id;
  return base.id;
 elsif p->>'action'='default' then
  if base.status is distinct from 'published' then raise exception 'Not published'; end if;
  update calendar_templates set is_default=(id=base.id) where organization_id=org and is_default;
  update calendar_templates set is_default=true where id=base.id;
  return base.id;
 end if;
 fam:=coalesce(base.family_id,gen_random_uuid());
 if base.status='draft' then
  tid:=base.id;
  delete from template_fields where template_id=tid;
  update calendar_templates set name=p->>'name',administrative=coalesce((p->>'administrative')::boolean,false) where id=tid;
 else
  select coalesce(max(version),0)+1 into ver from calendar_templates where organization_id=org and family_id=fam;
  insert into calendar_templates(organization_id,family_id,version,name,status,created_by,administrative)
  values(org,fam,ver,p->>'name','draft',auth.uid(),coalesce((p->>'administrative')::boolean,false)) returning id into tid;
 end if;
 for f in select value from jsonb_array_elements(p->'fields') loop
  k:=f->>'field_key'; typ:=f->>'field_type'; opts:=coalesce(f->'options','[]');
  rules:=coalesce(f->'validation_rules','{}'); aliases:=coalesce(f->'excel_aliases','[]');
  if k in ('id','week_id','custom_fields','resource_snapshot','sort_order','created_by','created_at','updated_at','source','raw','alerts')
   or (k='session' and (typ<>'dropdown' or not ('["S","C","T"]'::jsonb @> opts)))
   or exists(select from jsonb_array_elements(opts||aliases) a where jsonb_typeof(a)<>'string' or trim(a#>>'{}')='')
   or exists(select from jsonb_array_elements(opts) a group by a having count(*)>1)
   or (typ in ('dropdown','multi_select') and jsonb_array_length(opts)=0)
   or exists(select from jsonb_each(rules) a where case
    when a.key in ('min','max','length') then jsonb_typeof(a.value)<>'number'
    when a.key in ('resource_type','count_key') then jsonb_typeof(a.value)<>'string'
    else true end)
   or (rules->>'min')::numeric>(rules->>'max')::numeric
   or (rules->>'length')::integer<1
   or (typ='reference' and coalesce(trim(rules->>'resource_type'),'')='')
   or (base.id is not null and base.status<>'draft'
     and not exists(select from template_fields x where x.template_id=base.id and x.field_key=k)
     and exists(select from template_fields x join calendar_templates t on t.id=x.template_id
      where t.organization_id=org and t.family_id=fam and x.field_key=k and t.status<>'draft'))
   or exists(select from template_fields x join calendar_templates t on t.id=x.template_id
     where t.organization_id=org and t.family_id=fam and x.field_key=k and x.field_type<>typ)
   then raise exception 'Invalid field %',k; end if;
  insert into template_fields(template_id,field_key,field_label,field_type,is_required,is_visible,display_order,options,validation_rules,excel_aliases)
   values(tid,k,f->>'field_label',typ,(f->>'is_required')::boolean,(f->>'is_visible')::boolean,pos,opts,rules,aliases);
  pos:=pos+1;
 end loop;
 if (select count(*) from template_fields where template_id=tid and
  (field_key,field_type,is_required) in (('event_date','date',true),('start_time','time',true),
  ('end_time','time',false),('content','textarea',true)))<>4
  or exists(select from template_fields a where template_id=tid and validation_rules?'count_key'
   and not exists(select from template_fields b where b.template_id=tid and b.field_key=a.validation_rules->>'count_key' and b.field_type='number'))
 then raise exception 'Invalid core fields or capacity rule'; end if;
 if p->>'action'='publish' then
  update calendar_templates set status='published',is_default=not exists(
    select from calendar_templates where organization_id=org and is_default) where id=tid;
 end if;
 return tid;
end $$;

-- Internal validator. Called under the organization lock for each row, including bulk writes.
create function public.org_validate(w public.organization_weeks, e public.organization_events, confirmed boolean)
returns jsonb language plpgsql set search_path=pg_catalog,public as $$
declare f template_fields; v jsonb; s text; r organization_resources; snap jsonb:='{}'; rule jsonb;
begin
 if e.event_date is null or e.start_time is null or e.event_date not between w.start_date and w.end_date or e.start_time>=time '24:00'
  or e.end_time>=time '24:00' or e.end_time<=e.start_time or trim(e.content)=''
  or jsonb_typeof(e.custom_fields)<>'object' then raise exception 'Invalid date/time/content'; end if;
 if exists(select from jsonb_object_keys(e.custom_fields) k where not exists(
  select from template_fields where template_id=w.template_id and core_binding is null and field_key=k))
 then raise exception 'Unknown field'; end if;
 if exists(select from template_fields where template_id=w.template_id and field_key='content'
    and char_length(e.content)>(validation_rules->>'length')::int) then raise exception 'Content too long'; end if;
 for f in select * from template_fields where template_id=w.template_id and core_binding is null loop
  v:=e.custom_fields->f.field_key; s:=v#>>'{}'; rule:=f.validation_rules;
  if v is null or v='null' or trim(s)='' or v='[]' then
   if f.is_required then raise exception 'Required: %',f.field_key; end if;
   if v is null or v='null' then continue; end if;
  end if;
  if (case f.field_type
   when 'number' then jsonb_typeof(v)<>'number'
   when 'checkbox' then jsonb_typeof(v)<>'boolean'
   when 'multi_select' then jsonb_typeof(v)<>'array' or not (f.options @> v)
   else jsonb_typeof(v)<>'string' end) then raise exception 'Invalid type: %',f.field_key; end if;
  if length(s)>(rule->>'length')::int then raise exception 'Too long: %',f.field_key; end if;
  if f.field_type='multi_select' and exists(select from jsonb_array_elements(v) a where jsonb_typeof(a)<>'string')
    then raise exception 'Invalid options'; end if;
  case f.field_type
   when 'number' then
    if s::numeric<(rule->>'min')::numeric or s::numeric>(rule->>'max')::numeric then raise exception 'Out of bounds: %',f.field_key; end if;
   when 'date' then
    if s!~'^\d{4}-\d\d-\d\d$' or s::date::text<>s then raise exception 'Invalid date'; end if;
   when 'time' then
    if s!~'^([01]\d|2[0-3]):[0-5]\d$' then raise exception 'Invalid time'; end if;
   when 'url' then
    if s!~'^https?://[^[:space:]]+$' then raise exception 'Invalid URL'; end if;
   when 'dropdown' then
    if not (f.options?s) then raise exception 'Invalid choice: %',f.field_key; end if;
   when 'user' then
    if not exists(select from organization_members where organization_id=w.organization_id and user_id=s::uuid)
    then raise exception 'Unknown member'; end if;
   when 'reference' then
    select * into strict r from organization_resources where organization_id=w.organization_id and id=s::uuid
      and resource_type=rule->>'resource_type' and is_active;
    snap:=snap||jsonb_build_object(f.field_key,jsonb_build_object('id',r.id,'code',r.code,'name',r.name,'capacity',r.capacity));
    if not confirmed and (e.end_time is null or (e.custom_fields->>(rule->>'count_key'))::numeric>r.capacity
      or exists(select from organization_events old cross join lateral jsonb_each(old.resource_snapshot) booking
       where old.week_id=w.id and old.id<>e.id and old.event_date=e.event_date and booking.value->>'id'=r.id::text
       and (old.end_time is null or (old.start_time<e.end_time and old.end_time>e.start_time))))
     then raise exception 'Confirm resource warning: %',r.code; end if;
   else null;
  end case;
 end loop;
 return snap;
end $$;
revoke all on function public.org_validate(public.organization_weeks,public.organization_events,boolean) from public,anon,authenticated;

-- Normalize optional empties, spaces and multi-select ordering for comparison only.
create function public.org_comparison(fields jsonb) returns jsonb
language sql immutable set search_path=pg_catalog as $$
 select coalesce(jsonb_object_agg(k,
   case jsonb_typeof(v)
    when 'string' then to_jsonb(regexp_replace(btrim(v#>>'{}'),'[[:space:]]+',' ','g'))
    when 'array' then (select jsonb_agg(value order by value) from jsonb_array_elements(v))
    else v end),'{}'::jsonb)
 from jsonb_each(fields) a(k,v)
 where v not in ('null','[]') and btrim(v#>>'{}')<>''
$$;
revoke all on function public.org_comparison(jsonb) from public,anon,authenticated;

create function public.org_write(org uuid, op text, p jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public as $$
declare
 actor uuid:=auth.uid(); target uuid; access_role text; w organization_weeks; e organization_events;
 row_data jsonb; added int:=0; skipped int:=0; tid uuid; ordering int; label text;
begin
 if not exists(select from auth.users where id=actor and is_anonymous is false) then raise exception 'Forbidden'; end if;
 if op='create' then
  insert into organizations(name,created_by) values(p->>'name',actor) returning id into org;
  insert into organization_members(organization_id,user_id,role,display_name)
    select org,id,'admin',coalesce(nullif(raw_user_meta_data->>'full_name',''),split_part(email,'@',1),id::text) from auth.users where id=actor;
  return to_jsonb(org);
 end if;
 -- Serialize changes including membership and resource checks within an organization.
 perform 1 from organizations where id=org for update;
 access_role:=org_role(org);
 if access_role is null then raise exception 'Forbidden'; end if;
 if op='leave' or (op='member' and access_role='admin') then
  if op='leave' then target:=actor;
  elsif p->>'email' is not null then
   select id,coalesce(nullif(raw_user_meta_data->>'full_name',''),split_part(email,'@',1)) into strict target,label
    from auth.users where lower(email)=lower(trim(p->>'email')) and is_anonymous is false;
   insert into organization_members(organization_id,user_id,role,display_name) values(org,target,p->>'role',label);
  else target:=(p->>'user_id')::uuid; end if;
  if op='leave' or p->>'role'='remove' then
   delete from organization_members where organization_id=org and user_id=target;
  else update organization_members set role=p->>'role' where organization_id=org and user_id=target; end if;
  if not exists(select from organization_members where organization_id=org and role='admin') then raise exception 'Last admin'; end if;
  return 'true';
 elsif access_role='admin' and op='settings' then
  update organizations set name=p->>'name',allow_ai=(p->>'allow_ai')::boolean,updated_at=now() where id=org;
  return 'true';
 elsif access_role='admin' and op='resource' then
  if p->>'id' is null then
   insert into organization_resources(organization_id,resource_type,name,code,capacity)
    values(org,p->>'resource_type',p->>'name',upper(trim(p->>'code')),(p->>'capacity')::int);
  else
   update organization_resources set resource_type=p->>'resource_type',name=p->>'name',code=upper(trim(p->>'code')),
    capacity=(p->>'capacity')::int,is_active=(p->>'is_active')::boolean where organization_id=org and id=(p->>'id')::uuid;
   if not found then raise exception 'Unknown resource'; end if;
  end if;
  return 'true';
 end if;
 if access_role not in ('admin','editor') or op not in ('week','save','import','delete','remap') or op is null
  then raise exception 'Forbidden'; end if;
 tid:=(p->>'template_id')::uuid;
 select * into w from organization_weeks where organization_id=org and start_date=(p->>'start_date')::date;
 if w.id is null or op='remap' then
  if not exists(select from calendar_templates where id=tid and organization_id=org and status='published')
   then raise exception 'Not published'; end if;
  if op='remap' then
   if access_role<>'admin' or w.id is null or (p->>'confirmed')::boolean is not true
    or (select count(*) from organization_events where week_id=w.id)<>jsonb_array_length(p->'rows')
    then raise exception 'Confirm mapping'; end if;
   update organization_weeks set template_id=tid where id=w.id returning * into w;
  else
   if op='delete' then raise exception 'Unknown week'; end if;
   insert into organization_weeks(organization_id,start_date,template_id,issued_on,issued_place,next_week_notes)
    values(org,(p->>'start_date')::date,tid,(p->>'issued_on')::date,p->>'issued_place',p->>'next_week_notes') returning * into w;
  end if;
 elsif tid is distinct from w.template_id then raise exception 'Template changed'; end if;
 if op='week' then
  update organization_weeks set issued_on=(p->>'issued_on')::date,issued_place=p->>'issued_place',
    next_week_notes=p->>'next_week_notes',updated_at=now() where id=w.id;
  return to_jsonb(w.id);
 elsif op='delete' then
  delete from organization_events where week_id=w.id and id=(p->>'id')::uuid;
  if not found then raise exception 'Unknown event'; end if;
  return 'true';
 end if;
 if jsonb_typeof(p->'rows') is distinct from 'array' or jsonb_array_length(p->'rows')>1000
  or (op<>'remap' and jsonb_array_length(p->'rows')=0) then raise exception 'Invalid rows'; end if;
 if op='remap' and (select count(distinct x->>'id') from jsonb_array_elements(p->'rows') x)<>jsonb_array_length(p->'rows')
  then raise exception 'Invalid mapping'; end if;
 select coalesce(max(sort_order),0) into ordering from organization_events where week_id=w.id;
 for row_data in select value from jsonb_array_elements(p->'rows') loop
  begin
   e:=null;
   if op<>'import' and row_data->>'id' is not null then
    select * into strict e from organization_events where week_id=w.id and id=(row_data->>'id')::uuid;
    if op='remap' and e.updated_at is distinct from (row_data->>'updated_at')::timestamptz then raise exception 'Stale row'; end if;
   else
    e.id:=gen_random_uuid(); e.week_id:=w.id; ordering:=ordering+1; e.sort_order:=ordering; e.created_by:=actor;
   end if;
   if row_data->>'event_date' !~ '^\d{4}-\d\d-\d\d$' or row_data->>'start_time' !~ '^([01]\d|2[0-3]):[0-5]\d$'
    or row_data->>'end_time' !~ '^([01]\d|2[0-3]):[0-5]\d$' or jsonb_typeof(row_data->'content') is distinct from 'string'
    then raise exception 'Invalid row'; end if;
   e.event_date:=(row_data->>'event_date')::date; e.start_time:=(row_data->>'start_time')::time;
   e.end_time:=(row_data->>'end_time')::time; e.content:=trim(row_data->>'content');
   e.custom_fields:=coalesce(row_data->'custom_fields','{}');
   if op='import' and exists(select from organization_events x where x.week_id=w.id and x.event_date=e.event_date
    and x.start_time=e.start_time and x.end_time is not distinct from e.end_time
    and lower(regexp_replace(trim(x.content),'[[:space:]]+',' ','g'))=lower(regexp_replace(e.content,'[[:space:]]+',' ','g'))
    and org_comparison(x.custom_fields)=org_comparison(e.custom_fields))
    then skipped:=skipped+1; continue; end if;
   e.resource_snapshot:=org_validate(w,e,coalesce((p->>'confirmed')::boolean,false));
   insert into organization_events(id,week_id,event_date,start_time,end_time,content,custom_fields,resource_snapshot,sort_order,created_by)
   values(e.id,w.id,e.event_date,e.start_time,e.end_time,e.content,e.custom_fields,e.resource_snapshot,e.sort_order,e.created_by)
   on conflict(id) do update set event_date=e.event_date,start_time=e.start_time,end_time=e.end_time,content=e.content,
   custom_fields=e.custom_fields,resource_snapshot=e.resource_snapshot,updated_at=now() where organization_events.week_id=w.id;
   added:=added+1;
  exception when others then raise exception 'Row %: %',coalesce(row_data->>'source',(added+skipped+1)::text),sqlerrm;
  end;
 end loop;
 return jsonb_build_object('added',added,'skipped',skipped);
end $$;
revoke all on function public.org_template(uuid,jsonb),public.org_write(uuid,text,jsonb) from public,anon;
grant execute on function public.org_template(uuid,jsonb),public.org_write(uuid,text,jsonb) to authenticated;
