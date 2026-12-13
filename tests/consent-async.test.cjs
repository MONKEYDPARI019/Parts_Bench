const fs=require("node:fs");const regression=function regression(code){
 const nodes={};for(const id of ["status","login","review","client","redirect","scope","approve","deny"])nodes[id]={hidden:id==="review",textContent:"",resetCount:0,reset(){this.resetCount++},addEventListener(t,f){this.handler=f}};
 let release,inspections=0,approved=0,redirect="";
 const client={auth:{signInWithPassword:()=>new Promise(r=>release=r),oauth:{getAuthorizationDetails:async()=>{inspections++;return {data:{authorization_id:"test",client:{name:"Test client"},redirect_uri:"https://example.invalid/callback",scope:"openid"}}},approveAuthorization:async()=>{approved++;return{data:{redirect_url:"https://example.invalid/callback?code=test"}}}}}};
 const location={search:"?authorization_id=test",assign:x=>redirect=x};
 const w={PARTS_BENCH_CONFIG:{url:"https://example.invalid",publishableKey:"sb_publishable_test"},supabase:{createClient:()=>client}};
 const fd=function(){this.get=k=>k==="email"?"test@example.invalid":"test-password"};
 const Params=function(){this.get=()=>"test"};const Url=function(v){this.href=v;this.protocol=v.split(":")[0]+":";this.username="";this.password=""};
 new Function("document","window","location","URLSearchParams","URL","FormData","confirm",code)({getElementById:k=>nodes[k]},w,location,Params,Url,fd,()=>true);
 return (async()=>{const ev={currentTarget:nodes.login,preventDefault(){}};const pending=nodes.login.handler(ev);ev.currentTarget=null;release({error:null});await pending;if(nodes.login.resetCount!==1||inspections!==1||nodes.review.hidden||!nodes.login.hidden)throw Error("Async login regression: "+nodes.status.textContent);await nodes.approve.onclick();if(approved!==1||!redirect.startsWith("https://example.invalid/callback"))throw Error("Approve regression");return 6;})();
};regression(fs.readFileSync("src/consent.js","utf8")).then(n=>console.log(n+" consent checks passed")).catch(e=>{console.error(e);process.exitCode=1;});
