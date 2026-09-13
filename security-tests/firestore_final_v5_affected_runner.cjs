const {spawnSync}=require('child_process');const path=require('path');
const tests=["trade_negotiation_security_test.mjs","trade_pricing_security_test.mjs","trade_quote_timing_contract_test.mjs"];
for(const t of tests){console.log(t);const r=spawnSync(process.execPath,[path.join(__dirname,t)],{stdio:'inherit',env:process.env});if(r.status!==0)process.exit(r.status||1)}
