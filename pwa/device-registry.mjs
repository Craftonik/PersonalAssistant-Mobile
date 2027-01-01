import {canonical} from './protocol.mjs';
export const DEVICE_VERSION='0.7.0';
export const deviceKey=id=>'device-v1:'+id;
export const validDeviceId=id=>typeof id==='string'&&/^[0-9a-f]{32}$/.test(id);
export class DeviceRevoked extends Error{constructor(){super('To urządzenie zostało odłączone. Zaloguj się ponownie, aby je zarejestrować.');}}
export function validateDevice(id,p,revoked,revision){
  if(!validDeviceId(id)||!p||Object.keys(p).length!==5||p.v!==1||typeof p.name!=='string'||!p.name.trim()||p.name.length>80||!['Android','iPhone','Windows','PWA','Flutter'].includes(p.platform)||typeof p.version!=='string'||p.version.length>30||typeof p.last_seen!=='string'||!Number.isFinite(Date.parse(p.last_seen))||typeof revoked!=='boolean'||typeof revision!=='string'||!revision)throw Error('Nieprawidłowy wpis urządzenia.');
  return {...p,id,revoked,revision};
}
export function registry(s,call,root){
  const collection=root(s)+'/users/'+s.uid+'/devices';
  async function decode(doc){
    const id=doc.name.split('/').pop();
    if(!validDeviceId(id))throw Error('Nieprawidłowy identyfikator urządzenia.');
    return validateDevice(id,JSON.parse(await s.cipher.decryptRaw(deviceKey(id),doc.fields.cipher.stringValue,4096)),doc.fields.revoked.booleanValue,doc.updateTime);
  }
  async function get(id){
    if(!validDeviceId(id))throw Error('Nieprawidłowy identyfikator urządzenia.');
    try{return await decode(await call(s,collection+'/'+id));}catch(e){if(e.status===404)return null;throw e;}
  }
  async function put(id,p,revoked,revision){
    validateDevice(id,p,revoked,revision||'new');
    const cipher=await s.cipher.encryptRaw(deviceKey(id),canonical(p),4096);
    await call(s,root(s)+':commit','POST',{writes:[{update:{name:collection+'/'+id,fields:{cipher:{stringValue:cipher},revoked:{booleanValue:revoked}}},currentDocument:revision?{updateTime:revision}:{exists:false}}]});
  }
  async function heartbeat(id,name,enrolled){
    const old=await get(id);
    if(old?.revoked||!old&&enrolled)throw new DeviceRevoked();
    const now=Date.now(),age=old?now-Date.parse(old.last_seen):Infinity;
    if(old&&old.name===name&&old.version===DEVICE_VERSION&&age>=0&&age<300000)return;
    const payload={v:1,name,platform:'PWA',version:DEVICE_VERSION,last_seen:new Date(now).toISOString()};
    try{await put(id,payload,false,old?.revision);}
    catch(e){if(!e.contention&&e.status!==403)throw e;const current=await get(id);if(current?.revoked||!current&&enrolled)throw new DeviceRevoked();if(!current||current.name!==name)throw e;}
  }
  async function list(){
    const out=[];let page='';
    do{
      const params=new URLSearchParams({pageSize:'100'});if(page)params.set('pageToken',page);
      const r=await call(s,collection+'?'+params);for(const d of r.documents||[]){out.push(await decode(d));if(out.length>1000)throw Error('Za dużo urządzeń.');}page=r.nextPageToken||'';
    }while(page);
    return out.sort((a,b)=>Date.parse(b.last_seen)-Date.parse(a.last_seen));
  }
  async function revoke(id,own){
    if(id===own)throw Error('Odłącz bieżące urządzenie w ustawieniach.');
    const d=await get(id);if(!d)throw Error('Urządzenie już niedostępne.');if(d.revoked)return;
    const {v,name,platform,version,last_seen}=d;
    await put(id,{v,name,platform,version,last_seen},true,d.revision);
  }
  return {get,heartbeat,list,revoke};
}
