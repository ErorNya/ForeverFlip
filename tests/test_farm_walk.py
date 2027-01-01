"""The way on foot to a goal (Modules/FarmWalk.lua), on a small made-up land and on the real one."""

import base64
import random
import unittest
import zlib

from farm_world import world
from test_addon import ADDON, load_lua
from test_farm_run import RUN

WIDE = 4096
MID = 51200 / 3
YARDS = 25 / 3
LEFT, TOP = 2048, 2048  # the square in the north-west corner of the land
SIDES = {(0, -1): 0, (1, 0): 1, (0, 1): 2, (-1, 0): 3}


def pack(first, high, more):
    """One sheet as tools/walk/pack.mjs writes it."""
    raw = bytearray(first) + bytearray(1024)
    before, rows = 0, []
    for i in range(1024):
        z = high(i % 32 * 2, i // 32 * 2)
        before = rows[i - 1] if i % 32 else rows[i - 32] if i else 0
        rows.append(z)
        raw[4096 + i] = (z - before) & 255
    last = 0
    for c, over, mark, ways in sorted(more):
        while c - last > 254:
            raw.append(255)
            last += 255
        raw += bytes([c - last, over + 128, mark, len(ways), *ways])
        last = c
    squeeze = zlib.compressobj(9, zlib.DEFLATED, -15)
    return base64.b64encode(squeeze.compress(bytes(raw)) + squeeze.flush()).decode()


class Land:
    """A land of 64 x 64 squares from rows of text, 8 yards high where `high` says so: "#" a wall, "." ground, "~"
    water, "u" the floor of a cave, "b" ground with a cave under it. Every floor joins those beside it on its level."""

    def __init__(self, rows, high=None, links=()):
        rows = [r.ljust(64, '#') for r in rows] + ['#' * 64] * (64 - len(rows))
        self.rows, self.high, self.links = rows, high or (lambda x, y: 0), links
        floors = {}
        for y, row in enumerate(rows):
            for x, c in enumerate(row):
                floors[x, y] = {'#': [], '.': ['s'], '~': ['w'], 'u': ['c'], 'b': ['s', 'c'], 'm': ['m']}[c]
        self.floors = floors

    def joins(self, a, b):
        return a == b or 'm' in (a, b) or {a, b} == {'s', 'w'}

    def near(self):
        first, more = bytearray(4096), []
        for (x, y), here in self.floors.items():
            if not here:
                continue
            value = 1 | {'s': 0, 'w': 16, 'c': 8, 'm': 0}[here[0]]
            for side, bit in (((1, 0), 2), ((0, 1), 4)):
                there = self.floors.get((x + side[0], y + side[1]))
                if there and not self.joins(here[0], there[0]):
                    value |= bit
            first[y * 64 + x] = value
            for k, kind in enumerate(here[1:], 1):
                ways = [
                    d * 32 + j
                    for (dx, dy), d in SIDES.items()
                    for j, other in enumerate(self.floors.get((x + dx, y + dy), []))
                    if self.joins(kind, other)
                ]
                more.append((y * 64 + x, -10, 8 | (64 if getattr(self, 'known', None) == (x, y) else 0), ways))
        return pack(first, self.high, more)

    def far(self):
        """Blocks of 8 x 8 squares with their parts, the largest first."""
        of, parts = {}, {}
        for block in range(64):
            bx, by = block % 8, block // 8
            own = []
            squares = [(x, y) for y in range(by * 8, by * 8 + 8) for x in range(bx * 8, bx * 8 + 8)]
            for x, y in squares:
                for k in range(len(self.floors[x, y])):
                    if (x, y, k) in of:
                        continue
                    group, stack = [], [(x, y, k)]
                    of[x, y, k] = None
                    while stack:
                        a = stack.pop()
                        group.append(a)
                        for b in self.beside(*a):
                            if b not in of and (b[0] // 8, b[1] // 8) == (bx, by):
                                of[b] = None
                                stack.append(b)
                    own.append(group)
            own.sort(key=lambda g: -len(g))
            for n, group in enumerate(own):
                for a in group:
                    of[a] = (block, n)
            parts[block] = len(own)
        joined = {((of[a]), of[b]) for a in of for b in self.beside(*a) if of[a][0] != of[b][0]}
        first, more = bytearray(4096), []
        for block, n in parts.items():
            bx, by = block % 8, block // 8
            if not n:
                continue
            value = 1
            for (dx, dy), bit in (((1, 0), 2), ((0, 1), 4)):
                other = (by + dy) * 8 + bx + dx
                if bx + dx < 8 and by + dy < 8 and parts[other] and ((block, 0), (other, 0)) not in joined:
                    value |= bit
            first[by * 64 + bx] = value
            for k in range(1, n):
                ways = [
                    d * 32 + o[1]
                    for (dx, dy), d in SIDES.items()
                    for (a, o) in joined
                    if a == (block, k) and o[0] == (by + dy) * 8 + bx + dx and 0 <= bx + dx < 8
                ]
                more.append((by * 64 + bx, 0, 0, ways))
        self.of = of
        return pack(first, lambda x, y: 0, more)

    def beside(self, x, y, k):
        for dx, dy in SIDES:
            for j, other in enumerate(self.floors.get((x + dx, y + dy), [])):
                if self.joins(self.floors[x, y][k], other):
                    yield x + dx, y + dy, j

    def lua(self):
        near, far = self.near(), self.far()

        def end(x, y, k=0):
            block, part = self.of[x, y, k]
            key = (TOP // 8 + block // 8) * WIDE + LEFT // 8 + block % 8
            return f'{(TOP + y) * WIDE + LEFT + x},{k},{key},{part}'

        links = ''.join(f"{{{kind},'{side}',{wait},{end(*a)},{end(*b)},{one}}}," for kind, side, wait, a, b, one in self.links)
        key, big = TOP // 64 * 64 + LEFT // 64, TOP // 8 // 64 * 64 + LEFT // 8 // 64
        return f"F.Static.walk={{[7]={{links={{{links}}},near={{[{key}]='{near}'}},far={{[{big}]='{self.shift(far)}'}}}}}}"

    def shift(self, far):
        """The blocks of this land lie in the middle of a sheet of blocks."""
        assert TOP // 8 % 64 == 0 and LEFT // 8 % 64 == 0
        return far


START = '''
function errors() local e=F.db.errors return e and e[1] and tostring(e[1].text or e[1].msg or e[1]) or nil end
W=F.FarmWalk
local clock=0 debugprofilestop=function() clock=clock+0.01 return clock end
local MID,YARDS=51200/3,25/3
function at(x,y) return MID-(2048+y+.5)*YARDS,MID-(2048+x+.5)*YARDS end
function square(north,west) return math.floor((MID-west)/YARDS)-2048,math.floor((MID-north)/YARDS)-2048 end
function go(x,y,tx,ty,want)
    local n,w=at(x,y) local tn,tw=at(tx,ty)
    local left,north,west,sign,ahead=W.lead(7,n,w,tn,tw,want)
    local slices=0
    while W.working() do W.work() slices=slices+1 assert(slices<5000,'ends') end
    if not W.path then return nil end
    return W.lead(7,n,w,tn,tw,want)
end
function kinds() local out={} for i,s in ipairs(W.path.signs) do out[i]=s.kind end return table.concat(out,' ') end
'''


def client(lua):
    """The client's own unpacking: both steps are done in the second one, so that no raw bytes pass through Python."""
    wrap = lua.eval('function(f) return function(...) return f(...) end end')
    lua.globals()['C_EncodingUtil'] = lua.table_from({
        'DecodeBase64': wrap(lambda s, *_: s),
        'DecompressString': wrap(lambda s, *_: zlib.decompress(base64.b64decode(s, validate=True), -15)),
    })


def land(rows, code, high=None, links=(), known=None):
    lua = world()
    client(lua)
    made = Land(rows, high, links)
    made.known = known
    lua.execute(made.lua() + START + code)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


OPEN = ['.' * 30] * 20
WALL = ['.' * 30] * 8 + ['.' * 2 + '#' * 28] + ['.' * 30] * 8


class WayTests(unittest.TestCase):
    def test_over_open_ground_it_is_a_straight_line(self):
        land(OPEN, '''
        local left=go(2,2,25,12) local n,w=at(2,2) local tn,tw=at(25,12)
        assert(#W.path.north==2 and math.abs(left-math.sqrt((n-tn)^2+(w-tw)^2))<.1,left)
        assert(#W.path.signs==0)
        ''')

    def test_round_a_wall_through_its_gap(self):
        land(WALL, '''
        local left,north,west=go(20,2,20,14) local x,y=square(north,west)
        assert(x<=2 and y>=7 and y<=9,'the arrow points at the gap: '..x..','..y)
        assert(left>2*18*25/3 and left<2*24*25/3,left)
        ''')

    def test_no_corner_lies_behind_a_wall(self):
        """Every piece of the way between two corners crosses floors only."""
        rows = ['.' * 40] * 40
        random.seed(3)
        for _ in range(26):
            x, y, long = random.randrange(34), random.randrange(3, 37), random.randrange(4, 16)
            for i in range(long):
                px, py = (x + i, y) if _ % 2 else (x, y + i)
                if px < 40 and py < 40:
                    rows[py] = rows[py][:px] + '#' + rows[py][px + 1:]
        rows[1] = rows[38] = '.' * 40
        lua = land(rows, 'assert(go(1,1,38,38),"there is a way")')
        north, west = (list(lua.eval(f'W.path.{k}').values()) for k in ('north', 'west'))
        for a in range(1, len(north)):
            steps = 400
            for i in range(steps + 1):
                n, w = north[a - 1] + (north[a] - north[a - 1]) * i / steps, west[a - 1] + (west[a] - west[a - 1]) * i / steps
                x, y = (MID - w) / YARDS - LEFT, (MID - n) / YARDS - TOP
                edge = min(x % 1, 1 - x % 1, y % 1, 1 - y % 1)
                self.assertTrue(rows[int(y)][int(x)] == '.' or edge < 0.15, (x, y))

    def test_without_a_way_there_is_none(self):
        land(['.' * 10 + '#' + '.' * 10] * 12, "assert(go(2,2,18,2)==nil and W.path==nil and not W.working())")

    def test_it_swims_only_when_walking_round_takes_much_longer(self):
        lake = ['.' * 40] * 6 + ['.' * 12 + '~' * 16 + '.' * 12] * 8 + ['.' * 40] * 6
        land(lake, '''
        go(5,9,35,9) assert(kinds()=='','round the lake: '..kinds())
        ''')
        river = ['.' * 10 + '~' * 5 + '.' * 10] * 30
        land(river, "go(2,3,22,3) assert(kinds()=='swim',kinds())")


class LookoutTests(unittest.TestCase):
    def test_the_foot_of_a_climb(self):
        """Flat for 20 squares, then up 8 yards every other square."""
        land(['.' * 50] * 6, '''
        local _,_,_,sign,ahead=go(2,2,40,2) assert(sign.kind=='climb' and #W.path.signs==1,kinds())
        assert(math.abs(ahead-18*25/3)<20,ahead)
        ''', high=lambda x, y: max(0, min(6, (x - 20) // 2)))

    def test_a_gentle_slope_is_no_climb(self):
        land(['.' * 60] * 6, "go(2,2,55,2) assert(kinds()=='',kinds())", high=lambda x, y: x // 16)

    def test_the_mouth_of_a_cave_and_the_way_out(self):
        """The hill over the cave has a floor of its own; the vein in the cave is reached through the mouth, `m`."""
        rows = ['.' * 30] * 4 + ['.' * 4 + 'm' + 'b' * 12 + '.' * 13] + ['.' * 30] * 4
        land(rows, '''
        local left=go(14,1,14,4) assert(kinds()=='' and left<30,'on the hill over it')
        W.stop() local left,north,west,sign,ahead=go(14,1,14,4,'ore')
        assert(sign.kind=='cave' and left>150,kinds()..' '..left)
        local x,y=square(sign.north,sign.west) assert(x<=5 and y==4,x..','..y)
        F.Compat.indoors=function() return true end
        W.stop() local _,_,_,out=go(14,4,20,1) assert(out.kind=='out' and kinds()=='out',kinds())
        ''')

    def test_the_floor_where_something_is_known_to_be(self):
        rows = ['.' * 30] * 4 + ['.' * 4 + 'm' + 'b' * 12 + '.' * 13] + ['.' * 30] * 4
        land(rows, "local left=go(14,1,14,4) assert(kinds()=='cave' and left>150,kinds())", known=(14, 4))

    def test_a_ship_and_whom_it_serves(self):
        rows = ['.' * 10 + '#' * 20 + '.' * 10] * 10
        ship = (1, 'A', 100, (9, 5, 0), (30, 5, 0), 0)
        land(rows, '''
        C_Map.GetBestMapForUnit=C_Map.GetBestMapForUnit
        local left,_,_,sign,ahead=go(2,5,37,5) assert(sign.kind=='ship' and math.abs(ahead-7*25/3)<1,kinds())
        assert(math.abs(left-14*25/3)<1,'the crossing is not walked: '..left)
        local gaps=0 for _ in pairs(W.path.gap) do gaps=gaps+1 end assert(gaps==1)
        W.close() UnitFactionGroup=function() return 'Horde' end
        assert(go(2,5,37,5)==nil,'not for the other side')
        ''', links=[ship])


class FollowTests(unittest.TestCase):
    def test_the_arrow_goes_from_corner_to_corner(self):
        land(WALL, '''
        go(20,2,20,14) local tn,tw=at(20,14) local path,least=W.path,math.huge
        for i=2,#path.north do
            for step=0,20 do
                local n=path.north[i-1]+(path.north[i]-path.north[i-1])*step/20
                local w=path.west[i-1]+(path.west[i]-path.west[i-1])*step/20
                local left=W.lead(7,n,w,tn,tw) assert(left<=least+.5,'never longer on the way: '..left..' '..least) least=left
                assert(W.path==path and not W.working(),'nothing is looked for again')
            end
        end
        assert(least<1,least)
        ''')

    def test_off_the_way_a_new_one_is_found(self):
        land(WALL, '''
        go(20,2,20,14) local first=W.path local tn,tw=at(20,14)
        local n,w=at(28,2) W.lead(7,n,w,tn,tw) assert(not W.working(),'not at once')
        now=now+3 uptime=(uptime or 0)+3 run(3) W.lead(7,n,w,tn,tw) assert(W.working() and W.path==first,'the old one serves meanwhile')
        while W.working() do W.work() end assert(W.path~=first and math.abs(W.path.west[1]-w)<1)
        ''')

    def test_aboard_a_ship_the_way_in_hand_stays(self):
        rows = ['.' * 10 + '#' * 30 + '.' * 10] * 10
        land(rows, '''
        go(2,5,45,5) local first=W.path local tn,tw=at(45,5)
        local n,w=at(25,5) run(3) W.lead(7,n,w,tn,tw) while W.working() do W.work() end
        assert(W.path==first and first,'no floor at sea')
        ''', links=[(1, '', 100, (9, 5, 0), (40, 5, 0), 0)])

    def test_a_flight_master_s_ride_looks_for_nothing(self):
        land(OPEN, '''
        F.Compat.onTaxi=function() return true end
        local n,w=at(2,2) local tn,tw=at(20,2) W.lead(7,n,w,tn,tw) assert(not W.working())
        ''')

    def test_a_slice_of_a_frame_at_most(self):
        """Each slice ends within its share; the clock here runs a hundredth of a millisecond at every look."""
        land(WALL, '''
        local n,w=at(28,0) local tn,tw=at(28,16) W.lead(7,n,w,tn,tw) local slices=0
        W.SLICE=.05 while W.working() do local a=debugprofilestop() W.work(a+10) slices=slices+1 end
        assert(slices>3 and W.path,slices)
        ''')


TELDRASSIL = RUN.replace('UI=nil', '') + '''
W=F.FarmWalk debugprofilestop=debugprofilestop or function() return 0 end
world.maps[1438]={name='Teldrassil',kind=3,parent=1414,c=1,wide=5091.66,high=3393.75,n=11831.25,w=3814.58}
world.map,world.x,world.y=1438,.374,.545 fire('ZONE_CHANGED_NEW_AREA') run(1)
function toward(x,y,group)
    P.start({map=1438,what=2770}) run(1) local w,h=T.size(1438)
    T.trail.stops[T.trail.at]={x=x*w,y=y*h,n=1,group=group or 'ore'} run(2)
end
'''


def teldrassil(code, walk=True, **more):
    lua = world('', **more)
    if walk:
        load_lua(lua, ADDON / 'Data' / 'WalkForever.lua')
    client(lua)
    lua.execute(TELDRASSIL + code)
    errors = lua.eval('errors()')
    assert not errors, errors
    return lua


class RealLandTests(unittest.TestCase):
    """The data that ships, with the trip, the card and the maps on top."""

    def test_the_vein_in_the_cave_by_the_road(self):
        teldrassil('''
        toward(.463,.509) local now=T.now
        assert(now.sign=='cave' and now.dist>now.air and now.dist<560 and now.ahead<now.dist,now.dist)
        local track=T.track(1438) assert(#track>3 and track[1].x/5091.66>.373 and track[1].x/5091.66<.375)
        local last=track[#track] assert(math.abs(last.x/5091.66-.463)<.001 and math.abs(last.y/3393.75-.509)<.001)
        assert(track.signs[1].kind=='cave')
        ''')

    def test_on_the_hill_over_it_one_is_not_there(self):
        teldrassil('''
        world.x,world.y=.463,.505 toward(.463,.5105)
        assert(T.now.air<40 and T.now.here or T.now.dist>60,T.now.dist)
        ''')

    def test_without_the_data_the_line_is_straight_as_by_flight(self):
        teldrassil('''
        toward(.463,.509) assert(not W.on() and not W.path and T.now.dist==T.now.air and not T.now.sign)
        local track=T.track(1438) assert(#track==2 and #track.signs==0)
        ''', walk=False)

    def test_the_card_says_what_comes_next(self):
        teldrassil('''
        toward(.463,.509) local R=F.UI.common.farmRun R.refresh()
        assert(R.frame.crowd:GetText():find('^Cave entrance in %d+ yd$'),R.frame.crowd:GetText())
        F.db.settings.farmSmall=true R.refresh() assert(not R.frame.crowd:GetText():find('Cave'),'the strip has no room yet')
        world.x,world.y=.455,.52 run(3) R.refresh()
        assert(R.frame.crowd:GetText()=='Cave entrance',R.frame.crowd:GetText())
        ''')

    def test_the_way_is_drawn_on_the_page_the_world_map_and_the_minimap(self):
        from test_farm_maps import MAPS
        teldrassil(MAPS + '''
        local w=openMap(1438) w.GetWidth=function() return 1002 end w.GetHeight=function() return 668 end
        world.map,world.x,world.y=1438,.374,.545 toward(.463,.509) openMap(1438) local n=#T.track(1438)-1
        assert(w.lead.lines==n and w.lead.dots==2 and w.lead.words==1,w.lead.lines)
        local first local line=w.lead.line
        w.lead.line=function(x,...) first=first or x return line(x,...) end
        world.x=.38 w:GetScript('OnUpdate')(w,.06) assert(first and math.abs(first-.38*1002)<1,'it moves with him')
        M.wake() followMinimap() assert(M.mini.draw.lines>=1)
        M.choose('off') assert(w.lead.lines==n and M.mini.draw.lines==0,'each map has its own switch')
        M.chooseWorld('off') assert(w.lead.lines==0,'off is off')
        M.choose('run') M.chooseWorld('both') P.finish() assert(not W.path,'nothing is kept after the run')
        M.wake() assert(w.lead.lines==0)
        ''')

    def test_every_ship_lift_and_portal_lands_on_ground(self):
        teldrassil('''
        local n=0
        for id,land in pairs(F.Static.walk) do
            for _,l in ipairs(land.links) do
                n=n+1 W.close() UnitFactionGroup=function() return l[2]=='H' and 'Horde' or 'Alliance' end
                local function at(key) return 51200/3-(math.floor(key/4096)+.5)*25/3,51200/3-(key%4096+.5)*25/3 end
                local n1,w1=at(l[4]) local n2,w2=at(l[8])
                F.Compat.indoors=function() return l[5]>0 end
                W.lead(id,n1,w1,n2,w2) while W.working() do W.work() end
                assert(W.path,'a way for '..id..' '..l[1]..' '..l[4])
            end
        end
        assert(n>=12,n)
        ''')


class OwnFindTests(unittest.TestCase):
    """A listed vein stands to a tenth of a percent where somebody else stood; the player's own find is nearer."""

    def test_the_find_takes_the_place_of_the_listed_one(self):
        teldrassil('''
        local w,h=T.size(1438) local spot
        for _,p in ipairs(T.all(1438)) do if p.group=='ore' and math.abs(p.x/w-.463)<.003 and math.abs(p.y/h-.509)<.003 then spot=p end end
        local n=#T.all(1438) toward(spot.x/w,spot.y/h)
        world.x,world.y=(spot.x+14)/w,(spot.y+9)/h loot('GameObject',1731,{{2770,3}})
        assert(#T.all(1438)==n,'one place, not two')
        local mine for _,p in ipairs(T.all(1438)) do assert(p~=spot) if p.own then mine=p end end
        assert(mine.instead and math.abs(mine.x-spot.x-14)<2)
        T.trail.at=1 T.trail.stops[1]={x=spot.x,y=spot.y,n=1,group='ore'}
        local goal=T.goal() assert(math.abs(goal.x*w-mine.x)<1,'the arrow goes to where he stood')
        ''')

    def test_another_material_moves_nothing(self):
        teldrassil('''
        local w,h=T.size(1438) local spot for _,p in ipairs(T.all(1438)) do if p.group=='ore' then spot=p break end end
        local n=#T.all(1438) world.x,world.y=(spot.x+5)/w,spot.y/h loot('GameObject',1617,{{765,2}})
        local still for _,p in ipairs(T.all(1438)) do still=still or p==spot end assert(still)
        ''')


if __name__ == '__main__':
    unittest.main()
