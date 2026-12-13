const BenchEngineering = (function engineering(){
 const norm=x=>String(x??"").trim().replace(/\s+/g," ").toLowerCase();
 const fail=m=>{throw Error(m)};
 function rows(input){
  if(typeof input!=="string"||input.length>1000000)fail("BOM exceeds 1 MB.");
  input=input.replace(/^\uFEFF/,"");
  const head=input.split(/\r?\n/)[0];const sep=head.includes("\t")?"\t":head.includes(";")&&!head.includes(",")?";":",";
  const out=[];let row=[],cell="",quoted=false,closed=false;
  function end(){row.push(cell);cell="";closed=false;}
  function newline(){end();if(row.some(x=>x.trim()))out.push(row);row=[];}
  for(let i=0;i<input.length;i++){const c=input[i];if(quoted){if(c==='"'){if(input[i+1]==='"'){cell+='"';i++;}else{quoted=false;closed=true;}}else cell+=c;}
   else if(c===sep)end();else if(c==="\r"||c==="\n"){if(c==="\r"&&input[i+1]==="\n")i++;newline();}else if(c==='"'&&!cell&&!closed)quoted=true;else{if(closed||c==='"')fail("Malformed BOM CSV.");cell+=c;}}
  if(quoted)fail("Unclosed BOM quote.");newline();if(out.length>1001)fail("Maximum 1000 BOM rows.");return out;
 }
 function parse(text){
  const r=rows(text);if(r.length<2)fail("Export a BOM with a header and at least one component.");
  const headers=r.shift().map(norm);const col=(names)=>headers.findIndex(x=>names.includes(x));
  const val=col(["value","name","component","part name"]),foot=col(["footprint","package"]),refs=col(["reference","references","ref","designator"]),quantity=col(["qty","quantity","count"]),mpn=col(["mpn","manufacturer part number","part number","manufacturer part no."]),dnp=col(["dnp","do not populate","exclude from bom","exclude from board"]);
  if(val<0||(quantity<0&&refs<0))fail("BOM needs Value and Qty (or Reference) columns.");
  const result=[];let skipped=0;
  for(const row of r){
   if(dnp>=0&&["1","yes","true","dnp","x","excluded"].includes(norm(row[dnp]))){skipped++;continue;}
   const value=String(row[val]??"").trim(), footprint=foot<0?"":String(row[foot]??"").trim(), partNumber=mpn<0?"":String(row[mpn]??"").trim(), references=refs<0?"":String(row[refs]??"").trim();
   if(!value||value.length>200||footprint.length>200||partNumber.length>120||references.length>4000)fail("Invalid or oversized BOM row.");
   if(quantity<0&&(!references||/[–-]/.test(references)))fail("Use an explicit Qty column for reference ranges.");
   const raw=quantity<0?"":String(row[quantity]??"").trim();if(quantity>=0&&!/^\d+$/.test(raw))fail("Invalid BOM quantity for "+value);const q=quantity<0?references.split(/[,;\s]+/).filter(Boolean).length:Number(raw);
   if(!Number.isSafeInteger(q)||q<1||q>1000000)fail("Invalid BOM quantity for "+value);
   result.push({value,footprint,partNumber,references,qty:q});
  }
  const grouped=new Map();
  for(const x of result){const k=[norm(x.value),norm(x.footprint),norm(x.partNumber)].join("\0");const old=grouped.get(k);if(old){old.qty+=x.qty;old.references=[old.references,x.references].filter(Boolean).join(", ");if(old.qty>1000000||old.references.length>4000)fail("Grouped BOM row too large.");}else grouped.set(k,{...x});}
  return {lines:[...grouped.values()],skipped};
 }
 function match(state,lines){
  return lines.map(line=>{const candidates=state.components.filter(c=>norm(c.name)===norm(line.value)||line.partNumber&&norm(c.partNumber)===norm(line.partNumber));
   // A value alone is not an electrical match. Never auto-match an unspecified footprint or conflicting MPN.
   const exact=candidates.filter(c=>line.footprint&&norm(c.footprint)===norm(line.footprint)&&(!line.partNumber||norm(c.partNumber)===norm(line.partNumber)));
   return {...line,candidates:candidates.map(c=>({id:c.id,name:c.name,footprint:c.footprint||"",partNumber:c.partNumber||""})),suggested:exact.length===1?exact[0].id:null,status:exact.length===1?"exact candidate":candidates.length?"review required":"not found"};});
 }
 return {parse,match};
})();
if(typeof module!=="undefined"&&module.exports)module.exports=BenchEngineering;
