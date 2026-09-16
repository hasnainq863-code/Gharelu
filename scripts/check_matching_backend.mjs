import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
import {pathToFileURL} from 'node:url';
export function validateMatchingInventory(inventory) {
 if (!Array.isArray(inventory)) throw Error('Invalid Edge Function inventory.');
 for(const [name,jwt] of [['instant-worker-matching',true],['maintain-instant-matches',false],['sync-worker-discovery-authorization',true]]) {
  const entry=inventory.find(x=>(x.slug??x.name)===name);
  if(!entry || entry.status!=='ACTIVE') throw Error('Missing active Edge Function: '+name);
  if(entry.verify_jwt!==jwt) throw Error('Unexpected authentication configuration: '+name);
 }
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
 try {
  const project=process.argv[2];
  if(!['uuqaqgqjsmtjgkocgblq','pyovisnvclkzqdzohawg'].includes(project)) throw Error('Supply an explicit approved project ref.');
  let inventory;
  if(process.argv[3]) {
   const snapshot=JSON.parse(fs.readFileSync(process.argv[3],'utf8'));
   if(snapshot.projectId!==project) throw Error('Inventory project does not match target.');
   inventory=snapshot.functions;
  } else {
   const result=spawnSync(process.platform==='win32'?'supabase.cmd':'supabase',['functions','list','--project-ref',project,'-o','json'],{encoding:'utf8',shell:process.platform==='win32'});
   if(result.status!==0) throw Error('Could not read target inventory; authenticate Supabase CLI first.');
   inventory=JSON.parse(result.stdout);
  }
  validateMatchingInventory(inventory);
  console.log('PASS: matching Edge Function inventory and authentication for '+project);
 } catch(error) { console.error(error.message); process.exitCode=1; }
}
