'use strict'
const {fields,requireThat,transaction} = require('./base.cjs')

// This endpoint receives the existing, already redacted display value only.
// Reject arbitrary text, email, raw input, IPs, owner IDs and client clocks.
function validMask(kind, value) {
  if (typeof value!=='string' || value.length>24 || value.trim()!==value) return false
  if (kind==='phone') return /^\+[1-9]\d{0,2} (?:\d{2}••••\d{2}|••••)$/.test(value)
  if (kind==='ipv4') return /^(?:[1-9]\d?|1\d\d|2[01]\d|22[0-3])\.(?:0|[1-9]\d?|1\d\d|2[0-4]\d|25[0-5])\.•••\.•••$/.test(value)
  return kind==='ipv6' && /^[23][0-9a-f]{3}:••••:…$/.test(value)
}
function receipt(db,auth,token,data,now) {
  return transaction(db,()=>{
    const {owner} = auth.getSession(token)
    const error = '未能保存本机查询备案，请重试。'
    fields(data,['id','kind','masked','outcome'])
    const {id,kind,masked,outcome} = data
    requireThat(typeof id==='string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(id) &&
      validMask(kind,masked) && (kind==='phone'?outcome==='matched':['analysed','detected'].includes(outcome)),error)
    if (outcome==='analysed') {
      // Both network stages are one lookup. A retry updates the same receipt.
      const result = db.prepare(`UPDATE lookup_receipts SET outcome='analysed'
        WHERE id=? AND owner=? AND kind=? AND masked=? AND outcome IN ('detected','analysed')`)
        .run(id,owner,kind,masked)
      requireThat(result.changes===1,error)
    } else {
      const result = db.prepare(`INSERT INTO lookup_receipts (id,owner,happened,kind,masked,outcome)
        VALUES (?,?,?,?,?,?) ON CONFLICT(id) DO NOTHING`).run(id,owner,now(),kind,masked,outcome)
      if (!result.changes) {
        requireThat(db.prepare(`SELECT 1 FROM lookup_receipts WHERE id=? AND owner=? AND
          kind=? AND masked=? AND outcome=?`).get(id,owner,kind,masked,outcome),error)
      }
    }
    return {recorded:true}
  })
}
module.exports = {receipt,validMask}
