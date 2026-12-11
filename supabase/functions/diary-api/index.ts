const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'apikey,authorization,content-type','Access-Control-Allow-Methods':'POST,OPTIONS'};
const actions=new Set(['diary_login','diary_snapshot','diary_save','diary_comment','diary_logout']);
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
 if(req.method!=='POST')return reply({message:'method_not_allowed'},405);
 const action=new URL(req.url).pathname.split('/').pop()!;
 if(!actions.has(action))return reply({message:'not_found'},404);
 try{
  const raw=await req.text();if(raw.length>12000)return reply({message:'too_large'},413);
  const body=JSON.parse(raw);
  if(!body||Array.isArray(body)||typeof body!=='object')return reply({message:'invalid_request'},400);
  // Login verifies the hashed PIN and durable lockout. Every other RPC validates
  // an expiring session token; save also checks the session owns the diary.
  if(!['diary_login','diary_snapshot'].includes(action)&&!/^[a-f0-9]{64}$/.test(body.p_token||''))return reply({message:'diary_unauthorized'},401);
  const url=Deno.env.get('SUPABASE_URL')!,key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const result=await fetch(url+'/rest/v1/rpc/'+action,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body)});
  const data=await result.json();
  if(!result.ok){const known=['diary_unauthorized','diary_forbidden','diary_conflict','invalid_entry','invalid_date','diary_rate_limit','invalid_comment'];return reply({message:known.includes(data.message)?data.message:'request_failed'},result.status)}
  return reply(data);
 }catch{return reply({message:'request_failed'},500)}
});
