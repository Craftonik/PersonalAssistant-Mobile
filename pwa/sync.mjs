import {canonical,hashRaw,modeFor,same,validateDeep,included,purged,PURGED,newId,syncCipher} from './protocol.mjs';
import {readState,mutate} from './storage.mjs';
import {registry,DeviceRevoked,validDeviceId} from './device-registry.mjs';
import {shouldPoll} from './runtime-policy.mjs';

class ApiError extends Error{constructor(status,reason){super('Firebase: '+status+' '+reason);this.status=status;this.reason=reason;}get contention(){return [409,412].includes(this.status)||['FAILED_PRECONDITION','ABORTED','ALREADY_EXISTS'].includes(this.reason);}}
async function api(url,method='GET',body=null,token=null,form=false){
  const headers={'Accept':'application/json'};if(token)headers.Authorization='Bearer '+token;
  if(body!==null)headers['Content-Type']=form?'application/x-www-form-urlencoded':'application/json';
  const ctl=new AbortController(),timer=setTimeout(()=>ctl.abort(),20000);
  try{
    const response=await fetch(url,{method,headers,body:body===null?undefined:form?new URLSearchParams(body):JSON.stringify(body),cache:'no-store',credentials:'omit',signal:ctl.signal,redirect:'error'});
    let value={};try{value=await response.json();}catch{}
    if(!response.ok)throw new ApiError(response.status,String(value.error?.status||value.error?.message||'Błąd').replace(/[^a-zA-Z0-9_ -]/g,'').slice(0,100));
    return value;
  }finally{clearTimeout(timer);}
}
let session=null,busy=false,lastAttempt=0,retry=0,lastHead=null,failures=0,lastSuccess=0,lastDuration=null,lastOutcome='brak',lastChanged=false;
export const syncStatus=()=>({connected:!!session,busy,lastAttempt,retry,lastSuccess,lastDuration,lastOutcome,lastChanged,deviceId:session?.device?.id,deviceName:session?.device?.name||'PWA',registryStatus:session?.registryStatus||'Połącz się z Firebase.'});
const keyURL=(host,path,key)=>'https://'+host+path+'?key='+encodeURIComponent(key);
const root=s=>'projects/'+s.project+'/databases/(default)/documents';
const collection=s=>root(s)+'/users/'+s.uid+'/records';
const call=(s,path,method='GET',body=null)=>api('https://firestore.googleapis.com/v1/'+path,method,body,s.token);
async function get(s,id){
  try{const d=await call(s,collection(s)+'/'+id);return {raw:id==='_head'?d.fields.nonce.stringValue:await s.cipher.decryptRaw(id,d.fields.cipher.stringValue),version:d.updateTime};}
  catch(e){if(e.status===404)return null;throw e;}
}
async function put(s,id,raw,version){
  const data=await s.cipher.encryptRaw(id,raw);
  await call(s,root(s)+':commit','POST',{writes:[
    {update:{name:collection(s)+'/'+id,fields:{cipher:{stringValue:data}}},currentDocument:version?{updateTime:version}:{exists:false}},
    {update:{name:collection(s)+'/_head',fields:{nonce:{stringValue:newId()}}}}
  ]});
}
async function checkKey(s){
  // Read only: a web client never initializes an unknown cloud key, avoiding accidental creation on a different account.
  const key=await get(s,'_key');
  if(!key||canonical(JSON.parse(key.raw))!==canonical({check:'personal-assistant-v1'}))throw Error('Najpierw skonfiguruj synchronizację w natywnej aplikacji lub na komputerze.');
}
export async function connect(project,apiKey,email,password,encryption){
  if(busy)throw Error('Synchronizacja trwa.');
  busy=true;
  try{
    project=project.trim();apiKey=apiKey.trim();
    if(!/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(project)||! /^[A-Za-z0-9_-]{20,100}$/.test(apiKey))throw Error('Sprawdź Project ID i klucz API.');
    const r=await api(keyURL('identitytoolkit.googleapis.com','/v1/accounts:signInWithPassword',apiKey),'POST',{email:email.trim(),password,returnSecureToken:true});
    const uid=r.localId;if(!/^[A-Za-z0-9_-]{1,128}$/.test(uid||''))throw Error('Nieprawidłowy użytkownik.');
    const s={project,uid,apiKey,refresh:r.refreshToken,token:r.idToken,expires:Date.now()+50*60000,cipher:await syncCipher(project,uid,encryption)};
    await checkKey(s);const binding=project+':'+uid;
    await mutate(state=>{if(state.prefs.binding&&state.prefs.binding!==binding)throw Error('Dane są przypisane do innego konta.');state.prefs.binding=binding;});
    await mutate(state=>{
      let d=state.prefs.deviceRegistry;
      if(d?.binding!==binding||!validDeviceId(d.id)){d={binding,id:newId(),name:'PWA',enrolled:false};state.prefs.deviceRegistry=d;}
      s.device={...d};
    });
    session=s;lastHead=null;lastAttempt=0;retry=0;failures=0;
  }finally{busy=false;}
}
export function disconnect(){if(busy)throw Error('Poczekaj na zakończenie synchronizacji.');session=null;lastHead=null;}
async function refresh(s){if(Date.now()<s.expires)return;const r=await api(keyURL('securetoken.googleapis.com','/v1/token',s.apiKey),'POST',{grant_type:'refresh_token',refresh_token:s.refresh},null,true);if(r.user_id!==s.uid)throw Error('Niezgodność konta.');s.refresh=r.refresh_token;s.token=r.id_token;s.expires=Date.now()+50*60000;await checkKey(s);}
async function list(s){
  const out={};let page='';
  do{const params=new URLSearchParams({pageSize:'1000'});if(page)params.set('pageToken',page);
    const r=await call(s,collection(s)+'?'+params);for(const d of r.documents||[]){
      const id=d.name.split('/').pop();if(id==='_key'||id==='_head')continue;
      const raw=await s.cipher.decryptRaw(id,d.fields.cipher.stringValue);await validateDeep(id,JSON.parse(raw));out[id]={raw,version:d.updateTime};
    }page=r.nextPageToken||'';
  }while(page);return out;
}
async function checkRegistry(s,force=false){
  if(!force&&!s.device.enrolled&&Date.now()<(s.registryRetry||0))return false;
  try{
    await registry(s,call,root).heartbeat(s.device.id,s.device.name,s.device.enrolled);
    if(!s.device.enrolled){
      s.device.enrolled=true;
      await mutate(st=>{if(st.prefs.deviceRegistry?.id===s.device.id)st.prefs.deviceRegistry={...s.device};});
    }
    s.registryStatus='Rejestr urządzeń aktywny';s.registryRetry=0;return true;
  }catch(e){
    if(e.status===403&&!s.device.enrolled){s.registryStatus='Zaktualizuj reguły Firestore, aby włączyć listę urządzeń.';s.registryRetry=Date.now()+600000;return false;}
    throw e;
  }
}
async function revoked(s){
  // Clear credentials in memory even if storage cleanup fails. Other tabs still check their own ID.
  session=null;lastHead=null;
  await mutate(st=>{if(st.prefs.deviceRegistry?.id===s.device.id)delete st.prefs.deviceRegistry;});
}
async function deviceAction(action){
  if(!session||busy)throw Error('Połącz się i poczekaj na zakończenie synchronizacji.');
  busy=true;const s=session;
  try{
    await refresh(s);
    if(!await checkRegistry(s,true))throw Error(s.registryStatus);
    return await action(registry(s,call,root),s);
  }catch(e){if(e instanceof DeviceRevoked)await revoked(s);throw e;}finally{busy=false;}
}
export const listDevices=()=>deviceAction(r=>r.list());
export const revokeDevice=id=>deviceAction((r,s)=>r.revoke(id,s.device.id));
export async function renameDevice(name){
  name=name.trim();if(!name||name.length>80)throw Error('Nazwa musi mieć 1–80 znaków.');
  await deviceAction(async(r,s)=>{
    await r.heartbeat(s.device.id,name,true);s.device.name=name;
    await mutate(st=>{if(st.prefs.deviceRegistry?.id===s.device.id)st.prefs.deviceRegistry={...s.device};});
  });
}
export async function sync(force=false,localChange=false){
  if(!session||busy)return null;
  const now=Date.now(),state=await readState();
  if(!shouldPoll({connected:!!session,busy,automatic:state.prefs.autoSync!==false,force,localChange,immediate:state.prefs.syncImmediate!==false,now,lastAttempt,retry,seconds:state.prefs.syncInterval}))return null;
  busy=true;lastAttempt=now;const started=performance.now();let changed=false;
  try{
    const s=session;await refresh(s);await checkRegistry(s,force);const snap=await readState();
    if(snap.prefs.binding!==s.project+':'+s.uid)throw Error('Niezgodność przypisania konta.');
    const head=(await get(s,'_head'))?.raw||'';
    const dirty=(await Promise.all(Object.values(snap.records).map(async r=>included(JSON.parse(r.payload))&&await hashRaw(r.payload)!==(r.base||'')))).some(Boolean);
    const reconcile=force||dirty||lastHead!==head||Object.keys(snap.conflicts).length>0;
    if(reconcile){
      const remote=await list(s);let count=0,deferred=false;
      for(const id of Object.keys({...snap.records,...remote})){
        const l=snap.records[id]?.payload??null,r=remote[id]?.raw??null,base=snap.records[id]?.base||'';
        if(l!==null&&!included(JSON.parse(l)))continue;
        if(l!==null&&r!==null&&!purged(JSON.parse(l))&&!purged(JSON.parse(r))&&JSON.parse(l).kind!==JSON.parse(r).kind)throw Error('Niezgodny typ wpisu. Synchronizacja zatrzymana.');
        const mode=await modeFor(l,r,base,snap.conflicts[id]);
        if(mode==='push'){
          if(count>=100){deferred=true;continue;}
          const raw=l??canonical(PURGED);
          try{await put(s,id,raw,remote[id]?.version);count++;}catch(e){if(e.contention){deferred=true;continue;}throw e;}
          const hash=await hashRaw(raw);
          await mutate(current=>{const row=current.records[id];if((row?.payload??null)===l){if(row?.payload!==raw||current.conflicts[id])changed=true;current.records[id]={payload:raw,base:hash};delete current.conflicts[id];}else if(row&&(row.base||'')===base){row.base=hash;delete current.conflicts[id];deferred=true;}else deferred=true;});
        }else if(mode==='pull'||mode==='same'){
          const raw=r??l;if(raw===null)continue;const hash=await hashRaw(raw);
          if(mode==='same'&&raw===l&&base===hash&&!snap.conflicts[id])continue;
          await mutate(current=>{if((current.records[id]?.payload??null)!==l){deferred=true;return;}if(raw!==l||current.conflicts[id])changed=true;current.records[id]={payload:raw,base:hash};delete current.conflicts[id];});
        }else{
          await mutate(current=>{if((current.records[id]?.payload??null)!==l){deferred=true;return;}const before=current.conflicts[id];const next={local:l,cloud:r,choice:before&&same(before.local,l)&&same(before.cloud,r)?before.choice:''};if(!before||canonical(before)!==canonical(next))changed=true;current.conflicts[id]=next;});
        }
      }lastHead=deferred?null:head;
    }
    const actual=reconcile?await readState():snap;const conflicts=Object.keys(actual.conflicts).length;
    let pending=0;
    if(reconcile){for(const row of Object.values(actual.records)){if(included(JSON.parse(row.payload))&&await hashRaw(row.payload)!==(row.base||''))pending++;}}
    failures=0;retry=0;lastSuccess=Date.now();
    lastOutcome=conflicts?'konflikty':pending?'oczekujące':'ok';
    return {message:conflicts?'Konflikty: '+conflicts:pending?'Oczekujące rekordy: '+pending:'Zsynchronizowano',changed};
  }catch(e){if(e instanceof DeviceRevoked&&session){lastOutcome='odłączono';await revoked(session);throw e;}lastOutcome=e.status?'błąd Firebase ('+Number(e.status)+')':'błąd połączenia lub danych';lastHead=null;failures++;retry=Date.now()+((e.status===429||e.reason==='RESOURCE_EXHAUSTED')?300000:[15,30,60,120,300][Math.min(4,failures-1)]*1000);if(e.status===401&&session)session.expires=0;throw e;}
  finally{lastDuration=Math.round(performance.now()-started);lastChanged=changed;busy=false;}
}
