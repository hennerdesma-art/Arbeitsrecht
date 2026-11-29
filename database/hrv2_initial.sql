
-- NXT HR Experience V2. Separate private schema; does not mutate legacy data.
create schema hrv2;
revoke all on schema hrv2 from public, anon, authenticated;
create table hrv2.games(id text primary key, seq int unique not null, chapter int not null check(chapter between 1 and 5), kind text not null, title text not null, content jsonb not null, solution jsonb not null);
create table hrv2.sessions(id uuid primary key default gen_random_uuid(), label text not null check(char_length(label) between 3 and 90), is_demo boolean not null default true, current_game text references hrv2.games(id), created_at timestamptz not null default now(), finished boolean not null default false);
create table hrv2.control(id int primary key check(id=1), session_id uuid references hrv2.sessions(id));
create table hrv2.rounds(session_id uuid references hrv2.sessions(id) on delete cascade, game_id text references hrv2.games(id), phase text not null default 'ready' check(phase in ('ready','voting','closed','results','revealed')), deadline timestamptz, primary key(session_id,game_id));
create table hrv2.people(session_id uuid references hrv2.sessions(id) on delete cascade, device uuid not null, nickname text not null check(char_length(nickname) between 2 and 30), persona text not null check(persona in ('mia','murat','sabine','tim')), last_seen timestamptz not null default now(), primary key(session_id,device));
create table hrv2.votes(session_id uuid,game_id text,device uuid,answer jsonb not null,updated_at timestamptz not null default now(),primary key(session_id,game_id,device),foreign key(session_id,game_id) references hrv2.rounds(session_id,game_id) on delete cascade,foreign key(session_id,device) references hrv2.people(session_id,device) on delete cascade);
create index hrv2_votes_person_idx on hrv2.votes(session_id,device);
create table hrv2.admin_tokens(token uuid primary key,expires_at timestamptz not null);
create table hrv2.login_guard(id int primary key check(id=1), attempts int not null default 0, window_start timestamptz not null default now());
insert into hrv2.login_guard(id) values(1);
do $$declare t text;begin foreach t in array array['games','sessions','control','rounds','people','votes','admin_tokens','login_guard'] loop execute format('alter table hrv2.%I enable row level security',t);end loop;end$$;
revoke all on all tables in schema hrv2 from public, anon, authenticated;
insert into hrv2.games(id,seq,chapter,kind,title,content,solution) values
('contract',1,1,'choice','Darf HR diesen Vertrag freigeben?','{"prompt":"Ihr seid die Personalabteilung der NovaTech GmbH. Prüft den vorliegenden Vertragsentwurf.","facts":[["Bewerberin","Julia, 21 Jahre"],["Beschäftigungsform","Freiwilliges Orientierungspraktikum"],["Dauer","4 Monate · September–Dezember 2026"],["Arbeitszeit","40 h/Woche"],["Monat 1–3","10,00 €/h"],["Monat 4","13,90 €/h"]],"options":[{"value":"A","label":"Vertrag unverändert freigeben."},{"value":"B","label":"Mindestlohn ab dem ersten Monat verlangen."},{"value":"C","label":"Frei verhandelbar, wenn Julia zustimmt."},{"value":"D","label":"Praktikanten müssen grundsätzlich nicht bezahlt werden."}]}'::jsonb,'{"choice":"B","explanation":"Das von Anfang an auf vier Monate angelegte Orientierungspraktikum fällt nicht unter die Dreimonatsausnahme. Der Mindestlohn gilt grundsätzlich ab Beginn, sofern keine andere Ausnahme greift. § 22 Abs. 1 Satz 2 Nr. 2 MiLoG."}'::jsonb),
('absence',2,1,'choice','Keine Arbeit – trotzdem Gehalt?','{"prompt":"Ein neuer Mitarbeiter befindet sich in seiner dritten Beschäftigungswoche. Zwei unabhängige Situationen. Muss der Arbeitgeber bezahlen?","cases":[{"title":"A · Gesetzlicher Feiertag","text":"Am Donnerstag hätte der Mitarbeiter regulär gearbeitet. Die Arbeit entfällt allein wegen des Feiertags."},{"title":"B · Krankheit","text":"Der Mitarbeiter wird unverschuldet für zwei Tage arbeitsunfähig krank."}],"options":[{"value":"A","label":"Feiertag: Ja · Krankheit: Ja"},{"value":"B","label":"Feiertag: Ja · Krankheit: Nein"},{"value":"C","label":"Feiertag: Nein · Krankheit: Ja"},{"value":"D","label":"Feiertag: Nein · Krankheit: Nein"}]}'::jsonb,'{"choice":"B","explanation":"Feiertag: ja (§ 2 EntgFG). Krankheit: nein, da die vierwöchige Wartezeit noch nicht erfüllt ist (§ 3 Abs. 3 EntgFG). Ein möglicher Krankengeldanspruch ist separat zu prüfen."}'::jsonb),
('salary',3,2,'salary','Welches Fixgehalt bietet ihr an?','{"prompt":"NovaTech sucht einen Junior Business Analyst. Ihr entscheidet als Personalabteilung. Gebt ein Jahresbruttofixgehalt ein.","facts":[["Stelle","Junior Business Analyst"],["Profil","Grade 3 · 2 Jahre Erfahrung · keine Führung"],["Internes Gehaltsband","42.000–60.000 €"],["Angenommener Markt","46.000–54.000 €"],["Maximales Fixgehaltsbudget","52.000 €"],["Gehaltswunsch","57.000 €"]],"min":1000,"max":200000,"default":51000}'::jsonb,'{"lower":46000,"upper":52000,"recommendedLower":49000,"recommendedUpper":52000,"example":51000,"explanation":"Rechnerischer Korridor: 46.000–52.000 €. Engere HR-Empfehlung: 49.000–52.000 € (Modellentscheidung, kein gesetzlicher Anspruch). Beispielangebot 51.000 €, Compa-Ratio 100 %."}'::jsonb),
('equalpay',4,3,'wordcloud','Gleiche Arbeit, weniger Gehalt?','{"prompt":"Was würdet ihr an Lenas Stelle tun? Ein Wort oder kurzer Begriff genügt.","facts":[["Mitarbeiterin","Lena Becker, 34 · Projektmanagerin"],["Unternehmen","NovaTech GmbH · Logistik · 600 Beschäftigte"],["Betriebszugehörigkeit","3 Jahre"],["Vergleich","Jonas: gleicher Einstieg, gleiche Ausbildung, gleiche Arbeit"],["Differenz","Jonas erhält 500 € mehr pro Monat"],["Begründung","„Jonas hat beim Einstieg eben besser verhandelt.“"]]}'::jsonb,'{"explanation":"Informieren, vergleichen, Beweislast nutzen und Ansprüche durchsetzen. Die Sechs-Personen-Grenze betrifft die Medianauskunft, nicht den individuellen Paarvergleich. Siehe Präsentationsfolien 22–23."}'::jsonb),
('sara',5,4,'multi','Ein Bonusjahr mit Sara','{"prompt":"Sara, 37, Key Account Managerin bei NovaTech: drei Aussagen zur variablen Vergütung. Beantwortet alle drei gemeinsam.","questions":[{"id":"jan","title":"Januar · Vertrag","text":"Im Vertrag: „Der monatliche Leistungsbonus ist freiwillig und jederzeit widerruflich. Ein Rechtsanspruch entsteht nicht.“","prompt":"NovaTech kann den Bonus jederzeit ohne Grund einstellen.","options":[{"value":"true","label":"Richtig"},{"value":"false","label":"Falsch"}]},{"id":"oct","title":"Oktober · Ziele","text":"Sara bekommt ihre Ziele für 2026 erst am 15. Oktober. Sie hatte vorher nicht nachgefragt.","prompt":"Weil Sara nicht nachgefragt hat, kann sie keinen Ausgleich verlangen.","options":[{"value":"true","label":"Richtig"},{"value":"false","label":"Falsch"}]},{"id":"dec","title":"Dezember · Kündigung","text":"Auszahlung des Zielbonus 2026 nur bei ungekündigtem Arbeitsverhältnis am 31.03.2027. Sara kündigt zum 31.12.2026.","prompt":"Sara verliert den Bonus für 2026 vollständig.","options":[{"value":"true","label":"Richtig"},{"value":"false","label":"Falsch"}]}]}'::jsonb,'{"answers":{"jan":"false","oct":"false","dec":"false"},"explanation":"Alle drei Aussagen sind falsch. Laufendes Entgelt kann nicht beliebig entzogen werden (§ 307 BGB); verspätete Zielvorgaben können Schadensersatz auslösen (§§ 280, 283 BGB); ein Stichtag nach dem Leistungsjahr ist bei arbeitsleistungsbezogenem Bonus unwirksam."}'::jsonb),
('cafeteria',6,5,'benefits','Cafeteria-Game: Euer Benefit-Paket','{"prompt":"Wählt passend zur zugeteilten Persona. Jedes Benefit nur einmal, Budget nicht überschreiten. Restbudget verfällt. Änderungen bis zum Ende der Zeit möglich.","duration":240,"personas":{"mia":{"name":"Mia","age":27,"budget":50,"info":"Teilzeit, 20 h/Woche, tägliche Bahnpendlerin, Masterstudium, achtet aufs Geld."},"murat":{"name":"Murat","age":38,"budget":100,"info":"Vollzeit, zwei Kinder (3 und 5) in der Kita, Bahnpendler, Rückenprobleme."},"sabine":{"name":"Sabine","age":58,"budget":100,"info":"Vollzeit, denkt an die Rente, Rückenprobleme, wünscht sich mehr Freizeit."},"tim":{"name":"Tim","age":24,"budget":100,"info":"Berufseinsteiger, fährt Rad, will sich weiterbilden, technikaffin."}},"catalog":[{"id":"ticket","label":"Jobticket-Zuschuss","cost":50,"icon":"🚆"},{"id":"care","label":"Kita-Zuschuss","cost":60,"icon":"🧸"},{"id":"learn","label":"Weiterbildungsbudget","cost":60,"icon":"📚"},{"id":"pension","label":"Zuschuss zur Betriebsrente","cost":50,"icon":"🛡️"},{"id":"voucher","label":"Gutscheinkarte","cost":50,"icon":"🎁"},{"id":"health","label":"Gesundheitsbudget","cost":40,"icon":"💚"},{"id":"bike","label":"Dienstrad-Leasing","cost":30,"icon":"🚲"},{"id":"vacation","label":"2 zusätzliche Urlaubstage/Jahr","cost":30,"icon":"🌴"},{"id":"device","label":"Diensthandy zur Privatnutzung","cost":20,"icon":"📱"}]}'::jsonb,'{"tax":[{"id":"ticket","label":"Jobticket-Zuschuss","tax":"Steuerfrei unter den Voraussetzungen des § 3 Nr. 15 EStG."},{"id":"care","label":"Kita-Zuschuss","tax":"Steuerfrei unter den Voraussetzungen des § 3 Nr. 33 EStG."},{"id":"learn","label":"Weiterbildungsbudget","tax":"Steuerfrei bei begünstigten Weiterbildungsleistungen (§ 3 Nr. 19 EStG)."},{"id":"pension","label":"Zuschuss zur Betriebsrente","tax":"Steuerfrei innerhalb der gesetzlichen Grenzen (§ 3 Nr. 63 EStG)."},{"id":"voucher","label":"Gutscheinkarte","tax":"Sachbezug bis 50 € / Monat unter den Voraussetzungen des § 8 Abs. 2 Satz 11 EStG."},{"id":"health","label":"Gesundheitsbudget","tax":"Steuerfrei bis zu 600 € / Jahr bei begünstigter Gesundheitsförderung (§ 3 Nr. 34 EStG)."},{"id":"bike","label":"Dienstrad-Leasing","tax":"Steuerfrei bei zusätzlicher Überlassung und gesetzlichen Voraussetzungen (§ 3 Nr. 37 EStG)."},{"id":"vacation","label":"2 zusätzliche Urlaubstage/Jahr","tax":"Kein besonderer Steuervorteil – Zeit statt Geld. 30 € sind der fiktive monatliche Spielwert."},{"id":"device","label":"Diensthandy zur Privatnutzung","tax":"Steuerfrei bei begünstigter Überlassung durch den Arbeitgeber (§ 3 Nr. 45 EStG)."}],"explanation":"Kein pauschal richtiges Paket. Die Steuerbegünstigung hängt von den gesetzlichen Voraussetzungen des jeweiligen Benefits ab. Arbeitgeberkosten und individueller Nettowert sind nicht identisch."}'::jsonb),
('twist1',7,5,'choice','Twist 1: Gehalt umwandeln statt Budget?','{"prompt":"Der CFO meint: Statt eines zusätzlichen Budgets wandeln wir einfach 100 € Gehalt in Benefits um. Gleicher Steuervorteil?","options":[{"value":"A","label":"Ja. Der Arbeitgeber zahlt den Betrag so oder so, für die Steuer spielt die Herkunft keine Rolle."},{"value":"B","label":"Nein. Der Steuervorteil gilt meist nur, wenn der Benefit zusätzlich zum geschuldeten Lohn kommt."},{"value":"C","label":"Nein. Gehalt in Benefits umzuwandeln ist arbeitsrechtlich grundsätzlich unzulässig."},{"value":"D","label":"Ja, solange der Sachbezug unter 50 € im Monat bleibt."}]}'::jsonb,'{"choice":"B","explanation":"Das Zusätzlichkeitserfordernis (§ 8 Abs. 4 EStG) gilt, wenn die jeweilige Steuerbegünstigung es voraussetzt. Ausnahme beispielsweise betriebliche Altersversorgung per Entgeltumwandlung (§ 1a BetrAVG, § 3 Nr. 63 EStG)."}'::jsonb),
('twist2',8,5,'choice','Twist 2: Weniger Budget für Teilzeit?','{"prompt":"Mia arbeitet 20 Stunden pro Woche und bekommt nur 50 € statt 100 € Budget. Ist das zulässig?","options":[{"value":"A","label":"Unzulässig. Teilzeitkräfte dürfen nicht schlechter gestellt werden, Mia stehen 100 € zu."},{"value":"B","label":"Zulässig, weil Benefits freiwillig sind und die Gleichbehandlung hier nicht gilt."},{"value":"C","label":"Nur zulässig, wenn der Betriebsrat der Kürzung zustimmt."},{"value":"D","label":"Zulässig. Eine Kürzung im Verhältnis zur Arbeitszeit ist erlaubt, ein Ausschluss nicht."}]}'::jsonb,'{"choice":"D","explanation":"Teilbare geldwerte Leistungen dürfen bei vergleichbarer Vollzeit anteilig gewährt werden (§ 4 Abs. 1 Satz 2 TzBfG). Ein Ausschluss allein wegen Teilzeit ist ohne sachlichen Grund nicht zulässig. Nicht teilbare Leistungen und mögliche mittelbare Diskriminierung gesondert prüfen."}'::jsonb),
('twist3',9,5,'multi','Twist 3: Budget in der Krise streichen?','{"prompt":"In der Krise will NovaTech nach zwei Jahren das Budget streichen. Geht das? Und wer hätte bei der Einführung mitreden müssen?","questions":[{"id":"withdraw","title":"Frage 1","prompt":"Darf NovaTech das Budget streichen?","options":[{"value":"A","label":"Ja, in der Krise sind Benefits jederzeit streichbar."},{"value":"B","label":"Nein, nach zwei Jahren besteht ein fester Anspruch."},{"value":"C","label":"Kommt darauf an, wie das Budget eingeführt wurde."}]},{"id":"council","title":"Frage 2","prompt":"Wo redet der Betriebsrat mit?","options":[{"value":"D","label":"Nur bei Menü und Verteilungsregeln."},{"value":"E","label":"Beim Ob, bei der Höhe und bei der Verteilung."},{"value":"F","label":"Gar nicht, weil die Leistung freiwillig ist."}]}]}'::jsonb,'{"answers":{"withdraw":"C","council":"D"},"explanation":"Die Rücknahme hängt von der konkreten Anspruchsgrundlage ab. Beim freiwilligen Dotierungsrahmen entscheidet der Arbeitgeber, sofern keine bindenden Ansprüche entgegenstehen; Menü und Verteilung unterliegen der Mitbestimmung (§ 87 Abs. 1 Nr. 10 BetrVG)."}'::jsonb);
with s as (insert into hrv2.sessions(label,is_demo) values('HR Experience V2 · Demo',true) returning id) insert into hrv2.control(id,session_id) select 1,id from s;
insert into hrv2.rounds(session_id,game_id) select c.session_id,g.id from hrv2.control c cross join hrv2.games g;
create function hrv2.effective_phase(r hrv2.rounds) returns text language sql stable set search_path='' as $$select case when r.phase='voting' and r.deadline<=now() then 'closed' else r.phase end$$;
create function hrv2.aggregate(sid uuid,gid text) returns jsonb language plpgsql stable set search_path='' as $$
declare g hrv2.games%rowtype; n int; d jsonb;
begin
 select * into g from hrv2.games where id=gid;
 select count(*) into n from hrv2.votes where session_id=sid and game_id=gid;
 if g.kind='choice' then
  select coalesce(jsonb_object_agg(k,nc),'{}'::jsonb) into d from (select answer->>'choice' k,count(*) nc from hrv2.votes where session_id=sid and game_id=gid group by 1) x;
 elsif g.kind='multi' then
  select coalesce(jsonb_object_agg(q,counts),'{}'::jsonb) into d from (select q,jsonb_object_agg(val,nc) counts from (select e.key q,e.value val,count(*) nc from hrv2.votes v cross join lateral jsonb_each_text(v.answer->'answers') e where v.session_id=sid and v.game_id=gid group by 1,2) a group by q) b;
 elsif g.kind='salary' then
  select coalesce(jsonb_agg((answer->>'salary')::int order by (answer->>'salary')::int),'[]'::jsonb) into d from hrv2.votes where session_id=sid and game_id=gid;
 elsif g.kind='wordcloud' then
  select coalesce(jsonb_agg(jsonb_build_object('word',word,'count',nc) order by nc desc,word),'[]'::jsonb) into d from (select lower(btrim(e.value)) word,count(*) nc from hrv2.votes v cross join lateral jsonb_array_elements_text(v.answer->'ideas') e where v.session_id=sid and v.game_id=gid group by 1 order by 2 desc,1 limit 100) a;
 elsif g.kind='benefits' then
  select coalesce(jsonb_agg(jsonb_build_object('persona',p.key,'votes',(select count(*) from hrv2.votes v join hrv2.people u using(session_id,device) where v.session_id=sid and v.game_id=gid and u.persona=p.key),'averageSpent',(select round(avg((v.answer->>'spent')::numeric),2) from hrv2.votes v join hrv2.people u using(session_id,device) where v.session_id=sid and v.game_id=gid and u.persona=p.key),'items',(select coalesce(jsonb_object_agg(item,nc),'{}'::jsonb) from (select i.value item,count(*) nc from hrv2.votes v join hrv2.people u using(session_id,device) cross join lateral jsonb_array_elements_text(v.answer->'items') i where v.session_id=sid and v.game_id=gid and u.persona=p.key group by 1) x)) order by p.key),'[]'::jsonb) into d from jsonb_each(g.content->'personas') p;
 else d='null'::jsonb; end if;
 return jsonb_build_object('votes',n,'data',d);
end$$;
create function hrv2.snapshot(dev uuid,admin boolean) returns jsonb language plpgsql stable set search_path='' as $$
declare s hrv2.sessions%rowtype; g hrv2.games%rowtype; r hrv2.rounds%rowtype; u hrv2.people%rowtype; a jsonb; phase text; game_data jsonb; summary jsonb; history jsonb; n int;
begin
 select ss.* into s from hrv2.control c join hrv2.sessions ss on ss.id=c.session_id where c.id=1;
 if s.id is null then return jsonb_build_object('session',null);end if;
 if dev is not null then select * into u from hrv2.people where session_id=s.id and device=dev;end if;
 select count(*) into n from hrv2.people where session_id=s.id;
 select jsonb_agg(jsonb_build_object('id',gg.id,'seq',gg.seq,'chapter',gg.chapter,'title',gg.title,'kind',gg.kind,'phase',hrv2.effective_phase(rr),'votes',(select count(*) from hrv2.votes v where v.session_id=s.id and v.game_id=gg.id)) order by gg.seq) into summary from hrv2.games gg join hrv2.rounds rr on rr.game_id=gg.id and rr.session_id=s.id;
 if s.current_game is not null then
  select * into g from hrv2.games where id=s.current_game;
  select * into r from hrv2.rounds where session_id=s.id and game_id=g.id;
  phase=hrv2.effective_phase(r);
  if u.device is not null then select answer into a from hrv2.votes where session_id=s.id and game_id=g.id and device=u.device;end if;
  game_data=jsonb_build_object('id',g.id,'title',g.title,'kind',g.kind,'chapter',g.chapter,'content',g.content,'phase',phase,'deadline',r.deadline,'own',a,'votes',(select count(*) from hrv2.votes where session_id=s.id and game_id=g.id),'results',case when admin or phase in ('results','revealed') or (phase='voting' and g.kind='wordcloud') or (phase='voting' and a is not null and g.kind<>'benefits') then hrv2.aggregate(s.id,g.id) else null end,'solution',case when phase='revealed' then g.solution else null end);
 end if;
 if admin then select jsonb_agg(jsonb_build_object('id',id,'label',label,'isDemo',is_demo,'finished',finished) order by created_at desc) into history from hrv2.sessions;end if;
 return jsonb_build_object('session',jsonb_build_object('id',s.id,'label',s.label,'isDemo',s.is_demo,'finished',s.finished),'games',summary,'game',game_data,'joined',u.device is not null,'persona',u.persona,'name',u.nickname,'participants',n,'active',(select count(*) from hrv2.people where session_id=s.id and last_seen>now()-interval '60 seconds'),'serverTime',now(),'sessions',history);
end$$;
create function hrv2.read_state(p_device uuid default null) returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if p_device is not null then update hrv2.people set last_seen=now() where session_id=(select session_id from hrv2.control where id=1) and device=p_device and last_seen<now()-interval '15 seconds';end if;
 return hrv2.snapshot(p_device,false);
end$$;
create function hrv2.join_game(p_device uuid,p_name text) returns jsonb language plpgsql security definer set search_path='' as $$
declare sid uuid; persona_id text;
begin
 if p_device is null or p_name is null or char_length(btrim(p_name)) not between 2 and 30 then raise exception 'Name oder Gerätekennung ungültig.';end if;
 select session_id into sid from hrv2.control where id=1 for share;
 if sid is null or not exists(select 1 from hrv2.sessions where id=sid and not finished) then raise exception 'Keine offene Session.';end if;
 -- Serialize persona assignment without blocking unrelated sessions.
 perform pg_advisory_xact_lock(hashtextextended(sid::text,0));
 select persona into persona_id from hrv2.people where session_id=sid and device=p_device;
 if persona_id is null then select x.p into persona_id from (values('mia'),('murat'),('sabine'),('tim')) x(p) order by (select count(*) from hrv2.people where session_id=sid and persona=x.p),random() limit 1;end if;
 insert into hrv2.people(session_id,device,nickname,persona) values(sid,p_device,btrim(p_name),persona_id) on conflict(session_id,device) do update set nickname=excluded.nickname,last_seen=now();
 return hrv2.snapshot(p_device,false);
end$$;
create function hrv2.submit_vote(p_device uuid,p_session uuid,p_game text,p_answer jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare sid uuid; s hrv2.sessions%rowtype; r hrv2.rounds%rowtype; g hrv2.games%rowtype; u hrv2.people%rowtype; q jsonb; a jsonb; old_a jsonb; idea text; spent int; budget int; n int;
begin
 if p_answer is null or jsonb_typeof(p_answer)<>'object' or octet_length(p_answer::text)>15000 then raise exception 'Ungültige Antwort.';end if;
 select session_id into sid from hrv2.control where id=1 for share;
 select * into s from hrv2.sessions where id=sid;
 if sid is distinct from p_session or s.finished or s.current_game is distinct from p_game then raise exception 'Die Runde wurde gewechselt.';end if;
 select * into r from hrv2.rounds where session_id=sid and game_id=p_game for share;
 if not found or hrv2.effective_phase(r)<>'voting' or (r.deadline is not null and r.deadline<=clock_timestamp()) then raise exception 'Abstimmung ist geschlossen.';end if;
 select * into u from hrv2.people where session_id=sid and device=p_device for update;
 if not found then raise exception 'Bitte zuerst beitreten.';end if;
 select * into g from hrv2.games where id=p_game;
 if g.kind='choice' then
  if not exists(select 1 from jsonb_array_elements(g.content->'options') x where x->>'value'=p_answer->>'choice') then raise exception 'Bitte eine Antwort auswählen.';end if;
  a=jsonb_build_object('choice',p_answer->>'choice');
 elsif g.kind='multi' then
  if jsonb_typeof(p_answer->'answers') is distinct from 'object' then raise exception 'Alle Teilfragen beantworten.';end if;
  a='{}'::jsonb;
  for q in select value from jsonb_array_elements(g.content->'questions') loop
   if not exists(select 1 from jsonb_array_elements(q->'options') x where x->>'value'=p_answer->'answers'->>(q->>'id')) then raise exception 'Alle Teilfragen beantworten.';end if;
   a=a||jsonb_build_object(q->>'id',p_answer->'answers'->>(q->>'id'));
  end loop;
  a=jsonb_build_object('answers',a);
 elsif g.kind='salary' then
  if jsonb_typeof(p_answer->'salary') is distinct from 'number' or coalesce(p_answer->>'salary','') !~ '^[0-9]{1,6}$' then raise exception 'Bitte ein ganzzahliges Jahresgehalt eingeben.';end if;
  n=(p_answer->>'salary')::int;
  if n<(g.content->>'min')::int or n>(g.content->>'max')::int then raise exception 'Gehalt außerhalb des Eingabebereichs.';end if;
  a=jsonb_build_object('salary',n);
 elsif g.kind='wordcloud' then
  idea=btrim(coalesce(p_answer->>'idea',''));
  if char_length(idea) not between 1 and 100 then raise exception 'Idee muss 1–100 Zeichen haben.';end if;
  select answer into old_a from hrv2.votes where session_id=sid and game_id=p_game and device=p_device;
  old_a=coalesce(old_a->'ideas','[]'::jsonb);
  if exists(select 1 from jsonb_array_elements_text(old_a) x where lower(btrim(x))=lower(idea)) then return hrv2.snapshot(p_device,false);end if;
  if jsonb_array_length(old_a)>=25 then raise exception 'Maximal 25 Ideen pro Person.';end if;
  a=jsonb_build_object('ideas',old_a||jsonb_build_array(idea));
 elsif g.kind='benefits' then
  if jsonb_typeof(p_answer->'items') is distinct from 'array' then raise exception 'Ungültige Auswahl.';end if;
  if jsonb_array_length(p_answer->'items')>9 or exists(select 1 from jsonb_array_elements(p_answer->'items') x where jsonb_typeof(x)<>'string') then raise exception 'Ungültige Benefits.';end if;
  select count(distinct x) into n from jsonb_array_elements_text(p_answer->'items') x;
  if n<>jsonb_array_length(p_answer->'items') or exists(select 1 from jsonb_array_elements_text(p_answer->'items') x where not exists(select 1 from jsonb_array_elements(g.content->'catalog') b where b->>'id'=x)) then raise exception 'Benefits nur einmal und aus dem Menü wählen.';end if;
  select coalesce(sum((b->>'cost')::int),0) into spent from jsonb_array_elements(g.content->'catalog') b where p_answer->'items' ? (b->>'id');
  budget=(g.content->'personas'->u.persona->>'budget')::int;
  if spent>budget then raise exception 'Budget überschritten.';end if;
  a=jsonb_build_object('items',p_answer->'items','spent',spent);
 else raise exception 'Unbekanntes Spiel.';end if;
 if r.deadline is not null and r.deadline<=clock_timestamp() then raise exception 'Zeit abgelaufen.';end if;
 insert into hrv2.votes(session_id,game_id,device,answer) values(sid,p_game,p_device,a) on conflict(session_id,game_id,device) do update set answer=excluded.answer,updated_at=now();
 update hrv2.people set last_seen=now() where session_id=sid and device=p_device;
 return hrv2.snapshot(p_device,false);
end$$;
create function hrv2.login_admin(p_password text) returns jsonb language plpgsql security definer set search_path='' as $$
declare h text; guard hrv2.login_guard%rowtype; tok uuid;
begin
 select * into guard from hrv2.login_guard where id=1 for update;
 if guard.window_start<now()-interval '2 minutes' then update hrv2.login_guard set attempts=0,window_start=now() where id=1;guard.attempts=0;end if;
 if guard.attempts>=12 then return jsonb_build_object('error','Zu viele Anmeldeversuche. Bitte in zwei Minuten erneut versuchen.');end if;
 select password_hash into h from public.arb_admin_auth where id=1;
 if p_password is null or char_length(p_password)>200 or h is null or extensions.crypt(p_password,h) is distinct from h then update hrv2.login_guard set attempts=attempts+1 where id=1;return jsonb_build_object('error','Admin-Zugang verweigert.');end if;
 update hrv2.login_guard set attempts=0,window_start=now() where id=1;
 delete from hrv2.admin_tokens where expires_at<=now();
 tok=gen_random_uuid();
 insert into hrv2.admin_tokens values(tok,now()+interval '8 hours');
 return jsonb_build_object('token',tok);
end$$;
create function hrv2.admin_command(p_token uuid,p_action text default 'status',p_game text default null,p_label text default null,p_demo boolean default true,p_session uuid default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare sid uuid; s hrv2.sessions%rowtype; r hrv2.rounds%rowtype; next_sid uuid; chosen text;
begin
 if not exists(select 1 from hrv2.admin_tokens where token=p_token and expires_at>now()) then raise exception 'Admin-Anmeldung erforderlich.';end if;
 if p_action='logout' then delete from hrv2.admin_tokens where token=p_token;return jsonb_build_object('ok',true);end if;
 if p_action='status' then return hrv2.snapshot(null,true);end if;
 select session_id into sid from hrv2.control where id=1 for update;
 select * into s from hrv2.sessions where id=sid;
 if s.current_game is not null then select * into r from hrv2.rounds where session_id=sid and game_id=s.current_game;end if;
 if p_action in ('new','switch','select') and hrv2.effective_phase(r)='voting' then raise exception 'Bitte laufende Abstimmung zuerst schließen.';end if;
 if p_action='new' then
  if p_label is null or char_length(btrim(p_label)) not between 3 and 90 then raise exception 'Sessionname 3–90 Zeichen.';end if;
  insert into hrv2.sessions(label,is_demo) values(btrim(p_label),coalesce(p_demo,true)) returning id into next_sid;
  insert into hrv2.rounds(session_id,game_id) select next_sid,id from hrv2.games;
  update hrv2.control set session_id=next_sid where id=1;
 elsif p_action='switch' then
  if not exists(select 1 from hrv2.sessions where id=p_session) then raise exception 'Session nicht gefunden.';end if;
  update hrv2.control set session_id=p_session where id=1;
 elsif p_action='finish' then
  update hrv2.rounds set phase='closed' where session_id=sid and phase='voting';
  update hrv2.sessions set finished=true where id=sid;
 elsif s.finished then raise exception 'Session abgeschlossen. Neue Session anlegen.';
 elsif p_action='select' then
  if not exists(select 1 from hrv2.games where id=p_game) then raise exception 'Spiel nicht gefunden.';end if;
  update hrv2.sessions set current_game=p_game where id=sid;
 elsif p_action='open' then
  chosen=s.current_game;
  if chosen is null or (p_game is not null and p_game<>chosen) or hrv2.effective_phase(r) not in ('ready','closed') then raise exception 'Runde kann nicht geöffnet werden.';end if;
  update hrv2.rounds set phase='voting',deadline=case when chosen='cafeteria' then clock_timestamp()+interval '4 minutes' else null end where session_id=sid and game_id=chosen;
 elsif p_action='close' then
  if r.phase is distinct from 'voting' then raise exception 'Keine laufende Runde.';end if;
  update hrv2.rounds set phase='closed' where session_id=sid and game_id=s.current_game;
 elsif p_action='results' then
  if hrv2.effective_phase(r) is distinct from 'closed' then raise exception 'Abstimmung zuerst schließen.';end if;
  update hrv2.rounds set phase='results' where session_id=sid and game_id=s.current_game;
 elsif p_action='reveal' then
  if hrv2.effective_phase(r) is distinct from 'results' then raise exception 'Ergebnisse zuerst freigeben.';end if;
  update hrv2.rounds set phase='revealed' where session_id=sid and game_id=s.current_game;
 else raise exception 'Unbekannte Aktion.';end if;
 return hrv2.snapshot(null,true);
end$$;
-- Only narrow entrypoints can be invoked by browser roles. Privileged helpers stay private.
revoke all on all functions in schema hrv2 from public,anon,authenticated;
grant usage on schema hrv2 to anon,authenticated;
grant execute on function hrv2.read_state(uuid),hrv2.join_game(uuid,text),hrv2.submit_vote(uuid,uuid,text,jsonb),hrv2.login_admin(text),hrv2.admin_command(uuid,text,text,text,boolean,uuid) to anon,authenticated;
create function public.hrv2_state(p_device uuid default null) returns jsonb language sql security invoker set search_path='' as $$select hrv2.read_state(p_device)$$;
create function public.hrv2_join(p_device uuid,p_name text) returns jsonb language sql security invoker set search_path='' as $$select hrv2.join_game(p_device,p_name)$$;
create function public.hrv2_submit(p_device uuid,p_session uuid,p_game text,p_answer jsonb) returns jsonb language sql security invoker set search_path='' as $$select hrv2.submit_vote(p_device,p_session,p_game,p_answer)$$;
create function public.hrv2_login(p_password text) returns jsonb language sql security invoker set search_path='' as $$select hrv2.login_admin(p_password)$$;
create function public.hrv2_admin(p_token uuid,p_action text default 'status',p_game text default null,p_label text default null,p_demo boolean default true,p_session uuid default null) returns jsonb language sql security invoker set search_path='' as $$select hrv2.admin_command(p_token,p_action,p_game,p_label,p_demo,p_session)$$;
revoke all on function public.hrv2_state(uuid),public.hrv2_join(uuid,text),public.hrv2_submit(uuid,uuid,text,jsonb),public.hrv2_login(text),public.hrv2_admin(uuid,text,text,text,boolean,uuid) from public,anon,authenticated;
grant execute on function public.hrv2_state(uuid),public.hrv2_join(uuid,text),public.hrv2_submit(uuid,uuid,text,jsonb),public.hrv2_login(text),public.hrv2_admin(uuid,text,text,text,boolean,uuid) to anon,authenticated;
notify pgrst,'reload schema';
