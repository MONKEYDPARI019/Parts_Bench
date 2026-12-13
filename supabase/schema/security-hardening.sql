-- Development-only. No live grants or user data.
create or replace function bench_private.live_workspace_session() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from auth.sessions s where s.user_id=auth.uid() and s.id::text=auth.jwt()->>'session_id' and (s.not_after is null or s.not_after>now()) and ((s.oauth_client_id is null and auth.jwt()->>'client_id' is null) or (s.oauth_client_id::text=auth.jwt()->>'client_id' and exists(select 1 from bench_private.write_grants g join auth.oauth_consents c on c.user_id=g.user_id and c.client_id=g.client_id join auth.oauth_clients a on a.id=c.client_id where g.user_id=s.user_id and g.client_id=s.oauth_client_id and c.revoked_at is null and a.deleted_at is null))))
$$;
revoke all on function bench_private.live_workspace_session() from public,anon,authenticated;
grant execute on function bench_private.live_workspace_session() to authenticated;
alter policy bench_owner_read on public.bench_workspaces using ((select auth.uid())=user_id and (select bench_private.live_workspace_session()));
alter policy bench_owner_insert on public.bench_workspaces with check ((select auth.uid())=user_id and (select auth.jwt()->>'client_id') is null and (select bench_private.live_workspace_session()));
alter policy bench_owner_update on public.bench_workspaces using ((select auth.uid())=user_id and (select auth.jwt()->>'client_id') is null and (select bench_private.live_workspace_session())) with check ((select auth.uid())=user_id and (select auth.jwt()->>'client_id') is null and (select bench_private.live_workspace_session()));
create or replace function bench_private.valid_int(v jsonb,lo bigint,hi bigint) returns boolean language sql immutable set search_path='' as $$select case when jsonb_typeof(v)='number' and v::text ~ '^-?[0-9]{1,14}$' then v::text::bigint between lo and hi else false end$$;
create or replace function bench_private.valid_id(v jsonb) returns boolean language sql immutable set search_path='' as $$select coalesce(jsonb_typeof(v)='string' and (v#>>'{}') ~ '^[A-Za-z0-9_-]{1,100}$',false)$$;
create or replace function bench_private.valid_name(v jsonb) returns boolean language sql immutable set search_path='' as $$select coalesce(jsonb_typeof(v)='string' and length(btrim(v#>>'{}')) between 1 and 200,false)$$;
create or replace function bench_private.validate_workspace(st jsonb) returns void language plpgsql set search_path='' as $$
declare tbl text; entry jsonb; proj jsonb; ln jsonb; ancestor text; seen text[];
begin
 if jsonb_typeof(st) is distinct from 'object' or st->'version' is distinct from '2'::jsonb or octet_length(st::text)>5000000 then raise exception 'Invalid workspace format';end if;
 foreach tbl in array array['components','projects','purchases','movements'] loop
  if jsonb_typeof(st->tbl) is distinct from 'array' then raise exception 'Invalid workspace collection';end if;
  if jsonb_array_length(st->tbl)>5000 then raise exception 'Workspace collection limit exceeded';end if;
  if exists(select 1 from jsonb_array_elements(st->tbl) a where jsonb_typeof(a) is distinct from 'object' or not bench_private.valid_id(a->'id')) or (select count(distinct a->>'id') from jsonb_array_elements(st->tbl) a)<>jsonb_array_length(st->tbl) then raise exception 'Invalid or duplicate workspace ID';end if;
 end loop;
 for entry in select value from jsonb_array_elements(st->'components') loop
  if not bench_private.valid_name(entry->'name') or not (entry ? 'qty') or not (entry->'qty'='null'::jsonb or bench_private.valid_int(entry->'qty',0,1000000)) or not bench_private.valid_int(coalesce(entry->'min','0'),0,1000000) or (entry->'priceCents' is not null and entry->'priceCents'<>'null'::jsonb and not bench_private.valid_int(entry->'priceCents',0,1000000)) then raise exception 'Invalid component quantity, price or name';end if;
 end loop;
 for proj in select value from jsonb_array_elements(st->'projects') loop
  if not bench_private.valid_name(proj->'name') or not bench_private.valid_int(coalesce(proj->'progress','0'),0,100) or jsonb_typeof(proj->'bom') is distinct from 'array' then raise exception 'Invalid project';end if;
  if jsonb_array_length(proj->'bom')>5000 or (select count(distinct l->>'componentId') from jsonb_array_elements(proj->'bom') l)<>jsonb_array_length(proj->'bom') then raise exception 'Invalid or duplicate BOM line';end if;
  if proj->>'parent' is not null then
   if not bench_private.valid_id(proj->'parent') then raise exception 'Invalid parent reference';end if;
   seen:=array[proj->>'id'];ancestor:=proj->>'parent';
   while ancestor is not null loop
    if ancestor=any(seen) then raise exception 'Project hierarchy cycle';end if;
    seen:=array_append(seen,ancestor);
    select a->>'parent' into ancestor from jsonb_array_elements(st->'projects') a where a->>'id'=ancestor;
    if not found then raise exception 'Missing project parent';end if;
   end loop;
  end if;
  for ln in select value from jsonb_array_elements(proj->'bom') loop
   if jsonb_typeof(ln) is distinct from 'object' or not bench_private.valid_id(ln->'componentId') or not bench_private.valid_int(ln->'need',1,1000000) or not bench_private.valid_int(coalesce(ln->'reserved','0'),0,1000000) or not bench_private.valid_int(coalesce(ln->'consumed','0'),0,1000000) or not exists(select 1 from jsonb_array_elements(st->'components') c where c->>'id'=ln->>'componentId') then raise exception 'Invalid BOM quantity or reference';end if;
  end loop;
 end loop;
 if exists(select 1 from jsonb_array_elements(st->'projects') p cross join lateral jsonb_array_elements(p->'bom') b join lateral (select c from jsonb_array_elements(st->'components') c where c->>'id'=b->>'componentId') q on true group by b->>'componentId',q.c having sum(coalesce((b->>'reserved')::bigint,0))>coalesce((q.c->>'qty')::bigint,0)) then raise exception 'Reservations exceed known stock';end if;
 for entry in select value from jsonb_array_elements(st->'purchases') loop
  if not bench_private.valid_id(entry->'componentId') or not bench_private.valid_int(entry->'qty',1,1000000) or coalesce(entry->>'status','') not in ('pending','bought','skipped') or not exists(select 1 from jsonb_array_elements(st->'components') c where c->>'id'=entry->>'componentId') or (entry->>'projectId' is not null and not exists(select 1 from jsonb_array_elements(st->'projects') p where p->>'id'=entry->>'projectId')) then raise exception 'Invalid purchase quantity or reference';end if;
 end loop;
 for entry in select value from jsonb_array_elements(st->'movements') loop
  if not bench_private.valid_id(entry->'componentId') or not bench_private.valid_name(entry->'name') or not bench_private.valid_int(entry->'delta',-1000000,1000000) then raise exception 'Invalid stock movement';end if;
 end loop;
end$$;
revoke all on function bench_private.valid_int(jsonb,bigint,bigint),bench_private.valid_id(jsonb),bench_private.valid_name(jsonb),bench_private.validate_workspace(jsonb) from public,anon,authenticated;
create or replace function bench_private.validate_workspace_trigger() returns trigger language plpgsql security definer set search_path='' as $$begin perform bench_private.validate_workspace(new.state);return new;end$$;
revoke all on function bench_private.validate_workspace_trigger() from public,anon,authenticated;
create trigger bench_00_validate_workspace before insert or update of state on public.bench_workspaces for each row execute function bench_private.validate_workspace_trigger();
do $$declare w record;begin for w in select state from public.bench_workspaces loop perform bench_private.validate_workspace(w.state);end loop;end$$;
create or replace function bench_private.validate_mcp_payload(op text,payload jsonb) returns void language plpgsql set search_path='' as $$
declare keys text[]; item_keys text[]; item jsonb; mode text;
begin
 if op is null or jsonb_typeof(payload) is distinct from 'object' then raise exception 'Invalid write request';end if;
 keys:=case op when 'add_components' then array['items'] when 'update_stock' then array['componentId','delta'] when 'create_project' then array['name','mode','items'] when 'generate_buylist' then array['projectId'] when 'add_project_components' then array['projectId','items'] when 'update_project_component' then array['projectId','componentId','need','reserved'] when 'remove_project_component' then array['projectId','componentId'] when 'consume_project_components' then array['projectId','items'] when 'link_consumed_components' then array['projectId','items'] else null end;
 if keys is null or exists(select 1 from jsonb_object_keys(payload) k where not k=any(keys)) then raise exception 'Unexpected operation or argument';end if;
 if 'projectId'=any(keys) and not bench_private.valid_id(payload->'projectId') then raise exception 'Invalid project ID';end if;
 if 'componentId'=any(keys) and not bench_private.valid_id(payload->'componentId') then raise exception 'Invalid component ID';end if;
 if op='update_stock' and (not bench_private.valid_int(payload->'delta',-1000000,1000000) or payload->'delta'='0'::jsonb) then raise exception 'Invalid stock delta';end if;
 if op='update_project_component' and (not bench_private.valid_int(payload->'need',1,1000000) or (payload ? 'reserved' and not bench_private.valid_int(payload->'reserved',0,1000000))) then raise exception 'Invalid BOM quantity';end if;
 if op='create_project' then
  if not bench_private.valid_name(payload->'name') or (payload ? 'mode' and (jsonb_typeof(payload->'mode') is distinct from 'string' or payload->>'mode' not in ('plan','reserve','consume'))) then raise exception 'Invalid project name or mode';end if;
  mode:=coalesce(payload->>'mode','plan');if not (payload ? 'items') and mode<>'plan' then raise exception 'Reserve or consume requires items';end if;
 end if;
 if 'items'=any(keys) and (op<>'create_project' or payload ? 'items') then
  if jsonb_typeof(payload->'items') is distinct from 'array' then raise exception 'Expected items array';end if;
  if jsonb_array_length(payload->'items') not between 1 and 100 then raise exception 'Expected 1–100 items';end if;
  item_keys:=case op when 'add_components' then array['name','qty','category'] when 'link_consumed_components' then array['componentId','movementId','qty'] when 'consume_project_components' then array['componentId','qty'] else array['componentId','need','reserved'] end;
  for item in select value from jsonb_array_elements(payload->'items') loop
   if jsonb_typeof(item) is distinct from 'object' then raise exception 'Invalid item';end if;
   if exists(select 1 from jsonb_object_keys(item) k where not k=any(item_keys)) then raise exception 'Unexpected item argument';end if;
   if op='add_components' then
    if not bench_private.valid_name(item->'name') or (item ? 'category' and (jsonb_typeof(item->'category') is distinct from 'string' or length(item->>'category')>100)) then raise exception 'Invalid component name or category';end if;
   elsif not bench_private.valid_id(item->'componentId') then raise exception 'Invalid component ID';end if;
   if 'qty'=any(item_keys) and not bench_private.valid_int(item->'qty',1,1000000) then raise exception 'Invalid quantity';end if;
   if 'need'=any(item_keys) and (not bench_private.valid_int(item->'need',1,1000000) or (item ? 'reserved' and not bench_private.valid_int(item->'reserved',0,1000000))) then raise exception 'Invalid BOM quantity';end if;
   if 'movementId'=any(item_keys) and not bench_private.valid_id(item->'movementId') then raise exception 'Invalid movement ID';end if;
   if op='create_project' and mode in ('reserve','consume') and item ? 'reserved' then raise exception 'Use plan mode for custom reservations';end if;
  end loop;
 end if;
end$$;
revoke all on function bench_private.validate_mcp_payload(text,jsonb) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION bench_private.mutate(p_request_id uuid, p_operation text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid(); cid text:=auth.jwt()->>'client_id'; sid text:=auth.jwt()->>'session_id'; st jsonb; rev bigint; receipt bench_private.write_receipts%rowtype;
 change jsonb; affected_project text; item jsonb; part jsonb; pr jsonb; ln jsonb; pname text; cat text; norm text; n integer; idx integer; matches integer; oldq integer; delta integer; reserved bigint; shortage integer; project_id text; comp_id text; results jsonb:='[]'; nowtext text:=pg_catalog.to_char(pg_catalog.now() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
 if u is null or cid is null or sid is null or not exists(select 1 from bench_private.write_grants g join auth.oauth_consents c on c.user_id=g.user_id and c.client_id=g.client_id join auth.oauth_clients a on a.id=c.client_id join auth.sessions ss on ss.user_id=g.user_id and ss.oauth_client_id=g.client_id where g.user_id=u and g.client_id::text=cid and ss.id::text=sid and (ss.not_after is null or ss.not_after>now()) and c.revoked_at is null and a.deleted_at is null) then raise exception 'MCP write permission not granted' using errcode='42501';end if;
 if p_request_id is null or p_operation is null or p_operation not in ('add_components','update_stock','create_project','generate_buylist','add_project_components','update_project_component','remove_project_component','consume_project_components','link_consumed_components') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>60000 then raise exception 'Invalid write request';end if;
 perform bench_private.validate_mcp_payload(p_operation,p_payload);
 insert into public.bench_workspaces(user_id) values(u) on conflict do nothing;
 select state,revision into st,rev from public.bench_workspaces where user_id=u for update;
 select * into receipt from bench_private.write_receipts where user_id=u and client_id::text=cid and request_id=p_request_id;
 if found then if receipt.operation<>p_operation or receipt.payload<>p_payload then raise exception 'Request ID already used with different arguments';end if;return receipt.result||jsonb_build_object('replayed',true);end if;
 if (select count(*) from bench_private.write_receipts where user_id=u and created_at>now()-interval '1 minute')>=30 then raise exception 'Write rate limit exceeded';end if;
 if p_operation in ('create_project','add_project_components','update_project_component','remove_project_component','consume_project_components','link_consumed_components') then
  change:=bench_private.project_mutation(st,p_operation,p_payload);st:=change->'state';results:=change->'items';affected_project:=change->>'projectId';
 elsif p_operation='add_components' then
  if jsonb_typeof(p_payload->'items') is distinct from 'array' then raise exception 'Expected items array';end if;
  if jsonb_array_length(p_payload->'items') not between 1 and 100 then raise exception 'Add 1–100 items per request';end if;
  for item in select value from jsonb_array_elements(p_payload->'items') loop
   pname:=btrim(item->>'name'); cat:=coalesce(nullif(btrim(item->>'category'),''),'Misc');
   if pname is null or length(pname) not between 1 and 200 or length(cat)>100 or coalesce(item->>'qty','') !~ '^[0-9]{1,7}$' then raise exception 'Invalid component name, category or quantity';end if;
   n:=(item->>'qty')::integer;if n not between 1 and 1000000 then raise exception 'Invalid quantity';end if;
   norm:=lower(regexp_replace(pname,'[[:space:]]+',' ','g'));
   select count(*),min(ordinality::integer-1) into matches,idx from jsonb_array_elements(st->'components') with ordinality x(v,ordinality) where lower(regexp_replace(btrim(v->>'name'),'[[:space:]]+',' ','g'))=norm;
   if matches>1 then raise exception 'Ambiguous duplicate component';end if;
   if matches=1 then
    part:=st->'components'->idx; if part->>'qty' is null then raise exception 'Verify unknown stock before adding';end if;
    oldq:=(part->>'qty')::integer;if oldq+n>1000000 then raise exception 'Stock limit exceeded';end if;
    part:=jsonb_set(part,'{qty}',to_jsonb(oldq+n)); st:=jsonb_set(st,array['components',idx::text],part);
   else
    part:=jsonb_build_object('id',gen_random_uuid()::text,'name',pname,'category',cat,'qty',n,'min',0,'verifiedAt','');
    st:=jsonb_set(st,'{components}',(st->'components')||jsonb_build_array(part));
   end if;
   st:=jsonb_set(st,'{movements}',jsonb_build_array(jsonb_build_object('id',gen_random_uuid()::text,'componentId',part->>'id','name',part->>'name','delta',n,'reason','MCP stock addition','at',nowtext))||(st->'movements'));
   results:=results||jsonb_build_array(jsonb_build_object('id',part->>'id','name',part->>'name','added',n,'qty',part->'qty'));
  end loop;
 elsif p_operation='update_stock' then
  comp_id:=p_payload->>'componentId';if coalesce(p_payload->>'delta','') !~ '^-?[0-9]{1,7}$' then raise exception 'Invalid stock delta';end if;
  delta:=(p_payload->>'delta')::integer;if delta=0 or abs(delta)>1000000 then raise exception 'Invalid stock delta';end if;
  select ordinality::integer-1,v into idx,part from jsonb_array_elements(st->'components') with ordinality x(v,ordinality) where v->>'id'=comp_id;
  if not found or part->>'qty' is null then raise exception 'Component missing or quantity unknown';end if;
  select coalesce(sum((b->>'reserved')::integer),0) into reserved from jsonb_array_elements(st->'projects') p cross join lateral jsonb_array_elements(p->'bom') b where b->>'componentId'=comp_id;
  n:=(part->>'qty')::integer+delta;if n<reserved or n>1000000 then raise exception 'Stock cannot go below reservations or exceed limit';end if;
  st:=jsonb_set(st,array['components',idx::text,'qty'],to_jsonb(n));
  st:=jsonb_set(st,'{movements}',jsonb_build_array(jsonb_build_object('id',gen_random_uuid()::text,'componentId',comp_id,'name',part->>'name','delta',delta,'reason','MCP stock movement','at',nowtext))||(st->'movements'));
  results:=jsonb_build_array(jsonb_build_object('name',part->>'name','qty',n,'delta',delta));
 elsif p_operation='create_project' then
  pname:=btrim(p_payload->>'name'); if pname is null or length(pname) not between 1 and 200 then raise exception 'Invalid project name';end if;
  if exists(select 1 from jsonb_array_elements(st->'projects') p where lower(btrim(p->>'name'))=lower(pname)) then raise exception 'Project name already exists';end if;
  pr:=jsonb_build_object('id',gen_random_uuid()::text,'name',pname,'status','Planning','progress',0,'parent',null,'bom','[]'::jsonb);
  st:=jsonb_set(st,'{projects}',(st->'projects')||jsonb_build_array(pr));results:=jsonb_build_array(pr);
 else
  project_id:=p_payload->>'projectId';select p into pr from jsonb_array_elements(st->'projects') p where p->>'id'=project_id;if not found then raise exception 'Project not found';end if;
  for ln in select value from jsonb_array_elements(pr->'bom') loop
   comp_id:=ln->>'componentId';select c into part from jsonb_array_elements(st->'components') c where c->>'id'=comp_id;
   if coalesce((ln->>'consumed')::int,0)>=(ln->>'need')::int then continue;end if;
   if not found or part->>'qty' is null then results:=results||jsonb_build_array(jsonb_build_object('componentId',comp_id,'status','verify stock'));continue;end if;
   select coalesce(sum((b->>'reserved')::integer),0) into reserved from jsonb_array_elements(st->'projects') p cross join lateral jsonb_array_elements(p->'bom') b where p->>'id'<>project_id and b->>'componentId'=comp_id;
   shortage:=greatest(0,(ln->>'need')::integer-coalesce((ln->>'consumed')::integer,0)-greatest(0,(part->>'qty')::integer-reserved));
   select count(*) into matches from jsonb_array_elements(st->'purchases') p where p->>'componentId'=comp_id and p->>'projectId'=project_id and p->>'status'='pending';
   if matches>0 then results:=results||jsonb_build_array(jsonb_build_object('name',part->>'name','shortage',shortage,'status','existing pending purchase retained'));continue;end if;
   if shortage>0 then st:=jsonb_set(st,'{purchases}',(st->'purchases')||jsonb_build_array(jsonb_build_object('id',gen_random_uuid()::text,'componentId',comp_id,'projectId',project_id,'qty',shortage,'status','pending')));end if;
   results:=results||jsonb_build_array(jsonb_build_object('name',part->>'name','shortage',shortage));
  end loop;
 end if;
 update public.bench_workspaces set state=st where user_id=u returning revision into rev;
 results:=jsonb_build_object('saved',true,'revision',rev,'items',results,'replayed',false,'projectId',affected_project);
 insert into bench_private.write_receipts(user_id,client_id,request_id,operation,payload,result) values(u,cid::uuid,p_request_id,p_operation,p_payload,results);
 return results;
end$function$
;

