create table public.organizations(
 id uuid primary key default gen_random_uuid(), name text not null check(trim(name)<>''),
 created_by uuid not null, allow_ai boolean not null default false,
 created_at timestamptz default now(),updated_at timestamptz default now()
);
create table public.organization_members(
 organization_id uuid references public.organizations, user_id uuid references auth.users,
 role text not null check(role in ('admin','editor','member')), display_name text not null,
 created_at timestamptz default now(), primary key(organization_id,user_id)
);
create index org_member_user on public.organization_members(user_id);
create table public.calendar_templates(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null references public.organizations,
 family_id uuid not null default gen_random_uuid(), version int not null default 1,
 name text not null check(trim(name)<>''), description text not null default '',
 status text not null check(status in ('draft','published','archived')),
 is_default boolean not null default false check(not is_default or status='published'),
 administrative boolean not null default false,created_by uuid not null, created_at timestamptz default now(),
 unique(organization_id,id),unique(organization_id,family_id,version)
);
create unique index org_default_template on public.calendar_templates(organization_id) where is_default;
create table public.template_fields(
 id uuid primary key default gen_random_uuid(),template_id uuid not null references public.calendar_templates,
 field_key text not null check(field_key ~ '^[a-z][a-z0-9_]{0,62}$'),
 field_label text not null check(trim(field_label)<>''),field_type text not null check(field_type in
 ('text','textarea','number','date','time','dropdown','multi_select','checkbox','user','url','reference')),
 core_binding text generated always as (case when field_key in ('event_date','start_time','end_time','content') then field_key end) stored,
 is_required boolean not null,is_visible boolean not null,display_order int not null,
 options jsonb not null default '[]', validation_rules jsonb not null default '{}',excel_aliases jsonb not null default '[]',
 unique(template_id,field_key),check(is_visible or not is_required),
 check(jsonb_typeof(options)='array' and jsonb_typeof(validation_rules)='object' and jsonb_typeof(excel_aliases)='array')
);
create table public.organization_resources(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null references public.organizations,
 resource_type text not null check(trim(resource_type)<>''),code text not null check(trim(code)<>''),
 name text not null check(trim(name)<>''),capacity int check(capacity>=0),attributes jsonb not null default '{}',
 is_active boolean not null default true,unique(organization_id,code)
);
create table public.organization_weeks(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null references public.organizations,
 start_date date not null check(extract(isodow from start_date)=1),
 end_date date generated always as (start_date+6) stored,
 week_number int generated always as (extract(week from start_date)::int) stored,
 week_year int generated always as (extract(isoyear from start_date)::int) stored,
 template_id uuid not null,issued_on date,issued_place text,next_week_notes text,updated_at timestamptz default now(),
 unique(organization_id,start_date),foreign key(organization_id,template_id) references public.calendar_templates(organization_id,id)
);
create table public.organization_events(
 id uuid primary key default gen_random_uuid(),week_id uuid not null references public.organization_weeks,
 event_date date not null,start_time time not null,end_time time check(end_time>start_time),
 content text not null check(trim(content)<>''),custom_fields jsonb not null default '{}' check(jsonb_typeof(custom_fields)='object'),
 resource_snapshot jsonb not null default '{}',sort_order int not null,created_by uuid not null,
 created_at timestamptz default now(),updated_at timestamptz default now()
);
create index org_week_date on public.organization_events(week_id,event_date,sort_order);
create index org_fields on public.organization_events using gin(custom_fields);
