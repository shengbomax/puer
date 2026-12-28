'use strict'
const fs=require('node:fs')
const path=require('node:path')
const root=!process.versions.electron&&fs.existsSync(path.join(__dirname,'../Resources/ResearchCore.js'))?
  path.join(__dirname,'../Resources'):path.join(__dirname,'assets')
module.exports={root,core:require(path.join(root,'ResearchCore.js')),desk:require(path.join(root,'ResearchDesk.js')),word:require(path.join(root,'ResearchWord.js')),
  privacy:require(path.join(root,'ResearchPrivacy.js')),codes:require(path.join(root,'CallingCodes.json'))}
