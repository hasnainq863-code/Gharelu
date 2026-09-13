import assert from 'node:assert/strict';
import { AdminMutationService } from '../supabase/functions/admin-management/operations.mjs';

const manager={uid:'manager',isAdmin:true,accountStatus:'active',adminRole:'superAdmin'};
const users=new Map([
 ['a',{uid:'a',isAdmin:false,accountStatus:'active'}],
 ['b',{uid:'b',isAdmin:true,accountStatus:'active',adminRole:'admin'}],
 ['s',{uid:'s',isAdmin:true,accountStatus:'active',adminRole:'superAdmin'}],
 ['r',{uid:'r',isAdmin:true,accountStatus:'active',adminRole:'rootSuperAdmin'}],
]);
const calls=[];
const d={now:()=>0,tickets:{consume:async(...v)=>calls.push(['ticket',...v])},auth:{revoke:async u=>calls.push(['revoke',u]),updatePassword:async u=>calls.push(['password',u]),disable:async u=>calls.push(['disable',u]),revokeOthers:async u=>calls.push(['others',u])},authority:{getUser:async u=>users.get(u),commitRole:async v=>calls.push(['role',v]),commitPasswordReset:async v=>calls.push(['reset',v]),completeTemporaryPassword:async u=>calls.push(['complete',u])}};
const service=new AdminMutationService(d);
assert.equal((await service.grantRole({actor:manager,targetUid:'a',role:'admin',ticket:'t'})).role,'admin');
assert.equal((await service.changeRole({actor:manager,targetUid:'b',role:'superAdmin',ticket:'t'})).role,'superAdmin');
assert.equal((await service.changeRole({actor:manager,targetUid:'s',role:'admin',ticket:'t'})).role,'admin');
assert.equal((await service.removeRole({actor:manager,targetUid:'b',ticket:'t'})).isAdmin,false);
assert.equal((await service.resetPassword({actor:manager,targetUid:'b',password:'temporary-pass',ticket:'t'})).mustChangePassword,true);
await assert.rejects(()=>service.removeRole({actor:manager,targetUid:'r',ticket:'t'}),/root-protected/);
const temporary={uid:'b',isAdmin:true,accountStatus:'active',adminRole:'admin',mustChangePassword:true,temporaryPasswordExpiresAt:new Date(86400000).toISOString()};
assert.equal((await service.completeTemporaryPassword({actor:temporary,password:'new-password'})).mustChangePassword,false);
await assert.rejects(()=>service.completeTemporaryPassword({actor:{...temporary,temporaryPasswordExpiresAt:new Date(0).toISOString()},password:'new-password'}),/expired/);
assert.equal(JSON.stringify(calls).includes('temporary-pass'),false);
assert.ok(calls.some(([name])=>name==='revoke'));
console.log('ADMIN MANAGEMENT OPERATIONS TEST: PASSED');
