"""Read the SavedVariables subset used by Forever Flip and the two Sync price packs.

Like Sync's ffscan reader, this accepts literal tables. Keep strings as bytes because packed
history stores byte lengths and Lua's decimal escapes can represent individual UTF-8 bytes.
"""

import base64
import math
import re
import zlib


_SPACE = re.compile(rb"(?:\s+|--[^\n]*)*")
_NAME = re.compile(rb"([A-Za-z_][A-Za-z_0-9]*)\s*=")
_NUMBER = re.compile(rb"-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)")
_LONG = re.compile(rb"\[(=*)\[")
_ESCAPES = dict(zip(b"abfnrtv", b"\a\b\f\n\r\t\v"))


def _unescape(match):
    token = match[1]
    if token.isdigit():
        return bytes([int(token)])
    return bytes([_ESCAPES.get(token[0], token[0])])


def add_encoding(lua):
    """Gives a simulator the game's C_EncodingUtil: the game saves the history compressed, and a tool
    without these calls would find no history in the file.

    Lua strings reach Python as UTF-8 here, which compressed bytes are not. So CompressString already
    answers in Base64 and the two Base64 calls hand the text through: what is saved is the same."""
    calls = {
        "CompressString": lambda text, *_: base64.b64encode(zlib.compress(text.encode(), 1, -15)),
        "DecompressString": lambda data, *_: zlib.decompress(base64.b64decode(data), -15),
        "EncodeBase64": lambda data, *_: data,
        "DecodeBase64": lambda text, *_: text,
    }
    # The addon asks for functions; a Python callable is userdata to Lua.
    wrap = lua.execute("return function(call) return function(...) return call(...) end end")
    lua.globals().C_EncodingUtil = lua.table_from({name: wrap(call) for name, call in calls.items()})


class Reader:
    def __init__(self, path):
        self.data = path.read_bytes().removeprefix(b"\xef\xbb\xbf").replace(b"\r\n", b"\n")
        self.pos = 0

    def skip(self):
        self.pos = _SPACE.match(self.data, self.pos).end()

    def take(self, token):
        self.skip()
        if self.data.startswith(token, self.pos):
            self.pos += len(token)
            return True
        return False

    def expect(self, token):
        if not self.take(token):
            raise ValueError(f"unexpected format at byte {self.pos}")

    def string(self, quote):
        start = self.pos + 1
        end = self.data.find(quote, start)
        while end >= 0:
            back = end - 1
            while back >= start and self.data[back] == 92:
                back -= 1
            if (end - back) % 2:
                self.pos = end + 1
                body = self.data[start:end]
                if b"\\" not in body:
                    return body
                if body.count(b"\\") == body.count(b"\\n"):
                    return body.replace(b"\\n", b"\n")
                return re.sub(rb"\\(\d{1,3}|.)", _unescape, body, flags=re.S)
            end = self.data.find(quote, end + 1)
        raise ValueError("unfinished string")

    def value(self, depth=0):
        self.skip()
        if depth > 64:
            raise ValueError("table nesting too deep")
        c = self.data[self.pos:self.pos + 1]
        if c in (b'"', b"'"):
            return self.string(c)
        if c == b"{":
            self.pos += 1
            return self.table(depth + 1)
        if match := _LONG.match(self.data, self.pos):
            end = self.data.find(b"]" + match[1] + b"]", match.end())
            if end < 0:
                raise ValueError("unfinished long string")
            self.pos = end + len(match[1]) + 2
            return self.data[match.end():end].removeprefix(b"\n")
        if match := _NUMBER.match(self.data, self.pos):
            self.pos = match.end()
            num = match[0]
            value = float.fromhex(num.decode()) if b"x" in num.lower() else float(num)
            if math.isfinite(value):
                return value
            raise ValueError("nonfinite number")
        for token, value in ((b"true", True), (b"false", False), (b"nil", None)):
            if self.take(token):
                return value
        raise ValueError(f"expected a literal at byte {self.pos}")

    def table(self, depth):
        result, index = {}, 1
        while not self.take(b"}"):
            if match := _NAME.match(self.data, self.pos):
                key = match[1]
                self.pos = match.end()
            elif not _LONG.match(self.data, self.pos) and self.take(b"["):
                key = self.value(depth)
                if type(key) not in (bytes, float):
                    raise ValueError("invalid table key")
                self.expect(b"]")
                self.expect(b"=")
            else:
                key, index = index, index + 1
            result[key] = self.value(depth)
            if not (self.take(b",") or self.take(b";")):
                self.expect(b"}")
                break
        return result

    def assignments(self, *names):
        result = {}
        self.skip()
        while self.pos < len(self.data):
            match = _NAME.match(self.data, self.pos)
            if not match or match[1] not in names or match[1] in result:
                raise ValueError(f"unexpected assignment at byte {self.pos}")
            self.pos = match.end()
            value = self.value()
            if value is not None:
                if not isinstance(value, dict):
                    raise ValueError("expected a saved table")
                result[match[1]] = value
            self.take(b";")
            self.skip()
        return result


# Sync's price_file has one fixed loop. Recognize it as a delimiter and filter the
# community scans here, so no code from the installed pack needs to run.
_FILTER = b"""local kept = {}
for _, text in ipairs(type(shared.scans) == "table" and shared.scans or {}) do
    local scope, at = text:match("^FF%d+|([^|]+)|(%w+)|")
    if not (scope and covered[scope] and (tonumber(at, 36) or 0) <= covered[scope] + 3600) then
        kept[#kept + 1] = text
    end
end"""


def price_pack(path, shared):
    reader = Reader(path)
    if not reader.take(b"local"):
        return reader.assignments(b"ForeverFlipShared")[b"ForeverFlipShared"]
    result = shared if shared is not None else {}
    if reader.take(b"s = ForeverFlipShared or {}"):
        reader.expect(b"ForeverFlipShared = s")
        reader.expect(b"s.generated = s.generated or")
        result.setdefault(b"generated", reader.value())
        for field in (b"official", b"scans"):
            reader.expect(b"s." + field + b" =")
            result[field] = reader.value()
    else:
        reader.expect(b'shared = type(ForeverFlipShared) == "table" and ForeverFlipShared or {}')
        reader.expect(b"ForeverFlipShared = shared")
        reader.expect(b"shared.generated = shared.generated or")
        result.setdefault(b"generated", reader.value())
        reader.expect(b"local covered =")
        covered = result[b"official"] = reader.value()
        reader.expect(b"shared.official = covered")
        reader.expect(b"shared.sales =")
        result[b"sales"] = reader.value()
        if reader.take(b"shared.revisions ="):
            result[b"revisions"] = reader.value()
        reader.expect(_FILTER)
        kept = []
        for line in result.get(b"scans", {}).values():
            match = re.match(rb"FF\d+\|([^|]+)\|([0-9a-zA-Z]+)\|", line)
            if match and match[1] in covered and int(match[2], 36) <= covered[match[1]] + 3600:
                continue
            kept.append(line)
        while reader.take(b"kept[#kept + 1] ="):
            kept.append(reader.value())
        reader.expect(b"shared.scans = kept")
        result[b"scans"] = kept
    reader.skip()
    if reader.pos != len(reader.data):
        raise ValueError("unexpected code after price pack")
    return result
