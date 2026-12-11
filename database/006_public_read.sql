-- Public reading is intentional; all write RPCs still require an owner session.
create or replace function public.diary_snapshot(p_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare member text;
begin
 member:=case when coalesce(p_token,'')='' then null else diary_private.session_member(p_token) end;
 return jsonb_build_object('friend_id',member,
 'friends',coalesce((select jsonb_agg(profile order by (profile->>'sortOrder')::int) from diary_private.members),'[]'::jsonb),
 'entries',coalesce((select jsonb_agg(jsonb_build_object('friend_id',friend_id,'moment_index',moment_index,'date_label',date_label,'caption',caption,'revision',revision)) from diary_private.entries),'[]'::jsonb),
 'comments',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'friend_id',c.friend_id,'nickname',m.display_name,'message',c.message,'created_at',c.created_at) order by c.created_at) from diary_private.comments c join diary_private.members m on m.id=c.author_id),'[]'::jsonb));
end $$;
