import { BenchCore as C } from "./core.js";
const base=Deno.env.get("SUPABASE_URL")!,key=Deno.env.get("SUPABASE_ANON_KEY")!;
const resource=base+"/functions/v1/parts-bench-mcp",metadata=resource+"/metadata";
const tools=[{name:"search_components",description:"Search your inventory by name or part number.",inputSchema:{type:"object",properties:{query:{type:"string",maxLength:200}},required:["query"],additionalProperties:false}},{name:"inventory_report",description:"Summarize your stock and project readiness.",inputSchema:{type:"object",properties:{},additionalProperties:false}},{name:"list_projects",description:"List your project names and IDs.",inputSchema:{type:"object",properties:{},additionalProperties:false}},{name:"check_project",description:"Check quantities and reservations for a project.",inputSchema:{type:"object",properties:{projectId:{type:"string",maxLength:100}},required:["projectId"],additionalProperties:false}}].map(t=>({...t,annotations:{readOnlyHint:true,destructiveHint:false,openWorldHint:false}}));
const writeTools=[{"name":"add_components","description":"Add purchased or owned component quantities in one atomic batch. Exact existing names increment stock. Use the same requestId if retrying.","inputSchema":{"type":"object","properties":{"requestId":{"type":"string","description":"Unique UUID for this operation; reuse for retries"},"items":{"type":"array","minItems":1,"maxItems":100,"items":{"type":"object","properties":{"name":{"type":"string","minLength":1,"maxLength":200},"category":{"type":"string","maxLength":100},"qty":{"type":"integer","minimum":1,"maximum":1000000}},"required":["name","qty"],"additionalProperties":false}}},"required":["requestId","items"],"additionalProperties":false},"annotations":{"readOnlyHint":false,"destructiveHint":false,"idempotentHint":true,"openWorldHint":false}},{"name":"update_stock","description":"Apply a signed stock quantity change to a component; cannot consume reserved stock.","inputSchema":{"type":"object","properties":{"requestId":{"type":"string"},"componentId":{"type":"string"},"delta":{"type":"integer","minimum":-1000000,"maximum":1000000}},"required":["requestId","componentId","delta"],"additionalProperties":false},"annotations":{"readOnlyHint":false,"destructiveHint":true,"idempotentHint":true,"openWorldHint":false}},{"name":"create_project","description":"Create a new empty project with a unique name.","inputSchema":{"type":"object","properties":{"requestId":{"type":"string"},"name":{"type":"string","minLength":1,"maxLength":200}},"required":["requestId","name"],"additionalProperties":false},"annotations":{"readOnlyHint":false,"destructiveHint":false,"idempotentHint":true,"openWorldHint":false}},{"name":"generate_buylist","description":"Add verified project shortages to the purchase list. Existing pending entries are retained; unknown stock is flagged, not purchased.","inputSchema":{"type":"object","properties":{"requestId":{"type":"string"},"projectId":{"type":"string"}},"required":["requestId","projectId"],"additionalProperties":false},"annotations":{"readOnlyHint":false,"destructiveHint":false,"idempotentHint":true,"openWorldHint":false}}];
const headers={"Content-Type":"application/json","Cache-Control":"no-store"};
const json=(v:unknown,status=200,extra:Record<string,string>={})=>new Response(JSON.stringify(v),{status,headers:{...headers,...extra}});
const unauthorized=()=>json({error:"Authentication required"},401,{"WWW-Authenticate":'Bearer resource_metadata="'+metadata+'"'});
Deno.serve(async(req)=>{
 try{
  if(req.headers.has("Origin"))return json({error:"Browser origins not permitted"},403);
  if(req.method==="GET"&&new URL(req.url).pathname.endsWith("/metadata"))return json({resource,authorization_servers:[base+"/auth/v1"],bearer_methods_supported:["header"],scopes_supported:["openid"]});
  const auth=req.headers.get("Authorization")||"";
  if(!/^Bearer [A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(auth))return unauthorized();
  const h={apikey:key,Authorization:auth};
  const u=await fetch(base+"/auth/v1/user",{headers:h});if(!u.ok)return unauthorized();const user=await u.json();if(!user.id)return unauthorized();
  if(req.method!=="POST")return json({error:"POST required"},405,{"Allow":"POST"});
  if(!req.headers.get("content-type")?.includes("application/json"))return json({error:"JSON required"},415);
  const reader=req.body?.getReader();if(!reader)return json({error:"Missing request"},400);const dec=new TextDecoder();let text="",bytes=0;
  while(true){const {value,done}=await reader.read();if(done)break;bytes+=value.length;if(bytes>65536){await reader.cancel();return json({error:"Request too large"},413);}text+=dec.decode(value,{stream:true});}text+=dec.decode();
  let msg;try{msg=JSON.parse(text);}catch{return json({jsonrpc:"2.0",id:null,error:{code:-32700,message:"Parse error"}},400);}
  if(msg?.jsonrpc!=="2.0"||typeof msg.method!=="string")return json({jsonrpc:"2.0",id:null,error:{code:-32600,message:"Invalid request"}},400);
  if(msg.id===undefined)return new Response(null,{status:202,headers:{"Cache-Control":"no-store"}});
  const response=(result:unknown)=>json({jsonrpc:"2.0",id:msg.id,result});
  const error=(code:number,message:string)=>json({jsonrpc:"2.0",id:msg.id,error:{code,message}});
  if(msg.method==="initialize")return response({protocolVersion:"2025-06-18",capabilities:{tools:{}},serverInfo:{name:"Parts Bench Private",version:"0.9.0-preview"}});
  if(msg.method==="ping")return response({});
  if(msg.method==="tools/list")return response({tools:[...tools,...writeTools]});
  if(msg.method!=="tools/call")return error(-32601,"Method not found");
  const name=msg.params?.name,a=msg.params?.arguments||{};
  if(writeTools.some(t=>t.name===name)){
   const {requestId,...payload}=a;
   if(typeof requestId!=="string"||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(requestId))return error(-32602,"A unique requestId UUID is required; reuse it for retries.");
   const allowed:Record<string,string[]>={add_components:["items"],update_stock:["componentId","delta"],create_project:["name"],generate_buylist:["projectId"]};
   if(Object.keys(payload).some(k=>!allowed[name].includes(k)))return error(-32602,"Unexpected arguments");
   const result=await fetch(base+"/rest/v1/rpc/bench_mcp_mutate",{method:"POST",headers:{...h,"Content-Type":"application/json"},body:JSON.stringify({p_request_id:requestId,p_operation:name,p_payload:payload})});
   if(!result.ok){let msg="Write rejected; verify permission, quantities and references.";try{const x=await result.json();if(["42501","P0001","23514"].includes(x.code)&&typeof x.message==="string")msg=x.code==="23514"?"Workspace limit or validation constraint reached.":x.message;}catch{}return response({isError:true,content:[{type:"text",text:msg}]});}
   return response({content:[{type:"text",text:JSON.stringify(await result.json())}]});
  }
  if(!tools.some(t=>t.name===name))return error(-32602,"Unknown tool");
  if(name==="search_components"&&(typeof a.query!=="string"||a.query.length>200))return error(-32602,"Invalid query");
  if(name==="check_project"&&(typeof a.projectId!=="string"||a.projectId.length>100))return error(-32602,"Invalid project ID");
  const r=await fetch(base+"/rest/v1/bench_workspaces?select=state&user_id=eq."+encodeURIComponent(user.id),{headers:h});if(!r.ok)return error(-32000,"Workspace unavailable");
  const rows=await r.json(),s=C.check(rows[0]?.state??C.empty());let result;
  if(name==="inventory_report")result=C.report(s);
  else if(name==="list_projects")result=s.projects.map((p:any)=>({id:p.id,name:p.name,status:p.status,progress:p.progress}));
  else if(name==="search_components"){const q=C.norm(a.query);result=s.components.filter((c:any)=>[c.name,c.partNumber,c.footprint,c.location,c.category].some(x=>C.norm(x).includes(q))).slice(0,100).map((c:any)=>({id:c.id,name:c.name,qty:c.qty,partNumber:c.partNumber,footprint:c.footprint,location:c.location,reserved:C.reserved(s,c.id)}));}
  else {const p=s.projects.find((x:any)=>x.id===a.projectId);if(!p)return response({isError:true,content:[{type:"text",text:"Project not found"}]});result={name:p.name,lines:p.bom.map((b:any)=>({...b,name:s.components.find((c:any)=>c.id===b.componentId)?.name,...C.lineStatus(s,p,b)}))};}
  return response({content:[{type:"text",text:JSON.stringify(result)}]});
 }catch{return json({error:"Request could not be completed"},500);}
});