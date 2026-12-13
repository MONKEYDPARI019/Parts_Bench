CREATE OR REPLACE FUNCTION bench_private.mutate(p_request_id uuid, p_operation text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid(); cid text:=auth.jwt()->>'client_id'; sid text:=auth.jwt()->>'session_id'; st jsonb; rev bigint; receipt bench_private.write_receipts%rowtype;
 change jsonb; affected_project text; manual_qty bigint; generated_qty integer; old_purchase jsonb; item jsonb; part jsonb; pr jsonb; ln jsonb; pname text; cat text; norm text; n integer; idx integer; matches integer; oldq integer; delta integer; reserved bigint; shortage integer; project_id text; comp_id text; results jsonb:='[]'; nowtext text:=pg_catalog.to_char(pg_catalog.now() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"');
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
  st:=jsonb_set(st,'{purchases}',coalesce((select jsonb_agg(x order by ordinality) from jsonb_array_elements(st->'purchases') with ordinality a(x,ordinality) where not (coalesce(x->>'projectId','')=project_id and x->>'status'='pending' and coalesce(x->>'source','')='shortage' and not exists(select 1 from jsonb_array_elements(pr->'bom') b where b->>'componentId'=x->>'componentId'))),'[]'::jsonb));
  for ln in select value from jsonb_array_elements(pr->'bom') loop
   comp_id:=ln->>'componentId';select c into part from jsonb_array_elements(st->'components') c where c->>'id'=comp_id;
   if coalesce((ln->>'consumed')::int,0)>=(ln->>'need')::int then shortage:=0;
   elsif not found or part->>'qty' is null then results:=results||jsonb_build_array(jsonb_build_object('componentId',comp_id,'status','verify stock'));continue;
   else
    select coalesce(sum((b->>'reserved')::integer),0) into reserved from jsonb_array_elements(st->'projects') p cross join lateral jsonb_array_elements(p->'bom') b where p->>'id'<>project_id and b->>'componentId'=comp_id;
    shortage:=greatest(0,(ln->>'need')::integer-coalesce((ln->>'consumed')::integer,0)-greatest(0,(part->>'qty')::integer-reserved));
   end if;
   select coalesce(sum((x->>'qty')::bigint),0) into manual_qty from jsonb_array_elements(st->'purchases') x where x->>'componentId'=comp_id and x->>'projectId'=project_id and x->>'status'='pending' and coalesce(x->>'source','')<>'shortage';
   generated_qty:=greatest(0,shortage-manual_qty);
   select x into old_purchase from jsonb_array_elements(st->'purchases') x where x->>'componentId'=comp_id and x->>'projectId'=project_id and x->>'status'='pending' and x->>'source'='shortage' limit 1;
   st:=jsonb_set(st,'{purchases}',coalesce((select jsonb_agg(x order by ordinality) from jsonb_array_elements(st->'purchases') with ordinality a(x,ordinality) where not(coalesce(x->>'componentId','')=comp_id and coalesce(x->>'projectId','')=project_id and x->>'status'='pending' and coalesce(x->>'source','')='shortage')),'[]'::jsonb));
   if generated_qty>0 then
    old_purchase:=coalesce(old_purchase,jsonb_build_object('id',gen_random_uuid()::text,'componentId',comp_id,'projectId',project_id,'status','pending','source','shortage'));
    st:=jsonb_set(st,'{purchases}',(st->'purchases')||jsonb_build_array(old_purchase||jsonb_build_object('qty',generated_qty)));
   end if;
   results:=results||jsonb_build_array(jsonb_build_object('name',part->>'name','shortage',shortage,'manualPending',manual_qty,'generatedPending',generated_qty));
  end loop;
 end if;
 update public.bench_workspaces set state=st where user_id=u returning revision into rev;
 results:=jsonb_build_object('saved',true,'revision',rev,'items',results,'replayed',false,'projectId',affected_project);
 insert into bench_private.write_receipts(user_id,client_id,request_id,operation,payload,result) values(u,cid::uuid,p_request_id,p_operation,p_payload,results);
 return results;
end$function$
;

