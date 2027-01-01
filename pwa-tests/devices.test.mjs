import test from 'node:test';
import assert from 'node:assert/strict';
import {webcrypto} from 'node:crypto';
import {readFile} from 'node:fs/promises';
globalThis.crypto??=webcrypto;
import {syncCipher,canonical} from '../pwa/protocol.mjs';
import {registry,deviceKey,DeviceRevoked,validateDevice} from '../pwa/device-registry.mjs';
const vector=JSON.parse(await readFile(new URL('./device-vector.json',import.meta.url)));
test('registry ciphertext interoperates with Windows V1 encryption and distinct AAD',async()=>{
  const c=await syncCipher(vector.project,vector.uid,vector.password);
  assert.deepEqual(JSON.parse(await c.decryptRaw(deviceKey(vector.id),vector.cipher,4096)),vector.payload);
  await assert.rejects(c.decryptRaw(vector.id,vector.cipher,4096));
  assert.equal(await c.encryptRaw(deviceKey(vector.id),canonical(vector.payload),4096,new Uint8Array(12).map((_,i)=>i)),vector.cipher);
});
test('registration, five-minute write throttling, rename and remote unlink',async()=>{
  const cipher=await syncCipher(vector.project,vector.uid,vector.password);
  const docs=new Map();let writes=0,rev=0;
  const root=()=> 'projects/mock/databases/(default)/documents';
  const session={uid:'test-user',cipher};
  const err=(status,contention=false)=>Object.assign(new Error('mock'),{status,contention});
  const call=async(s,path,method='GET',body=null)=>{
    if(path.endsWith(':commit')){
      const w=body.writes[0],id=w.update.name.split('/').pop(),old=docs.get(id);
      if(w.currentDocument.exists===false&&old||w.currentDocument.updateTime&&old?.updateTime!==w.currentDocument.updateTime)throw err(409,true);
      if(old?.fields.revoked.booleanValue)throw err(403);
      docs.set(id,{...w.update,updateTime:'v'+(++rev)});writes++;return {};
    }
    if(path.includes('?'))return {documents:[...docs.values()]};
    const d=docs.get(path.split('/').pop());if(!d)throw err(404);return d;
  };
  const r=registry(session,call,root),id=vector.id,other='00000000000000000000000000000001';
  await r.heartbeat(id,'Telefon',false);assert.equal(writes,1);
  await r.heartbeat(id,'Telefon',true);assert.equal(writes,1);
  await r.heartbeat(id,'iPhone prywatny',true);assert.equal(writes,2);
  assert.equal((await r.list())[0].name,'iPhone prywatny');
  await assert.rejects(r.revoke(id,id));
  const last=(await r.get(id)).last_seen;
  await r.revoke(id,other);assert.equal((await r.get(id)).revoked,true);assert.equal((await r.get(id)).last_seen,last);
  await assert.rejects(r.heartbeat(id,'iPhone prywatny',true),DeviceRevoked);
  await assert.rejects(r.heartbeat(other,'Brak',true),DeviceRevoked);
  assert.equal(writes,3);assert.ok(docs.get(id).fields.cipher.stringValue);
});
test('malformed device metadata rejected',()=>{
  assert.throws(()=>validateDevice('bad',vector.payload,false,'v1'));
  assert.throws(()=>validateDevice(vector.id,{...vector.payload,name:''},false,'v1'));
  assert.throws(()=>validateDevice(vector.id,{...vector.payload,last_seen:'invalid'},false,'v1'));
});
