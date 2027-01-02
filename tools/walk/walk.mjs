// Step 2 of 3: finds where a player can stand in each tile, on every level of it, and which spots join.
//   node tools/walk/walk.mjs <cache folder> [world] [x_y ...]
//
// The tile is looked at in columns a yard wide. What stands in a column makes solid pieces; the top of a piece is a
// floor when it is flat enough and has room above it. Floors of neighbouring columns join when a step leads from one to
// the other. The addon does not need yards, so a square of 8 x 8 columns (8.3 yards) keeps one node for each separate
// floor in it and the squares it leads to.
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { isMainThread, parentPort, Worker, workerData } from 'node:worker_threads'
import { fileURLToPath } from 'node:url'

export const TILE = 1600 / 3
export const MID = 32 * TILE
export const CELLS = 64 // squares along a side of a tile
const FINE = 8 // columns along a side of a square
const N = CELLS * FINE
const W = N + FINE // one more row of squares south and east, to join them with those of this tile
const UNIT = TILE / N
const FLAT = Math.cos((50 * Math.PI) / 180) // the steepest ground a player can walk up
const STEP = 1.6 // yards up or down between two columns
const ROOM = 2 // yards over a floor
const SWIM = 1.2 // yards of water that carry a player
const SMALL = 3 // columns; less is no place to stand
const HEIGHTS = 256 * 145

export const WATER = 1
export const ROOF = 2
export const INSIDE = 4 // a room or a cave
export const UNDER = 8 // below the ground that is drawn there

function readTile(folder, name) {
  const file = path.join(folder, `${name}.bin`)
  if (!fs.existsSync(file)) return null
  const b = fs.readFileSync(file)
  const a = b.buffer.slice(b.byteOffset, b.byteOffset + b.length)
  let o = 0
  const take = (Kind, n) => {
    const v = new Kind(a, o, n)
    o += n * Kind.BYTES_PER_ELEMENT
    return v
  }
  return {
    heights: take(Float32Array, HEIGHTS),
    corner: take(Float32Array, 512),
    holes: take(Uint8Array, 2048),
    water: take(Float32Array, 256 * 81),
    wet: take(Uint8Array, 256 * 64),
  }
}

const models = new Map()
function readModel(cache, id) {
  if (models.has(id)) return models.get(id)
  const file = path.join(cache, 'models', `${id}.bin`)
  let m = null
  if (fs.existsSync(file)) {
    const b = fs.readFileSync(file)
    const a = b.buffer.slice(b.byteOffset, b.byteOffset + b.length)
    const [, nv, nt] = new Uint32Array(a, 0, 3)
    m = {
      verts: new Float32Array(a, 12, nv),
      tris: new Uint32Array(a, 12 + nv * 4, nt),
      inside: new Uint8Array(a, 12 + nv * 4 + nt * 4, nt / 3),
    }
  }
  models.set(id, m)
  return m
}

// A building's own corner points as they stand in the world: north, west, up.
function placed(m, s) {
  const [rx, ry, rz] = s.rot.map((d) => (d * Math.PI) / 180)
  const [ca, sa, cb, sb, cc, sc] = [Math.cos(ry), Math.sin(ry), Math.cos(rx), Math.sin(rx), Math.cos(rz), Math.sin(rz)]
  const r = [ca * cb, ca * sb * sc - sa * cc, ca * sb * cc + sa * sc, sa * cb, sa * sb * sc + ca * cc, sa * sb * cc - ca * sc, -sb, cb * sc, cb * cc]
  const out = new Float64Array(m.verts.length)
  for (let i = 0; i < m.verts.length; i += 3) {
    const [x, y, z] = [m.verts[i] * s.scale, m.verts[i + 1] * s.scale, m.verts[i + 2] * s.scale]
    out[i] = MID - (r[0] * x + r[1] * y + r[2] * z + s.pos[2])
    out[i + 1] = MID - (r[3] * x + r[4] * y + r[5] * z + s.pos[0])
    out[i + 2] = r[6] * x + r[7] * y + r[8] * z + s.pos[1]
  }
  return out
}

// The solid pieces of each column, lowest first: a linked list in flat arrays.
class Solid {
  constructor() {
    this.head = new Int32Array(W * W).fill(-1)
    this.low = new Float32Array(1 << 20)
    this.high = new Float32Array(1 << 20)
    this.kind = new Uint8Array(1 << 20) // 1 flat on top, INSIDE
    this.next = new Int32Array(1 << 20)
    this.n = 0
  }

  grow() {
    for (const k of ['low', 'high', 'kind', 'next']) {
      const more = new this[k].constructor(this[k].length * 2)
      more.set(this[k])
      this[k] = more
    }
  }

  add(column, low, high, kind) {
    let before = -1
    let at = this.head[column]
    while (at >= 0) {
      if (this.low[at] > high + 0.05) break
      if (this.high[at] < low - 0.05) {
        before = at
        at = this.next[at]
        continue
      }
      // They touch and become one; its top is that of the higher.
      const gap = high - this.high[at]
      kind = gap > 0.3 ? kind : gap < -0.3 ? this.kind[at] : kind | this.kind[at]
      low = Math.min(low, this.low[at])
      high = Math.max(high, this.high[at])
      at = this.next[at]
      if (before >= 0) this.next[before] = at
      else this.head[column] = at
    }
    if (this.n === this.low.length) this.grow()
    const i = this.n++
    this.low[i] = low
    this.high[i] = high
    this.kind[i] = kind
    this.next[i] = at
    if (before >= 0) this.next[before] = i
    else this.head[column] = i
  }
}

// The part of a polygon between two lines across it. `axis` 0 or 1.
function cut(from, n, to, axis, line, keep) {
  let m = 0
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const a = (from[j * 3 + axis] - line) * keep
    const b = (from[i * 3 + axis] - line) * keep
    if (a >= 0 !== b >= 0) {
      const t = a / (a - b)
      for (let k = 0; k < 3; k++) to[m * 3 + k] = from[j * 3 + k] + (from[i * 3 + k] - from[j * 3 + k]) * t
      m++
    }
    if (b >= 0) {
      for (let k = 0; k < 3; k++) to[m * 3 + k] = from[i * 3 + k]
      m++
    }
  }
  return m
}

const A = new Float64Array(36)
const B = new Float64Array(36)
const C = new Float64Array(36)
const D = new Float64Array(36)

// `p`: nine numbers, a triangle in columns east, columns south and yards up.
function triangle(solid, p, kind) {
  const left = Math.min(p[0], p[3], p[6])
  const right = Math.max(p[0], p[3], p[6])
  const top = Math.min(p[1], p[4], p[7])
  const bottom = Math.max(p[1], p[4], p[7])
  if (right < 0 || bottom < 0 || left >= W || top >= W) return
  const r1 = Math.min(W - 1, Math.floor(bottom))
  for (let r = Math.max(0, Math.floor(top)); r <= r1; r++) {
    let n = cut(p, 3, A, 1, r, 1)
    n = cut(A, n, B, 1, r + 1, -1)
    if (n < 3) continue
    let from = Infinity
    let to = -Infinity
    for (let i = 0; i < n; i++) {
      from = Math.min(from, B[i * 3])
      to = Math.max(to, B[i * 3])
    }
    const q1 = Math.min(W - 1, Math.floor(to))
    for (let q = Math.max(0, Math.floor(from)); q <= q1; q++) {
      let m = cut(B, n, C, 0, q, 1)
      m = cut(C, m, D, 0, q + 1, -1)
      if (m < 3) continue
      let low = Infinity
      let high = -Infinity
      for (let i = 0; i < m; i++) {
        low = Math.min(low, D[i * 3 + 2])
        high = Math.max(high, D[i * 3 + 2])
      }
      solid.add(r * W + q, low, high, kind)
    }
  }
}

function addModel(solid, m, verts, north, west) {
  const p = new Float64Array(9)
  for (let t = 0; t < m.tris.length; t += 3) {
    for (let k = 0; k < 3; k++) {
      const v = m.tris[t + k] * 3
      p[k * 3] = (west - verts[v + 1]) / UNIT
      p[k * 3 + 1] = (north - verts[v]) / UNIT
      p[k * 3 + 2] = verts[v + 2]
    }
    const [ax, ay, az] = [(p[3] - p[0]) * UNIT, (p[4] - p[1]) * UNIT, p[5] - p[2]]
    const [bx, by, bz] = [(p[6] - p[0]) * UNIT, (p[7] - p[1]) * UNIT, p[8] - p[2]]
    const [nx, ny, nz] = [ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx]
    const long = Math.hypot(nx, ny, nz)
    // Some floors are drawn from below, so a face counts whichever side it shows.
    if (long > 0) triangle(solid, p, (Math.abs(nz) / long >= FLAT ? 1 : 0) | (m.inside[t / 3] ? INSIDE : 0))
  }
}

// Ground and water of one tile into the columns from (east, south) on.
function addGround(solid, sea, lava, land, t, east, south) {
  const SQUARE = N / 128 // columns along one of the 8 x 8 squares of a part
  for (let k = 0; k < 256; k++) {
    const left = east + (k % 16) * 8 * SQUARE
    const top = south + (k >> 4) * 8 * SQUARE
    if (left >= W || top >= W) continue
    const h = (i) => t.heights[k * 145 + i]
    for (let r = 0; r < 8; r++) {
      for (let q = 0; q < 8; q++) {
        const hole = t.holes[k * 8 + r] & (1 << q)
        const [nw, ne, sw, se, c] = [h(r * 17 + q), h(r * 17 + q + 1), h(r * 17 + 17 + q), h(r * 17 + 18 + q), h(r * 17 + 9 + q)]
        const wet = t.wet[k * 64 + r * 8 + q]
        const level = (i, j) => t.water[k * 81 + (r + j) * 9 + q + i]
        for (let j = 0; j < SQUARE; j++) {
          for (let i = 0; i < SQUARE; i++) {
            const x = left + q * SQUARE + i
            const y = top + r * SQUARE + j
            if (x < 0 || y < 0 || x >= W || y >= W) continue
            const u = (i + 0.5) / SQUARE
            const v = (j + 0.5) / SQUARE
            if (wet) {
              const z = (level(0, 0) * (1 - u) + level(1, 0) * u) * (1 - v) + (level(0, 1) * (1 - u) + level(1, 1) * u) * v
              if (wet === 2) sea[y * W + x] = Infinity
              else if (wet === 3) lava[y * W + x] = z
              else sea[y * W + x] = z
            }
            // Four triangles round the middle point.
            let a, b, du, dv
            if (Math.abs(u - 0.5) > Math.abs(v - 0.5)) {
              ;[a, b] = u < 0.5 ? [nw, sw] : [ne, se]
              dv = b - a
              du = u < 0.5 ? 2 * (c - (a + b) / 2) : 2 * ((a + b) / 2 - c)
            } else {
              ;[a, b] = v < 0.5 ? [nw, ne] : [sw, se]
              du = b - a
              dv = v < 0.5 ? 2 * (c - (a + b) / 2) : 2 * ((a + b) / 2 - c)
            }
            const z = c + (u - 0.5) * du + (v - 0.5) * dv
            land[y * W + x] = z
            if (hole) continue
            const slope = Math.hypot(du, dv) / (TILE / 128)
            const flat = 1 / Math.sqrt(1 + slope * slope) >= FLAT
            const thick = Math.max(0.3, (slope * UNIT) / 2)
            solid.add(y * W + x, z - thick, z, flat ? 1 : 0)
          }
        }
      }
    }
  }
}

// { cells: for each of 65 x 65 squares a list of nodes { z, n, flags, e: [], s: [] } }
export function tileNodes(cache, world, x, y, standing) {
  const folder = path.join(cache, String(world))
  const north = MID - y * TILE
  const west = MID - x * TILE
  const solid = new Solid()
  const sea = new Float32Array(W * W).fill(-Infinity)
  const lava = new Float32Array(W * W).fill(-Infinity)
  const land = new Float32Array(W * W).fill(-Infinity)
  const seen = new Set()
  const things = []
  for (const [dx, dy] of [[0, 0], [1, 0], [0, 1], [1, 1], [-1, 0], [0, -1], [-1, -1], [1, -1], [-1, 1]]) {
    const name = `${x + dx}_${y + dy}`
    if (dx >= 0 && dy >= 0) {
      const t = readTile(folder, name)
      if (t) addGround(solid, sea, lava, land, t, dx * N, dy * N)
      else if (!dx && !dy) return null
    }
    for (const s of standing[name] ?? []) {
      if (seen.has(s.unique)) continue
      seen.add(s.unique)
      things.push(s)
    }
  }
  for (const s of things) {
    const m = readModel(cache, s.file)
    if (!m) continue
    const verts = placed(m, s)
    let [n0, n1, w0, w1] = [Infinity, -Infinity, Infinity, -Infinity]
    for (let i = 0; i < verts.length; i += 3) {
      n0 = Math.min(n0, verts[i])
      n1 = Math.max(n1, verts[i])
      w0 = Math.min(w0, verts[i + 1])
      w1 = Math.max(w1, verts[i + 1])
    }
    if (n0 > north || n1 < north - W * UNIT || w0 > west || w1 < west - W * UNIT) continue
    addModel(solid, m, verts, north, west)
  }

  // Floors. Over deep water the player swims at its surface, whatever lies on the bottom; the open sea is no way.
  const first = new Int32Array(W * W + 1)
  const z = []
  const roof = [] // the free height over it
  const flags = []
  for (let c = 0; c < W * W; c++) {
    first[c] = z.length
    let swum = false
    for (let i = solid.head[c]; i >= 0; i = solid.next[i]) {
      const over = solid.next[i]
      const ceiling = over >= 0 ? solid.low[over] : Infinity
      let floor = solid.high[i]
      if (lava[c] > floor - 0.5 && floor > lava[c] - 60) continue
      let flag = solid.kind[i] & INSIDE
      let good = solid.kind[i] & 1
      if (sea[c] === Infinity ? floor < -SWIM : sea[c] - floor > SWIM && !(flag && ceiling < sea[c] + 30 && solid.head[c] !== i)) {
        if (sea[c] === Infinity || ceiling < sea[c] + 1 || swum) continue
        floor = sea[c]
        flag |= WATER
        good = 1
        swum = true
      }
      if (!good || ceiling - floor < ROOM) continue
      z.push(floor)
      roof.push(ceiling)
      flags.push(flag | (ceiling < Infinity ? ROOF : 0) | (land[c] - floor > 3 && ceiling < Infinity ? UNDER : 0))
    }
  }
  first[W * W] = z.length

  // Floors of one square that join are one node.
  const joins = (a, b) => Math.abs(z[a] - z[b]) <= STEP && Math.min(roof[a], roof[b]) - Math.max(z[a], z[b]) >= ROOM
  const node = new Int32Array(z.length).fill(-1)
  const cells = []
  const stack = []
  for (let cy = 0; cy <= CELLS; cy++) {
    for (let cx = 0; cx <= CELLS; cx++) {
      const list = []
      for (let r = cy * FINE; r < (cy + 1) * FINE; r++) {
        for (let q = cx * FINE; q < (cx + 1) * FINE; q++) {
          for (let f = first[r * W + q]; f < first[r * W + q + 1]; f++) {
            if (node[f] !== -1) continue
            const id = list.length
            const own = { z: 0, n: 0, water: 0, roof: 0, inside: 0, under: 0, x: 0, y: 0, low: Infinity, high: -Infinity, e: [], s: [] }
            stack.push(f, r, q)
            node[f] = id
            while (stack.length) {
              const q0 = stack.pop()
              const r0 = stack.pop()
              const f0 = stack.pop()
              own.n++
              own.z += z[f0]
              own.x += q0
              own.y += r0
              own.low = Math.min(own.low, z[f0])
              own.high = Math.max(own.high, z[f0])
              if (flags[f0] & WATER) own.water++
              if (flags[f0] & ROOF) own.roof++
              if (flags[f0] & INSIDE) own.inside++
              if (flags[f0] & UNDER) own.under++
              for (let d = 0; d < 4; d++) {
                const r1 = r0 + (d === 0 ? 1 : d === 1 ? -1 : 0)
                const q1 = q0 + (d === 2 ? 1 : d === 3 ? -1 : 0)
                if (r1 >> 3 !== cy || q1 >> 3 !== cx || r1 < 0 || q1 < 0) continue
                for (let g = first[r1 * W + q1]; g < first[r1 * W + q1 + 1]; g++) {
                  if (node[g] === -1 && joins(f0, g)) {
                    node[g] = id
                    stack.push(g, r1, q1)
                  }
                }
              }
            }
            list.push(own)
          }
        }
      }
      cells.push(list)
    }
  }
  const across = (a, b, list, side) => {
    for (let f = first[a]; f < first[a + 1]; f++) {
      for (let g = first[b]; g < first[b + 1]; g++) {
        if (!joins(f, g)) continue
        const way = list[node[f]][side]
        if (!way.includes(node[g])) way.push(node[g])
      }
    }
  }
  for (let cy = 0; cy < CELLS; cy++) {
    for (let cx = 0; cx < CELLS; cx++) {
      const list = cells[cy * (CELLS + 1) + cx]
      for (let i = 0; i < FINE; i++) {
        const r = cy * FINE + i
        const q = cx * FINE + FINE - 1
        across(r * W + q, r * W + q + 1, list, 'e')
        across((cy * FINE + FINE - 1) * W + cx * FINE + i, (cy * FINE + FINE) * W + cx * FINE + i, list, 's')
      }
    }
  }
  return cells
}

// One tile as numbers, for the next step: for each square the nodes big enough and the ways between them.
function pack(cells) {
  const out = []
  for (let cy = 0; cy < CELLS; cy++) {
    for (let cx = 0; cx < CELLS; cx++) {
      const list = cells[cy * (CELLS + 1) + cx]
      out.push(
        list.map((n) => [
          Math.round((n.z / n.n) * 10) / 10,
          n.n,
          (n.water * 2 > n.n ? WATER : 0) | (n.roof * 2 > n.n ? ROOF : 0) | (n.inside * 2 > n.n ? INSIDE : 0) | (n.under * 2 > n.n ? UNDER : 0),
          Math.round((n.x / n.n - cx * FINE) * 10) / 10,
          Math.round((n.y / n.n - cy * FINE) * 10) / 10,
          n.e,
          n.s,
        ]),
      )
    }
  }
  return out
}

async function main(cache, only, ...names) {
  const jobs = []
  for (const world of only ? [only] : ['0', '1', '2991']) {
    const standing = JSON.parse(fs.readFileSync(path.join(cache, world, 'standing.json'), 'utf8'))
    fs.mkdirSync(path.join(cache, 'nodes', world), { recursive: true })
    for (const name of names.length ? names : Object.keys(standing)) jobs.push([world, name, (standing[name] ?? []).length])
  }
  // The fullest tiles first, so that no worker is left alone with one at the end.
  jobs.sort((a, b) => b[2] - a[2])
  const began = Date.now()
  const crew = Math.min(jobs.length, Math.max(2, Math.floor(os.cpus().length * 0.6)))
  let done = 0
  await Promise.all(
    Array.from({ length: crew }, () => {
      const w = new Worker(fileURLToPath(import.meta.url), { workerData: { floors: cache } })
      return new Promise((resolve, reject) => {
        const give = () => {
          const job = jobs.shift()
          if (job) w.postMessage(job)
          else w.terminate().then(resolve)
        }
        w.on('message', () => {
          done++
          give()
        })
        w.on('error', reject)
        give()
      })
    }),
  )
  console.log(`${done} tiles in ${Math.round((Date.now() - began) / 1000)} s`)
}

if (workerData?.floors) {
  const cache = workerData.floors
  const lists = {}
  parentPort.on('message', ([world, name]) => {
    lists[world] ??= JSON.parse(fs.readFileSync(path.join(cache, world, 'standing.json'), 'utf8'))
    const [x, y] = name.split('_').map(Number)
    const cells = tileNodes(cache, world, x, y, lists[world])
    fs.writeFileSync(path.join(cache, 'nodes', world, `${name}.json`), JSON.stringify(pack(cells)))
    parentPort.postMessage(name)
  })
} else if (isMainThread && process.argv[1]?.endsWith('walk.mjs')) {
  await main(...process.argv.slice(2))
}
