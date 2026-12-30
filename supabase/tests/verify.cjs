// Isolated PostgreSQL in memory with just the Supabase auth primitives.
const {PGlite}=require('@electric-sql/pglite');
const {btree_gist}=require('@electric-sql/pglite/contrib/btree_gist');
const fs=require('node:fs');
(async()=>{
 const db=new PGlite({extensions:{btree_gist}});
 await db.exec(`create schema extensions; create schema auth; create role anon; create role authenticated;
 create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb,is_anonymous boolean default false);
 create function auth.uid() returns uuid language sql as $$select coalesce(
   nullif(current_setting('test.uid',true),''),
   nullif(current_setting('request.jwt.claim.sub',true),'')
 )::uuid$$;
 grant usage on schema auth to authenticated; set search_path=public,extensions;
 `);
 for(const dir of ['supabase/migrations','supabase/tests']){
  for(const file of fs.readdirSync(dir).filter(f=>f.endsWith('.sql')).sort()){
   console.log(file);
   await db.exec(fs.readFileSync(dir+'/'+file,'utf8'));
  }
 }
 await db.close();
})().catch(e=>{console.error(e.message,e.position,e.where,e.detail); process.exitCode=1});
