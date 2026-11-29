
-- HR finale: immutable session-specific score snapshot. Existing votes unchanged.
alter table hrv2.sessions add column finale jsonb, add column finale_at timestamptz;
create function hrv2.question_points(kind text,solution jsonb,answer jsonb)
returns integer language sql immutable set search_path='' as $$
 select case when kind='choice' then
  case when solution->>'choice' is not null and solution->>'choice'=answer->>'choice' then 1 else 0 end
 when kind='multi' then
  (select count(*)::int from jsonb_each_text(coalesce(solution->'answers','{}'::jsonb)) k where answer->'answers'->>k.key=k.value)
 else 0 end
$$;
create function hrv2.build_finale(sid uuid)
returns jsonb language sql stable set search_path='' as $$
 with grading as (
  select g.id,g.kind,g.solution,case when g.kind='choice' then 1 else (select count(*)::int from jsonb_each(g.solution->'answers')) end as possible
  from hrv2.games g where g.kind in ('choice','multi')
 ), score as (
  select v.device,u.nickname,sum(hrv2.question_points(g.kind,g.solution,v.answer))::int points
  from hrv2.votes v join grading g on g.id=v.game_id
  join hrv2.people u on u.session_id=v.session_id and u.device=v.device
  where v.session_id=sid group by v.device,u.nickname
 ), ranked as (
  select *,rank() over(order by points desc)::int as place from score
 )
 select jsonb_build_object('maxPoints',coalesce((select sum(possible) from grading),0),
  'gradedRounds',(select count(*) from grading),
  'eligible',(select count(*) from ranked),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('device',device,'name',nickname,'points',points,'place',place) order by place,lower(nickname),device) from ranked),'[]'::jsonb))
$$;
create function hrv2.public_finale(s hrv2.sessions,dev uuid)
returns jsonb language sql stable set search_path='' as $$
 select case when s.finale is null then null else
  jsonb_build_object('publishedAt',s.finale_at,'maxPoints',s.finale->'maxPoints','eligible',s.finale->'eligible',
   'top',coalesce((select jsonb_agg(e - 'device' order by (e->>'place')::int,lower(e->>'name'),e->>'device') from jsonb_array_elements(s.finale->'entries') e where (e->>'place')::int<=3),'[]'::jsonb),
   'own',(select jsonb_build_object('points',e->'points','place',e->'place') from jsonb_array_elements(s.finale->'entries') e where e->>'device'=dev::text limit 1))
  end
$$;
revoke all on function hrv2.question_points(text,jsonb,jsonb),hrv2.build_finale(uuid),hrv2.public_finale(hrv2.sessions,uuid) from public,anon,authenticated;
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
  game_data=jsonb_build_object('id',g.id,'title',g.title,'kind',g.kind,'chapter',g.chapter,'content',g.content,'phase',phase,'deadline',r.deadline,'own',a,'votes',(select count(*) from hrv2.votes where session_id=s.id and game_id=g.id),'results',case when admin or phase in ('results','revealed') or (phase='voting' and g.kind='wordcloud') or (phase='voting' and a is not null and g.kind<>'benefits') then hrv2.aggregate(s.id,g.id) else null end,'solution',case when phase='revealed' then g.solution else null end);
 end if;
 if admin then select jsonb_agg(jsonb_build_object('id',id,'label',label,'isDemo',is_demo,'finished',finished) order by created_at desc) into history from hrv2.sessions;end if;
 return jsonb_build_object('session',jsonb_build_object('id',s.id,'label',s.label,'isDemo',s.is_demo,'finished',s.finished),'games',summary,'game',game_data,'joined',u.device is not null,'persona',u.persona,'name',u.nickname,'participants',n,'active',(select count(*) from hrv2.people where session_id=s.id and last_seen>now()-interval '60 seconds'),'serverTime',now(),'sessions',history,'finale',hrv2.public_finale(s,dev));
end$function$
;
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
end$function$
;
notify pgrst,'reload schema';
