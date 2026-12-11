const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'apikey,authorization,content-type,x-diary-session,x-photo-path','Access-Control-Allow-Methods':'POST,PUT,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const validPath=(p:unknown)=>typeof p==='string'&&/^[a-z0-9-]{1,32}\/(?:[0-9]{2}\.jpg|song\.mp3)$/.test(p);
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 if(!['POST','PUT'].includes(req.method))return reply({error:'method_not_allowed'},405);
 try{
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,secret=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const token=req.headers.get('x-diary-session')||'';
  if(req.method==='PUT'&&!/^[a-f0-9]{64}$/.test(token))return reply({error:'unauthorized'},401);
  const check=await fetch(url+'/rest/v1/rpc/diary_snapshot',{method:'POST',headers:{apikey:secret,Authorization:'Bearer '+secret,'Content-Type':'application/json'},body:JSON.stringify({p_token:token})});
  if(!check.ok)return reply({error:'unauthorized'},401);
  const session=await check.json();
  const allowedPaths=new Set((session.friends||[]).flatMap((friend:{photoPaths?:string[],audioPath?:string})=>[...(friend.photoPaths||[]),...(friend.audioPath?[friend.audioPath]:[])]));
  const headers={apikey:secret,Authorization:'Bearer '+secret};
  if(req.method==='PUT'){
   const path=req.headers.get('x-photo-path');
   if(!validPath(path)||!allowedPaths.has(path)||!path!.startsWith(session.friend_id+'/'))return reply({error:'forbidden'},403);
   const mime=path!.endsWith('.mp3')?'audio/mpeg':'image/jpeg';
   if(req.headers.get('content-type')!==mime)return reply({error:'invalid_type'},400);
   if(Number(req.headers.get('content-length')||0)>15*1024*1024)return reply({error:'too_large'},413);
   const data=await req.arrayBuffer();if(data.byteLength>15*1024*1024)return reply({error:'too_large'},413);
   const upload=await fetch(url+'/storage/v1/object/diary-photos/'+path,{method:'POST',headers:{...headers,'Content-Type':mime,'x-upsert':'false'},body:data});
   return reply(upload.ok?{ok:true}:{error:'upload_failed'},upload.ok?200:upload.status);
  }
  const {paths}=await req.json();
  if(!Array.isArray(paths)||paths.length>100||!paths.every(path=>validPath(path)&&allowedPaths.has(path)))return reply({error:'invalid_paths'},400);
  const signed=await fetch(url+'/storage/v1/object/sign/diary-photos',{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({paths,expiresIn:300})});
  if(!signed.ok)return reply({error:'sign_failed'},502);
  const data=await signed.json();
  return reply(data.map((item:{path:string,signedURL?:string,error?:string})=>({path:item.path,url:item.signedURL?url+'/storage/v1'+item.signedURL:null})));
 }catch{return reply({error:'request_failed'},500)}
});
