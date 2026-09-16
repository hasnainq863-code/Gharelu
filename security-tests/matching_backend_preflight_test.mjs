import assert from 'node:assert/strict';
import {test} from 'node:test';
import {validateMatchingInventory} from '../scripts/check_matching_backend.mjs';
const inventory=[{name:'instant-worker-matching',status:'ACTIVE',verify_jwt:true},{name:'maintain-instant-matches',status:'ACTIVE',verify_jwt:false},{name:'sync-worker-discovery-authorization',status:'ACTIVE',verify_jwt:true}];
test('missing matcher blocks release',()=>assert.throws(()=>validateMatchingInventory(inventory.slice(1))));
test('missing maintainer blocks release',()=>assert.throws(()=>validateMatchingInventory(inventory.filter(x=>x.name!=='maintain-instant-matches'))));
test('public customer matcher blocks release',()=>assert.throws(()=>validateMatchingInventory(inventory.map(x=>({...x,verify_jwt:false})))));
test('complete protected inventory passes',()=>assert.doesNotThrow(()=>validateMatchingInventory(inventory)));
