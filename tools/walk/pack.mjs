// Step 3 of 3, after seeds.py: thins the floors out to what a way needs and writes them for the addon.
//   node --max-old-space-size=5000 tools/walk/pack.mjs <cache folder> <game folder> <product>
//
// Kept are the islands big enough to matter. Floors of a square that a player gets to from each other by a step or two
// become one, and scraps that lead nowhere go. Blocks of 8 x 8 squares make a second, coarse grid in the same form, in
// which the addon looks for a long way first.
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { isMainThread, parentPort, Worker, workerData } from 'node:worker_threads'
import { fileURLToPath } from 'node:url'
import { islands, load, nodeAt, WIDE } from './graph.mjs'
import { CELLS, INSIDE, MID, UNDER, WATER } from './walk.mjs'
import { links, ways } from './links.mjs'

const WORLDS = ['0', '1', '2991']
const BIG = 500 // squares: an island worth keeping though nothing is known to live on it
const YARDS = 25 / 3 // a square

// The thinned graph: for each square that has any a list of { z, size, flags, to: Map(other node -> true) }.
function thin(g, of, keep, wanted) {
  const nodes = new Array(g.n)
  const at = new Map()
  for (let i = 0; i < g.n; i++) {
    if (!keep[of[i]]) continue
    const key = g.y[i] * WIDE + g.x[i]
    const n = { key, z: g.z[i], size: g.size[i], flags: g.flags[i], to: new Set(), goal: 0 }
    nodes[i] = n
    if (!at.has(key)) at.set(key, [])
    at.get(key).push(n)
  }
  for (let w = 0; w < g.ways; w++) {
    const a = nodes[g.from[w]]
    const b = nodes[g.to[w]]
    if (!a || !b) continue
    a.to.add(b)
    b.to.add(a)
  }
  for (const [i, count] of wanted) if (nodes[i]) nodes[i].goal += count

  const merge = (a, b) => {
    a.z = (a.z * a.size + b.z * b.size) / (a.size + b.size)
    a.flags = b.size > a.size ? b.flags : a.flags
    a.size += b.size
    a.goal += b.goal
    for (const n of b.to) {
      n.to.delete(b)
      n.to.add(a)
      a.to.add(n)
    }
  }
  const drop = (n) => {
    for (const m of n.to) m.to.delete(n)
    n.to.clear()
  }
  // Whether the neighbours of a node reach each other within a few squares without it.
  const spare = (n) => {
    const all = [...n.to]
    const seen = new Set([n, all[0]])
    let edge = [all[0]]
    for (let d = 0; d < 4 && edge.length; d++) {
      const next = []
      for (const a of edge) {
        for (const b of a.to) {
          if (!seen.has(b)) {
            seen.add(b)
            next.push(b)
          }
        }
      }
      edge = next
    }
    return all.every((m) => seen.has(m))
  }
  for (let round = 0; round < 3; round++) {
    for (const [key, list] of at) {
      if (list.length > 1) {
        list.sort((a, b) => b.size - a.size)
        for (let i = 0; i < list.length; i++) {
          for (let j = list.length - 1; j > i; j--) {
            const [a, b] = [list[i], list[j]]
            if (Math.abs(a.z - b.z) <= 3 && [...b.to].some((n) => a.to.has(n))) {
              merge(a, b)
              list.splice(j, 1)
            }
          }
        }
        for (let j = list.length - 1; j >= 0 && list.length > 1; j--) {
          const n = list[j]
          if (!n.goal && (n.to.size === 0 || (n.size < 24 && (n.to.size === 1 || spare(n))))) {
            drop(n)
            list.splice(j, 1)
          }
        }
      }
      const n = list[0]
      if (list.length === 1 && !n.goal && n.size < 12 && n.to.size <= 1) {
        drop(n)
        at.delete(key)
      }
    }
  }
  // First the floor under the open sky, then the largest: the addon takes the first when nothing tells it better.
  for (const list of at.values()) {
    list.sort((a, b) => (a.flags & UNDER) - (b.flags & UNDER) || b.size - a.size)
    list.forEach((n, k) => (n.k = k))
  }
  return at
}

// Blocks of 8 x 8 squares in the same form. A floor of a block is what joins inside it, numbered by size and then by
// its first square, so that the addon can tell which one a square belongs to.
function coarse(at) {
  const blocks = new Map()
  for (const [key, list] of at) {
    const b = ((key / WIDE) >> 3) * WIDE + ((key % WIDE) >> 3)
    if (!blocks.has(b)) blocks.set(b, [])
    blocks.get(b).push(...list)
  }
  const out = new Map()
  for (const [key, all] of blocks) {
    all.sort((a, b) => a.key - b.key || a.k - b.k)
    const parts = []
    for (const first of all) {
      if (first.part) continue
      const part = { key, z: 0, size: 0, flags: 0, to: new Set(), goal: 0, wet: 0, dark: 0 }
      const stack = [first]
      first.part = part
      while (stack.length) {
        const n = stack.pop()
        part.size++
        part.z += n.z
        if (n.flags & WATER) part.wet++
        if (n.flags & UNDER) part.dark++
        for (const m of n.to) {
          if (!m.part && ((m.key / WIDE) >> 3) * WIDE + ((m.key % WIDE) >> 3) === key) {
            m.part = part
            stack.push(m)
          }
        }
      }
      part.z /= part.size
      part.flags = (part.wet * 2 > part.size ? WATER : 0) | (part.dark * 2 > part.size ? UNDER : 0)
      parts.push(part)
    }
    parts.sort((a, b) => b.size - a.size) // equal sizes stay in the order of their first squares
    parts.forEach((n, k) => (n.k = k))
    out.set(key, parts)
  }
  for (const all of blocks.values()) {
    for (const n of all) {
      for (const m of n.to) {
        if (n.part === m.part || n.part.key === m.part.key) continue
        n.part.to.add(m.part)
        m.part.to.add(n.part)
      }
    }
  }
  return out
}

const quarter = (z) => Math.round(z / 8)

// One sheet of 64 x 64 squares, before it is pressed:
//   4096 bytes, one a square: 1 there is a floor, 2 no way east though there is a floor, 4 none south, 8 under the
//   ground, 16 water, 32 a room or a cave;
//   1024 bytes: the height of each 2 x 2 squares in steps of 8 yards, as the step from the one before;
//   then the other floors of a square: how far on its square is, its height over the first floor in steps of 2 yards,
//   its marks (64: what is known to be here is on this floor), how many ways it has and the ways, each the side (0 north,
//   1 east, 2 south, 3 west) * 32 + the number of the floor there.
function sheet(at, left, top) {
  const first = Buffer.alloc(4096)
  const high = Buffer.alloc(1024)
  const more = []
  const level = []
  let any = false
  let last = 0
  const get = (x, y) => at.get((top + y) * WIDE + left + x)
  for (let y = 0; y < 64; y += 2) {
    for (let x = 0; x < 64; x += 2) {
      const some = [get(x, y), get(x + 1, y), get(x, y + 1), get(x + 1, y + 1)].filter(Boolean).map((l) => l[0].z)
      const before = x ? level[level.length - 1] : y ? level[level.length - 32] : 0
      const z = some.length ? quarter(some.reduce((a, b) => a + b, 0) / some.length) : before
      high[(y / 2) * 32 + x / 2] = (z - before) & 255
      level.push(z)
    }
  }
  for (let y = 0; y < 64; y++) {
    for (let x = 0; x < 64; x++) {
      const list = get(x, y)
      if (!list) continue
      any = true
      const n = list[0]
      const side = (dx, dy) => at.get((top + y + dy) * WIDE + left + x + dx)?.[0]
      const [e, s] = [side(1, 0), side(0, 1)]
      const kind = (m) => (m.flags & UNDER ? 8 : 0) | (m.flags & WATER ? 16 : 0) | (m.flags & INSIDE ? 32 : 0)
      first[y * 64 + x] = 1 | (e && !n.to.has(e) ? 2 : 0) | (s && !n.to.has(s) ? 4 : 0) | kind(n)
      const most = Math.max(...list.map((m) => m.goal))
      for (const m of list.slice(1)) {
        const c = y * 64 + x
        for (; c - last > 254; last += 255) more.push(255)
        const over = Math.round((m.z - level[(y >> 1) * 32 + (x >> 1)] * 8) / 2)
        const ways = [...m.to].map((o) => {
          const [dx, dy] = [(o.key % WIDE) - left - x, Math.floor(o.key / WIDE) - top - y]
          return (dy < 0 ? 0 : dx > 0 ? 1 : dy > 0 ? 2 : 3) * 32 + Math.min(31, o.k)
        })
        more.push(c - last, Math.max(1, Math.min(255, over + 128)), kind(m) | (most > 0 && m.goal === most ? 64 : 0), ways.length, ...ways.sort((a, b) => a - b))
        last = c
      }
    }
  }
  return any ? Buffer.concat([first, high, Buffer.from(more)]) : null
}

function sheets(at) {
  const keys = new Set()
  for (const key of at.keys()) keys.add((Math.floor(key / WIDE) >> 6) * 64 + ((key % WIDE) >> 6))
  const out = {}
  for (const key of [...keys].sort((a, b) => a - b)) {
    const raw = sheet(at, (key % 64) * 64, (key >> 6) * 64)
    if (raw) out[key] = zlib.deflateRawSync(raw, { level: 9 }).toString('base64')
  }
  return out
}

function one(cache, world, carried) {
  const g = load(cache, world)
  const { of, size } = islands(g)
  const seeds = JSON.parse(fs.readFileSync(path.join(cache, 'seeds.json'), 'utf8'))[world] ?? []
  const lives = new Map()
  const wanted = new Map()
  for (const s of seeds) {
    const i = nodeAt(g, s[2], s[3], s[4])
    if (i < 0) continue
    lives.set(of[i], (lives.get(of[i]) ?? 0) + 1)
    if (s[0] !== 'g') wanted.set(i, (wanted.get(i) ?? 0) + 1)
  }
  const keep = size.map((n, k) => n >= 20000 || (n >= BIG && world === '2991') || (n >= 100 && (lives.get(k) ?? 0) >= 2))
  // A plateau nobody gets to over ground that is walked, as the one over Ironforge, would only draw ways up there.
  const main = size.reduce((a, n, k) => (n > size[a] ? k : a), 0)
  const shared = new Map()
  for (let sq = 0; sq < g.first.length; sq++) {
    if (g.first[sq] < 0) continue
    const here = new Set()
    for (let i = g.first[sq]; i < g.first[sq] + g.count[sq]; i++) if (keep[of[i]]) here.add(of[i])
    if (here.has(main)) for (const k of here) shared.set(k, (shared.get(k) ?? 0) + 1)
  }
  for (const [k, n] of shared) if (k !== main && n > size[k] * 0.3) keep[k] = false
  const at = thin(g, of, keep, wanted)
  const big = coarse(at)
  const count = [...at.values()].reduce((a, l) => a + l.length, 0)
  const out = { near: sheets(at), far: sheets(big), links: links(at, carried ?? []) }
  const bytes = (o) => Object.values(o).reduce((a, s) => a + s.length, 0)
  return [out, `world ${world}: ${keep.filter(Boolean).length} islands, ${at.size} squares, ${count - at.size} more floors, ${bytes(out.near)} + ${bytes(out.far)} bytes, ${out.links.length} links`]
}

// What the addon reads: F.Static.walk = { [continent] = { near = sheets, far = sheets, links = { ... } } }.
function lua(made, client) {
  const q = (v) => (typeof v === 'string' ? `"${v}"` : v)
  const out = [
    `-- Where one can walk in WoW Forever (client ${client}), written by tools/walk. What the letters mean: pack.mjs, sheet().`,
    'local F = ForeverFlip',
    '-- The game still runs on the file list of 0x40b2 until a restart. That list has no Compat yet here, and names only the',
    '-- files of the running game.',
    'if F.Compat and F.Compat.isRetail() then',
    '    return',
    'end',
    'F.Static = F.Static or {}',
    'F.Static.walk = {}',
  ]
  WORLDS.forEach((w, i) => {
    const { near, far, links } = made[i][0]
    out.push(`F.Static.walk[${w}] = {`, '    links = {')
    for (const l of links) out.push(`        { ${l.map(q).join(', ')} },`)
    out.push('    },')
    for (const [name, sheets] of [['near', near], ['far', far]]) {
      out.push(`    ${name} = {`)
      for (const [key, text] of Object.entries(sheets)) out.push(`        [${key}] = "${text}",`)
      out.push('    },')
    }
    out.push('}')
  })
  return out.join('\n') + '\n'
}

if (workerData?.pack) {
  parentPort.postMessage(one(...workerData.pack))
} else if (isMainThread && process.argv[1]?.endsWith('pack.mjs')) {
  const [cache, folder, product] = process.argv.slice(2)
  const carried = ways(folder, product)
  const made = await Promise.all(
    WORLDS.map((w) => new Promise((resolve, reject) => new Worker(fileURLToPath(import.meta.url), { workerData: { pack: [cache, w, carried[w]] }, resourceLimits: { maxOldGenerationSizeMb: 5000 } }).on('message', resolve).on('error', reject))),
  )
  for (const [, said] of made) console.log(said)
  const text = lua(made, fs.readFileSync(path.join(cache, 'client.txt'), 'utf8').trim())
  fs.writeFileSync(fileURLToPath(new URL('../../ForeverFlip/Data/WalkForever.lua', import.meta.url)), text)
  console.log(`${text.length} bytes`)
}
