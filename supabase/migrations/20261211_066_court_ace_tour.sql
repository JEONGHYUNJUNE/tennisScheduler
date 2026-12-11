begin;
create table if not exists public.court_tour_players (
 id uuid primary key default gen_random_uuid(), username text not null unique check(username ~ '^[a-z0-9_]{4,20}$'), password_hash text not null,
 nickname text not null check(char_length(nickname) between 1 and 12), appearance jsonb not null default '{"jersey":"#8fb8da","shorts":"#f0ead4","skin":"#dca27b","accent":"#e4efb0","style":"balanced"}',
 points integer not null default 0 check(points>=0), wins integer not null default 0, losses integer not null default 0, titles integer not null default 0, created_at timestamptz not null default now()
);
create table if not exists public.court_tour_sessions(token_hash text primary key,player_id uuid not null references public.court_tour_players on delete cascade,expires_at timestamptz not null default now()+interval '30 days');
create index if not exists court_tour_sessions_player_idx on public.court_tour_sessions(player_id);
create table if not exists public.court_tour_login_limits(username text primary key,failures integer not null default 0,window_start timestamptz not null default now());
create table if not exists public.court_tour_events (
 id text primary key,name text not null,city text not null,country text not null,category text not null,court text not null,lat numeric not null,lon numeric not null,min_points integer not null,max_rank integer not null,rounds integer not null,prize integer not null,difficulty integer not null
);
insert into public.court_tour_events values
 ('busan','부산 챌린저','부산','대한민국','CHALLENGER','hard',35.18,129.07,0,2000,3,80,0),
 ('taipei','타이베이 챌린저','타이베이','대만','CHALLENGER','hard',25.03,121.56,0,2000,3,100,0),
 ('lisbon','리스본 챌린저','리스본','포르투갈','CHALLENGER','clay',38.72,-9.14,0,2000,3,100,0),
 ('santiago','산티아고 챌린저','산티아고','칠레','CHALLENGER','clay',-33.45,-70.67,0,2000,3,100,0),
 ('adelaide','애들레이드 250','애들레이드','호주','ATP 250','hard',-34.93,138.6,100,950,4,250,1),
 ('doha','도하 250','도하','카타르','ATP 250','hard',25.29,51.53,100,950,4,250,1),
 ('tokyo','도쿄 500','도쿄','일본','ATP 500','hard',35.68,139.69,350,780,4,500,1),
 ('halle','할레 500','할레','독일','ATP 500','grass',52.06,8.36,350,780,4,500,1),
 ('indian-wells','인디언웰스 마스터스','인디언웰스','미국','MASTERS','hard',33.72,-116.34,750,520,5,1000,2),
 ('rome','로마 마스터스','로마','이탈리아','MASTERS','clay',41.9,12.5,750,520,5,1000,2),
 ('australian','호주 메이저','멜버른','호주','MAJOR','hard',-37.81,144.96,1400,128,5,2000,2),
 ('paris','프랑스 메이저','파리','프랑스','MAJOR','clay',48.86,2.35,1400,128,5,2000,2),
 ('london','영국 메이저','런던','영국','MAJOR','grass',51.51,-.13,1400,128,5,2000,2),
 ('new-york','미국 메이저','뉴욕','미국','MAJOR','hard',40.71,-74,1400,128,5,2000,2)
 on conflict(id) do nothing;
create table if not exists public.court_tour_runs (
 id uuid primary key default gen_random_uuid(),player_id uuid not null references public.court_tour_players on delete cascade,event_id text not null references public.court_tour_events,
 round integer not null default 1,status text not null default 'active' check(status in ('active','champion','eliminated')),match_token uuid,match_started_at timestamptz,created_at timestamptz not null default now()
);
create unique index if not exists court_tour_one_active on public.court_tour_runs(player_id) where status='active';
create table if not exists public.court_tour_results (
 match_token uuid primary key,run_id uuid not null references public.court_tour_runs on delete cascade,round integer not null,player_score integer not null,opponent_score integer not null,won boolean not null,created_at timestamptz not null default now(),unique(run_id,round)
);
create table if not exists public.court_tour_trophies (
 id uuid primary key default gen_random_uuid(),player_id uuid not null references public.court_tour_players on delete cascade,event_id text not null references public.court_tour_events,run_id uuid not null unique references public.court_tour_runs on delete cascade,earned_at timestamptz not null default now()
);
create index if not exists court_tour_trophies_player_idx on public.court_tour_trophies(player_id);
create index if not exists court_tour_runs_player_idx on public.court_tour_runs(player_id);
create index if not exists court_tour_rank_idx on public.court_tour_players(points desc);
alter table public.court_tour_players enable row level security;
alter table public.court_tour_sessions enable row level security;
alter table public.court_tour_login_limits enable row level security;
alter table public.court_tour_events enable row level security;
alter table public.court_tour_runs enable row level security;
alter table public.court_tour_results enable row level security;
alter table public.court_tour_trophies enable row level security;
revoke all on public.court_tour_players,public.court_tour_sessions,public.court_tour_login_limits,public.court_tour_events,public.court_tour_runs,public.court_tour_results,public.court_tour_trophies from anon,authenticated;

create or replace function public.court_tour_owner(session_token text) returns uuid language sql stable security definer set search_path='' as $$
 select player_id from public.court_tour_sessions where token_hash=encode(extensions.digest(session_token,'sha256'),'hex') and expires_at>now();
$$;
create or replace function public.court_tour_state(session_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);p public.court_tour_players;r jsonb;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 select * into p from public.court_tour_players where id=pid;
 return jsonb_build_object('player',jsonb_build_object('id',p.id,'username',p.username,'nickname',p.nickname,'appearance',p.appearance,'points',p.points,'wins',p.wins,'losses',p.losses,'titles',p.titles,'rank',greatest(1,1001-floor(p.points*.65)::integer)),
 'events',(select jsonb_agg(to_jsonb(e) order by min_points,name) from public.court_tour_events e),
 'activeRun',(select to_jsonb(x) from public.court_tour_runs x where player_id=pid and status='active'),
 'trophies',coalesce((select jsonb_agg(to_jsonb(t) order by earned_at desc) from public.court_tour_trophies t where player_id=pid),'[]'::jsonb),
 'history',coalesce((select jsonb_agg(to_jsonb(h)) from (select x.id,x.event_id,x.status,x.round,x.created_at from public.court_tour_runs x where player_id=pid order by created_at desc limit 20) h),'[]'::jsonb));
end;$$;
create or replace function public.court_tour_auth(account_id text,account_password text,create_account boolean default false,player_nickname text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare uid text:=lower(trim(account_id));p public.court_tour_players;lim public.court_tour_login_limits;token text;
begin
 if uid !~ '^[a-z0-9_]{4,20}$' or octet_length(account_password) not between 8 and 72 then return jsonb_build_object('error','INVALID_CREDENTIALS');end if;
 insert into public.court_tour_login_limits(username) values(uid) on conflict do nothing;
 select * into lim from public.court_tour_login_limits where username=uid for update;
 if lim.window_start<now()-interval '15 minutes' then update public.court_tour_login_limits set failures=0,window_start=now() where username=uid;lim.failures:=0;end if;
 if lim.failures>=6 then return jsonb_build_object('error','TOO_MANY_ATTEMPTS');end if;
 if create_account then
  if char_length(trim(coalesce(player_nickname,''))) not between 1 and 12 then return jsonb_build_object('error','INVALID_NICKNAME');end if;
  if exists(select 1 from public.court_tour_players where username=uid) then update public.court_tour_login_limits set failures=failures+1 where username=uid;return jsonb_build_object('error','ACCOUNT_EXISTS');end if;
  insert into public.court_tour_players(username,password_hash,nickname) values(uid,extensions.crypt(account_password,extensions.gen_salt('bf',10)),trim(player_nickname)) returning * into p;
 else
  select * into p from public.court_tour_players where username=uid;
  if p.id is null or p.password_hash<>extensions.crypt(account_password,p.password_hash) then update public.court_tour_login_limits set failures=failures+1 where username=uid;return jsonb_build_object('error','INVALID_CREDENTIALS');end if;
 end if;
 update public.court_tour_login_limits set failures=0 where username=uid;
 delete from public.court_tour_sessions where player_id=p.id and expires_at<now();
 token:=encode(extensions.gen_random_bytes(32),'hex');
 insert into public.court_tour_sessions(token_hash,player_id) values(encode(extensions.digest(token,'sha256'),'hex'),p.id);
 return jsonb_build_object('token',token,'state',public.court_tour_state(token));
end;$$;
create or replace function public.court_tour_save_character(session_token text,player_nickname text,character_data jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);v text;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 if char_length(trim(player_nickname)) not between 1 and 12 then return jsonb_build_object('error','INVALID_NICKNAME');end if;
 foreach v in array array['jersey','shorts','skin','accent'] loop
  if coalesce(character_data->>v,'') !~ '^#[0-9a-fA-F]{6}$' then return jsonb_build_object('error','INVALID_CHARACTER');end if;
 end loop;
 if coalesce(character_data->>'style','') not in ('balanced','power','spin','speed') then return jsonb_build_object('error','INVALID_CHARACTER');end if;
 update public.court_tour_players set nickname=trim(player_nickname),appearance=jsonb_build_object('jersey',character_data->>'jersey','shorts',character_data->>'shorts','skin',character_data->>'skin','accent',character_data->>'accent','style',character_data->>'style') where id=pid;
 return public.court_tour_state(session_token);
end;$$;
create or replace function public.court_tour_enter(session_token text,tournament_id text) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);p public.court_tour_players;e public.court_tour_events;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 select * into p from public.court_tour_players where id=pid for update;
 if exists(select 1 from public.court_tour_runs where player_id=pid and status='active') then return public.court_tour_state(session_token);end if;
 select * into e from public.court_tour_events where id=tournament_id;
 if e.id is null then return jsonb_build_object('error','EVENT_NOT_FOUND');end if;
 if p.points<e.min_points or greatest(1,1001-floor(p.points*.65)::integer)>e.max_rank then return jsonb_build_object('error','EVENT_LOCKED');end if;
 insert into public.court_tour_runs(player_id,event_id) values(pid,e.id);
 return public.court_tour_state(session_token);
end;$$;
create or replace function public.court_tour_start_match(session_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);r public.court_tour_runs;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 select * into r from public.court_tour_runs where player_id=pid and status='active' for update;
 if r.id is null then return jsonb_build_object('error','NO_ACTIVE_RUN');end if;
 if r.match_token is null then update public.court_tour_runs set match_token=gen_random_uuid(),match_started_at=now() where id=r.id returning * into r;end if;
 return jsonb_build_object('run',to_jsonb(r));
end;$$;
create or replace function public.court_tour_finish_match(session_token text,match_id uuid,my_score integer,rival_score integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare pid uuid:=public.court_tour_owner(session_token);r public.court_tour_runs;e public.court_tour_events;won boolean;champion boolean;reward integer;
begin
 if pid is null then return jsonb_build_object('error','SESSION_EXPIRED');end if;
 select x.* into r from public.court_tour_runs x join public.court_tour_results m on m.run_id=x.id where m.match_token=match_id and x.player_id=pid;
 if r.id is not null then return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when r.status='active' then 'advanced' else r.status end,'eventId',r.event_id,'duplicate',true);end if;
 select * into r from public.court_tour_runs where player_id=pid and status='active' and match_token=match_id for update;
 if r.id is null then return jsonb_build_object('error','MATCH_NOT_FOUND');end if;
 -- Recheck after acquiring the row lock: concurrent retries cannot award twice.
 if exists(select 1 from public.court_tour_results where match_token=match_id) then return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when r.status='active' then 'advanced' else r.status end,'eventId',r.event_id,'duplicate',true);end if;
 if my_score<0 or rival_score<0 or greatest(my_score,rival_score)<7 or abs(my_score-rival_score)<>2 and least(my_score,rival_score)>=6 or greatest(my_score,rival_score)>7 and least(my_score,rival_score)<6 or my_score+rival_score>2000 or my_score=rival_score then return jsonb_build_object('error','INVALID_SCORE');end if;
 if now()-r.match_started_at < make_interval(secs=>(my_score+rival_score)*1.2) then return jsonb_build_object('error','MATCH_TOO_SHORT');end if;
 select * into e from public.court_tour_events where id=r.event_id;
 won:=my_score>rival_score;champion:=won and r.round=e.rounds;
 reward:=case when won then case e.category when 'CHALLENGER' then 8 when 'ATP 250' then 20 when 'ATP 500' then 40 when 'MASTERS' then 80 else 150 end else 0 end + case when champion then e.prize else 0 end;
 insert into public.court_tour_results(match_token,run_id,round,player_score,opponent_score,won) values(match_id,r.id,r.round,my_score,rival_score,won);
 update public.court_tour_players set points=points+reward,wins=wins+case when won then 1 else 0 end,losses=losses+case when won then 0 else 1 end,titles=titles+case when champion then 1 else 0 end where id=pid;
 if champion then insert into public.court_tour_trophies(player_id,event_id,run_id) values(pid,e.id,r.id) on conflict(run_id) do nothing;end if;
 update public.court_tour_runs set status=case when champion then 'champion' when not won then 'eliminated' else 'active' end,round=round+case when won and not champion then 1 else 0 end,match_token=null,match_started_at=null where id=r.id;
 return jsonb_build_object('state',public.court_tour_state(session_token),'outcome',case when champion then 'champion' when won then 'advanced' else 'eliminated' end,'reward',reward,'eventId',e.id);
end;$$;
create or replace function public.court_tour_logout(session_token text) returns jsonb language plpgsql security definer set search_path='' as $$
begin delete from public.court_tour_sessions where token_hash=encode(extensions.digest(session_token,'sha256'),'hex');return '{"ok":true}'::jsonb;end;$$;
-- Helpers and all table data stay private. Only the narrow token-scoped API is exposed.
revoke all on function public.court_tour_owner(text) from public,anon,authenticated;
revoke all on function public.court_tour_state(text),public.court_tour_auth(text,text,boolean,text),public.court_tour_save_character(text,text,jsonb),public.court_tour_enter(text,text),public.court_tour_start_match(text),public.court_tour_finish_match(text,uuid,integer,integer),public.court_tour_logout(text) from public;
grant execute on function public.court_tour_state(text),public.court_tour_auth(text,text,boolean,text),public.court_tour_save_character(text,text,jsonb),public.court_tour_enter(text,text),public.court_tour_start_match(text),public.court_tour_finish_match(text,uuid,integer,integer),public.court_tour_logout(text) to anon,authenticated;
notify pgrst,'reload schema';
commit;
