begin;
insert into auth.users(id,email,is_anonymous) select ('00000000-0000-0000-0000-00000000000'||i)::uuid,i||'@example.test',i=4 from generate_series(1,5) i;
set local role authenticated;
set local test.uid='00000000-0000-0000-0000-000000000001';
do $$
declare a uuid; b uuid; t uuid; payload jsonb; item jsonb; room uuid; result jsonb; uid text; v2 uuid; bad jsonb;
begin
 a:=(org_write(null,'create','{"name":"A"}')#>>'{}')::uuid;
 b:=(org_write(null,'create','{"name":"B"}')#>>'{}')::uuid;
 begin perform org_write(a,'member','{"email":"2@example.test","role":"editor"}'); assert false;
 exception when raise_exception then assert sqlerrm='Forbidden'; end;
 perform org_write(a,'resource','{"resource_type":"room","code":"F101","capacity":60,"name":"Room"}');
 select id into strict room from organization_resources;
 select org_template(a,jsonb_build_object('name','School','action','publish','fields',
 jsonb_agg(jsonb_build_object('field_key',k,'field_type',typ,'field_label',k,'is_required',k<>'end_time',
 'is_visible',true,'validation_rules',case when k='room' then '{"resource_type":"room","count_key":"n"}'::jsonb else '{}'::jsonb end))))
 into t from (values('event_date','date'),('start_time','time'),('end_time','time'),('content','textarea'),
 ('n','number'),('ok','checkbox'),('room','reference')) f(k,typ);
 item:=jsonb_build_object('event_date','2025-12-29','start_time','08:00','end_time','09:00','content','A',
 'custom_fields',jsonb_build_object('n',0,'ok',false,'room',room));
 payload:=jsonb_build_object('start_date','2025-12-29','template_id',t,'rows',jsonb_build_array(item,item));
 begin perform org_write(b,'import',payload); assert false; exception when raise_exception then assert sqlerrm='Not published'; end;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000002',true);
 assert org_role(a) is null and org_role(b) is null;
 assert not exists(select from organizations where id in (a,b));
 begin perform org_write(a,'import',payload); assert false; exception when raise_exception then assert sqlerrm='Forbidden'; end;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000001',true);
 result:=org_write(a,'import',payload);
 assert result='{"added":1,"skipped":1}'::jsonb;
 assert org_write(a,'import',payload)->>'added'='0';
 assert (select week_year=2026 and week_number=1 from organization_weeks);
 begin perform org_write(a,'save',payload); assert false; exception when raise_exception then assert sqlerrm like '%resource warning%'; end;
 item:=item||'{"start_time":"09:00","end_time":"10:00"}';
 begin perform org_write(a,'import',payload||jsonb_build_object('rows',jsonb_build_array(item,
 jsonb_set(item,'{custom_fields,n}','"bad"')))); assert false; exception when raise_exception then assert sqlerrm like '%Invalid type%'; end;
 assert (select count(*)=1 from organization_events);
 perform org_write(a,'save',payload||jsonb_build_object('rows',jsonb_build_array(item)));
 assert (select count(*)=2 from organization_events);
 item:=item||'{"start_time":"10:00","end_time":"11:00"}';
 foreach bad in array array[
  jsonb_set(item,'{custom_fields,n}','65'),
  jsonb_set(item,'{custom_fields,rogue}','true'),
  jsonb_set(item,'{custom_fields,room}',to_jsonb(gen_random_uuid())),
  item#-'{custom_fields,ok}',item-'end_time',item||'{"event_date":"2026-01-10"}'
 ] loop
  begin perform org_write(a,'save',payload||jsonb_build_object('rows',jsonb_build_array(bad))); assert false;
  exception when raise_exception then assert sqlerrm like 'Row %'; end;
 end loop;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000001',true);
 perform org_write(a,'resource',jsonb_build_object('id',room,'resource_type','room','name','New','code','F101','capacity',80,'is_active',true));
 assert (select bool_and((resource_snapshot->'room'->>'capacity')::int=60) from organization_events);
 select org_template(a,jsonb_build_object('id',t,'action','publish','name','v2',
   'fields',jsonb_agg(to_jsonb(f)||jsonb_build_object('field_label','New '||f.field_label) order by display_order)))
 into v2 from template_fields f where template_id=t;
 assert v2<>t and (select version from calendar_templates where id=v2)=2;
 perform org_template(a,jsonb_build_object('action','default','id',v2));
 perform org_template(a,jsonb_build_object('action','archive','id',t));
 assert (select template_id=t from organization_weeks);
 assert (select count(*)=1 from calendar_templates where is_default);
 select jsonb_build_object('week_id',w.id,'start_date',w.start_date,'template_id',t,
   'event_ids',jsonb_agg(e.id)) into payload
   from organization_weeks w join organization_events e on e.week_id=w.id group by w.id;
 perform org_write(a,'save',jsonb_build_object('start_date','2026-01-05','template_id',v2,
   'rows',jsonb_build_array(item||'{"event_date":"2026-01-05"}')));
 begin perform clear_organization_week(a,payload#-'{event_ids,0}'); assert false;
 exception when raise_exception then assert sqlerrm='Week changed'; end;
 begin perform clear_organization_week(b,payload); assert false;
 exception when raise_exception then assert sqlerrm='Week changed'; end;
 assert (select count(*)=3 from organization_events);
 foreach uid in array array['3','4','5'] loop
  perform set_config('test.uid','00000000-0000-0000-0000-00000000000'||uid,true);
  assert (select count(*) from organization_events)=0;
  begin perform clear_organization_week(a,payload); assert false;
  exception when raise_exception then assert sqlerrm='Forbidden'; end;
  begin perform org_write(a,'import',payload); assert false; exception when raise_exception then assert sqlerrm='Forbidden'; end;
  begin perform org_template(a,'{}'); assert false; exception when raise_exception then assert sqlerrm='Forbidden'; end;
  begin delete from organization_events; assert false; exception when insufficient_privilege then null; end;
  if uid='4' then
   begin perform org_write(null,'create','{"name":"X"}'); assert false; exception when raise_exception then assert sqlerrm='Forbidden'; end;
  end if;
 end loop;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000001',true);
 assert clear_organization_week(a,payload)=2;
 assert (select count(*)=1 and min(event_date)='2026-01-05' from organization_events);
 assert exists(select from organization_weeks where template_id=t and start_date='2025-12-29');
end $$;
rollback;
