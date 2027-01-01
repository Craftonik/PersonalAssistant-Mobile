import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import {canonical,hashRaw,hashValue,syncCipher,modeFor,record,shiftData,validateDeep} from '../pwa/protocol.mjs';
import {makeBackup,readBackup,initial} from '../pwa/storage.mjs';
const vector=JSON.parse(await fs.readFile(new URL('../test/desktop_vector.json',import.meta.url),'utf8'));
test('Windows vector: canonical JSON, SHA256, PBKDF2/AES-GCM',async()=>{
 assert.equal(canonical(vector.value),vector.canonical);
 assert.equal(await hashRaw(vector.canonical),vector.digest);
 const c=await syncCipher(vector.project,vector.uid,vector.password);
 assert.equal(await c.encryptRaw(vector.key,vector.canonical,600000,new Uint8Array(vector.nonce)),vector.cipher);
 assert.equal(await c.decryptRaw(vector.key,vector.cipher),vector.canonical);
 await assert.rejects(c.decryptRaw('wrong-id',vector.cipher));
});
test('optimistic sync modes and numeric spelling',async()=>{
 const base=vector.canonical,hash=await hashRaw(base);
 const local=canonical({...vector.value,data:{...vector.value.data,body:'phone'}});
 const cloud=canonical({...vector.value,data:{...vector.value.data,body:'desktop'}});
 assert.equal(await modeFor(local,base,hash),'push');
 assert.equal(await modeFor(base,cloud,hash),'pull');
 assert.equal(await modeFor(local,cloud,hash),'conflict');
 assert.equal(await modeFor(local,cloud,hash,{local,cloud,choice:'cloud'}),'pull');
 assert.equal(await modeFor(base,null,hash),'push');
 assert.equal(await modeFor('{"x":12}','{"x":12.0}',''),'same');
 assert.equal(await modeFor(null,cloud,''),'pull');
});
test('shift validation including overnight and derived key',async()=>{
 const data=shiftData('2027-01-01','Praca','22:00','06:00',true,15,'');
 assert.equal(data.minutes,480);assert.equal(data.end,'2027-01-02 06:00');
 const id=await hashValue(['work_shift','2027-01-01']);
 await validateDeep(id,record('work_shift',data));
 await assert.rejects(validateDeep(vector.key,record('work_shift',data)));
});
test('encrypted mobile-compatible record backup roundtrip',async()=>{
 const s=initial();s.records[vector.key]={payload:vector.canonical,base:vector.digest};s.prefs.binding='test-project:sampleUser';
 const encrypted=await makeBackup(s,vector.password);assert.ok(!encrypted.includes(vector.value.data.title));
 const restored=await readBackup(new Blob([encrypted]),vector.password);
 assert.deepEqual(restored.records,s.records);assert.equal(restored.binding,s.prefs.binding);
 await assert.rejects(readBackup(new Blob([encrypted]),'wrong-password-1234'));
});
