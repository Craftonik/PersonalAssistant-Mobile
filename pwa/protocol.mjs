// Portable v1 protocol, compatible with the desktop/mobile cryptographic vector.
// Preserve actual decrypted JSON bytes for optimistic base hashes, including 12.0 vs 12.
export const KINDS = new Set(['event','reminder','task','note','contact','shopping','favorite','journal','payment','budget','budget_plan','budget_goal','study','vehicle','travel','work_shift']);
export const MAX_BYTES = 600000;
export const PURGED = {v:1,purged:true};
const encoder = new TextEncoder(), decoder = new TextDecoder('utf-8',{fatal:true});
const bytes = value => encoder.encode(value);
export const keyOk = id => typeof id === 'string' && /^(?:[a-f0-9]{32}|[a-f0-9]{64})$/.test(id);
export const purged = value => value?.v===1 && value.purged===true && Object.keys(value).length===2;
export function canonical(value) {
  if(value===null) return 'null';
  if(Array.isArray(value)) return '['+value.map(canonical).join(',')+']';
  if(typeof value==='object') return '{'+Object.keys(value).sort().map(k=>JSON.stringify(k)+':'+canonical(value[k])).join(',')+'}';
  if(typeof value==='number'&&!Number.isFinite(value)) throw Error('Nieprawidłowa liczba.');
  if(!['number','string','boolean'].includes(typeof value)) throw Error('Nieprawidłowa wartość.');
  return JSON.stringify(value);
}
export const hex = a=>Array.from(new Uint8Array(a),b=>b.toString(16).padStart(2,'0')).join('');
export const newId = ()=>hex(crypto.getRandomValues(new Uint8Array(16)));
export const hashRaw = async raw => raw==null?'':hex(await crypto.subtle.digest('SHA-256',bytes(raw)));
export const hashValue = value=>value==null?'':hashRaw(canonical(value));
export const same = (a,b)=>a===b || (a!=null&&b!=null&&canonical(JSON.parse(a))===canonical(JSON.parse(b)));
const web = s=>typeof s==='string' && /^https?:\/\//i.test(s);
export function included(v) {
  if(purged(v))return true;
  const d=v.data;
  if((['note','journal'].includes(v.kind))&&/<img\b/i.test(d.body_html||''))return false;
  if(v.kind==='favorite'&&!web(d.target))return false;
  if(['study','travel'].includes(v.kind)&&d.target&&!web(d.target))return false;
  return bytes(canonical(v)).length<=MAX_BYTES;
}
const isObject = x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
export function validate(id,v,{local=false}={}) {
  if(!keyOk(id)||!isObject(v)||v.v!==1)throw Error('Nieprawidłowy identyfikator lub wersja wpisu.');
  if(purged(v))return;
  if(Object.keys(v).length!==5||!KINDS.has(v.kind)||typeof v.deleted!=='boolean'||!isObject(v.data)||!isObject(v.refs)||typeof v.data.title!=='string')throw Error('Niezgodny wpis.');
  const reserved=new Set(['id','kind','sync_uid','_sync_refs','plan_id','legacy_id','birthday_contact']);
  if(Object.keys(v.data).some(k=>reserved.has(k))||Object.entries(v.refs).some(([k,r])=>!['plan_id','legacy_id','birthday_contact'].includes(k)||!keyOk(r)))throw Error('Niezgodne powiązania.');
  if(!local&&!included(v))throw Error('Wpis wyłączony z synchronizacji.');
}
export const record=(kind,data,old)=>({v:1,kind,deleted:false,data,refs:old?.refs||{}});
function to64(a,url=false){let s='';for(let i=0;i<a.length;i+=8192)s+=String.fromCharCode(...a.subarray(i,i+8192));let out=btoa(s);return url?out.replace(/\+/g,'-').replace(/\//g,'_'):out;}
function from64(s){if(typeof s!=='string'||!/^[A-Za-z0-9+/_-]*={0,2}$/.test(s))throw Error('Nieprawidłowe kodowanie.');return Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0));}
export {to64,from64};
export async function cipher(context,password,salt) {
  if([...password].length<12)throw Error('Hasło szyfrowania musi mieć minimum 12 znaków.');
  const material=await crypto.subtle.importKey('raw',bytes(password),'PBKDF2',false,['deriveKey']);
  const key=await crypto.subtle.deriveKey({name:'PBKDF2',hash:'SHA-256',salt,iterations:600000},material,{name:'AES-GCM',length:256},false,['encrypt','decrypt']);
  return {
    async encryptRaw(id,raw,limit=MAX_BYTES,nonce=crypto.getRandomValues(new Uint8Array(12))){
      const data=bytes(raw);if(data.length>limit)throw Error('Dane przekraczają limit.');
      const enc=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv:nonce,additionalData:bytes(context+':'+id)},key,data));
      const out=new Uint8Array(12+enc.length);out.set(nonce);out.set(enc,12);return to64(out,true);
    },
    async decryptRaw(id,value,limit=MAX_BYTES){
      try{const b=from64(value);if(b.length<28||b.length>limit+28)throw Error('Rozmiar.');
        return decoder.decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:b.subarray(0,12),additionalData:bytes(context+':'+id)},key,b.subarray(12)));
      }catch{throw Error('Nie można odszyfrować danych. Sprawdź hasło.');}
    }
  };
}
export async function syncCipher(project,uid,password){const context='personal-assistant-sync-v1:'+project+':'+uid;return cipher(context,password,new Uint8Array(await crypto.subtle.digest('SHA-256',bytes(context))));}
export async function modeFor(localRaw,remoteRaw,base,conflict){
  if(same(localRaw,remoteRaw))return 'same';
  if(conflict&&same(localRaw,conflict.local)&&same(remoteRaw,conflict.cloud)&&['local','cloud'].includes(conflict.choice))return conflict.choice==='local'?'push':'pull';
  const l=await hashRaw(localRaw),r=await hashRaw(remoteRaw);
  if(remoteRaw===null&&localRaw!==null&&base)return 'push';
  if(l===base)return 'pull';
  if(r===base)return 'push';
  return 'conflict';
}
const pad=x=>String(x).padStart(2,'0');
export const day=d=>d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate());
export const stamp=d=>day(d)+' '+pad(d.getHours())+':'+pad(d.getMinutes());
export function parseDate(s){if(typeof s!=='string'||!/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/.test(s))return null;const d=new Date(s.replace(' ','T'));return Number.isFinite(+d)&&stamp(d)===s?d:null;}
export function shiftData(dayValue,type,start,finish,alert,lead,body){
  if(!parseDate(dayValue+' 00:00')||!['Praca','Wolne','Urlop','L4'].includes(type))throw Error('Niepoprawny grafik.');
  if(type!=='Praca')return {title:type,work_day:dayValue,date:dayValue+' 00:00',category:'Grafik pracy',shift_type:type,start:'',finish:'',minutes:0,alert:false,lead:0,body};
  const a=parseDate(dayValue+' '+start),b=parseDate(dayValue+' '+finish);
  if(!a||!b||start===finish)throw Error('Wprowadź różne godziny rozpoczęcia i zakończenia.');
  const am=a.getHours()*60+a.getMinutes(),bm=b.getHours()*60+b.getMinutes();
  const end=new Date(b);if(bm<am)end.setDate(end.getDate()+1);
  return {title:'Praca '+start+'–'+finish,work_day:dayValue,date:dayValue+' '+start,end:day(end)+' '+finish,category:'Grafik pracy',shift_type:type,start,finish,minutes:(bm-am+1440)%1440,alert,lead,body};
}
export async function validateDeep(id,v,local=false){validate(id,v,{local});if(v.kind==='work_shift'){
  const d=v.data;if(id!==await hashValue(['work_shift',d.work_day]))throw Error('Niezgodny identyfikator grafiku.');
  const expected=shiftData(d.work_day,d.shift_type,d.start,d.finish,d.alert===true,d.lead??0,d.body??'');
  for(const [k,val] of Object.entries(expected))if(d[k]!==val)throw Error('Niezgodny format grafiku.');
}}
