"use strict";
(function(root){
 const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 const palette=["#00858c","#193e46","#78a9a0","#4d829a","#bfd9d2","#218076"];
 const trophy='<svg viewBox="0 0 64 64" fill="none" aria-hidden="true"><path d="M19 8h26v16a13 13 0 0 1-26 0V8ZM19 13H8v6c0 8 5 12 14 13M45 13h11v6c0 8-5 12-14 13M32 37v13m-12 5h24" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
 function confetti(){return '<div class="finale-confetti" aria-hidden="true">'+Array.from({length:44},(_,i)=>{const left=(i*37+11)%100,delay=-((i*13)%100)/10,duration=6+(i%7)*.72,drift=((i*53)%151)-75,rot=(i*67)%360,size=5+(i%6)*2;return '<i style="--x:'+left+'%;--delay:'+delay+'s;--duration:'+duration+'s;--drift:'+drift+'px;--rot:'+rot+'deg;--size:'+size+'px;--c:'+palette[i%palette.length]+'"></i>'}).join("")+'</div>'}
 function render(data,opts={}){
  if(!data||!data.publishedAt)return '<div class="finale-stage finale-wait"><div class="finale-content"><p class="finale-kicker">NXT · FINALE</p><div class="finale-trophy">'+trophy+'</div><h2>Die <em>HR-Champions.</em></h2><p class="finale-subtitle">Die Siegerehrung wird am Ende von der Moderation freigegeben.</p></div></div>';
  const top=(Array.isArray(data.top)?data.top:[]).filter(x=>[1,2,3].includes(Number(x.place)));
  const speed=data.scoringMode==="speed";
  const max=Number(data.maxPoints)||(speed?990:9);
  const fmt=v=>Number(v).toLocaleString("de-DE",{minimumFractionDigits:speed?2:0,maximumFractionDigits:speed?2:0});
  const maxLabel=Number(max).toLocaleString("de-DE");
  const name=x=>esc(x.name||"Teilnehmende");
  const groups=[2,1,3].map(place=>({place,people:top.filter(x=>Number(x.place)===place)})).filter(g=>g.people.length);
  const podium=groups.length?'<div class="finale-podium" style="--places:'+groups.length+'" aria-label="Siegerpodest">'+groups.map(g=>{
   const initials=g.people.length===1?Array.from(String(g.people[0].name||"?").trim())[0]||"?":"=";
   const tied=g.people.length>1;
   return '<section class="finale-slot place-'+g.place+'" aria-label="Platz '+g.place+(tied?", geteilt":"")+'"><div class="finale-avatar">'+esc(initials.toLocaleUpperCase("de-DE"))+'</div><div class="finale-block"><div class="finale-rank"><span aria-hidden="true">❧</span><strong>'+g.place+'</strong><span aria-hidden="true">❧</span></div><p class="finale-rank-label">'+(tied?"Geteilter ":"")+'Platz '+g.place+'</p><div class="finale-names">'+g.people.map(x=>'<span>'+name(x)+'</span>').join("")+'</div><div class="finale-points">'+fmt(g.people[0].points)+' '+(Number(g.people[0].points)===1?"Punkt":"Punkte")+'</div></div></section>';
  }).join("")+'</div>':'<div class="finale-empty">In dieser Session wurden keine bewertbaren Antworten abgegeben.</div>';
  const own=opts.personal&&data.own?'<div class="finale-own"><strong>Dein Ergebnis: '+fmt(data.own.points)+' / '+maxLabel+' Punkte</strong><span>Platz '+Number(data.own.place)+'</span></div>':"";
  const ties=top.length>3||groups.some(g=>g.people.length>1);
  return '<section class="finale-stage" aria-label="Siegerehrung">'+(groups.length?confetti():"")+'<div class="finale-content"><p class="finale-kicker">NXT · FINALE</p><h2>Die <em>HR-Champions.</em></h2><p class="finale-subtitle">Siegerehrung · Vergütung &amp; Arbeitsrecht</p>'+(opts.session?'<p class="finale-session">'+esc(opts.session)+'</p>':"")+'<div class="finale-trophy">'+trophy+'</div>'+podium+'<p class="finale-rule">'+(speed?'100 Punkte + bis zu 10 Zeitbonus je richtiger Frage':'1 Punkt pro richtiger Frage')+' · maximal '+maxLabel+' Punkte</p>'+(ties?'<p class="finale-note">Bei Punktgleichstand wird der Platz geteilt.</p>':"")+own+'<div class="finale-foot">NXT · REUTLINGEN UNIVERSITY</div></div></section>';
 }
 root.HRFinale=Object.freeze({render});
})(globalThis);
