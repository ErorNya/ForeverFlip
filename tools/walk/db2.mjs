// The rows of a client table (WDC5) by their ID, each an array of whole numbers in the order of the file. Encrypted
// sections are skipped.
export function table(b) {
  if (b.toString('latin1', 0, 4) !== 'WDC5') throw new Error('not a WDC5 table')
  let o = 136
  const next = () => b.readUInt32LE((o += 4) - 4)
  next() // rows
  next() // fields
  const size = next()
  for (let i = 0; i < 6; i++) next()
  const idColumn = b.readUInt16LE(o + 2)
  o += 4
  const fields = next()
  next()
  next()
  const info = next()
  const common = next()
  const pallet = next()
  const count = next()
  const sections = []
  for (let i = 0; i < count; i++) {
    const key = b.readBigUInt64LE(o)
    o += 8
    const [at, rows, text, , ids] = [next(), next(), next(), next(), next()]
    next()
    next()
    next()
    sections.push({ key, at, rows, text, ids })
  }
  o += 4 * fields
  const columns = []
  for (let i = 0; i < info / 24; i++, o += 24) {
    const [bit, bits] = [b.readUInt16LE(o), b.readUInt16LE(o + 2)]
    columns.push({ bit, bits, more: b.readUInt32LE(o + 4), kind: b.readUInt32LE(o + 8), first: b.readUInt32LE(o + 12) })
  }
  let p = o
  for (const c of columns) {
    if (c.kind === 3 || c.kind === 4) {
      c.pallet = p
      p += c.more
    }
  }
  p = o + pallet
  for (const c of columns) {
    if (c.kind !== 2) continue
    c.common = new Map()
    for (let i = 0; i < c.more; i += 8) c.common.set(b.readUInt32LE(p + i), b.readUInt32LE(p + i + 4))
    p += c.more
  }
  const read = (at, bit, bits) => {
    let v = 0n
    for (let i = 7; i >= 0; i--) v = (v << 8n) | BigInt(b[at + (bit >> 3) + i] ?? 0)
    return Number((v >> BigInt(bit & 7)) & ((1n << BigInt(bits)) - 1n))
  }
  const value = (c, at, id) => {
    if (c.kind === 0 && c.bits > 32) return Array.from({ length: c.bits / 32 }, (_, i) => read(at, c.bit + i * 32, 32))
    if (c.kind === 2) return c.common.get(id) ?? c.first
    const v = read(at, c.bit, c.bits)
    return c.pallet === undefined ? v : b.readUInt32LE(c.pallet + 4 * v)
  }
  const out = new Map()
  for (const s of sections) {
    if (s.key !== 0n && b.subarray(s.at, s.at + 64).every((v) => v === 0)) continue
    for (let i = 0; i < s.rows; i++) {
      const at = s.at + i * size
      const id = s.ids ? b.readUInt32LE(s.at + s.rows * size + s.text + i * 4) : null
      const row = columns.map((c) => value(c, at, id))
      out.set(id ?? row[idColumn], row)
    }
  }
  return out
}
