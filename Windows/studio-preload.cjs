'use strict'
const {contextBridge,ipcRenderer}=require('electron')
contextBridge.exposeInMainWorld('studio',Object.freeze({call:request=>ipcRenderer.invoke('puer:studio',request)}))

contextBridge.exposeInMainWorld('puerHost',Object.freeze({language:process.argv.includes('--puer-language=en')?'en':'zh'}))
