// Reads files of an installed World of Warcraft client by their number. Nothing is written and nothing is asked of
// Blizzard's servers: a file the client has not downloaded, or an encrypted one, is null.
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'

const KEY = 9 // the local index knows the first nine bytes of a key

export class Casc {
  constructor(folder, product) {
    this.data = path.join(folder, 'Data', 'data')
    const info = fs.readFileSync(path.join(folder, '.build.info'), 'utf8').trim().split(/\r?\n/)
    const names = info[0].split('|').map((s) => s.split('!')[0])
    const rows = info.slice(1).map((l) => Object.fromEntries(l.split('|').map((v, i) => [names[i], v])))
    const row = rows.find((r) => r.Product === product)
    if (!row) throw new Error(`no ${product} in ${folder}`)
    this.version = row.Version
    const key = row['Build Key']
    const config = fs.readFileSync(path.join(folder, 'Data', 'config', key.slice(0, 2), key.slice(2, 4), key), 'utf8')
    this.config = Object.fromEntries(
      config.split(/\r?\n/).filter((l) => l.includes(' = ')).map((l) => [l.split(' = ')[0], l.split(' = ')[1].split(' ')]),
    )
    this.open = new Map()
    this.readIndex()
    this.readEncoding(this.config.encoding[1])
    this.readRoot(this.ekey(this.config.root[0]))
  }

  readIndex() {
    const last = new Map()
    for (const name of fs.readdirSync(this.data)) {
      if (!name.endsWith('.idx')) continue
      const bucket = name.slice(0, 2)
      if (!last.has(bucket) || name > last.get(bucket)) last.set(bucket, name)
    }
    this.index = new Map()
    for (const name of last.values()) {
      const b = fs.readFileSync(path.join(this.data, name))
      let at = (8 + b.readUInt32LE(0) + 15) & ~15
      const size = b.readUInt32LE(at)
      at += 8
      for (const end = at + size; at + 18 <= end; at += 18) {
        const key = b.toString('latin1', at, at + KEY)
        if (this.index.has(key)) continue
        const high = b[at + 9]
        const low = b.readUInt32BE(at + 10)
        this.index.set(key, [(high << 2) | (low >>> 30), low & 0x3fffffff, b.readUInt32LE(at + 14)])
      }
    }
  }

  raw(ekey) {
    const at = this.index.get(ekey.slice(0, KEY))
    if (!at) return null
    const [archive, offset, size] = at
    let file = this.open.get(archive)
    if (!file) {
      file = fs.openSync(path.join(this.data, `data.${String(archive).padStart(3, '0')}`), 'r')
      this.open.set(archive, file)
    }
    const b = Buffer.allocUnsafe(size)
    fs.readSync(file, b, 0, size, offset)
    return b.subarray(30)
  }

  // `hollow`: an encrypted piece is left as zeros, for a table whose other pieces are wanted.
  unpack(ekey, hollow) {
    const b = this.raw(ekey)
    if (!b || b.toString('latin1', 0, 4) !== 'BLTE') return null
    const head = b.readUInt32BE(4)
    if (head === 0) return block(b.subarray(8))
    const n = b.readUIntBE(9, 3)
    const out = []
    for (let i = 0, at = head; i < n; i++) {
      const size = b.readUInt32BE(12 + i * 24)
      const part = block(b.subarray(at, at + size)) ?? (hollow ? Buffer.alloc(b.readUInt32BE(16 + i * 24)) : null)
      if (!part) return null
      out.push(part)
      at += size
    }
    return Buffer.concat(out)
  }

  readEncoding(hex) {
    const b = this.unpack(Buffer.from(hex, 'hex').toString('latin1'))
    const page = b.readUInt16BE(5) * 1024
    const pages = b.readUInt32BE(9)
    const spec = b.readUInt32BE(18)
    this.encoding = new Map()
    const start = 22 + spec + pages * 32
    for (let p = 0; p < pages; p++) {
      let at = start + p * page
      const end = at + page
      while (at + 22 < end && b[at] > 0) {
        this.encoding.set(b.toString('latin1', at + 6, at + 22), b.toString('latin1', at + 22, at + 38))
        at += 22 + 16 * b[at]
      }
    }
  }

  ekey(hex) {
    return this.encoding.get(Buffer.from(hex, 'hex').toString('latin1'))
  }

  // Of a file with several versions the one for English is taken.
  readRoot(ekey) {
    const b = this.unpack(ekey)
    this.root = new Map()
    let at = 0
    let version = 0
    if (b.toString('latin1', 0, 4) === 'TSFM') {
      const size = b.readUInt32LE(4)
      version = b.readUInt32LE(8)
      at = size
    }
    while (at + 12 <= b.length) {
      const n = b.readUInt32LE(at)
      let locale, flags
      if (version >= 2) {
        locale = b.readUInt32LE(at + 4)
        flags = (b.readUInt32LE(at + 8) | b.readUInt32LE(at + 12) | (b[at + 16] << 17)) >>> 0
        at += 17
      } else {
        flags = b.readUInt32LE(at + 4)
        locale = b.readUInt32LE(at + 8)
        at += 12
      }
      const keys = at + n * 4
      const english = (locale & 0x2) !== 0 || locale === 0xffffffff
      for (let i = 0, id = -1; i < n; i++) {
        id += b.readInt32LE(at + i * 4) + 1
        if (english && !this.root.has(id)) this.root.set(id, b.toString('latin1', keys + i * 16, keys + i * 16 + 16))
      }
      at = keys + n * 16
      if ((flags & 0x10000000) === 0) at += n * 8
    }
  }

  file(id, hollow) {
    const ekey = this.encoding.get(this.root.get(id))
    return ekey ? this.unpack(ekey, hollow) : null
  }
}

function block(b) {
  const mode = b[0]
  if (mode === 0x4e) return b.subarray(1)
  if (mode === 0x5a) return zlib.inflateSync(b.subarray(1))
  return null // 'E': encrypted
}

// The pieces of a map file: [name, bytes]. Names stand backwards in it.
export function* chunks(b, from = 0, to = b.length) {
  for (let at = from; at + 8 <= to; ) {
    const size = b.readUInt32LE(at + 4)
    yield [b.toString('latin1', at, at + 4).split('').reverse().join(''), b.subarray(at + 8, at + 8 + size)]
    at += 8 + size
  }
}
