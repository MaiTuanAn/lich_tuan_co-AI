alter table public.user_settings add column allow_ai boolean not null default false;

-- Keep prior consent only where all of the owner's calendars agreed.
update public.user_settings s set allow_ai=true
where (select bool_and(o.allow_ai) from public.organizations o where o.created_by=s.user_id);

-- Older clients and the Excel functions still read the organization column.
create function public.inherit_calendar_ai_setting() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  new.allow_ai := coalesce((select s.allow_ai from public.user_settings s
    where s.user_id=new.created_by),false);
  return new;
end $$;
revoke all on function public.inherit_calendar_ai_setting() from public,anon,authenticated;
create trigger calendar_ai_setting before insert or update of allow_ai on public.organizations
for each row execute function public.inherit_calendar_ai_setting();

create function public.sync_calendar_ai_setting() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  update public.organizations set allow_ai=new.allow_ai
    where created_by=new.user_id and allow_ai is distinct from new.allow_ai;
  return new;
end $$;
revoke all on function public.sync_calendar_ai_setting() from public,anon,authenticated;
create trigger sync_calendar_ai_setting after insert or update of allow_ai on public.user_settings
for each row execute function public.sync_calendar_ai_setting();

update public.organizations o set allow_ai=s.allow_ai from public.user_settings s
where s.user_id=o.created_by and o.allow_ai is distinct from s.allow_ai;
