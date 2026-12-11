-- Browser requests go through Edge Functions. No browser role can execute DB RPCs.
revoke all on function public.diary_login(text,text),public.diary_snapshot(text),public.diary_save(text,text,integer,text,text,integer),public.diary_comment(text,text,text,uuid),public.diary_logout(text) from public,anon,authenticated;
grant execute on function public.diary_login(text,text),public.diary_snapshot(text),public.diary_save(text,text,integer,text,text,integer),public.diary_comment(text,text,text,uuid),public.diary_logout(text) to service_role;
