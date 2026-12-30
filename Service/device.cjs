'use strict'
const {privateDatabase}=require('./base.cjs')
const {normalize}=require('./watch.cjs')

// Device-only public excerpts. This file is separate from the account database,
// is never read by the scheduler, and contains no project or login material.
function deviceReleases(directory) {
  let db
  const ensure=()=>{
    if(!db){
      db=privateDatabase(directory,'device-releases.sqlite')
      db.exec('CREATE TABLE IF NOT EXISTS initial(owner TEXT NOT NULL, watch TEXT NOT NULL, repo TEXT NOT NULL, releases TEXT NOT NULL, PRIMARY KEY(owner,watch)) STRICT')
    }
    return db
  }
  return {
    save(owner,id,repo,releases) {
      ensure().prepare('INSERT OR IGNORE INTO initial VALUES(?,?,?,?)').run(owner,id,repo,JSON.stringify(releases))
    },
    read(owner,id,repo) {
      const row=ensure().prepare('SELECT releases FROM initial WHERE owner=? AND watch=? AND repo=?').get(owner,id,repo)
      if(!row)return null
      const releases=JSON.parse(row.releases)
      if(!normalize(releases)||!releases.every(r=>/^[a-f0-9]{64}$/.test(r.releaseHash)))return null
      return releases
    },
    remove(owner,id) {
      if(id)ensure().prepare('DELETE FROM initial WHERE owner=? AND watch=?').run(owner,id)
      else ensure().prepare('DELETE FROM initial WHERE owner=?').run(owner)
    },
    close(){db?.close();db=null}
  }
}
module.exports={deviceReleases}
