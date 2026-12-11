-- =====================================================================
-- Class Q&A — database setup for Supabase
-- Paste this whole file into Supabase > SQL Editor > New query > Run.
-- It is safe to run again: it rebuilds the Q&A tables (old questions
-- are deleted when you re-run it).
-- =====================================================================

drop function if exists qa_create_session(text);
drop function if exists qa_poll(text, timestamptz);
drop function if exists qa_submit(text, text, text, text, text);
drop function if exists qa_vote(bigint, text);
drop function if exists qa_admin_session(text, text, text, text, text, boolean);
drop function if exists qa_admin_entry(text, text, bigint, text);
drop function if exists qa_admin_clear(text, text);
drop function if exists qa_admin_check(text, text);
drop table if exists qa_votes;
drop table if exists qa_entries;
drop table if exists qa_sessions;

create table qa_sessions (
  code        text primary key,
  admin_key   text not null,
  title       text not null default 'Class Q&A' check (char_length(title) <= 120),
  mode        text not null default 'qa' check (mode in ('qa', 'wordcloud', 'closed')),
  prompt      text not null default '' check (char_length(prompt) <= 200),
  round       int  not null default 1,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default clock_timestamp()
);

create table qa_entries (
  id          bigint generated always as identity primary key,
  session_code text not null references qa_sessions(code) on delete cascade,
  kind        text not null check (kind in ('q', 'w')),   -- q = question, w = word-cloud word
  round       int  not null default 1,
  body        text not null,
  author_name text not null default '',
  author_id   text not null,
  votes       int  not null default 0,
  status      text not null default 'open' check (status in ('open', 'answered', 'pinned', 'hidden')),
  created_at  timestamptz not null default clock_timestamp(),
  updated_at  timestamptz not null default clock_timestamp()
);
create index qa_entries_poll on qa_entries (session_code, updated_at);
create index qa_entries_author on qa_entries (author_id, created_at);

create table qa_votes (
  entry_id bigint not null references qa_entries(id) on delete cascade,
  voter_id text   not null,
  primary key (entry_id, voter_id)
);

-- Nobody reads or writes the tables directly: everything goes through the
-- functions below, which check the lecturer key and limit spam.
alter table qa_sessions enable row level security;
alter table qa_entries  enable row level security;
alter table qa_votes    enable row level security;
revoke all on qa_sessions, qa_entries, qa_votes from anon, authenticated;

-- ---------------------------------------------------------------------
-- Lecturer: create a session. Returns the join code and a secret key.
-- ---------------------------------------------------------------------
create function qa_create_session(p_title text)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_code text;
  v_key  text := md5(random()::text || clock_timestamp()::text) || md5(random()::text);
  v_chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  i int;
begin
  if (select count(*) from qa_sessions where created_at > now() - interval '1 hour') > 200 then
    raise exception 'Too many new sessions right now. Please try again later.';
  end if;
  loop
    v_code := '';
    for i in 1..5 loop
      v_code := v_code || substr(v_chars, 1 + floor(random() * length(v_chars))::int, 1);
    end loop;
    exit when not exists (select 1 from qa_sessions where code = v_code);
  end loop;
  insert into qa_sessions (code, admin_key, title)
  values (v_code, v_key, coalesce(nullif(left(btrim(p_title), 120), ''), 'Class Q&A'));
  return json_build_object('code', v_code, 'key', v_key);
end $$;

-- ---------------------------------------------------------------------
-- Everyone: get the session and every entry changed since p_since.
-- Hidden entries come back with an empty body so phones can drop them.
-- ---------------------------------------------------------------------
create function qa_poll(p_code text, p_since timestamptz default null)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'now', clock_timestamp(),
    'session', (select json_build_object('code', code, 'title', title, 'mode', mode,
                                         'prompt', prompt, 'round', round)
                from qa_sessions where code = upper(p_code)),
    'entries', coalesce((
      select json_agg(json_build_object(
               'id', id, 'kind', kind, 'round', round,
               'body', case when status = 'hidden' then '' else body end,
               'name', case when status = 'hidden' then '' else author_name end,
               'votes', votes, 'status', status, 'created_at', created_at)
             order by id)
      from qa_entries
      where session_code = upper(p_code)
        and (p_since is null or updated_at > p_since - interval '10 seconds')
    ), '[]'::json)
  );
$$;

-- ---------------------------------------------------------------------
-- Students: send a question (kind 'q') or a word-cloud word (kind 'w').
-- ---------------------------------------------------------------------
create function qa_submit(p_code text, p_kind text, p_body text, p_name text, p_author text)
returns json language plpgsql security definer set search_path = public as $$
declare
  s qa_sessions;
  v_body text := btrim(regexp_replace(coalesce(p_body, ''), '\s+', ' ', 'g'));
  v_id bigint;
begin
  select * into s from qa_sessions where code = upper(p_code);
  if not found then raise exception 'This session code does not exist.'; end if;
  if char_length(coalesce(p_author, '')) not between 8 and 64 then raise exception 'Bad request.'; end if;
  if p_kind = 'q' and s.mode <> 'qa' then raise exception 'Questions are closed right now.'; end if;
  if p_kind = 'w' and s.mode <> 'wordcloud' then raise exception 'The word cloud is closed right now.'; end if;
  if p_kind not in ('q', 'w') then raise exception 'Bad request.'; end if;
  if p_kind = 'w' then v_body := lower(v_body); end if;
  if char_length(v_body) < 1 then raise exception 'Please type something first.'; end if;
  if p_kind = 'q' and char_length(v_body) > 300 then raise exception 'Please keep it under 300 characters.'; end if;
  if p_kind = 'w' and char_length(v_body) > 30 then raise exception 'Please keep it under 30 characters.'; end if;
  if (select count(*) from qa_entries
      where author_id = p_author and created_at > now() - interval '1 minute') >= 5 then
    raise exception 'You are sending too fast. Please wait a minute.';
  end if;
  insert into qa_entries (session_code, kind, round, body, author_name, author_id)
  values (s.code, p_kind, s.round, v_body, left(btrim(coalesce(p_name, '')), 40), p_author)
  returning id into v_id;
  return json_build_object('id', v_id);
end $$;

-- ---------------------------------------------------------------------
-- Students: upvote a question, or take the upvote back.
-- ---------------------------------------------------------------------
create function qa_vote(p_entry bigint, p_voter text)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_votes int;
  v_on boolean;
begin
  if char_length(coalesce(p_voter, '')) not between 8 and 64 then raise exception 'Bad request.'; end if;
  perform 1 from qa_entries where id = p_entry and kind = 'q' and status <> 'hidden' for update;
  if not found then raise exception 'This question is no longer available.'; end if;
  delete from qa_votes where entry_id = p_entry and voter_id = p_voter;
  if found then
    v_on := false;
  else
    insert into qa_votes values (p_entry, p_voter);
    v_on := true;
  end if;
  update qa_entries
     set votes = (select count(*) from qa_votes where entry_id = p_entry),
         updated_at = clock_timestamp()
   where id = p_entry
  returning votes into v_votes;
  return json_build_object('votes', v_votes, 'voted', v_on);
end $$;

-- ---------------------------------------------------------------------
-- Lecturer-only functions (need the secret key from qa_create_session).
-- ---------------------------------------------------------------------
create function qa_admin_check(p_code text, p_key text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from qa_sessions where code = upper(p_code) and admin_key = p_key);
$$;

create function qa_admin_session(p_code text, p_key text, p_title text, p_mode text,
                                 p_prompt text, p_new_round boolean)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not qa_admin_check(p_code, p_key) then raise exception 'Lecturer key is not valid.'; end if;
  update qa_sessions set
    title  = coalesce(nullif(left(btrim(p_title), 120), ''), title),
    mode   = coalesce(p_mode, mode),
    prompt = coalesce(left(p_prompt, 200), prompt),
    round  = round + case when p_new_round then 1 else 0 end,
    updated_at = clock_timestamp()
  where code = upper(p_code);
  return json_build_object('ok', true);
end $$;

create function qa_admin_entry(p_code text, p_key text, p_entry bigint, p_status text)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not qa_admin_check(p_code, p_key) then raise exception 'Lecturer key is not valid.'; end if;
  update qa_entries set status = p_status, updated_at = clock_timestamp()
   where id = p_entry and session_code = upper(p_code);
  return json_build_object('ok', true);
end $$;

create function qa_admin_clear(p_code text, p_key text)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not qa_admin_check(p_code, p_key) then raise exception 'Lecturer key is not valid.'; end if;
  -- mark everything hidden (so open phones drop it), then the rows can be removed later
  update qa_entries set status = 'hidden', body = '', author_name = '', updated_at = clock_timestamp()
   where session_code = upper(p_code);
  return json_build_object('ok', true);
end $$;

revoke all on function qa_create_session(text), qa_poll(text, timestamptz),
  qa_submit(text, text, text, text, text), qa_vote(bigint, text),
  qa_admin_check(text, text), qa_admin_session(text, text, text, text, text, boolean),
  qa_admin_entry(text, text, bigint, text), qa_admin_clear(text, text) from public;
grant execute on function qa_create_session(text), qa_poll(text, timestamptz),
  qa_submit(text, text, text, text, text), qa_vote(bigint, text),
  qa_admin_check(text, text), qa_admin_session(text, text, text, text, text, boolean),
  qa_admin_entry(text, text, bigint, text), qa_admin_clear(text, text) to anon, authenticated;
