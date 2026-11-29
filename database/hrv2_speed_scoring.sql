
-- NXT HR: speed-weighted scoring. Non-destructive migration.
-- Existing finished or already-started graded sessions stay on classic scoring.
alter table hrv2.sessions add column scoring_mode text not null default 'classic'
 check (scoring_mode in ('classic','speed'));
alter table hrv2.sessions alter column scoring_mode set default 'speed';
alter table hrv2.rounds add column opened_at timestamptz;
update hrv2.sessions s set scoring_mode='speed'
 where not s.finished and s.finale is null
 and not exists(select 1 from hrv2.rounds r join hrv2.games g on g.id=r.game_id
  where r.session_id=s.id and g.kind in ('choice','multi') and r.phase<>'ready')
 and not exists(select 1 from hrv2.votes v join hrv2.games g on g.id=v.game_id
  where v.session_id=s.id and g.kind in ('choice','multi'));
-- 100 base + 300 / (30 + response seconds) for each correct subquestion.
-- A missing start timestamp earns the base only, never an artificial bonus.
create function hrv2.speed_points(correct_count integer,opened timestamptz,submitted timestamptz)
returns numeric language sql immutable set search_path='' as $$
 select greatest(0,correct_count)::numeric *
  case when opened is null or submitted is null then 100::numeric
       else round(100::numeric+300::numeric/(30::numeric+greatest(0::numeric,extract(epoch from submitted-opened))),2)
  end
$$;
revoke all on function hrv2.speed_points(integer,timestamptz,timestamptz) from public,anon,authenticated;
create or replace function hrv2.build_finale(sid uuid)
returns jsonb language sql stable set search_path='' as $$
 with settings as (
  select scoring_mode as mode from hrv2.sessions where id=sid
 ), grading as (
  select g.id,g.kind,g.solution,case when g.kind='choice' then 1 else (select count(*)::int from jsonb_each(g.solution->'answers')) end as possible
  from hrv2.games g where g.kind in ('choice','multi')
 ), per_vote as (
  select v.device,u.nickname,hrv2.question_points(g.kind,g.solution,v.answer) as correct_count,
         r.opened_at,v.updated_at
  from hrv2.votes v join grading g on g.id=v.game_id
  join hrv2.people u on u.session_id=v.session_id and u.device=v.device
  join hrv2.rounds r on r.session_id=v.session_id and r.game_id=v.game_id
  where v.session_id=sid
 ), score as (
  select p.device,p.nickname,sum(p.correct_count)::int as correct,
   sum(case when s.mode='speed' then hrv2.speed_points(p.correct_count,p.opened_at,p.updated_at) else p.correct_count::numeric end) as points
  from per_vote p cross join settings s group by p.device,p.nickname
 ), ranked as (
  select *,rank() over(order by points desc)::int as place from score
 )
 select jsonb_build_object('scoringMode',s.mode,
  'maxPoints',coalesce((select sum(possible) from grading),0)*case when s.mode='speed' then 110 else 1 end,
  'gradedRounds',(select count(*) from grading),
  'eligible',(select count(*) from ranked),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('device',device,'name',nickname,'points',points,'correct',correct,'place',place) order by place,lower(nickname),device) from ranked),'[]'::jsonb))
 from settings s
$$;
CREATE OR REPLACE FUNCTION hrv2.admin_command(p_token uuid, p_action text DEFAULT 'status'::text, p_game text DEFAULT NULL::text, p_label text DEFAULT NULL::text, p_demo boolean DEFAULT true, p_session uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 elsif p_action='finale' then
  if s.id is null then raise exception 'Keine aktive Session.';end if;
  if s.finale is not null then return hrv2.snapshot(null,true);end if;
  if exists(select 1 from hrv2.rounds rr where rr.session_id=sid and hrv2.effective_phase(rr)='voting') then raise exception 'Bitte laufende Abstimmung zuerst schließen.';end if;
  update hrv2.rounds set phase='closed' where session_id=sid and phase='voting';
  update hrv2.sessions set finished=true,finale=hrv2.build_finale(sid),finale_at=clock_timestamp() where id=sid;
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
  update hrv2.rounds set phase='voting',opened_at=coalesce(opened_at,clock_timestamp()),deadline=case when chosen='cafeteria' then clock_timestamp()+interval '4 minutes' else null end where session_id=sid and game_id=chosen;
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
end$function$
;
CREATE OR REPLACE FUNCTION hrv2.submit_vote(p_device uuid, p_session uuid, p_game text, p_answer jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 -- The existing per-device row lock serializes retries and simultaneous tabs.
 -- A retry returns the original answer without changing its time or score.
 if s.scoring_mode='speed' and g.kind in ('choice','multi') and exists(
  select 1 from hrv2.votes v where v.session_id=sid and v.game_id=p_game and v.device=p_device
 ) then return hrv2.snapshot(p_device,false);end if;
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
 insert into hrv2.votes(session_id,game_id,device,answer,updated_at) values(sid,p_game,p_device,a,clock_timestamp())
 on conflict(session_id,game_id,device) do update set answer=excluded.answer,updated_at=excluded.updated_at;
 update hrv2.people set last_seen=now() where session_id=sid and device=p_device;
 return hrv2.snapshot(p_device,false);
end$function$
;
CREATE OR REPLACE FUNCTION hrv2.snapshot(dev uuid, admin boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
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
  game_data=jsonb_build_object('id',g.id,'title',g.title,'kind',g.kind,'chapter',g.chapter,'content',g.content,'phase',phase,'deadline',r.deadline,'openedAt',r.opened_at,'scored',s.scoring_mode='speed' and g.kind in ('choice','multi'),'answerLocked',s.scoring_mode='speed' and g.kind in ('choice','multi') and a is not null,'own',a,'votes',(select count(*) from hrv2.votes where session_id=s.id and game_id=g.id),'results',case when admin or phase in ('results','revealed') or (phase='voting' and g.kind='wordcloud') or (phase='voting' and a is not null and g.kind<>'benefits') then hrv2.aggregate(s.id,g.id) else null end,'solution',case when phase='revealed' then g.solution else null end);
 end if;
 if admin then select jsonb_agg(jsonb_build_object('id',id,'label',label,'isDemo',is_demo,'finished',finished) order by created_at desc) into history from hrv2.sessions;end if;
 return jsonb_build_object('session',jsonb_build_object('id',s.id,'label',s.label,'isDemo',s.is_demo,'finished',s.finished,'scoringMode',s.scoring_mode),'games',summary,'game',game_data,'joined',u.device is not null,'persona',u.persona,'name',u.nickname,'participants',n,'active',(select count(*) from hrv2.people where session_id=s.id and last_seen>now()-interval '60 seconds'),'serverTime',now(),'sessions',history,'finale',hrv2.public_finale(s,dev));
end$function$
;
CREATE OR REPLACE FUNCTION hrv2.public_finale(s hrv2.sessions, dev uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select case when s.finale is null then null else
  jsonb_build_object('publishedAt',s.finale_at,'scoringMode',coalesce(s.finale->>'scoringMode','classic'),'maxPoints',s.finale->'maxPoints','eligible',s.finale->'eligible',
   'top',coalesce((select jsonb_agg(e - 'device' order by (e->>'place')::int,lower(e->>'name'),e->>'device') from jsonb_array_elements(s.finale->'entries') e where (e->>'place')::int<=3),'[]'::jsonb),
   'own',(select jsonb_build_object('points',e->'points','place',e->'place','correct',e->'correct') from jsonb_array_elements(s.finale->'entries') e where e->>'device'=dev::text limit 1))
  end
$function$
;
notify pgrst,'reload schema';
