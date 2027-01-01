import test from 'node:test';
import assert from 'node:assert/strict';
import {interval,intervalLabel,shouldPoll,WIDGETS,selectWidgets} from '../pwa/runtime-policy.mjs';
test('valid interval and compatibility defaults',()=>{
  assert.equal(interval(300),300);assert.equal(interval('30'),30);assert.equal(interval(17),30);
  assert.equal(intervalLabel(900),'Co 15 min');
  assert.equal(intervalLabel(15),'Co 15 s');
});
test('automatic polling respects interval, retry, local changes and manual sync',()=>{
  const base={connected:true,busy:false,automatic:true,force:false,localChange:false,immediate:true,now:100000,lastAttempt:90000,retry:0,seconds:30};
  const can=(delta={})=>shouldPoll({...base,...delta});
  assert.equal(can(),false);
  assert.equal(can({localChange:true}),true);
  assert.equal(can({localChange:true,immediate:false}),false);
  assert.equal(can({localChange:true,retry:100001}),false);
  assert.equal(can({automatic:false,localChange:true}),false);
  assert.equal(can({automatic:false,force:true}),true);
  assert.equal(can({connected:false,force:true}),false);
  assert.equal(can({busy:true,force:true}),false);
  assert.equal(can({lastAttempt:70000}),true);
  assert.equal(can({lastAttempt:110000}),true);
});
test('widget selection preserves explicit empty and removes duplicates/unknown',()=>{
  assert.deepEqual(selectWidgets(null),Object.keys(WIDGETS));
  assert.deepEqual(selectWidgets([]),[]);
  assert.deepEqual(selectWidgets(['today','tasks','unknown','tasks']),['tasks','today']);
});
