-- Synthetic, isolated fixture. Never use an existing user's organization.
begin;
do $test$
declare
  actor uuid := gen_random_uuid();
  org_id uuid;
  fields jsonb;
  payload jsonb;
  result jsonb;
begin
  insert into auth.users(id,email,is_anonymous) values(actor,actor::text||'@example.invalid',false);
  perform set_config('request.jwt.claim.sub',actor::text,true);
  org_id := (public.org_write(null,'create','{"name":"Activity schedule test"}')#>>'{}')::uuid;
  select jsonb_agg(jsonb_build_object('field_key',k,'field_type',typ,'field_label',k,
    'is_required',k in ('event_date','start_time','content','location'),
    'is_visible',k not in ('headcount','capacity','duration_hours')))
  into fields from (values ('event_date','date'),('start_time','time'),('end_time','time'),
    ('content','textarea'),('location','text'),('headcount','number'),
    ('duration_hours','number'),('capacity','number')) f(k,typ);
  payload := jsonb_build_object('start_date','2026-12-28','template',
    jsonb_build_object('name','Example','action','publish','fields',fields),
    'rows',(select jsonb_agg(jsonb_build_object('event_date','2026-12-28','start_time','08:00',
    'end_time','10:00','content','Activity '||i,
    'custom_fields',jsonb_build_object('location',i::text,'duration_hours',2,'headcount',5,'capacity',8)))
    from generate_series(1,2) i));
  perform public.org_template(org_id,payload->'template');
  result := public.org_activity_schedule(org_id,payload);
  if (result->>'added')::int is distinct from 2 then raise exception 'Missing events'; end if;
  begin
    perform public.org_activity_schedule(org_id,payload);
    raise exception 'Duplicate save accepted';
  exception when raise_exception then
    if sqlerrm <> 'Week already has events' then raise; end if;
  end;
end $test$;
rollback;
