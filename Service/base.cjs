'use strict'
// No vendor credentials or production addresses in the local build.
const fs = require('node:fs')
const path = require('node:path')
const sqlite = require('node:sqlite')
const DatabaseSync = sqlite.Database || sqlite.DatabaseSync
const {createHash,randomBytes,timingSafeEqual} = require('node:crypto')

class Problem extends Error {
  constructor(status, message, code = 'invalid') {
    super(message)
    this.status = status
    this.code = code
  }
}
function requireThat(ok, message, status = 400, code) {
  if (!ok) throw new Problem(status, message, code)
}
function fields(object, allowed) {
  requireThat(object && typeof object === 'object' && !Array.isArray(object) &&
    Object.keys(object).every(key => allowed.includes(key)), '请只提交当前操作需要的资料。')
}
const secret = () => randomBytes(32).toString('base64url')
const digest = input => createHash('sha256').update(input).digest('hex')
function same(a, b) {
  const x = Buffer.from(String(a)), y = Buffer.from(String(b))
  return x.length === y.length && timingSafeEqual(x, y)
}
function transaction(db, work) {
  db.exec('BEGIN IMMEDIATE')
  try {
    const result = work()
    db.exec('COMMIT')
    return result
  } catch (err) {
    db.exec('ROLLBACK')
    throw err
  }
}
function privateDatabase(directory,name) {
  const inMemory = directory === ':memory:'
  if (!['accounts.sqlite','device-releases.sqlite'].includes(name)) throw Error('Unknown store')
  const file = inMemory ? directory : path.join(directory,name)
  if (!inMemory) {
    fs.mkdirSync(directory, {recursive:true, mode:0o700})
    if (fs.lstatSync(directory).isSymbolicLink() ||
        (fs.existsSync(file) && !fs.lstatSync(file).isFile())) throw Error('Unsafe data path')
  }
  const db = new DatabaseSync(file, {timeout:5000})
  if (!inMemory) fs.chmodSync(file,0o600)
  db.exec('PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON; PRAGMA synchronous=FULL;')
  return db
}
function openDatabase(directory) {
  const db = privateDatabase(directory,'accounts.sqlite')
  const {user_version: version} = db.prepare('PRAGMA user_version').get()
  if (version > 1) { db.close(); throw Error('Newer account schema') }
  if (!version) transaction(db, () => db.exec(`
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY, email TEXT NOT NULL UNIQUE, password TEXT NOT NULL,
      created INTEGER NOT NULL, recovery TEXT, email_proof TEXT NOT NULL
    ) STRICT;
    CREATE TABLE IF NOT EXISTS sessions (
      id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      digest TEXT NOT NULL UNIQUE, device TEXT NOT NULL, created INTEGER NOT NULL,
      last_seen INTEGER NOT NULL, expires INTEGER NOT NULL
    ) STRICT;
    CREATE INDEX IF NOT EXISTS sessions_user ON sessions(owner);
    CREATE TABLE IF NOT EXISTS limits (
      bucket TEXT PRIMARY KEY, first INTEGER NOT NULL, count INTEGER NOT NULL
    ) STRICT;
    CREATE TABLE IF NOT EXISTS watches (
      id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      repo TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, revision INTEGER NOT NULL DEFAULT 1,
      created INTEGER NOT NULL, last_try INTEGER, last_ok INTEGER, next_try INTEGER NOT NULL,
      status TEXT NOT NULL, seen TEXT, demo INTEGER NOT NULL DEFAULT 0, UNIQUE(owner,repo)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS notices (
      id TEXT PRIMARY KEY, watch TEXT NOT NULL REFERENCES watches(id) ON DELETE CASCADE,
      happened INTEGER NOT NULL, kind TEXT NOT NULL, tag TEXT NOT NULL,
      read_at INTEGER
    ) STRICT;
    CREATE INDEX IF NOT EXISTS notices_watch ON notices(watch, happened);
    CREATE TABLE IF NOT EXISTS digests (
      owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, day TEXT NOT NULL,
      created INTEGER NOT NULL, status TEXT NOT NULL, PRIMARY KEY(owner,day)
    ) STRICT;
    PRAGMA user_version=1;
  `))
  // Optional, additive tables. Both the old console and older, transient
  // clients can still read v1. No projects or earlier lookups are imported.
  db.exec(`
    CREATE TABLE IF NOT EXISTS local_logins (
      slot TEXT PRIMARY KEY, installation TEXT NOT NULL,
      session TEXT NOT NULL UNIQUE REFERENCES sessions(id) ON DELETE CASCADE
    ) STRICT;
    CREATE TABLE IF NOT EXISTS lookup_receipts (
      id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      happened INTEGER NOT NULL, kind TEXT NOT NULL CHECK(kind IN ('phone','ipv4','ipv6')),
      masked TEXT NOT NULL CHECK(length(masked) BETWEEN 6 AND 24 AND instr(masked,'••')>0),
      outcome TEXT NOT NULL CHECK(outcome IN ('matched','detected','analysed')),
      CHECK((kind='phone')=(outcome='matched'))
    ) STRICT;
    CREATE INDEX IF NOT EXISTS lookup_time ON lookup_receipts(happened DESC,id);
    CREATE INDEX IF NOT EXISTS lookup_account ON lookup_receipts(owner,happened DESC,id);
  `)
  return db
}
module.exports = {Problem,requireThat,fields,secret,digest,same,transaction,openDatabase,privateDatabase}
