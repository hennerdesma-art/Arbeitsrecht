"use strict";
(() => {
const $=id=>document.getElementById(id),euro=x=>Number(x).toLocaleString("de-DE",{maximumFractionDigits:0})+" €";
const criteria=[["Fachwissen",25],["Komplexität",25],["Verantwortung",25],["Kommunikation / Führung",15],["Arbeitsbedingungen",10]];
const bands=[[30000,42000],[36000,50000],[42000,60000],[52000,70000],[60000,84000]],thresholds=[40,55,70,80];
const defaults={grades:[4,3,3,3,2],budget:52000,offer:51000,marketMin:46000,marketMax:54000};
let data={...defaults,grades:[...defaults.grades]};
const kpi=(label,value)=>'<div class="kpi"><small>'+label+'</small><strong class="compact">'+value+'</strong></div>';
const clamp=(v,l,h)=>Math.max(l,Math.min(h,v));
const pct=v=>clamp((v-20000)/80000*100,0,100);
function inputRow(label,id,min,max,step,value,formatter){return '<div class="range-control"><div class="control-head"><label for="'+id+'">'+label+'</label><output id="'+id+'-out" for="'+id+'">'+formatter(value)+'</output></div><input type="range" id="'+id+'" min="'+min+'" max="'+max+'" step="'+step+'" value="'+value+'"></div>'}
function build(){ $("grade-controls").innerHTML=criteria.map(([name,w],i)=>inputRow(name+" · "+w+" %","grade"+i,1,5,1,data.grades[i],v=>v+" / 5")).join("");$("offer-controls").innerHTML=[["Markt – Untergrenze","marketMin",20000,100000],["Markt – Obergrenze","marketMax",20000,100000],["Maximales Fixgehaltsbudget","budget",20000,100000],["Individuelles Angebot","offer",20000,100000]].map(([name,id,min,max])=>inputRow(name,id,min,max,500,data[id],euro)).join("");render() }
function render(){const points=Math.round(data.grades.reduce((n,v,i)=>n+v*criteria[i][1]/5,0)*10)/10,grade=1+thresholds.filter(t=>points>=t).length,band=bands[grade-1],lower=Math.max(band[0],data.marketMin),upper=Math.min(band[1],data.marketMax,data.budget),valid=lower<=upper,inside=valid&&data.offer>=lower&&data.offer<=upper,compa=data.offer/((band[0]+band[1])/2)*100;
 criteria.forEach((_,i)=>{$("grade"+i+"-out").textContent=data.grades[i]+" / 5";$("grade"+i).value=data.grades[i]});["marketMin","marketMax","budget","offer"].forEach(id=>{$(id+"-out").textContent=euro(data[id]);$(id).value=data[id]});
 $("grade-summary").innerHTML=kpi("Punktzahl",points+" / 100")+kpi("Job Grade","G"+grade)+kpi("Gehaltsband",band[0]/1000+"–"+band[1]/1000+" T€");
 $("grade-scale").innerHTML=["20–39","40–54","55–69","70–79","80–100"].map((t,i)=>'<div class="'+(i+1===grade?"active":"")+'"><strong>G'+(i+1)+'</strong>'+t+'</div>').join("");
 const rows=[["Gehaltsband",band[0],band[1],"#4d829a"],["Markt",data.marketMin,data.marketMax,"#78a9a0"],["Korridor",lower,upper,"#00858c"]];$("offer-chart").innerHTML='<div class="demo-chart" role="img" aria-label="Gehaltsband, Markt und Korridor mit Angebots- und Budgetmarkierung">'+rows.map(([label,lo,hi,color])=>'<div class="range-row"><span>'+label+'</span><div class="range-axis" title="'+(hi>=lo?euro(lo)+" – "+euro(hi):"Keine Schnittmenge")+'">'+(hi>=lo?'<i style="left:'+pct(lo)+'%;width:'+Math.max(0.4,pct(hi)-pct(lo))+'%;background:'+color+'"></i>':"")+'<span class="offer-line" style="left:'+pct(data.offer)+'%"></span><span class="budget-line-marker" style="left:'+pct(data.budget)+'%"></span></div></div>').join("")+'<div class="axis-labels"><span>20 T€</span><span>40</span><span>60</span><span>80</span><span>100</span></div><p class="legend">Orange: Angebot · Dunkel: Budgetgrenze</p></div>';
 $("offer-summary").innerHTML=kpi("Schnittmenge",valid?lower/1000+"–"+upper/1000+" T€":"Keine")+kpi("Compa-Ratio",compa.toLocaleString("de-DE",{maximumFractionDigits:1})+" %")+kpi("Bandmitte",euro((band[0]+band[1])/2));
 $("offer-status").className="notice "+(inside?"good":"warning");$("offer-status").textContent=inside?"✓ Angebot innerhalb von Gehaltsband, Markt und Budget.":!valid?"Keine gemeinsame Schnittmenge. Markt, Stellenwert oder Budget neu prüfen.":"Angebot liegt außerhalb des gemeinsamen Korridors.";
 }
 document.addEventListener("input",e=>{const id=e.target.id,v=Number(e.target.value);if(/^grade[0-4]$/.test(id))data.grades[Number(id.slice(5))]=v;else if(["marketMin","marketMax","budget","offer"].includes(id)){data[id]=v;if(id==="marketMin"&&v>data.marketMax)data.marketMax=v;if(id==="marketMax"&&v<data.marketMin)data.marketMin=v}else return;render()});
 $("reset").addEventListener("click",()=>{data={...defaults,grades:[...defaults.grades]};render()});document.querySelector('nav a[href="demo.html"]')?.setAttribute("aria-current","page");build();
})();
