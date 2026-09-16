import fs from 'node:fs';
import path from 'node:path';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,setDoc,serverTimestamp} from 'firebase/firestore';
const report=fs.readFileSync('.regular-requirement-report-path','utf8').trim();
const rulesPath=process.env.REGULAR_RULES_FILE || path.join(report,'staging-before.rules');
const env=await initializeTestEnvironment({projectId:'demo-regular-requirement',firestore:{host:'127.0.0.1',port:8080,rules:fs.readFileSync(rulesPath,'utf8')}});
const cookResponsibilities=['Prepare agreed meals','Food preparation','Roti / paratha where required','Basic organization of the cooking area','Basic cleanup of utensils and surfaces used while cooking'];
const driverResponsibilities=['Safe driving of the customer vehicle','Pickup and drop according to the agreed requirement','Reasonable waiting during agreed duty','Basic visual vehicle checks before driving','Basic driving-area cleanliness','Following agreed routes and driving tasks'];
const prices={partTime:[2000,3200,4500,6000,7500,9000],fullTime:[2500,4000,6000,8000,10000,12000]};
const durations=['oneDay','twoDays','threeDays','fourDays','fiveDays','sixDays','oneWeek'];
let failures=0,passed=0;
async function check(label,fn){try{await fn();passed++;console.log('PASS '+label);}catch(e){failures++;console.error('FAIL '+label+': '+e.message.slice(0,350));}}
function payload(service,id,arrangement,duration,days,budget){
 const common={id,customerId:'regular-customer',customerName:'Regular Customer',duration,arrangement,workingDays:days,startDate:new Date(Date.now()+86400000),customerBudget:budget,status:'open',selectedWorkerId:null,agreedAmount:null,createdAt:serverTimestamp(),updatedAt:serverTimestamp()};
 return service==='cook'?{...common,serviceId:'cook',serviceName:'Cook',requestKind:'cookHire',peopleCount:1,preferredSkills:[],targetWorkerId:null,ingredientsProvidedByCustomer:true,responsibilities:cookResponsibilities,notes:null}:{...common,dutyStartMinutes:480,dutyEndMinutes:1020,vehicleType:'sedan',transmission:'automatic',preferredCapabilities:['local'],customerProvidesVehicle:true,responsibilities:driverResponsibilities,notes:''};
}
try{
 await env.withSecurityRulesDisabled(async c=>setDoc(doc(c.firestore(),'users','regular-customer'),{uid:'regular-customer',role:'customer',accountStatus:'active',fullName:'Regular Customer',isAdmin:false}));
 const db=env.authenticatedContext('regular-customer').firestore();
 for(const service of ['cook','driver'])for(const [arrangement,table] of Object.entries(prices))for(let i=0;i<durations.length;i++){
  const count=Math.min(i+1,6),duration=durations[i],id=`${service}-${arrangement}-${duration}`;
  const days=count===2?[5,7]:Array.from({length:count},(_,i)=>i+1);
  const data=payload(service,id,arrangement,duration,days,table[count-1]);
  await check(id,()=>assertSucceeds(setDoc(doc(db,service+'_hire_requests',id),data)));
  if(process.env.REGULAR_STRICT==='1'){
   for(const [suffix,changes] of [['low',{customerBudget:table[count-1]-1}],['days',{workingDays:[...days,days[0]]}]]){
    const badId=id+'-'+suffix;
    await check(badId,()=>assertFails(setDoc(doc(db,service+'_hire_requests',badId),{...data,...changes,id:badId})));
   }
  }
 }
}finally{await env.cleanup();}
console.log(JSON.stringify({passed,failures}));process.exitCode=failures?1:0;
