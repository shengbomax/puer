'use strict'
const fs=require('node:fs')
const path=require('node:path')

// Resolve only this application's profile. Do not probe or adopt another installation.
function clientProfile(base){
  if(!path.isAbsolute(base))throw Error('Expected an absolute application data directory')
  fs.mkdirSync(base,{recursive:true,mode:0o700})
  function directory(parent,name){
    const folder=path.join(parent,name)
    try{fs.mkdirSync(folder,{mode:0o700})}catch(error){if(error.code!=='EEXIST')throw error}
    const state=fs.lstatSync(folder)
    if(!state.isDirectory()||state.isSymbolicLink())throw Error('Unsafe profile directory')
    return folder
  }
  const root=directory(directory(base,'Puer'),'Client')
  return Object.freeze({profile:directory(root,'Profile'),accounts:directory(root,'Accounts')})
}
module.exports={clientProfile}
