(() => {
 const config=window.DIARY_SYNC_CONFIG||{}, enabled=!!(config.url&&config.publicKey);
 let session=null,photoUrls={},photosValidUntil=0;
 try{session=JSON.parse(sessionStorage.getItem('diary-session'));if(session&&new Date(session.expires_at)<=new Date())session=null}catch{}
 function remember(value){session=value;if(!value){photoUrls={};photosValidUntil=0;}try{value?sessionStorage.setItem('diary-session',JSON.stringify(value)):sessionStorage.removeItem('diary-session')}catch{}}
 async function request(name,body){
  if(!enabled)throw new Error('共用日誌尚未連接。');
  const headers={apikey:config.publicKey,'Content-Type':'application/json'};
  if(config.publicKey.startsWith('eyJ'))headers.Authorization='Bearer '+config.publicKey;
  let response;
  try{response=await fetch(config.url.replace(/\/$/,'')+'/functions/v1/diary-api/'+name,{method:'POST',headers,body:JSON.stringify(body),signal:AbortSignal.timeout(12000)})}catch{throw new Error('目前連不上共用日誌，文字仍留在輸入框，請稍後再試。')}
  const result=await response.json().catch(()=>({}));
  if(!response.ok){
   if(result.message==='diary_unauthorized'){remember(null);window.dispatchEvent(new Event('diary-session-expired'));throw new Error('登入已過期，請保留文字後重新登入。')}
   const messages={diary_conflict:'這則回憶已在另一台裝置更新。請先保留你的文字，關閉後重新整理再編輯。',diary_forbidden:'只能修改自己的日誌。',invalid_date:'請輸入有效月份或日期，例如 3 月、03 或 03.21。',diary_rate_limit:'留言太快了，請等一分鐘再試。'};
   throw new Error(messages[result.message]||'共用儲存未成功，請稍後重試。');
  }
  return result;
 }
 window.DiarySync={enabled,get session(){return session},
  async login(name,pin){const result=await request('diary_login',{p_name:name,p_pin:pin});if(result.error)throw new Error(result.error==='locked'?'輸入錯誤次數過多，請稍後再試（通常為 15 分鐘，多次鎖定會延長至一天）。':'名字或通行碼不正確。');remember(result);return result},
  async logout(){if(session)await request('diary_logout',{p_token:session.token});remember(null)},
  async snapshot(){const token=session?.token||'',snapshot=await request('diary_snapshot',{p_token:token});
   if(Date.now()>photosValidUntil){const paths=(snapshot.friends||window.DIARY_FRIENDS).flatMap(f=>[...(f.photoPaths||[]),...(f.audioPath?[f.audioPath]:[])]);if(paths.length){
    const response=await fetch(config.url+'/functions/v1/diary-photos',{method:'POST',headers:{apikey:config.publicKey,'Content-Type':'application/json','x-diary-session':token},body:JSON.stringify({paths}),signal:AbortSignal.timeout(12000)});
    if(!response.ok)throw new Error('照片暫時無法載入，請稍後重新整理。');
    const links=await response.json();if((session?.token||'')===token){photoUrls=Object.fromEntries(links.filter(x=>x.url).map(x=>[x.path,x.url]));photosValidUntil=Date.now()+240000;}
   }}(snapshot.friends||[]).forEach(f=>{if(f.audioPath)f.audio=photoUrls[f.audioPath]||''});return snapshot;
  },
  photoUrl:path=>photoUrls[path]||'', 
  save:(friend,index,name,date,caption,revision)=>request('diary_save',{p_token:session?.token||'',p_friend:friend,p_index:index,p_date:date,p_caption:caption,p_revision:revision}),
  comment:(friend,name,message,id)=>request('diary_comment',{p_token:session?.token||'',p_friend:friend,p_message:message,p_id:id})
 };
})();
