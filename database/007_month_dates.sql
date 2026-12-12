create or replace function public.diary_save(p_token text,p_friend text,p_index integer,p_date text,p_caption text,p_revision integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare member text;result diary_private.entries;
begin
 member:=diary_private.session_member(p_token);
 if member<>p_friend then raise exception 'diary_forbidden'; end if;
 if p_caption is null or length(p_caption)>1000 or p_date is null then raise exception 'invalid_entry'; end if;
 p_date:=regexp_replace(btrim(p_date),'[[:space:]]','','g');
 if p_date ~ '^(0?[1-9]|1[0-2])月?$' then
  p_date:=lpad(replace(p_date,'月',''),2,'0')||'月';
 elsif p_date<>'' then
  if p_date !~ '^(0?[1-9]|1[0-2])[./](0?[1-9]|[12][0-9]|3[01])$' then raise exception 'invalid_date'; end if;
  p_date:=replace(p_date,'/','.');
  begin
   perform make_date(2026,split_part(p_date,'.',1)::int,split_part(p_date,'.',2)::int);
  exception when datetime_field_overflow then raise exception 'invalid_date'; end;
  p_date:=lpad(split_part(p_date,'.',1),2,'0')||'.'||lpad(split_part(p_date,'.',2),2,'0');
 end if;
 update diary_private.entries set date_label=p_date,caption=p_caption,revision=revision+1,updated_at=now()
 where friend_id=p_friend and moment_index=p_index and revision=p_revision returning * into result;
 if not found then raise exception 'diary_conflict'; end if;
 return to_jsonb(result);
end $$;

