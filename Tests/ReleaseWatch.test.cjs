'use strict'
// 第一课。用虚构的发布记录驱动普尔查现有规则，全程只操作内存。
// 在普尔查目录运行 node --test Tests/ReleaseWatch.test.cjs
const test = require('node:test')
const assert = require('node:assert/strict')
const core = require('../Resources/ResearchCore.js')

const original = {id: 1, tag_name: 'v1.0', draft: false, prerelease: false, body: 'v1.0 支持离线导出。'}
const added = {...original, id: 2, tag_name: 'v1.1', body: 'v1.1 新增夜间模式。'}
const edited = {...original, body: 'v1.0 仅支持在线导出。'}

function example() {
  const project = core.fresh()
  const apply = (op, data) => core.apply(project, op, data)
  apply('_identify', {id: '12345678-abcd-4567-8865-123456789012'})
  const url = 'https://github.com/example/training-notes'
  const [source] = apply('_record', {rows: [{url, title: '演示仓库', engine: 'github'}]})
  const selection = core.excerpt(original.body, 0, original.body.length)
  const quote = apply('_capture', {url, selection})
  const claim = apply('revise', {
    text: '该工具 v1.0 可以离线导出。', links: [{quote, version: 1, relation: '支持'}]
  })
  apply('confirm', {id: claim, rev: 1, human: true})
  const id = apply('watch', {source, type: 'github', frequency: 'day', consent: true})
  // 保留本次请求的版本号。模拟请求发出后，用户可能已经取消了订阅。
  const [request] = core.due(project)
  function check(releases, status = 'ok') {
    const result = apply('_check', {...request, status, releases})
    core.validate(project)
    return result.state
  }
  const state = () => core.stateOf(project, project.claims[0])
  assert.equal(check([original]), 'baseline')
  assert.equal(project.changes.length, 0)
  assert.equal(state(), '可采用')
  return {project, claim, check, state, cancel: () => apply('adjust', {id, action: 'cancel'})}
}

test('首次检查建立基线，重复检查同一份说明不会提醒', () => {
  const {project, check, state} = example()
  assert.equal(check([original]), 'same')
  assert.equal(project.changes.length, 0)
  assert.equal(state(), '可采用')
})

test('新增 v1.1 只提醒一次，引用 v1.0 的结论仍可采用', () => {
  const {project, check, state} = example()
  assert.equal(check([added, original]), 'changed')
  assert.equal(check([added, original]), 'same')
  assert.deepEqual(project.changes.map(n => n.reason), ['发现新版本'])
  assert.equal(state(), '可采用')
})

test('同一版本的原句被替换，相关结论转为待复核，保留原摘录', () => {
  const {project, claim, check, state} = example()
  assert.equal(check([edited]), 'changed')
  assert.equal(check([edited]), 'same')
  assert.deepEqual(project.changes.map(n => n.affected), [[claim]])
  assert.equal(project.quotes[0].exact, original.body)
  assert.equal(state(), '待复核')
})

test('首次限流不算资料变更，恢复后仍从上次成功的版本开始比较', () => {
  const {project, check, state} = example()
  assert.equal(check([], 'limited'), 'unavailable')
  assert.equal(project.changes.length, 0)
  assert.equal(state(), '可采用')
  assert.equal(check([edited]), 'changed')
  assert.equal(state(), '待复核')
})

test('取消订阅后忽略迟到的结果，不再产生检查任务', () => {
  const {project, check, cancel, state} = example()
  cancel()
  assert.equal(check([edited]), 'ignored')
  assert.deepEqual(core.due(project, Number.MAX_SAFE_INTEGER), [])
  assert.equal(project.changes.length, 0)
  assert.equal(state(), '可采用')
})
