create or replace function public.diary_login(p_name text,p_pin text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare m diary_private.members;token text;expiry timestamptz;attempts int;
begin
 if p_name is null or length(p_name)>40 or p_pin is null or p_pin !~ '^[0-9]{4}$' then
  return jsonb_build_object('error','invalid_credentials');
 end if;
 select * into m from diary_private.members where lower(login_name)=lower(trim(p_name)) or lower(display_name)=lower(trim(p_name)) or lower(translate(display_name,'☁️✨🧢🌹🐒⛰️📖',''))=lower(trim(p_name)) for update;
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

