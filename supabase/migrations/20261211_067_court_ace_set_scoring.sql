-- Set-score API is separate so in-flight seven-point clients and pending saves remain compatible.
begin;
alter table public.court_tour_results add column if not exists score_format text not null default 'points-v1';
create or replace function public.court_tour_finish_match(session_token text,match_id uuid,my_score integer,rival_score integer,result_format text) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);r public.court_tour_runs;e public.court_tour_events;won boolean;champion boolean;reward integer;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 select x.* into r from public.court_tour_runs x join public.court_tour_results m on m.run_id=x.id where m.match_token=match_id and x.player_id=pid;
 if r.id is not null then return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when r.status='active' then 'advanced' else r.status end,'eventId',r.event_id,'duplicate',true);end if;
 select * into r from public.court_tour_runs where player_id=pid and status='active' and match_token=match_id for update;
 if r.id is null then return jsonb_build_object('error','MATCH_NOT_FOUND');end if;
 -- Recheck after acquiring the row lock: concurrent retries cannot award twice.
 if exists(select 1 from public.court_tour_results where match_token=match_id) then return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when r.status='active' then 'advanced' else r.status end,'eventId',r.event_id,'duplicate',true);end if;
 if my_score is null or rival_score is null or my_score<0 or rival_score<0 or result_format not in ('set-v1','points-v1') or result_format is null then return jsonb_build_object('error','INVALID_SCORE');end if;
 if result_format='set-v1' then
  if not ((greatest(my_score,rival_score)=6 and least(my_score,rival_score)<=4) or (greatest(my_score,rival_score)=7 and least(my_score,rival_score) in (5,6))) then return jsonb_build_object('error','INVALID_SCORE');end if;
  if now()-r.match_started_at < make_interval(secs=>(my_score+rival_score)*4.8) then return jsonb_build_object('error','MATCH_TOO_SHORT');end if;
 else
  if greatest(my_score,rival_score)<7 or abs(my_score-rival_score)<>2 and least(my_score,rival_score)>=6 or greatest(my_score,rival_score)>7 and least(my_score,rival_score)<6 or my_score+rival_score>2000 or my_score=rival_score then return jsonb_build_object('error','INVALID_SCORE');end if;
  if now()-r.match_started_at < make_interval(secs=>(my_score+rival_score)*1.2) then return jsonb_build_object('error','MATCH_TOO_SHORT');end if;
 end if;
 select * into e from public.court_tour_events where id=r.event_id;
 won:=my_score>rival_score;champion:=won and r.round=e.rounds;
 reward:=case when won then case e.category when 'CHALLENGER' then 8 when 'ATP 250' then 20 when 'ATP 500' then 40 when 'MASTERS' then 80 else 150 end else 0 end + case when champion then e.prize else 0 end;
 insert into public.court_tour_results(match_token,run_id,round,player_score,opponent_score,won,score_format) values(match_id,r.id,r.round,my_score,rival_score,won,result_format);
 update public.court_tour_players set points=points+reward,wins=wins+case when won then 1 else 0 end,losses=losses+case when won then 0 else 1 end,titles=titles+case when champion then 1 else 0 end where id=pid;
 if champion then insert into public.court_tour_trophies(player_id,event_id,run_id) values(pid,e.id,r.id) on conflict(run_id) do nothing;end if;
 update public.court_tour_runs set status=case when champion then 'champion' when not won then 'eliminated' else 'active' end,round=round+case when won and not champion then 1 else 0 end,match_token=null,match_started_at=null where id=r.id;
 return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when champion then 'champion' when won then 'advanced' else 'eliminated' end,'reward',reward,'eventId',e.id);
end;$$;
revoke all on function public.court_tour_finish_match(text,uuid,integer,integer,text) from public;
grant execute on function public.court_tour_finish_match(text,uuid,integer,integer,text) to anon,authenticated;
notify pgrst,'reload schema';
commit;
