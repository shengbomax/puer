'use strict'
// Inspect the installed artifact on a disposable desktop runner. No private
// account, operator key, owner e-mail digest, or test login is required.
const path=require('node:path')
const fs=require('node:fs')
const assert=require('node:assert/strict')
const asar=require('@electron/asar')
const root=process.platform==='linux'?'/opt/puer':path.resolve(process.env.RUNNER_TEMP,'PuerInstall')
const file=path.join(root,'resources','app.asar')
const names=asar.listPackage(file).map(s=>s.replaceAll('\\','/').replace(/^\/+/,''))
const forbidden=/(^|\/)(?:admin|cloud\/migrations|\.env|\.git|\.credentials)(\/|$)|\.(sql|sqlite|swift|key|pem|p12|pfx|db)$/i
for(const entry of [...fs.readdirSync(root,{recursive:true}),...names])
  assert.ok(!forbidden.test(entry.replaceAll('\\','/')),'Unexpected private component')
for(const part of ['account/Account.html','account/Account.js','service/public.json','service/cloud.cjs','main.cjs','membership.cjs','platform.cjs','updater.cjs','public-markup.cjs','assets/markup-LICENSES.txt'])
  assert.ok(names.includes(part),'Missing desktop component')
const cfg=JSON.parse(asar.extractFile(file,'service/public.json'))
require('../../Service/cloud.cjs').gateway(cfg)
console.log('PASS installed public client has anonymous configuration and no private files')
