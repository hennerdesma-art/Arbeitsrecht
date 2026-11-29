import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";
const context={};
vm.runInNewContext(readFileSync(new URL("../wordcloud.js",import.meta.url),"utf8"),context);
const {pack,fontSizes,padding}=context.HRWordCloud;
const mixed=fontSizes([25,12,8,5,2,1],1000);
assert.ok(mixed[0]>=mixed.at(-1)*4,"clear frequency contrast");
assert.ok(mixed.every((v,i)=>i===0||v<mixed[i-1]));
assert.equal(new Set(fontSizes([1,1,1,1],800)).size,1);
assert.equal(fontSizes([3,3,1],420)[0],fontSizes([3,3,1],420)[1]);
function check(width,n,minHeight){
 const pad=padding(width);
 const sizes=fontSizes(Array.from({length:n},(_,i)=>Math.max(1,Math.floor(25/(i+1)))),width);
 const boxes=sizes.map((s,i)=>({w:Math.min(width-2*pad,Math.max(28,s*(i%11===0?35:2+i%10)*.52)),h:s*(i%11===0?2.32:1.16)}));
 const a=pack(boxes,width,minHeight),b=pack(boxes,width,minHeight);
 assert.equal(JSON.stringify(a),JSON.stringify(b),"deterministic");
 assert.equal(a.positions.length,n,"all terms shown");
 assert.ok(a.height>=minHeight);
 for(let i=0;i<n;i++){
  const p=a.positions[i];
  assert.ok(p.left>=pad-.01&&p.left+p.width<=width-pad+.01);
  assert.ok(p.top>=pad-.01&&p.top+p.height<=a.height-pad+.01);
  for(let j=0;j<i;j++){
   const q=a.positions[j];
   assert.ok(p.left+p.width<=q.left||q.left+q.width<=p.left||p.top+p.height<=q.top||q.top+q.height<=p.top,"no overlap");
  }
 }
 if(n)assert.ok(Math.abs(a.positions[0].left+a.positions[0].width/2-width/2)<.01,"most frequent term centred horizontally");
}
for(const width of [260,320,600,850,1440])for(const n of [1,4,25,100])check(width,n,width>900?560:340);
console.log("HR word cloud: scale, equal frequencies, bounds, 100 terms, deterministic packing passed.");
