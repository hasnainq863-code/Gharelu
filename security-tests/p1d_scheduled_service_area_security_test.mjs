import assert from 'node:assert/strict';
import fs from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, collection, query, where, or, and, serverTimestamp, Timestamp } from 'firebase/firestore';
const env = await initializeTestEnvironment({projectId:'demo-servly-p1d',firestore:{host:'127.0.0.1',port:8080,rules:fs.readFileSync(process.env.P1D_RULES_PATH || 'firestore.rules.proposed','utf8')}});
let passed=0, failed=0;
async function check(name,fn){try{await fn();passed++;console.log('PASS '+name);}catch(e){failed++;console.error('FAIL '+name+': '+e.message);}}
const worker=(city)=>({role:'worker',accountStatus:'active',workerProfileComplete:true,verificationStatus:'approved',...(city===undefined?{}:{city})});
const request=(id,city,extra={})=>({bookingId:id,serviceId:'plumber',serviceName:'Plumber',bookingType:'scheduled',status:'searching',scheduledAt:Timestamp.fromMillis(Date.now()+86400000),description:'Repair',customerTradeOffer:500,tradeRequestType:'repair',createdAt:serverTimestamp(),updatedAt:serverTimestamp(),...(city===undefined?{}:{serviceCity:city}),...extra});
const db=(uid)=>env.authenticatedContext(uid).firestore();
try{
 await env.clearFirestore();
 await env.withSecurityRulesDisabled(async c=>{
  await setDoc(doc(c.firestore(),'users','customer'),{role:'customer',accountStatus:'active'});
  for(const [id,city] of Object.entries({isb:'Islamabad',capital:'Islamabad Capital',territory:'Islamabad Capital Territory',lower:'islamabad',rwp:'Rawalpindi',rlower:'rawalpindi',missing:undefined,unsupported:'Lahore'})) await setDoc(doc(c.firestore(),'users',id),worker(city));
  for(const city of ['islamabad','rawalpindi']) await setDoc(doc(c.firestore(),'job_requests',city),request(city,city));
 });
 for(const [name,city,instant,ok] of [['Islamabad creation','islamabad',false,true],['Rawalpindi creation','rawalpindi',false,true],['missing city',undefined,false,false],['invalid city','Lahore',false,false],['Instant without city',undefined,true,true],['Instant with city','islamabad',true,false]]){
  await check(name,async()=>{
   const data=request(name,city,instant?{bookingType:'instant',scheduledAt:null}:{});
   await env.withSecurityRulesDisabled(async c=>{const privateData={...data,customerId:'customer'};delete privateData.serviceCity;await setDoc(doc(c.firestore(),'bookings',name),privateData);});
   await (ok?assertSucceeds:assertFails)(setDoc(doc(db('customer'),'job_requests',name),data));
  });
 }
 for(const [uid,city,ok] of [['isb','islamabad',true],['capital','islamabad',true],['territory','islamabad',true],['lower','islamabad',true],['rwp','islamabad',false],['isb','rawalpindi',false],['rwp','rawalpindi',true],['rlower','rawalpindi',true],['missing','islamabad',false],['unsupported','islamabad',false]]) await check(uid+' reads '+city,()=> (ok?assertSucceeds:assertFails)(getDoc(doc(db(uid),'job_requests',city))));
 for(const field of ['latitude','longitude','completeAddress','detectedAddress','phone','customerPhone','contact','landmark']) await check('privacy rejects '+field,async()=>{
 const id='privacy-'+field, data=request(id,'islamabad');
 await env.withSecurityRulesDisabled(async c=>{const privateData={...data,customerId:'customer'};delete privateData.serviceCity;await setDoc(doc(c.firestore(),'bookings',id),privateData);});
 await assertFails(setDoc(doc(db('customer'),'job_requests',id),{...data,[field]:'private'}));
 await assertSucceeds(setDoc(doc(db('customer'),'job_requests',id),data));
 });
 for(const serviceId of ['cook','driver']) {
  await env.withSecurityRulesDisabled(c=>setDoc(doc(c.firestore(),'job_requests',serviceId),request(serviceId,'islamabad',{serviceId,targetWorkerId:'isb'})));
  await check(serviceId+' target allowed',()=>assertSucceeds(getDoc(doc(db('isb'),'job_requests',serviceId))));
  await check(serviceId+' non-target denied',()=>assertFails(getDoc(doc(db('capital'),'job_requests',serviceId))));
  await check(serviceId+' wrong city denied',()=>assertFails(getDoc(doc(db('rwp'),'job_requests',serviceId))));
 }
 for(const serviceId of ['cook','driver']) await env.withSecurityRulesDisabled(c=>setDoc(doc(c.firestore(),'job_requests',serviceId+'-public'),request(serviceId+'-public','islamabad',{serviceId,targetWorkerId:null})));
 await check('unconstrained target list denied',()=>assertFails(getDocs(query(collection(db('capital'),'job_requests'),where('status','==','searching'),where('bookingType','==','scheduled'),where('serviceCity','==','islamabad')))));
 await check('Instant broad list denied',()=>assertFails(getDocs(query(collection(db('isb'),'job_requests'),where('status','==','searching'),where('bookingType','==','instant')))));
 await check('Scheduled city omission denied',()=>assertFails(getDocs(query(collection(db('isb'),'job_requests'),where('status','==','searching'),where('bookingType','==','scheduled')))));
 await check('Scheduled wrong city query denied',()=>assertFails(getDocs(query(collection(db('rwp'),'job_requests'),where('status','==','searching'),where('bookingType','==','scheduled'),where('serviceCity','==','islamabad')))));
 for(const uid of ['isb','capital','rwp']) await check(uid+' Flutter Scheduled query',async()=>{const city=uid!=='rwp'?'islamabad':'rawalpindi';const result=await assertSucceeds(getDocs(query(collection(db(uid),'job_requests'),and(where('status','==','searching'),where('bookingType','==','scheduled'),where('serviceCity','==',city),or(where('serviceId','in',['plumber','electrician','cleaner']),where('targetWorkerId','==',null),where('targetWorkerId','==',uid))))));assert.ok(result.docs.some(d=>d.id===city),'query must return same-city request');if(city==='islamabad') assert.ok(result.docs.some(d=>d.id==='cook-public') && result.docs.some(d=>d.id==='driver-public'),'untargeted cook/driver remain visible');assert.ok(result.docs.every(d=>!d.data().targetWorkerId || d.data().targetWorkerId===uid),'query must exclude other workers targeted requests');});
}finally{await env.cleanup();}
console.log(`P1-D emulator: ${passed} passed, ${failed} failed`);process.exitCode=failed?1:0;