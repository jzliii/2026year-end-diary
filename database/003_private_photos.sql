insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('diary-photos','diary-photos',false,5242880,array['image/jpeg']) on conflict(id) do nothing;
