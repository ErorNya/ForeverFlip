// The tiles of one world as a single graph in flat arrays. Node `i` stands in square (x[i], y[i]), counted from the
// north-west corner of the world's 64 x 64 tiles.
import fs from 'node:fs'
import path from 'node:path'
import { CELLS } from './walk.mjs'

export const WIDE = 64 * CELLS

export function load(cache, world) {
  const folder = path.join(cache, 'nodes', String(world))
  const names = fs.readdirSync(folder).filter((n) => n.endsWith('.json'))
  const tiles = new Map()
  let nodes = 0
  let ways = 0
  for (const name of names) {
    const squares = JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8'))
    for (const list of squares) {
      nodes += list.length
      for (const n of list) ways += n[5].length + n[6].length
    }
    const [x, y] = name.slice(0, -5).split('_').map(Number)
    tiles.set(y * 64 + x, squares)
  }
  const g = {
    n: nodes,
    x: new Uint16Array(nodes),
    y: new Uint16Array(nodes),
    z: new Float32Array(nodes),
    size: new Uint8Array(nodes),
    flags: new Uint8Array(nodes),
    dx: new Uint8Array(nodes),
    dy: new Uint8Array(nodes),
    first: new Int32Array(WIDE * WIDE).fill(-1),
    count: new Uint8Array(WIDE * WIDE),
    from: new Int32Array(ways),
    to: new Int32Array(ways),
    ways: 0,
  }
  let i = 0
  for (const [key, squares] of tiles) {
    for (let c = 0; c < squares.length; c++) {
      const x = (key % 64) * CELLS + (c % CELLS)
      const y = (key >> 6) * CELLS + Math.floor(c / CELLS)
      const at = y * WIDE + x
      g.first[at] = i
      g.count[at] = squares[c].length
      for (const n of squares[c]) {
        g.x[i] = x
        g.y[i] = y
        g.z[i] = n[0]
        g.size[i] = n[1]
        g.flags[i] = n[2]
        g.dx[i] = Math.round(n[3] * 10)
        g.dy[i] = Math.round(n[4] * 10)
        i++
      }
    }
  }
  for (const [key, squares] of tiles) {
    for (let c = 0; c < squares.length; c++) {
      const at = ((key >> 6) * CELLS + Math.floor(c / CELLS)) * WIDE + (key % 64) * CELLS + (c % CELLS)
      squares[c].forEach((n, k) => {
        for (const [side, next] of [[5, at + 1], [6, at + WIDE]]) {
          if (g.first[next] < 0) continue
          for (const m of n[side]) {
            if (m >= g.count[next]) continue
            g.from[g.ways] = g.first[at] + k
            g.to[g.ways++] = g.first[next] + m
          }
        }
      })
    }
    tiles.set(key, null)
  }
  index(g)
  return g
}

// The neighbours of node i are g.near[g.start[i] .. g.start[i + 1] - 1].
function index(g) {
  g.start = new Int32Array(g.n + 1)
  for (let w = 0; w < g.ways; w++) {
    g.start[g.from[w] + 1]++
    g.start[g.to[w] + 1]++
  }
  for (let i = 0; i < g.n; i++) g.start[i + 1] += g.start[i]
  g.near = new Int32Array(g.ways * 2)
  const at = g.start.slice()
  for (let w = 0; w < g.ways; w++) {
    g.near[at[g.from[w]]++] = g.to[w]
    g.near[at[g.to[w]]++] = g.from[w]
  }
}

// Every node's island: the nodes one can walk to from each other carry one number.
export function islands(g) {
  const of = new Int32Array(g.n).fill(-1)
  const size = []
  const stack = []
  for (let i = 0; i < g.n; i++) {
    if (of[i] !== -1) continue
    const id = size.length
    let n = 0
    of[i] = id
    stack.push(i)
    while (stack.length) {
      const k = stack.pop()
      n++
      for (let w = g.start[k]; w < g.start[k + 1]; w++) {
        const j = g.near[w]
        if (of[j] === -1) {
          of[j] = id
          stack.push(j)
        }
      }
    }
    size.push(n)
  }
  return { of, size }
}

// The node at a spot of the world (north, west, up), or -1.
export function nodeAt(g, north, west, z, reach = 6) {
  const TILE = 1600 / 3
  const x = Math.floor(((32 * TILE - west) / TILE) * CELLS)
  const y = Math.floor(((32 * TILE - north) / TILE) * CELLS)
  let best = -1
  let off = reach
  const at = y * WIDE + x
  for (let i = g.first[at]; i >= 0 && i < g.first[at] + g.count[at]; i++) {
    const d = Math.abs(g.z[i] - z)
    if (d < off) {
      best = i
      off = d
    }
  }
  return best
}
