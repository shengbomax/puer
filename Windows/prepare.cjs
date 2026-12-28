'use strict'
const fs = require('node:fs')
const path = require('node:path')
const dest = path.join(__dirname, 'assets')
fs.mkdirSync(dest, {recursive: true})
for (const file of [...fs.readdirSync(path.join(__dirname,'..','Resources')).filter(name=>/^Research\w*\.(?:js|css|html)$/.test(name)).map(name=>'Resources/'+name),'Resources/Maigret.json', 'Resources/Maigret-LICENSE.txt', 'Resources/CallingCodes.json', 'Resources/templates.json', 'Resources/Westminster.png',
  ...['ChatGPT','Gemini','Antigravity','Qwen','Doubao','DeepSeek'].map(name=>'Resources/Provider-'+name+'.png'),
  'Tools/Artwork/Detective.png', 'Resources/Sherlock-LICENSE.txt', 'Resources/SearchCredits.txt', 'Resources/DetectDee-LICENSE.txt']) {
  fs.copyFileSync(path.join(__dirname, '..', file), path.join(dest, path.basename(file)))
}
const flags = path.join(__dirname, 'node_modules', 'flag-icons')
const codes = require('./assets/CallingCodes.json')
fs.mkdirSync(path.join(dest,'flags'),{recursive:true})
const license=fs.readdirSync(flags).find(file=>/^licen[sc]e(\.(md|txt))?$/i.test(file))
if(!license)throw Error('Missing flag-icons license')
fs.copyFileSync(path.join(flags,license),path.join(dest,'flag-icons-LICENSE.txt'))
for (const region of Object.keys(codes)) {
  const name=region.toLowerCase()+'.svg'
  const original=path.join(flags,'flags','4x3',name)
  if (fs.existsSync(original)) fs.copyFileSync(original,path.join(dest,'flags',name))
}
