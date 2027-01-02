// Step 1 of 3: takes the ground, the water, the buildings and the rocks of the worlds out of an installed client.
//   node tools/walk/ground.mjs "<World of Warcraft folder>" wowf <cache folder>
// What it writes is an intermediate form for walk.mjs. It stays in the cache and is never part of the addon.
import fs from 'node:fs'
import path from 'node:path'
import { Casc, chunks } from './casc.mjs'
import { table } from './db2.mjs'

// Continent of the game -> the file that lists its tiles (Map.db2, WdtFileDataID).
export const WORLDS = { 0: 775971, 1: 782779, 2991: 7198644 }

const LIQUIDS = 1371380 // LiquidType.db2; its column 3 tells water 0, sea 1, lava 2 and slime 3 apart
const SEA = 5 // yards; the surface of the sea is at nought
const MODEL = 0x4d444c31

function pieces(b, from, to) {
  const out = {}
  for (const [name, bytes] of chunks(b, from, to)) out[name] ??= bytes
  return out
}

// 145 heights, the holes of the 8 x 8 squares and the water of the 256 parts of a tile.
function ground(b, liquids) {
  const parts = [...chunks(b)]
  const heights = new Float32Array(256 * 145)
  const corner = new Float32Array(256 * 2)
  const holes = new Uint8Array(256 * 8)
  const water = new Float32Array(256 * 81).fill(NaN)
  const wet = new Uint8Array(256 * 64) // 1 water, 2 the open sea, 3 lava, 4 slime in each square
  let i = 0
  for (const [name, c] of parts) {
    if (name !== 'MCNK') continue
    const k = c.readUInt32LE(8) * 16 + c.readUInt32LE(4)
    i++
    corner[k * 2] = c.readFloatLE(0x68)
    corner[k * 2 + 1] = c.readFloatLE(0x6c)
    const base = c.readFloatLE(0x70)
    const h = pieces(c, 128).MCVT
    for (let v = 0; v < 145; v++) heights[k * 145 + v] = base + h.readFloatLE(v * 4)
    if (c.readUInt32LE(0) & 0x10000) {
      for (let r = 0; r < 8; r++) holes[k * 8 + r] = c[0x14 + r]
    } else {
      const low = c.readUInt16LE(0x3c)
      for (let r = 0; r < 8; r++) {
        for (let q = 0; q < 8; q++) if (low & (1 << ((r >> 1) * 4 + (q >> 1)))) holes[k * 8 + r] |= 1 << q
      }
    }
  }
  if (i !== 256) throw new Error(`${i} parts in a tile`)
  const w = parts.find(([name]) => name === 'MH2O')?.[1]
  for (let k = 0; k < (w ? 256 : 0); k++) {
    const layers = w.readUInt32LE(k * 12 + 4)
    const marks = w.readUInt32LE(k * 12 + 8)
    // Water marked deep tires a swimmer to death out at sea. A part without marks is deep all over.
    const deep = (r, q) => !marks || w[marks + 8 + r] & (1 << q)
    for (let l = 0, at = w.readUInt32LE(k * 12); l < layers; l++, at += 24) {
      const kind = (liquids.get(w.readUInt16LE(at))?.[3] ?? 0) + 1
      const low = w.readFloatLE(at + 4)
      const high = w.readFloatLE(at + 8)
      const [x, y, wide, tall] = w.subarray(at + 12, at + 16)
      const exists = w.readUInt32LE(at + 16)
      const data = w.readUInt32LE(at + 20)
      const sloped = data > 0 && high - low > 0.01
      for (let r = 0; r <= tall; r++) {
        for (let q = 0; q <= wide; q++) {
          const n = r * (wide + 1) + q
          let z = sloped && data + n * 4 + 4 <= w.length ? w.readFloatLE(data + n * 4) : high
          if (!(z >= low - 1 && z <= high + 1)) z = high
          water[k * 81 + (y + r) * 9 + x + q] = z
          if (r < tall && q < wide) {
            const bit = r * wide + q
            if (!exists || w[exists + (bit >> 3)] & (1 << (bit & 7))) {
              wet[k * 64 + (y + r) * 8 + x + q] = kind === 1 && Math.abs(high) < SEA && deep(y + r, x + q) ? 2 : kind
            }
          }
        }
      }
    }
  }
  return { heights, corner, holes, water, wet }
}

// { kind (1 a building, 2 a rock or tree), file, unique, pos, rot, scale } of everything standing on a tile.
function standing(b) {
  const p = pieces(b)
  const out = []
  for (let at = 0; p.MDDF && at + 36 <= p.MDDF.length; at += 36) out.push(one(p.MDDF, at, 2, p.MDDF.readUInt16LE(at + 32) / 1024))
  for (let at = 0; p.MODF && at + 64 <= p.MODF.length; at += 64) {
    const flags = p.MODF.readUInt16LE(at + 56)
    out.push(one(p.MODF, at, 1, flags & 4 ? p.MODF.readUInt16LE(at + 62) / 1024 : 1))
  }
  return out
}

function one(b, at, kind, scale) {
  const f = (n) => b.readFloatLE(at + 8 + n * 4)
  return { kind, file: b.readUInt32LE(at), unique: b.readUInt32LE(at + 4), pos: [f(0), f(1), f(2)], rot: [f(3), f(4), f(5)], scale }
}

// The mesh that stops a player: { verts, tris, inside (1 for a room or a cave) }.
function rock(b) {
  const m = pieces(b)['12DM'] ?? b // models write the names of their pieces forwards
  if (m.toString('latin1', 0, 4) !== 'MD20') return null
  const n = m.readUInt32LE(0xd8)
  const nv = m.readUInt32LE(0xe0)
  if (!n || !nv) return null
  const verts = new Float32Array(nv * 3)
  const tris = new Uint32Array(n)
  for (let i = 0, at = m.readUInt32LE(0xe4); i < nv * 3; i++) verts[i] = m.readFloatLE(at + i * 4)
  for (let i = 0, at = m.readUInt32LE(0xdc); i < n; i++) tris[i] = m.readUInt16LE(at + i * 2)
  return { verts, tris, inside: new Uint8Array(n / 3) }
}

function building(casc, b) {
  const root = pieces(b)
  if (!root.MOHD || !root.GFID) return null
  const verts = []
  const tris = []
  const inside = []
  const groups = root.MOHD.readUInt32LE(4)
  for (let g = 0; g < groups; g++) {
    const id = root.GFID.readUInt32LE(g * 4)
    const file = id && casc.file(id)
    const mogp = file && pieces(file).MOGP
    if (!mogp) continue
    const flags = mogp.readUInt32LE(8)
    const p = pieces(mogp, 68)
    const index = p.MOVX ?? p.MOVI
    const kinds = p.MPY2 ?? p.MOPY
    if (!index || !kinds || !p.MOVT) continue
    const first = verts.length / 3
    for (let i = 0; i + 4 <= p.MOVT.length; i += 4) verts.push(p.MOVT.readFloatLE(i))
    const size = p.MOVX ? 4 : 2
    for (let t = 0; t * 3 * size < index.length; t++) {
      const f = p.MPY2 ? kinds.readUInt16LE(t * 4) : kinds[t * 2]
      // Drawn and not mere detail, or there only to stop the player.
      if (!((f & 0x20 && !(f & 0x04)) || f & 0x08)) continue
      for (let q = 0; q < 3; q++) tris.push(first + (p.MOVX ? index.readUInt32LE((t * 3 + q) * 4) : index.readUInt16LE((t * 3 + q) * 2)))
      inside.push(flags & 0x2000 ? 1 : 0)
    }
  }
  return tris.length ? { verts: Float32Array.from(verts), tris: Uint32Array.from(tris), inside: Uint8Array.from(inside) } : null
}

const bytes = (a) => Buffer.from(a.buffer, a.byteOffset, a.byteLength)

function main(folder, product, cache) {
  const casc = new Casc(folder, product)
  console.log(`client ${casc.version}`)
  const liquids = table(casc.file(LIQUIDS, true))
  const models = path.join(cache, 'models')
  fs.mkdirSync(models, { recursive: true })
  const known = new Map()
  const model = (s) => {
    if (known.has(s.file)) return known.get(s.file)
    const b = casc.file(s.file)
    const m = b && (s.kind === 1 ? building(casc, b) : rock(b))
    if (m) {
      const head = Buffer.alloc(12)
      head.writeUInt32LE(MODEL, 0)
      head.writeUInt32LE(m.verts.length, 4)
      head.writeUInt32LE(m.tris.length, 8)
      fs.writeFileSync(path.join(models, `${s.file}.bin`), Buffer.concat([head, bytes(m.verts), bytes(m.tris), bytes(m.inside)]))
    }
    known.set(s.file, m ? [m.verts.length / 3, m.tris.length / 3] : null)
    return known.get(s.file)
  }
  for (const [world, wdt] of Object.entries(WORLDS)) {
    const ids = pieces(casc.file(wdt)).MAID
    const out = path.join(cache, world)
    fs.mkdirSync(out, { recursive: true })
    const list = {}
    let lost = 0
    for (let i = 0; i < 4096; i++) {
      const root = ids.readUInt32LE(i * 32)
      if (!root) continue
      const b = casc.file(root)
      if (!b) {
        lost++
        continue
      }
      const g = ground(b, liquids)
      const name = `${i % 64}_${i >> 6}`
      fs.writeFileSync(path.join(out, `${name}.bin`), Buffer.concat([bytes(g.heights), bytes(g.corner), bytes(g.holes), bytes(g.water), bytes(g.wet)]))
      const obj = casc.file(ids.readUInt32LE(i * 32 + 4))
      list[name] = (obj ? standing(obj) : []).filter((s) => model(s))
    }
    fs.writeFileSync(path.join(out, 'standing.json'), JSON.stringify(list))
    const all = Object.values(list).flat()
    console.log(`world ${world}: ${Object.keys(list).length} tiles, ${lost} not on disk, ${all.filter((s) => s.kind === 1).length} buildings, ${all.length} things`)
  }
  fs.writeFileSync(path.join(cache, 'client.txt'), `${casc.version}\n`)
  console.log(`${[...known.values()].filter(Boolean).length} of ${known.size} models stop a player`)
}

if (process.argv[1]?.endsWith('ground.mjs')) main(...process.argv.slice(2))
