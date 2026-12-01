// Commons/KeyedModel.sync against a ListModel stand-in: random before/after
// key lists (duplicates included) must end in exactly the wanted order with
// every row carrying its new roles.
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")

const src = fs.readFileSync(path.join(__dirname, "../Commons/KeyedModel.js"), "utf8")
  .replace(".pragma library", "")
const KeyedModel = new Function(src + "\nreturn { sync: sync }")()

class Model {
  constructor(rows) { this.rows = rows.map(r => ({ ...r })) }
  get count() { return this.rows.length }
  get(i) { return this.rows[i] }
  set(i, o) { this.rows[i] = { ...o } }
  remove(i, n) { this.rows.splice(i, n) }
  insert(i, o) { this.rows.splice(i, 0, { ...o }) }
  move(from, to, n) { this.rows.splice(to, 0, ...this.rows.splice(from, n)) }
}

const keys = "abcdef"
const randomKeys = () => Array.from({ length: Math.floor(Math.random() * 9) },
  () => keys[Math.floor(Math.random() * keys.length)])

for (let t = 0; t < 3000; t++) {
  const before = randomKeys()
  const after = randomKeys()
  const model = new Model(before.map(k => ({ k, v: "old" })))
  KeyedModel.sync(model, after.map(k => ({ k, v: k + "!" })), "k")
  assert.deepEqual(model.rows.map(r => r.k), after, `${before.join("")} -> ${after.join("")}`)
  assert.ok(model.rows.every(r => r.v === r.k + "!"), "every row takes its new roles")
}

// A survivor is never re-created: the delegate (and a cursor painted on it)
// survives a keystroke.
const model = new Model([{ k: "a" }, { k: "b" }, { k: "c" }])
const b = model.rows[1]
let inserts = 0
const insert = model.insert.bind(model)
model.insert = (i, o) => { inserts++; insert(i, o) }
KeyedModel.sync(model, [{ k: "b" }, { k: "d" }], "k")
assert.deepEqual(model.rows.map(r => r.k), ["b", "d"])
assert.equal(inserts, 1, "only the newcomer is inserted")
void b
