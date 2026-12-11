-- Private diary: hashed four-digit PINs, expiring sessions, account lockout.
-- PINs are provisioned separately and must never be committed to this repository.
begin;
create extension if not exists pgcrypto with schema extensions;
create schema if not exists diary_private;
revoke all on schema diary_private from public,anon,authenticated;
create table diary_private.members (
 id text primary key, login_name text not null unique, display_name text not null,
 remote boolean not null default false, pin_hash text not null,
 failures integer not null default 0, lockouts integer not null default 0, locked_until timestamptz
);
create table diary_private.sessions (
 token_hash bytea primary key, member_id text not null references diary_private.members(id),
 expires_at timestamptz not null
);
create index diary_sessions_member on diary_private.sessions(member_id);
create table diary_private.entries (
 friend_id text references diary_private.members(id), moment_index integer check(moment_index>=0),
 date_label text not null default '', caption text not null default '' check(length(caption)<=1000),
 revision integer not null default 0,updated_at timestamptz not null default now(),
 primary key(friend_id,moment_index)
);
create table diary_private.comments (
 id uuid primary key,friend_id text not null references diary_private.members(id),
 author_id text not null references diary_private.members(id),
 message text not null check(length(message) between 1 and 140),created_at timestamptz not null default now()
);
create index diary_comments_friend_created on diary_private.comments(friend_id,created_at);
create index diary_comments_author_created on diary_private.comments(author_id,created_at);
alter table diary_private.members enable row level security;
alter table diary_private.sessions enable row level security;
alter table diary_private.entries enable row level security;
alter table diary_private.comments enable row level security;
revoke all on all tables in schema diary_private from public,anon,authenticated;

create function diary_private.session_member(p_token text) returns text
language plpgsql security definer set search_path='' as $$
declare member text;
begin
 if p_token is null or length(p_token)<>64 then raise exception 'diary_unauthorized'; end if;
 select member_id into member from diary_private.sessions
 where token_hash=extensions.digest(p_token,'sha256') and expires_at>now();
 if member is null then raise exception 'diary_unauthorized'; end if;
 return member;
end $$;

create function public.diary_login(p_name text,p_pin text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare m diary_private.members;token text;expiry timestamptz;attempts int;
begin
 if p_name is null or length(p_name)>40 or p_pin is null or p_pin !~ '^[0-9]{4}$' then
  return jsonb_build_object('error','invalid_credentials');
 end if;
 select * into m from diary_private.members where lower(login_name)=lower(trim(p_name)) for update;
 if not found then return jsonb_build_object('error','invalid_credentials'); end if;
 if m.locked_until>now() then return jsonb_build_object('error','locked','retry_after',ceil(extract(epoch from m.locked_until-now()))); end if;
 if extensions.crypt(p_pin,m.pin_hash)<>m.pin_hash then
  attempts:=m.failures+1;
  if attempts>=5 then
   update diary_private.members set failures=0,lockouts=lockouts+1,
    locked_until=now()+case when lockouts>=2 then interval '24 hours' else interval '15 minutes' end where id=m.id;
   return jsonb_build_object('error','locked');
  end if;
  update diary_private.members set failures=attempts where id=m.id;
  return jsonb_build_object('error','invalid_credentials');
 end if;
 update diary_private.members set failures=0,lockouts=0,locked_until=null where id=m.id;
 delete from diary_private.sessions where expires_at<now();
 token:=encode(extensions.gen_random_bytes(32),'hex');expiry:=now()+interval '8 hours';
 insert into diary_private.sessions values(extensions.digest(token,'sha256'),m.id,expiry);
 return jsonb_build_object('token',token,'friend_id',m.id,'expires_at',expiry);
end $$;

create function public.diary_snapshot(p_token text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare member text;
begin
 member:=diary_private.session_member(p_token);
 return jsonb_build_object('friend_id',member,
  'entries',coalesce((select jsonb_agg(jsonb_build_object('friend_id',friend_id,'moment_index',moment_index,'date_label',date_label,'caption',caption,'revision',revision)) from diary_private.entries),'[]'::jsonb),
  'comments',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'friend_id',c.friend_id,'nickname',m.display_name,'message',c.message,'created_at',c.created_at) order by c.created_at)
   from diary_private.comments c join diary_private.members m on m.id=c.author_id),'[]'::jsonb));
end $$;

create function public.diary_save(p_token text,p_friend text,p_index integer,p_date text,p_caption text,p_revision integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare member text;result diary_private.entries;
begin
 member:=diary_private.session_member(p_token);
 if member<>p_friend then raise exception 'diary_forbidden'; end if;
 if p_caption is null or length(p_caption)>1000 or p_date is null then raise exception 'invalid_entry'; end if;
 if p_date<>'' then
  if p_date !~ '^(0[1-9]|1[0-2])\.(0[1-9]|[12][0-9]|3[01])$' then raise exception 'invalid_date'; end if;
  perform make_date(2026,split_part(p_date,'.',1)::int,split_part(p_date,'.',2)::int);
 end if;
 update diary_private.entries set date_label=p_date,caption=p_caption,revision=revision+1,updated_at=now()
 where friend_id=p_friend and moment_index=p_index and revision=p_revision returning * into result;
 if not found then raise exception 'diary_conflict'; end if;
 return to_jsonb(result);
end $$;

create function public.diary_comment(p_token text,p_friend text,p_message text,p_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare member text;result diary_private.comments;display text;
begin
 member:=diary_private.session_member(p_token);
 if p_message is null or length(trim(p_message)) not between 1 and 140 then raise exception 'invalid_comment'; end if;
 perform 1 from diary_private.members where id=member for update;
 if not exists(select 1 from diary_private.comments where id=p_id) and
  (select count(*) from diary_private.comments where author_id=member and created_at>now()-interval '1 minute')>=10 then raise exception 'diary_rate_limit'; end if;
 insert into diary_private.comments(id,friend_id,author_id,message) values(p_id,p_friend,member,trim(p_message)) on conflict(id) do nothing;
 select * into result from diary_private.comments where id=p_id and author_id=member;
 if not found then raise exception 'diary_forbidden'; end if;
 select display_name into display from diary_private.members where id=member;
 return jsonb_build_object('id',result.id,'friend_id',result.friend_id,'nickname',display,'message',result.message,'created_at',result.created_at);
end $$;

create function public.diary_logout(p_token text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 delete from diary_private.sessions where token_hash=extensions.digest(p_token,'sha256');
 return '{"ok":true}'::jsonb;
end $$;
revoke all on function diary_private.session_member(text) from public,anon,authenticated;
revoke all on function public.diary_login(text,text),public.diary_snapshot(text),public.diary_save(text,text,integer,text,text,integer),public.diary_comment(text,text,text,uuid),public.diary_logout(text) from public,anon,authenticated;
grant execute on function public.diary_login(text,text),public.diary_snapshot(text),public.diary_save(text,text,integer,text,text,integer),public.diary_comment(text,text,text,uuid),public.diary_logout(text) to anon,authenticated;
commit;
