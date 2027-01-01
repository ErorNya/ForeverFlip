// What carries a player between two spots that no walk joins, within one continent. Ships come from the client's own
// routes; lifts, the portal of Teldrassil and the tram are few and written down here.
import { Casc } from './casc.mjs'
import { table } from './db2.mjs'
import { WIDE } from './graph.mjs'
import { MID, WATER } from './walk.mjs'

const ROUTES = 1000437 // TaxiPathNode.db2; its column 7 is how long a ship waits there
const WAITS = { ship: 500, zeppelin: 500, tram: 900, lift: 120, portal: 20 } // in yards of walking, as the addon counts
const KINDS = ['ship', 'zeppelin', 'tram', 'lift', 'portal']

// [kind, whom it serves, from, to, one way]; a spot is north, west and up.
const KNOWN = {
  0: [
    ['tram', 'A', [-4838, -1317, 502], [-8364, 535, 91]],
    ['lift', 'H', [1596, 283, 55], [1596, 302, -41]],
    ['lift', 'H', [1553, 241, 55], [1534, 241, -41]],
    ['lift', 'H', [1595, 198, 55], [1595, 179, -41]],
  ],
  1: [
    ['portal', '', [9945, 2617, 1316], [8786, 967, 30], true],
    ['portal', '', [8799, 970, 30], [9946, 2613, 1316], true],
    ['lift', '', [-1290, 188, 131], [-1310, 180, 68]],
    ['lift', '', [-1037, -49, 140], [-1028, -28, 69]],
    ['lift', '', [-4671, -1850, 86], [-4665, -1828, -44]],
    ['lift', '', [-5382, -2489, 89], [-5399, -2505, -41]],
  ],
}

// Every ship that lands twice on one continent: { world: [[kind, side, from, to]] }.
export function ways(folder, product) {
  const casc = new Casc(folder, product)
  const out = structuredClone(KNOWN)
  const f = new DataView(new ArrayBuffer(4))
  const real = (v) => (f.setUint32(0, v), f.getFloat32(0))
  const stops = new Map()
  for (const [spot, , route, , world, , wait] of table(casc.file(ROUTES, true)).values()) {
    if (wait > 0) stops.set(route, [...(stops.get(route) ?? []), [world, spot.map(real)]])
  }
  for (const list of stops.values()) {
    for (let i = 1; i < list.length; i++) {
      const [[w, a], [v, b]] = [list[i - 1], list[i]]
      if (w !== v || Math.hypot(a[0] - b[0], a[1] - b[1]) < 100) continue
      const same = (l) => l.some(([, , c, d]) => [c, d].some((s) => Math.hypot(s[0] - a[0], s[1] - a[1]) < 50) && [c, d].some((s) => Math.hypot(s[0] - b[0], s[1] - b[1]) < 50))
      const high = a[2] > 40 || b[2] > 40
      if (!same((out[w] ??= []))) out[w].push([high ? 'zeppelin' : 'ship', high ? 'H' : 'A', a, b])
    }
  }
  return out
}

// The floor one steps off on: the nearest dry one at about that height.
function landing(at, [north, west, up]) {
  const fx = ((MID - west) / (MID * 2)) * WIDE
  const fy = ((MID - north) / (MID * 2)) * WIDE
  let best = null
  let far = Infinity
  for (let y = Math.floor(fy) - 9; y <= fy + 9; y++) {
    for (let x = Math.floor(fx) - 9; x <= fx + 9; x++) {
      for (const n of at.get(y * WIDE + x) ?? []) {
        const d = Math.hypot(x + 0.5 - fx, y + 0.5 - fy) + Math.abs(n.z - up) / 6
        if (Math.abs(n.z - up) < 25 && !(n.flags & WATER) && d < far) {
          best = n
          far = d
        }
      }
    }
  }
  return best
}

// [kind, side, wait, from, its block, to, its block, one way]; a floor is its square's number and its own number in it.
export function links(at, list) {
  const out = []
  for (const [kind, side, a, b, single] of list) {
    const ends = [landing(at, a), landing(at, b)]
    if (!ends[0] || !ends[1]) {
      console.log(`no landing for the ${kind} at ${a.map(Math.round)} or ${b.map(Math.round)}`)
      continue
    }
    const flat = ends.flatMap((n) => [n.key, n.k, n.part.key, n.part.k])
    out.push([KINDS.indexOf(kind) + 1, side, WAITS[kind], ...flat, single ? 1 : 0])
  }
  return out
}
