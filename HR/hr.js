"use strict";
(() => {
const $=id=>document.getElementById(id),mode=document.body.dataset.mode;
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const euro=v=>Number(v).toLocaleString("de-DE",{maximumFractionDigits:2})+" €";
const chapters=["Rechtssicherheit","Fixgehalt","Gerechtigkeit","Variable Vergütung","Benefits"];
const phaseNames={ready:"Bereit",voting:"Abstimmung offen",closed:"Geschlossen",results:"Ergebnisse",revealed:"Aufgelöst"};
const activeNav=document.querySelector('nav a[href="'+({play:"play",admin:"admin",live:"live"}[mode]) +'.html"]');if(activeNav)activeNav.setAttribute("aria-current","page");
const config=window.HR_CONFIG;
let state=null,token=sessionStorage.getItem("nxt_hr_admin_v2")||"",busy=false,polling=false,revision=0,lastRender="",draft=null,clockDelta=0,toastTimer;
let device=localStorage.getItem("nxt_hr_device_v2");if(!device){device=crypto.randomUUID();localStorage.setItem("nxt_hr_device_v2",device);}
function toast(msg){const t=$("toast");if(!t)return;t.textContent=msg;t.hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>{t.hidden=true},5500)}
function status(ok){const el=$("connection");if(el){el.textContent=ok?"Live verbunden":"Verbindung unterbrochen";el.className="status "+(ok?"online":"offline")}}
async function rpc(name,args={}){
 const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),12000);
 try{const response=await fetch(config.api+"hrv2_"+name,{method:"POST",headers:{"apikey":config.key,"Content-Type":"application/json",...(config.key.startsWith("eyJ")?{"Authorization":"Bearer "+config.key}:{})},body:JSON.stringify(args),signal:controller.signal});
 const data=await response.json();if(!response.ok)throw new Error(data.message||"Verbindung fehlgeschlagen.");if(data?.error)throw new Error(data.error);return data;
 }finally{clearTimeout(timeout)}
}
const kpi=(label,value,small=false)=>'<div class="kpi"><small>'+esc(label)+'</small><strong'+(small?' class="compact"':'')+'>'+esc(value)+'</strong></div>';
function sync(s){state=s;clockDelta=Date.parse(s.serverTime)-Date.now();status(true);render()}
async function refresh(){if(polling||busy||(mode==="admin"&&!token))return;polling=true;const rev=revision;try{const s=await(mode==="admin"?rpc("admin",{p_token:token,p_action:"status"}):rpc("state",{p_device:mode==="play"?device:null}));if(rev===revision&&!busy)sync(s)}catch(e){if(rev===revision){status(false);if(mode==="admin"&&/Admin-Anmeldung/.test(e.message)){token="";sessionStorage.removeItem("nxt_hr_admin_v2");render();toast("Bitte erneut anmelden.")}else if(!state){const l=$("loading");if(l){l.hidden=false;l.textContent="Keine Verbindung. Erneuter Versuch läuft …"}}}}finally{polling=false}}
async function action(fn){if(busy)return;busy=true;revision++;document.body.setAttribute("aria-busy","true");try{await fn()}catch(e){toast(e.message||"Aktion fehlgeschlagen.")}finally{busy=false;document.body.removeAttribute("aria-busy");updateSubmit();refresh()}}
function phase(g){return g?phaseNames[g.phase]||g.phase:"Warten auf Moderation"}
function progress(s){return chapters.map((n,i)=>{const gg=(s.games||[]).filter(g=>g.chapter===i+1);const done=gg.length&&gg.every(g=>g.phase==="revealed");return '<div class="chapter '+(s.game?.chapter===i+1?"current":done?"done":"")+'"><strong>0'+(i+1)+'</strong><span>'+esc(n)+'</span></div>'}).join("")}
function facts(list){return '<div class="facts">'+list.map(([l,v])=>'<div class="fact"><small>'+esc(l)+'</small><strong>'+esc(v)+'</strong></div>').join("")+'</div>'}
function gameContext(g){const c=g.content||{};let h='<p class="lead">'+esc(c.prompt)+'</p>';
 if(c.facts){if(g.id==="contract")h+='<div class="contract"><div class="contract-head"><div><strong>Praktikumsvertrag</strong><div class="fine" style="margin-top:0">NovaTech GmbH · Entwurf zur Freigabe</div></div><span class="status">Freigabe offen</span></div>'+facts(c.facts)+'</div>';else h+=facts(c.facts)}
 if(c.cases)h+='<div class="cases">'+c.cases.map(x=>'<section class="case"><h3>'+esc(x.title)+'</h3><p>'+esc(x.text)+'</p></section>').join("")+'</div>';return h}
function options(list,name,selected,disabled=false){return '<div class="options'+(list.some(o=>o.label.length>45)?' long':'')+'">'+list.map(o=>'<label class="option"><input type="radio" name="'+esc(name)+'" value="'+esc(o.value)+'" '+(selected===o.value?"checked ":"")+(disabled?"disabled":"")+'><span>'+(["A","B","C","D","E","F"].includes(o.value)?esc(o.value)+" – ":"")+esc(o.label)+'</span></label>').join("")+'</div>'}
function initDraft(g){const own=g.own||{};draft={choice:own.choice||"",answers:{...(own.answers||{})},salary:own.salary??g.content?.default??51000,items:[...(own.items||[])],idea:""}}
function benefitSpent(g){return (g.content.catalog||[]).reduce((sum,b)=>sum+(draft.items.includes(b.id)?Number(b.cost):0),0)}
function benefitHTML(g,disabled){const p=g.content.personas[state.persona];if(!p)return '<div class="notice warning">Persona konnte nicht zugeteilt werden.</div>';const spent=benefitSpent(g),remain=p.budget-spent;
 return '<div class="persona"><p class="eyebrow">DEINE PERSONA</p><strong>'+esc(p.name)+', '+esc(p.age)+'</strong><p>'+esc(p.info)+'</p><b>'+euro(p.budget)+' Budget pro Monat</b></div><div class="budget-line"><strong>'+euro(spent)+' / '+euro(p.budget)+'</strong><span class="timer" id="timer">04:00</span></div><div class="meter"><i style="width:'+Math.min(100,100*spent/p.budget)+'%"></i></div><p class="muted">Verbleibend: '+euro(remain)+' · Restbudget verfällt.</p><div class="benefits">'+g.content.catalog.map(b=>{const sel=draft.items.includes(b.id),available=sel||b.cost<=remain;return '<button type="button" class="benefit" data-benefit="'+esc(b.id)+'" aria-pressed="'+sel+'" '+(disabled||!available?"disabled":"")+'><span class="emoji">'+esc(b.icon)+'</span><strong>'+esc(b.label)+'</strong><small>'+euro(b.cost)+' / Monat</small></button>'}).join("")+'</div>'}
function multiHTML(g,disabled){return g.content.questions.map(q=>'<section class="question"><p class="eyebrow">'+esc(q.title)+'</p>'+(q.text?'<p>'+esc(q.text)+'</p>':"")+'<h3>'+esc(q.prompt)+'</h3>'+options(q.options,"q_"+q.id,draft.answers[q.id],disabled)+'</section>').join("")}
function fields(g,disabled){const c=g.content;switch(g.kind){
 case "choice":return '<h3>Wie entscheidet ihr?</h3>'+options(c.options,"choice",draft.choice,disabled);
 case "multi":return multiHTML(g,disabled);
 case "salary":return '<label for="salary">Jahresbruttofixgehalt in Euro</label><input type="number" id="salary" min="'+c.min+'" max="'+c.max+'" step="1" value="'+esc(draft.salary)+'" '+(disabled?"disabled":"")+'><input type="range" id="salary-range" min="30000" max="80000" step="500" value="'+Math.max(30000,Math.min(80000,draft.salary))+'" aria-label="Jahresgehalt wählen" '+(disabled?"disabled":"")+'><p class="fine">Die Eingabe darf auch außerhalb des Markt- oder Budgetrahmens liegen. Begründe dein Angebot anschließend im Plenum.</p>';
 case "wordcloud":return '<div class="idea-list" id="ideas">'+(g.own?.ideas||[]).map(x=>'<span>'+esc(x)+'</span>').join("")+'</div><label for="idea">Deine Idee</label><input id="idea" maxlength="100" autocomplete="off" value="'+esc(draft.idea)+'" placeholder="Ein Wort oder kurzer Begriff" '+(disabled?"disabled":"")+'><p class="fine">Bis zu 25 unterschiedliche Ideen pro Person. Keine persönlichen Daten eingeben.</p>';
 case "benefits":return benefitHTML(g,disabled);
 default:return ""}}
function valid(g){if(!draft||!g||g.phase!=="voting"||state?.session?.finished||busy)return false;switch(g.kind){case "choice":return !!draft.choice;case "multi":return g.content.questions.every(q=>q.options.some(o=>o.value===draft.answers[q.id]));case "salary":return Number.isInteger(draft.salary)&&draft.salary>=g.content.min&&draft.salary<=g.content.max;case "wordcloud":return !!draft.idea.trim()&&draft.idea.trim().length<=100;case "benefits":return benefitSpent(g)<=g.content.personas[state.persona]?.budget&&(!g.deadline||Date.parse(g.deadline)>Date.now()+clockDelta);default:return false}}
function updateSubmit(){const btn=$("submit-answer");if(btn)btn.disabled=!valid(state?.game)}
function answer(g){switch(g.kind){case "choice":return {choice:draft.choice};case "multi":return {answers:draft.answers};case "salary":return {salary:draft.salary};case "wordcloud":return {idea:draft.idea.trim()};case "benefits":return {items:draft.items}}}
function choiceBars(opts,counts,total){return '<div class="bars">'+opts.map(o=>{const count=Number(counts?.[o.value]||0),pct=total?Math.round(count/total*100):0;return '<div class="bar-head"><span>'+esc((["A","B","C","D","E","F"].includes(o.value)?o.value+" – ":"")+o.label)+'</span><strong>'+count+' · '+pct+' %</strong></div><div class="bar-track" aria-hidden="true"><i style="width:'+pct+'%"></i></div>'}).join("")+'</div>'}
function salaryResults(values){const v=(Array.isArray(values)?values:[]).map(Number).filter(Number.isFinite).sort((a,b)=>a-b);if(!v.length)return '<p class="muted">Noch keine Angebote.</p>';const n=v.length,median=n%2?v[(n-1)/2]:(v[n/2-1]+v[n/2])/2,avg=v.reduce((a,b)=>a+b,0)/n;
 const lo=Math.floor(Math.min(40000,v[0])/5000)*5000,hi=Math.ceil(Math.max(60000,v[n-1]+1)/5000)*5000,step=Math.max(2000,Math.ceil((hi-lo)/10/1000)*1000),bins=Array.from({length:Math.max(1,Math.ceil((hi-lo)/step))},(_,i)=>({start:lo+i*step,count:0}));v.forEach(x=>bins[Math.min(bins.length-1,Math.floor((x-lo)/step))].count++);const max=Math.max(1,...bins.map(b=>b.count));
 return '<div class="kpis">'+kpi("Median",euro(median),true)+kpi("Durchschnitt",euro(avg),true)+kpi("Angebote",n)+'</div><div class="histogram" role="img" aria-label="Histogramm der Angebote">'+bins.map(b=>'<div class="hist-col" title="'+euro(b.start)+' bis unter '+euro(b.start+step)+': '+b.count+'"><b>'+b.count+'</b><i style="height:'+Math.round(b.count/max*75)+'%"></i><small>'+(b.start/1000)+'k</small></div>').join("")+'</div><p class="fine">Jahresfixgehalt in T€ · Minimum '+euro(v[0])+' · Maximum '+euro(v[n-1])+'</p>'}
function results(g){if(!g?.results)return '<p class="muted">Ergebnisse werden von der Moderation freigegeben.</p>';const {votes,data}=g.results;let h='<p class="eyebrow">LIVE-AUSWERTUNG · '+Number(votes)+' '+(g.kind==="wordcloud"?"Teilnehmende":"Antworten")+'</p>';if(!votes)return h+'<p class="muted">Noch keine Antworten.</p>';
 if(g.kind==="choice")h+=choiceBars(g.content.options,data,votes);
 else if(g.kind==="multi")h+=g.content.questions.map(q=>'<section class="question"><h3>'+esc(q.title)+'</h3><p>'+esc(q.prompt)+'</p>'+choiceBars(q.options,data[q.id],votes)+'</section>').join("");
 else if(g.kind==="salary")h+=salaryResults(data);
 else if(g.kind==="wordcloud"){
  const words=(Array.isArray(data)?data:[]).map(w=>({word:String(w.word??""),count:Number(w.count)})).filter(w=>w.word&&Number.isFinite(w.count)&&w.count>0).sort((a,b)=>b.count-a.count||a.word.localeCompare(b.word,"de"));
  h+='<div class="wordcloud-card"><div class="wordcloud-stage" role="list" aria-label="Wortwolke nach Nennungshäufigkeit">'+words.map(w=>'<span class="wordcloud-item" role="listitem" data-count="'+w.count+'" title="'+esc(w.word)+': '+w.count+' Nennungen"><span class="wordcloud-label">'+esc(w.word)+'</span> <small>('+w.count+')</small></span>').join("")+'</div></div><p class="fine wordcloud-caption">'+words.reduce((n,w)=>n+w.count,0)+' angezeigte Ideen · '+words.length+' unterschiedliche Begriffe · Schriftgröße nach Häufigkeit</p>';
 }
 else if(g.kind==="benefits"){h+='<div class="result-grid">'+data.map(p=>{const persona=g.content.personas[p.persona];return '<div class="case"><h3>'+esc(persona?.name||p.persona)+'</h3><p>'+p.votes+' Pakete · Ø '+(p.averageSpent==null?"–":euro(p.averageSpent))+' / '+euro(persona?.budget||0)+'</p>'+choiceBars(g.content.catalog.map(b=>({value:b.id,label:b.label})),p.items,p.votes)+'</div>'}).join("")+'</div>'}
 return h}
function solution(g){if(!g?.solution||g.phase!=="revealed")return "";const s=g.solution;let h='<section class="solution"><p class="eyebrow">AUFLÖSUNG · FACHLICHE EINORDNUNG</p>';
 if(s.choice){const o=g.content.options.find(x=>x.value===s.choice);h+='<h3>'+esc(s.choice)+' – '+esc(o?.label||"")+'</h3>'}
 if(s.answers)h+='<div class="facts">'+g.content.questions.map(q=>{const v=s.answers[q.id],o=q.options.find(x=>x.value===v);return '<div class="fact"><small>'+esc(q.title)+'</small><strong>'+esc((["A","B","C","D","E","F"].includes(v)?v+" – ":"")+(o?.label||v))+'</strong></div>'}).join("")+'</div>';
 if(s.lower){h+='<div class="kpis">'+kpi("Rechnerischer Korridor",s.lower/1000+"–"+s.upper/1000+" T€",true)+kpi("HR-Empfehlung",s.recommendedLower/1000+"–"+s.recommendedUpper/1000+" T€",true)+kpi("Beispielangebot",euro(s.example),true)+'</div>';const v=g.results?.data;if(Array.isArray(v)&&v.length)h+='<p>'+v.filter(x=>x>=s.lower&&x<=s.upper).length+' von '+v.length+' Angeboten im rechnerischen Korridor.</p>'}
 h+='<p>'+esc(s.explanation)+'</p>';if(s.tax)h+='<div class="result-grid">'+s.tax.map(t=>'<div class="fact"><strong>'+esc(t.label)+'</strong><p class="fine">'+esc(t.tax)+'</p></div>').join("")+'</div>';return h+'</section>'}
// Retain the result DOM on unchanged polling responses to avoid cloud jitter.
const stableMarkup=new WeakMap();
function setStableHTML(el,html){if(!el||stableMarkup.get(el)===html)return;el.innerHTML=html;stableMarkup.set(el,html)}
function renderPlay(s){$("loading").hidden=true;$("join").hidden=!!s.joined;$("player").hidden=!s.joined;if(!s.joined){if(s.session?.finished){$("join-form").hidden=true;$("join").querySelector("h2").textContent="Session abgeschlossen."}else{$("join-form").hidden=false;$("join").querySelector("h2").textContent="Sei dabei."}return}
 $("progress").innerHTML=progress(s);$("player-name").textContent=s.name||"Teilnehmer";$("participant-count").textContent=s.participants+" Teilnehmende · "+s.active+" aktiv";$("round-status").textContent=phase(s.game);
 const g=s.game,signature=[s.session?.id,g?.id,g?.phase,s.session?.finished].join("|");
 if(!g){$("game").innerHTML='<p class="eyebrow">WARTEBEREICH</p><h2>'+(s.session?.finished?"Session beendet.":"Gleich geht es los.")+'</h2><p>Die Moderation gibt die nächste Aufgabe frei.</p>';lastRender=signature;return}
 if(lastRender!==signature||!draft){initDraft(g);lastRender=signature;
 const editable=g.phase==="voting"&&!s.session.finished;
 $("game").innerHTML='<p class="eyebrow">KAPITEL 0'+g.chapter+' · '+esc(chapters[g.chapter-1])+'</p><h2>'+esc(g.title)+'</h2>'+gameContext(g)+'<div id="answer-status"></div><form id="answer-form">'+fields(g,!editable)+'<button id="submit-answer" class="primary" '+(!editable?"hidden":"")+'>'+(g.kind==="wordcloud"?"Idee hinzufügen":g.own?"Antwort aktualisieren":"Entscheidung abgeben")+'</button></form><div id="player-results" class="result-wrap"></div><div id="player-solution"></div>';
 }
 $("answer-status").innerHTML=g.own?'<div class="notice good">✓ Deine Antwort ist gespeichert.'+(g.phase==="voting"?" Du kannst sie noch ändern.":"")+'</div>':g.phase!=="voting"?'<div class="notice">'+esc(phase(g))+' · Warte auf die Moderation.</div>':"";
 const ideas=$("ideas");if(ideas)ideas.innerHTML=(g.own?.ideas||[]).map(x=>'<span>'+esc(x)+'</span>').join("");
 setStableHTML($("player-results"),g.results?results(g):"");setStableHTML($("player-solution"),solution(g));updateTimer();updateSubmit()
}
function renderAdmin(s){$("login").hidden=!!token;$("control").hidden=!token;if(!token||!s)return;const g=s.game;const done=(s.games||[]).filter(x=>x.phase==="revealed").length;
 $("kpis").innerHTML=kpi("Teilnehmende",s.participants)+kpi("Aktiv (60 Sek.)",s.active)+kpi("Aufgelöst",done+" / 9");
 const running=g?.phase==="voting";$("game-list").innerHTML=chapters.map((n,i)=>'<div class="game-list-group">0'+(i+1)+' · '+esc(n)+'</div>'+s.games.filter(x=>x.chapter===i+1).map(x=>'<button class="game-button '+(g?.id===x.id?"current":"")+'" data-select="'+esc(x.id)+'" '+(running||s.session?.finished?"disabled":"")+'><span>'+String(x.seq).padStart(2,"0")+' · '+esc(x.title)+'</span><span>'+esc(phaseNames[x.phase])+' · '+x.votes+'</span></button>').join("")).join("");
 let reg='<h2>'+esc(g?.title||"Spiel auswählen")+'</h2><p class="muted">'+esc(s.session?.finished?"Session abgeschlossen":phase(g))+'</p>';
 if(g){reg+='<p class="fine">'+g.votes+' abgegebene Antworten · '+(g.deadline?'<span class="timer" id="timer"></span>':"")+'</p><div class="actions">';
 const cmds=[["open","Abstimmung öffnen",["ready","closed"].includes(g.phase)],["close","Abstimmung schließen",g.phase==="voting"],["results","Ergebnisse zeigen",g.phase==="closed"],["reveal","Lösung freigeben",g.phase==="results"]];
 reg+=cmds.map(([id,label,ok])=>'<button class="'+(ok?"primary":"secondary")+'" data-action="'+id+'" '+(!ok||s.session?.finished?"disabled":"")+'>'+esc(label)+'</button>').join("")+'</div>';
 }
 $("regie").innerHTML=reg;setStableHTML($("admin-results"),g?'<div class="result-wrap">'+results(g)+solution(g)+'</div>':"");
 const select=$("sessions"),prev=select.value;const opts=(s.sessions||[]).map(x=>'<option value="'+esc(x.id)+'">'+esc(x.label)+(x.isDemo?" · Demo":"")+(x.finished?" · Beendet":"")+'</option>').join("");if(select.innerHTML!==opts){select.innerHTML=opts;select.value=prev&&Array.from(select.options).some(o=>o.value===prev)?prev:s.session?.id||""}updateTimer()
}
function renderLive(s){$("progress").innerHTML=progress(s);$("kpis").innerHTML=kpi("Teilnehmende",s.participants)+kpi("Antworten",s.game?.votes||0)+kpi("Status",s.session?.finished?"Beendet":phase(s.game),true);
 const g=s.game;setStableHTML($("live-game"),g?'<p class="eyebrow">KAPITEL 0'+g.chapter+' · '+esc(chapters[g.chapter-1])+'</p><h2>'+esc(g.title)+'</h2>'+gameContext(g)+(g.deadline?'<p class="timer" id="timer"></p>':"")+(g.results?results(g):'<div class="notice">'+esc(g.phase==="voting"?"Abstimmung läuft – bitte auf dem Smartphone antworten.":phase(g))+'</div>')+solution(g):'<h2>'+esc(s.session?.finished?"Session beendet.":"Warte auf die nächste Aufgabe.")+'</h2><p>Die Moderation führt durch die Präsentation.</p>');updateTimer()
}
function updateTimer(){const el=$("timer"),g=state?.game;if(!el||!g?.deadline)return;const left=Math.max(0,Math.ceil((Date.parse(g.deadline)-Date.now()-clockDelta)/1000));el.textContent=g.phase==="voting"?String(Math.floor(left/60)).padStart(2,"0")+":"+String(left%60).padStart(2,"0"):"Zeit beendet";if(!left)updateSubmit()}
function render(){if(mode==="admin"&&!token){$("login").hidden=false;$("control").hidden=true;return}if(!state)return;const s=state;if($("session"))$("session").textContent=(s.session?.label||"Keine Session")+(s.session?.isDemo?" · Demo":"");if(mode==="play")renderPlay(s);if(mode==="admin")renderAdmin(s);if(mode==="live")renderLive(s);const panel=mode==="play"?$("game"):mode==="admin"?$("admin-results"):$("live-game");if(panel)panel.classList.toggle("wordcloud-panel",s.game?.kind==="wordcloud");window.HRWordCloud?.hydrate()}
if(mode==="play"){
 $("nickname").value=localStorage.getItem("nxt_hr_name_v2")||"";
 $("join-form").addEventListener("submit",e=>{e.preventDefault();action(async()=>{const name=$("nickname").value.trim();const s=await rpc("join",{p_device:device,p_name:name});localStorage.setItem("nxt_hr_name_v2",name);lastRender="";sync(s)})});
 document.addEventListener("input",e=>{if(!draft)return;const t=e.target;if(t.name==="choice")draft.choice=t.value;else if(t.name?.startsWith("q_"))draft.answers[t.name.slice(2)]=t.value;else if(t.id==="salary"){draft.salary=t.value===""?NaN:Number(t.value);if($("salary-range")&&Number.isFinite(draft.salary))$("salary-range").value=draft.salary}else if(t.id==="salary-range"){draft.salary=Number(t.value);$("salary").value=t.value}else if(t.id==="idea")draft.idea=t.value;updateSubmit()});
 document.addEventListener("click",e=>{const b=e.target.closest("[data-benefit]");if(!b||!draft||busy||state.game?.phase!=="voting")return;const id=b.dataset.benefit;draft.items=draft.items.includes(id)?draft.items.filter(x=>x!==id):[...draft.items,id];$("answer-form").innerHTML=benefitHTML(state.game,false)+'<button class="primary" id="submit-answer">'+(state.game.own?"Paket aktualisieren":"Paket abschicken")+'</button>';updateTimer();updateSubmit()});
 document.addEventListener("submit",e=>{if(e.target.id!=="answer-form")return;e.preventDefault();const g=state.game;if(!valid(g))return;const payload=answer(g);action(async()=>{const s=await rpc("submit",{p_device:device,p_session:state.session.id,p_game:g.id,p_answer:payload});lastRender="";sync(s);toast(g.kind==="wordcloud"?"Idee gespeichert.":"Entscheidung gespeichert.")})});
}
if(mode==="admin"){
 $("login-form").addEventListener("submit",e=>{e.preventDefault();action(async()=>{const r=await rpc("login",{p_password:$("password").value});$("password").value="";token=r.token;sessionStorage.setItem("nxt_hr_admin_v2",token);sync(await rpc("admin",{p_token:token,p_action:"status"}))})});
 const cmd=(a,extra={})=>action(async()=>{const s=await rpc("admin",{p_token:token,p_action:a,...extra});if(a==="logout"){token="";sessionStorage.removeItem("nxt_hr_admin_v2");state=null;render()}else{sync(s);toast("Einstellung übernommen.")}});
 document.addEventListener("click",e=>{const b=e.target.closest("[data-select],[data-action]");if(!b)return;if(b.dataset.select)cmd("select",{p_game:b.dataset.select});else if(b.dataset.action==="finish"){if(confirm("Diese Session wirklich abschließen?"))cmd("finish")}else cmd(b.dataset.action)});
 $("new-session").addEventListener("submit",e=>{e.preventDefault();cmd("new",{p_label:$("session-label").value.trim(),p_demo:$("demo-session").checked})});
 $("switch-session").addEventListener("submit",e=>{e.preventDefault();if($("sessions").value)cmd("switch",{p_session:$("sessions").value})});
}
if(mode==="live")$("fullscreen").addEventListener("click",async()=>{try{if(document.fullscreenElement)await document.exitFullscreen();else await document.documentElement.requestFullscreen()}catch(e){toast("Vollbild wird auf diesem Gerät nicht unterstützt.")}});
refresh();setInterval(refresh,2500);setInterval(updateTimer,250);document.addEventListener("visibilitychange",()=>{if(!document.hidden)refresh()});
})();
