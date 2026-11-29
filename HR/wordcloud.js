"use strict";
/* Frequency-weighted, deterministic word cloud. No external dependency. */
(function(root){
 const palette=["#007b83","#193e46","#326b82","#247d73","#21596b","#397b76"];
 const clamp=(value,lo,hi)=>Math.max(lo,Math.min(hi,value));
 function padding(width){return Math.round(clamp(width*.022,9,23))}
 function fontSizes(counts,width){
  if(!counts.length)return [];
  const max=Math.max(...counts),min=Math.min(...counts);
  const low=Math.round(clamp(width*.039,14,19));
  const high=Math.round(clamp(width*.118,34,106));
  if(max===min){
   const equal=Math.round(clamp(width/(counts.length>25?33:counts.length>10?24:17),low,Math.min(high,40)));
   return counts.map(()=>equal);
  }
  return counts.map(count=>Math.round(low+(high-low)*Math.pow(clamp((count-1)/(max-1),0,1),.72)));
 }
 // Measured rectangles are packed around a common centre, using the edges
 // of existing rectangles as deterministic candidates. There is no overlap
 // fallback: when a screen is crowded the canvas grows vertically.
 function pack(boxes,width,minHeight){
  if(!boxes.length)return {height:minHeight,positions:[]};
  const pad=padding(width),gap=Math.round(clamp(width*.012,5,12)),cx=width/2;
  const aspect=clamp(width/Math.max(minHeight,1),1.05,1.75);
  const placed=[];
  for(let i=0;i<boxes.length;i++){
   const w=Math.min(Math.max(1,boxes[i].w),width-2*pad),h=Math.max(1,boxes[i].h);
   let best=null,bestScore=Infinity;
   const consider=(x,y)=>{
    if(x-w/2<pad-.001||x+w/2>width-pad+.001)return;
    const rect={x,y,w,h,l:x-w/2,r:x+w/2,t:y-h/2,b:y+h/2};
    const score=((x-cx)/aspect)**2+y*y+Math.abs(y)*.001;
    if(score>=bestScore)return;
    if(placed.some(p=>rect.l<p.r+gap-.001&&rect.r>p.l-gap+.001&&rect.t<p.b+gap-.001&&rect.b>p.t-gap+.001))return;
    best=rect;bestScore=score;
   };
   consider(cx,0);
   for(const p of placed){
    const left=p.l-gap-w/2,right=p.r+gap+w/2,above=p.t-gap-h/2,below=p.b+gap+h/2;
    for(const y of [p.y,p.t+h/2,p.b-h/2,0]){consider(left,y);consider(right,y)}
    for(const x of [p.x,p.l+w/2,p.r-w/2,cx,pad+w/2,width-pad-w/2]){consider(x,above);consider(x,below)}
   }
   if(!best){
    const bottom=placed.length?Math.max(...placed.map(p=>p.b)):0;
    consider(cx,bottom+gap+h/2);
   }
   if(!best)throw new Error("Word cloud item cannot fit.");
   placed.push(best);
  }
  const top=Math.min(...placed.map(p=>p.t)),bottom=Math.max(...placed.map(p=>p.b));
  const height=Math.ceil(Math.max(minHeight,bottom-top+2*pad)),offset=(height-(bottom-top))/2-top;
  return {height,positions:placed.map(p=>({left:p.l,top:p.t+offset,width:p.w,height:p.h}))};
 }
 const cached=new WeakMap();
 let observer=null,observed=new Set();
 function layout(stage,force=false){
  const width=Math.floor(stage.clientWidth);
  if(width<60||(!force&&cached.get(stage)===width))return;
  const nodes=Array.from(stage.querySelectorAll(".wordcloud-item"));
  if(!nodes.length)return;
  const minHeight=parseFloat(root.getComputedStyle(stage).minHeight)||340;
  const pad=padding(width);
  const counts=nodes.map(n=>Number(n.dataset.count));
  const sizes=fontSizes(counts,width);
  stage.classList.add("is-packed");
  // Use the same font, wrapping and count badge as the final display.
  // Measuring actual DOM dimensions also handles long words, emoji and phrases.
  nodes.forEach((node,i)=>{
   node.style.fontSize=sizes[i]+"px";
   node.style.color=palette[i%palette.length];
   node.style.maxWidth=(width-2*pad)+"px";
   node.style.left="0px";node.style.top="0px";
  });
  const boxes=nodes.map(node=>{const r=node.getBoundingClientRect();return {w:r.width,h:r.height}});
  if(boxes.some(b=>!b.w||!b.h))return;
  const packed=pack(boxes,width,minHeight);
  stage.style.height=packed.height+"px";
  nodes.forEach((node,i)=>{
   const p=packed.positions[i];
   node.style.left=p.left.toFixed(2)+"px";
   node.style.top=p.top.toFixed(2)+"px";
  });
  cached.set(stage,width);
 }
 function hydrate(){
  if(!root.document)return;
  const stages=new Set(root.document.querySelectorAll(".wordcloud-stage"));
  if(!observer&&typeof root.ResizeObserver==="function")observer=new root.ResizeObserver(entries=>entries.forEach(entry=>layout(entry.target)));
  for(const stage of observed)if(!stages.has(stage))observer?.unobserve(stage);
  for(const stage of stages){
   layout(stage);
   if(!observed.has(stage))observer?.observe(stage);
  }
  observed=stages;
 }
 if(root.document){
  let frame=0;
  root.addEventListener("resize",()=>{
   if(frame)root.cancelAnimationFrame(frame);
   frame=root.requestAnimationFrame(()=>{frame=0;hydrate()});
  },{passive:true});
  if(root.document.fonts?.ready)root.document.fonts.ready.then(()=>observed.forEach(stage=>layout(stage,true))).catch(()=>{});
 }
 root.HRWordCloud=Object.freeze({fontSizes,pack,hydrate,padding});
})(globalThis);
