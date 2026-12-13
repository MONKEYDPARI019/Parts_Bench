create or replace function bench_private.project_mutation(st jsonb, op text, payload jsonb) returns jsonb language plpgsql security invoker set search_path='' as $$
declare p jsonb; b jsonb; c jsonb; m jsonb; item jsonb; items jsonb; outitems jsonb:='[]'; pid text; cid text; mid text; mode text; pname text; pi int; bi int; ci int; mi int; need int; res int; used int; amount int; q int; others bigint; seen text[]:='{}'; nowtext text:=to_char(now() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
 if op='create_project' then
  pname:=btrim(payload->>'name');if pname is null or length(pname) not between 1 and 200 then raise exception 'Invalid project name';end if;
  if exists(select 1 from jsonb_array_elements(st->'projects') x where lower(btrim(x->>'name'))=lower(pname)) then raise exception 'Project name already exists';end if;
  pid:=gen_random_uuid()::text;p:=jsonb_build_object('id',pid,'name',pname,'status','Planning','progress',0,'parent',null,'bom','[]'::jsonb);pi:=jsonb_array_length(st->'projects');st:=jsonb_set(st,'{projects}',(st->'projects')||jsonb_build_array(p));
  mode:=coalesce(payload->>'mode','plan');if mode not in ('plan','reserve','consume') then raise exception 'Invalid project mode';end if;
  items:=coalesce(payload->'items','[]'::jsonb);
 else
  pid:=payload->>'projectId';select ordinality::int-1,v into pi,p from jsonb_array_elements(st->'projects') with ordinality x(v,ordinality) where v->>'id'=pid;
  if not found then raise exception 'Project not found';end if;
  mode:=case op when 'consume_project_components' then 'consume' when 'link_consumed_components' then 'link' when 'remove_project_component' then 'remove' else 'plan' end;
  items:=case when op in ('update_project_component','remove_project_component') then jsonb_build_array(payload-'projectId') else payload->'items' end;
 end if;
 if jsonb_typeof(items) is distinct from 'array' then raise exception 'Expected items array';end if;
 if jsonb_array_length(items)>100 or (op<>'create_project' and jsonb_array_length(items)=0) then raise exception 'Expected 1–100 items';end if;
 for item in select value from jsonb_array_elements(items) loop
  if jsonb_typeof(item) is distinct from 'object' then raise exception 'Invalid item';end if;
  cid:=item->>'componentId';if cid is null or cid=any(seen) then raise exception 'Missing or duplicate component ID';end if;seen:=array_append(seen,cid);
  select ordinality::int-1,v into ci,c from jsonb_array_elements(st->'components') with ordinality x(v,ordinality) where v->>'id'=cid;
  if not found then raise exception 'Component not found';end if;
  select ordinality::int-1,v into bi,b from jsonb_array_elements(p->'bom') with ordinality x(v,ordinality) where v->>'componentId'=cid;
  if not found then bi:=null;b:=null;end if;
  used:=coalesce((b->>'consumed')::int,0);res:=coalesce((b->>'reserved')::int,0);need:=coalesce((b->>'need')::int,0);
  select coalesce(sum((l->>'reserved')::int),0) into others from jsonb_array_elements(st->'projects') x cross join lateral jsonb_array_elements(x->'bom') l where x->>'id'<>pid and l->>'componentId'=cid;
  q:=(c->>'qty')::int;
  if mode='remove' then
   if b is null then raise exception 'BOM line not found';end if;if used>0 then raise exception 'Cannot remove a consumed BOM line';end if;
   if exists(select 1 from jsonb_array_elements(st->'purchases') x where x->>'projectId'=pid and x->>'componentId'=cid and x->>'status'='pending') then raise exception 'Resolve pending purchase before removing BOM line';end if;
   p:=jsonb_set(p,'{bom}',(p->'bom')-bi);outitems:=outitems||jsonb_build_array(jsonb_build_object('componentId',cid,'removed',true));continue;
  elsif mode='link' then
   mid:=item->>'movementId';
   select ordinality::int-1,v into mi,m from jsonb_array_elements(st->'movements') with ordinality x(v,ordinality) where v->>'id'=mid;
   if not found or m->>'componentId' is distinct from cid or coalesce((m->>'delta')::int,0)>=0 or nullif(m->>'projectId','') is not null or m->>'reason' is distinct from 'MCP stock movement' then raise exception 'Movement is missing, already linked or not an eligible historical deduction';end if;
   amount:=-(m->>'delta')::int;
   if jsonb_typeof(item->'qty') is distinct from 'number' or item->>'qty' !~ '^[0-9]{1,7}$' or (item->>'qty')::int<>amount then raise exception 'Historical deduction quantity must match exactly';end if;
   used:=used+amount;need:=greatest(need,used+res);
   st:=jsonb_set(st,array['movements',mi::text],m||jsonb_build_object('projectId',pid,'kind','project_consumption','linkedAt',nowtext));
  elsif mode='consume' then
   if op='create_project' then
    if jsonb_typeof(item->'need') is distinct from 'number' or item->>'need' !~ '^[0-9]{1,7}$' then raise exception 'Invalid required quantity';end if;
    need:=(item->>'need')::int;amount:=need;
   else
    if b is null then raise exception 'Add the BOM requirement first';end if;
    if jsonb_typeof(item->'qty') is distinct from 'number' or item->>'qty' !~ '^[0-9]{1,7}$' then raise exception 'Invalid consumed quantity';end if;
    amount:=(item->>'qty')::int;
   end if;
   if amount<1 or amount>1000000 or used+amount>need then raise exception 'Consumption exceeds remaining requirement';end if;
   if q is null or q-others<amount then raise exception 'Insufficient verified stock (other projects reserved stock protected)';end if;
   res:=greatest(0,res-amount);q:=q-amount;used:=used+amount;
   st:=jsonb_set(st,array['components',ci::text,'qty'],to_jsonb(q));
   st:=jsonb_set(st,'{movements}',jsonb_build_array(jsonb_build_object('id',gen_random_uuid()::text,'componentId',cid,'name',c->>'name','delta',-amount,'reason','Project consumption','at',nowtext,'projectId',pid,'kind','project_consumption'))||(st->'movements'));
  else
   if op='add_project_components' and b is not null then raise exception 'BOM line already exists; use update';end if;
   if op='update_project_component' and b is null then raise exception 'BOM line not found';end if;
   if jsonb_typeof(item->'need') is distinct from 'number' or item->>'need' !~ '^[0-9]{1,7}$' then raise exception 'Invalid required quantity';end if;
   need:=(item->>'need')::int;
   if item ? 'reserved' then if jsonb_typeof(item->'reserved') is distinct from 'number' or item->>'reserved' !~ '^[0-9]{1,7}$' then raise exception 'Invalid reservation';end if;res:=(item->>'reserved')::int;end if;
   if mode='reserve' then res:=need;end if;
  end if;
  if need not between 1 and 1000000 or used<0 or res<0 or used+res>need or (res>0 and (q is null or res+others>q)) then raise exception 'Invalid requirement, consumption or stock reservation';end if;
  b:=jsonb_build_object('componentId',cid,'need',need,'reserved',res,'consumed',used);
  if bi is null then p:=jsonb_set(p,'{bom}',(p->'bom')||jsonb_build_array(b));else p:=jsonb_set(p,array['bom',bi::text],b);end if;
  outitems:=outitems||jsonb_build_array(b||jsonb_build_object('name',c->>'name','stock',q,'remaining',need-used));
 end loop;
 st:=jsonb_set(st,array['projects',pi::text],p);
 return jsonb_build_object('state',st,'items',outitems,'projectId',pid);
end$$;
revoke all on function bench_private.project_mutation(jsonb,text,jsonb) from public,anon,authenticated;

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
 if p_request_id is null or p_operation not in ('add_components','update_stock','create_project','generate_buylist','add_project_components','update_project_component','remove_project_component','consume_project_components','link_consumed_components') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>60000 then raise exception 'Invalid write request';end if;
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

create or replace function bench_private.protect_consumption() returns trigger language plpgsql security invoker set search_path='' as $$
declare m jsonb; p jsonb; b jsonb; oldm jsonb; used bigint; expected bigint;
begin
 if tg_op='UPDATE' then
  for oldm in select value from jsonb_array_elements(old.state->'movements') where value->>'kind'='project_consumption' loop
   if not exists(select 1 from jsonb_array_elements(new.state->'movements') x where x->>'id'=oldm->>'id' and x->>'kind'='project_consumption' and x->>'projectId'=oldm->>'projectId' and x->>'componentId'=oldm->>'componentId' and x->>'delta'=oldm->>'delta') then raise exception 'Consumed project history cannot be removed or changed; reload using the updated app';end if;
  end loop;
 end if;
 for m in select value from jsonb_array_elements(new.state->'movements') where value->>'kind'='project_consumption' loop
  if m->>'projectId' is null or coalesce((m->>'delta')::int,0)>=0 or not exists(select 1 from jsonb_array_elements(new.state->'projects') x cross join lateral jsonb_array_elements(x->'bom') l where x->>'id'=m->>'projectId' and l->>'componentId'=m->>'componentId') then raise exception 'Invalid project consumption movement';end if;
  if current_user in ('authenticated','anon') then
   if tg_op='INSERT' then raise exception 'Use authenticated project consumption operation';end if;
   if not exists(select 1 from jsonb_array_elements(old.state->'movements') x where x->>'id'=m->>'id' and x->>'kind'='project_consumption') then raise exception 'Use authenticated project consumption operation';end if;
  end if;
 end loop;
 for p in select value from jsonb_array_elements(new.state->'projects') loop
  if (select count(*) from jsonb_array_elements(p->'bom'))<>(select count(distinct l->>'componentId') from jsonb_array_elements(p->'bom') l) then raise exception 'Duplicate BOM line';end if;
  for b in select value from jsonb_array_elements(p->'bom') loop
   used:=coalesce((b->>'consumed')::bigint,0);
   select coalesce(sum(-(x->>'delta')::bigint),0) into expected from jsonb_array_elements(new.state->'movements') x where x->>'kind'='project_consumption' and x->>'projectId'=p->>'id' and x->>'componentId'=b->>'componentId';
   if used<>expected or used<0 or coalesce((b->>'reserved')::bigint,0)<0 or coalesce((b->>'need')::bigint,0)<1 or used+coalesce((b->>'reserved')::bigint,0)>coalesce((b->>'need')::bigint,0) then raise exception 'BOM consumption or reservation mismatch; reload using the updated app';end if;
  end loop;
 end loop;
 if (select count(*) from jsonb_array_elements(new.state->'movements') where value->>'kind'='project_consumption')<>(select count(distinct value->>'id') from jsonb_array_elements(new.state->'movements') where value->>'kind'='project_consumption') then raise exception 'Duplicate project movement';end if;
 return new;
end$$;
revoke all on function bench_private.protect_consumption() from public,anon,authenticated;
create trigger bench_protect_consumption before insert or update of state on public.bench_workspaces for each row execute function bench_private.protect_consumption();