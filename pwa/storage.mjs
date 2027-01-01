import {canonical,cipher,from64,to64,validateDeep,keyOk} from './protocol.mjs';
let db;
export function initial(){return {records:{},conflicts:{},photos:{},prefs:{modules:null,favorites:[],theme:'system',privacy:false,pin:null,autoSync:true,syncInterval:30,syncImmediate:true,widgetPrivate:true,widgetRows:4,widgetKinds:null,dashboardWidgets:false,binding:null}};}
export async function openDB(){
  if(db)return;
  db=await new Promise((resolve,reject)=>{const r=indexedDB.open('personal-assistant-pwa-v1',1);r.onupgradeneeded=()=>r.result.createObjectStore('state');r.onerror=()=>reject(r.error);r.onsuccess=()=>resolve(r.result);});
}
export async function readState(){
  await openDB();return new Promise((resolve,reject)=>{const r=db.transaction('state').objectStore('state').get('main');r.onsuccess=()=>resolve(r.result||initial());r.onerror=()=>reject(r.error);});
}
// Every change is a single read-write transaction. No stale full-state overwrites across tabs.
export async function mutate(fn){
  await openDB();return new Promise((resolve,reject)=>{
    const tx=db.transaction('state','readwrite'), store=tx.objectStore('state'), req=store.get('main');let result;
    req.onsuccess=()=>{try{const state=req.result||initial();result=fn(state);store.put(state,'main');}catch(e){reject(e);tx.abort();}};
    tx.oncomplete=()=>resolve(result);tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error||Error('Zmiana anulowana.'));
  });
}
const backupLimit=25*1024*1024;
export async function makeBackup(state,password){
  const payload={v:2,binding:state.prefs.binding?JSON.stringify(state.prefs.binding):null,records:Object.entries(state.records).map(([id,row])=>({id,payload:row.payload,base:row.base||''})),photos:[],scans:[]};
  let total=0;
  for(const [id,p] of Object.entries(state.photos)){total+=p.blob.size;if(total>16*1024*1024)throw Error('Załączniki przekraczają limit 16 MB.');payload.photos.push({id,record_id:p.record_id,bytes:to64(new Uint8Array(await p.blob.arrayBuffer()))});}
  const salt=crypto.getRandomValues(new Uint8Array(32));const c=await cipher('personal-assistant-backup-v1',password,salt);
  return JSON.stringify({format:'PA-mobile-1',salt:to64(salt),cipher:await c.encryptRaw('backup',canonical(payload),backupLimit)});
}
export async function readBackup(file,password){
  if(file.size>36*1024*1024)throw Error('Kopia jest zbyt duża.');
  const env=JSON.parse(await file.text());if(env.format!=='PA-mobile-1')throw Error('Nieznany format kopii.');
  const salt=from64(env.salt);if(salt.length!==32)throw Error('Nieprawidłowa kopia.');
  const c=await cipher('personal-assistant-backup-v1',password,salt), value=JSON.parse(await c.decryptRaw('backup',env.cipher,backupLimit));
  if(![1,2].includes(value.v)||!Array.isArray(value.records)||value.scans?.length)throw Error('Ta kopia zawiera skany lub nieobsługiwane dane. Użyj natywnej aplikacji, aby nie utracić dokumentów.');
  const records={},photos={};
  for(const row of value.records){if(!keyOk(row.id)||records[row.id]||typeof row.payload!=='string'||typeof row.base!=='string'||!/^(?:[a-f0-9]{64})?$/.test(row.base))throw Error('Uszkodzona kopia.');await validateDeep(row.id,JSON.parse(row.payload),true);records[row.id]={payload:row.payload,base:row.base};}
  let total=0;
  for(const p of value.photos||[]){if(!/^[a-f0-9]{32}$/.test(p.id)||!records[p.record_id]||photos[p.id])throw Error('Niezgodny załącznik.');const data=from64(p.bytes);total+=data.length;if(total>16*1024*1024||data[0]!==255||data[1]!==216)throw Error('Niezgodny format lub rozmiar zdjęć.');photos[p.id]={record_id:p.record_id,blob:new Blob([data],{type:'image/jpeg'})};}
  let binding=null;if(value.binding!=null){binding=JSON.parse(value.binding);if(typeof binding!=='string'||!/^[a-z][a-z0-9-]+:[A-Za-z0-9_-]+$/.test(binding))throw Error('Nieprawidłowe przypisanie konta.');}
  return {records,photos,binding};
}
export async function pinHash(pin,salt){const key=await crypto.subtle.importKey('raw',new TextEncoder().encode(pin),'PBKDF2',false,['deriveBits']);return to64(new Uint8Array(await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt,iterations:250000},key,256)));}
