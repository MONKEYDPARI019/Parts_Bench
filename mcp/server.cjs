"use strict";
const fs=require("node:fs"),path=require("node:path"),crypto=require("node:crypto"),readline=require("node:readline");
const C=require("../src/bench-core.js"),E=require("../src/engineering.js");
const makeTools=function makeTools(C,E,store,makeId,now,writeEnabled){
 const obj=(properties,required=[])=>({type:"object",properties,required,additionalProperties:false});
 const str={type:"string"},num={type:"integer",minimum:1,maximum:1000000},id={type:"string",pattern:"^[A-Za-z0-9_-]{1,100}$"};
 const specs=[
 ["search_components","Search catalog name, part number, footprint and location.",obj({query:str},["query"])],
 ["inventory_report","Summarize stock, duplicates and project readiness.",obj({})],
 ["list_projects","List projects and IDs.",obj({})],
 ["check_project","Report BOM availability, reservations and verified shortages.",obj({projectId:id},["projectId"])],
 ["review_kicad_bom","Parse and review KiCad BOM without writing inventory.",obj({csv:str},["csv"])],
 ["add_components","Add verified quantities from a bulk list.",obj({items:{type:"array",minItems:1,maxItems:1000,items:obj({name:str,qty:num},["name","qty"])}},["items"])],
 ["create_project","Create a project.",obj({name:str,parent:id},["name"])],
 ["update_stock","Record a signed stock movement.",obj({componentId:id,delta:{type:"integer",minimum:-1000000,maximum:1000000}},["componentId","delta"])],
 ["set_bom_line","Set project requirement and reservation.",obj({projectId:id,componentId:id,need:num,reserved:{type:"integer",minimum:0,maximum:1000000}},["projectId","componentId","need"])],
 ["generate_buylist","Update verified shortages in a project purchase list.",obj({projectId:id},["projectId"])]
 ];
 const writes=new Set(specs.slice(5).map(s=>s[0]));
 const tools=specs.filter(s=>writeEnabled||!writes.has(s[0])).map(([name,description,inputSchema])=>({name,description,inputSchema,annotations:{readOnlyHint:!writes.has(name),destructiveHint:writes.has(name),openWorldHint:false}}));
 const safe=c=>({id:c.id,name:c.name,category:c.category,partNumber:c.partNumber,footprint:c.footprint,qty:c.qty,location:c.location,reserved:undefined});
 function call(name,a={}){
  if(!tools.some(t=>t.name===name))throw Error("Tool unavailable; writes require explicit startup opt-in.");
  const s=C.check(store.read()),p=s.projects.find(p=>p.id===a.projectId);
  switch(name){
   case "search_components":{const q=C.norm(a.query);return s.components.filter(c=>[c.name,c.partNumber,c.footprint,c.location,c.category].some(x=>C.norm(x).includes(q))).slice(0,100).map(c=>({...safe(c),reserved:C.reserved(s,c.id)}));}
   case "inventory_report":return C.report(s);
   case "list_projects":return s.projects.map(p=>({id:p.id,name:p.name,status:p.status,progress:p.progress,parent:p.parent}));
   case "check_project":if(!p)throw Error("Project not found.");return {name:p.name,lines:p.bom.map(b=>({...b,name:s.components.find(c=>c.id===b.componentId).name,...C.lineStatus(s,p,b)}))};
   case "review_kicad_bom":{const b=E.parse(a.csv);return {skipped:b.skipped,lines:E.match(s,b.lines)};}
   default:{let op;switch(name){case "add_components":op={type:"import",items:a.items};break;case "create_project":op={type:"project",data:{name:a.name,parent:a.parent}};break;case "update_stock":op={type:"stock",id:a.componentId,delta:a.delta};break;case "set_bom_line":op={type:"bom",projectId:a.projectId,componentId:a.componentId,need:a.need,reserved:a.reserved??0};break;case "generate_buylist":op={type:"shortages",projectId:a.projectId};break;}const next=C.apply(s,op,makeId,now());store.write(next,s);return {saved:true,components:next.components.length,projects:next.projects.map(p=>({id:p.id,name:p.name})),pending:next.purchases.filter(p=>p.status==="pending").length};}
  }
 }
 return {tools,call};
};
const args=process.argv.slice(2),idx=args.indexOf("--file");
if(idx<0||!args[idx+1]){console.error("Usage: node mcp/server.cjs --file /absolute/path/backup.json [--allow-write]");process.exit(2);}
const file=path.resolve(args[idx+1]),allow=args.includes("--allow-write");
const read=()=>{const st=fs.lstatSync(file);if(!st.isFile()||st.size>5000000)throw Error("Expected regular backup file under 5MB.");return C.check(JSON.parse(fs.readFileSync(file,"utf8")));};
const write=(next,old)=>{if(!allow)throw Error("Read only.");const lock=file+".lock";let fd;try{fd=fs.openSync(lock,"wx",0o600);}catch{throw Error("Workspace locked; retry after other writer exits.");}let temp;try{if(JSON.stringify(read())!==JSON.stringify(old))throw Error("Workspace changed; retry.");temp=file+"."+crypto.randomUUID()+".tmp";fs.writeFileSync(temp,JSON.stringify(next,null,2),{mode:0o600,flag:"wx"});fs.renameSync(temp,file);}finally{if(temp&&fs.existsSync(temp))fs.unlinkSync(temp);fs.closeSync(fd);fs.unlinkSync(lock);}};
try{read();}catch(e){console.error("Cannot open validated workspace: "+e.message);process.exit(2);}
const api=makeTools(C,E,{read,write},()=>crypto.randomUUID(),()=>new Date().toISOString(),allow);
const supported=["2024-11-05","2025-03-26","2025-06-18","2025-11-25"];
let initialized=false;
const send=o=>process.stdout.write(JSON.stringify(o)+"\n");
const rl=readline.createInterface({input:process.stdin,crlfDelay:Infinity});
rl.on("line",line=>{let q;try{if(line.length>1100000)throw Error("Message too large");q=JSON.parse(line);}catch{send({jsonrpc:"2.0",id:null,error:{code:-32700,message:"Invalid JSON"}});return;}
if(!q||q.jsonrpc!=="2.0"||typeof q.method!=="string"){send({jsonrpc:"2.0",id:q?.id??null,error:{code:-32600,message:"Invalid request"}});return;}
if(q.id===undefined)return;
const reply=result=>send({jsonrpc:"2.0",id:q.id,result}),error=(code,message)=>send({jsonrpc:"2.0",id:q.id,error:{code,message}});
try{switch(q.method){case "initialize":initialized=true;reply({protocolVersion:supported.includes(q.params?.protocolVersion)?q.params.protocolVersion:"2025-11-25",capabilities:{tools:{}},serverInfo:{name:"parts-bench-private",version:"0.1.0"}});break;case "ping":reply({});break;case "tools/list":if(!initialized){error(-32002,"Initialize first");break;}reply({tools:api.tools});break;case "tools/call":if(!initialized){error(-32002,"Initialize first");break;}try{const result=api.call(q.params?.name,q.params?.arguments??{});reply({content:[{type:"text",text:JSON.stringify(result)}]});}catch(e){reply({isError:true,content:[{type:"text",text:e.message}]});}break;default:error(-32601,"Method not found");}}catch{error(-32603,"Internal error");}});
