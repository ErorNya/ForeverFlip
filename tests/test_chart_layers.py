"""The chart card under a table: views laid over each other for one item, and nothing of the last item."""

import unittest

from test_addon import run

CHART = '''local F,UI,M=ForeverFlip,ForeverFlip.UI,ForeverFlip.Market
local today,hour=math.floor(now/86400),math.floor(now/3600)
local v=UI.dealInsight
v.spark.GetWidth=function() return 480 end
v.spark.GetHeight=function() return 90 end
local function days(prices,sold)
    local h={days={},sales={}}
    for i,m in ipairs(prices) do h.days[i]={d=today-#prices+i,m=m,min=m,n=9,ls=sold and sold[i]} end
    return h
end
local A=days({400,300,350,600,320},{10,40,0,80,20})
local function open(key,h) UI.fillInsight(v,{key=key,id=tonumber(key:match('%d+')),market=true},h,now) end
local tab={}
for _,b in ipairs(v.tabs) do tab[b.view]=b end
local function left(id) tab[id].scripts.OnClick(tab[id],'LeftButton') end
local function right(id) tab[id].scripts.OnClick(tab[id],'RightButton') end
local function on()
    local out,set={},v.layers()
    for _,b in ipairs(v.tabs) do if set[b.view] then out[#out+1]=b.view end end
    return table.concat(out,' ')
end
local function shownBars()
    local n=0
    for _,b in pairs(v.bars) do if b:IsShown() then n=n+1 end end
    return n
end
UI.chartChoice.detail.mode,UI.chartChoice.detail.range='history','week'
'''


class StaleBarTests(unittest.TestCase):
    def test_bars_after_an_empty_hour_go_with_their_item(self):
        # In game: the last 13 hours of one item stayed over the next item's price line.
        run(CHART + '''UI.chartChoice.detail.range='hours'; UI.chartChoice.detail.mode='sell'
        local ring
        for i=11,23 do ring=M.ringPut(ring,hour-23+i,200+i*7,24) end
        open('c:10',{days={},sales={},hr=ring})
        assert(shownBars()==13, shownBars())
        UI.chartChoice.detail.mode,UI.chartChoice.detail.range='history','week'
        open('c:11',A)
        assert(shownBars()==0, shownBars()..' bars of the last item are left')
        assert(#v.xy==5 and not v.summary:IsShown())
        for _,band in pairs(v.bands) do assert(not band:IsShown()) end''')

    def test_fewer_bars_leave_none_behind(self):
        run(CHART + '''UI.chartChoice.detail.mode='buy'
        open('c:10',A); assert(shownBars()==5)
        open('c:11',days({500,510})); assert(shownBars()==2, shownBars())
        open('c:12',{days={},sales={}}); assert(shownBars()==0 and v.empty:IsShown())
        UI.fillInsight(v,nil,nil,now); assert(shownBars()==0)''')


class LayerTests(unittest.TestCase):
    def test_left_click_adds_a_view_and_right_click_takes_it_off(self):
        run(CHART + '''open('c:10',A)
        assert(on()=='history')
        left('sales'); assert(on()=='history sales', on())
        assert(#v.xy==5 and v.dot:IsShown() and shownBars()==4, 'the line stays over the bars')
        left('buy'); assert(on()=='history buy sales' and shownBars()==9)
        left('buy'); assert(on()=='history buy sales', 'a second left click changes nothing')
        right('history'); assert(on()=='buy sales' and not v.dot:IsShown() and not v.xy)
        right('buy'); assert(on()=='sales' and not v.over and UI.chartChoice.detail.mode=='sales')
        right('sales'); assert(on()=='sales', 'the last one stays')
        right('history'); assert(on()=='sales', 'one that is off stays off')''')

    def test_the_layers_are_of_one_item(self):
        run(CHART + '''open('c:10',A); left('sales'); left('sell')
        assert(on()=='history sell sales')
        now=now+1; open('c:10',days({400,300,350,600,320},{10,40,0,80,20}))
        assert(on()=='history sell sales', 'new prices of the same item keep them')
        UI.fillInsight(v,nil,nil,now); open('c:10',A)
        assert(on()=='history sell sales', 'and so does a moment without a selection')
        open('c:11',A)
        assert(on()=='sell' and not v.over, 'another item opens on the view chosen last: '..on())
        open('c:10',A); assert(on()=='sell')''')

    def test_an_item_whose_key_comes_later_is_the_same_item(self):
        run(CHART + '''UI.fillInsight(v,{id=10,name='Linen Cloth'},nil,now)
        left('sales'); open('c:10',A); assert(on()=='history sales')
        UI.fillInsight(v,{key='g:10:of the bear',id=10},A,now); left('buy')
        UI.fillInsight(v,{key='g:10:of the owl',id=10},A,now); assert(not v.over, 'another ending is another item')''')

    def test_other_cards_keep_one_view(self):
        run(CHART + '''open('c:10',A); left('sales')
        for _,other in ipairs(UI.insights) do
            if other~=v and other.choice==v.choice then
                assert(not other.over and other.layers().sales and not other.layers().history)
            end
        end''')

    def test_the_period_changes_under_every_layer(self):
        run(CHART + '''open('c:10',A); left('sales')
        v.ranges[3]:Click()
        assert(on()=='history sales' and v.slotCount==30 and #v.xy==5 and v.dates[1]:IsShown())''')

    def test_a_fact_adds_and_removes_its_view_too(self):
        run(CHART + '''open('c:10',A)
        local hit=v.demandHit
        hit.scripts.OnClick(hit,'LeftButton'); assert(on()=='history sales')
        hit.scripts.OnClick(hit,'RightButton'); assert(on()=='history')''')


class DrawingTests(unittest.TestCase):
    def test_bars_and_line_share_the_scale_of_the_labels(self):
        run(CHART + '''open('c:10',A); left('buy')
        for i,p in ipairs(v.xy) do
            assert(math.abs(v.bars[i].height-p.y)<.01, i..': '..v.bars[i].height..' '..p.y)
        end
        assert(v.axis[1]:GetText()=='6.0s' and v.axis[2]:GetText()=='3.0s')
        right('history'); assert(on()=='buy' and v.axis[1]:GetText()=='', 'bars alone have their words')''')

    def test_units_sold_stay_low_under_prices(self):
        run(CHART + '''open('c:10',A); left('sales')
        local most=0
        for _,b in ipairs(v.bars) do if b:IsShown() then most=math.max(most,b.height) end end
        assert(math.abs(most-90*.45)<.01, most)
        right('history'); most=0
        for _,b in ipairs(v.bars) do if b:IsShown() then most=math.max(most,b.height) end end
        assert(most==90, most)''')

    def test_each_finding_is_said_with_its_colour(self):
        run(CHART + '''open('c:10',A); left('buy'); left('sell'); left('sales')
        v.summary.GetStringWidth=function() return 200 end; v.paintView()
        local s=v.summary:GetText()
        assert(s:find('Observed low',1,true) and s:find('Observed high',1,true) and s:find('Most sold',1,true),s)
        assert(s:find('80 units',1,true) and select(2,s:gsub('•',''))==3,s)
        local dated=#s
        v.summary.GetStringWidth=function() return 900 end; v.paintView()
        assert(#v.summary:GetText()<dated, 'the days go when the line is too long')
        for _,id in ipairs({'buy','sell','sales'}) do assert(v.bands[id]:IsShown()) end''')

    def test_one_price_is_said_once(self):
        run(CHART + '''open('c:10',days({500})); left('buy'); left('sell')
        local s=v.summary:GetText()
        assert(select(2,s:gsub('Only one price',''))==1,s)''')

    def test_a_layer_without_data_says_so(self):
        run(CHART + '''open('c:10',days({400,300})); left('sales')
        assert(v.summary:GetText():find('No recorded sales in this range.',1,true) and not v.empty:IsShown())
        assert(#v.xy==2, 'and the prices stay')''')

    def test_the_pointer_reads_every_layer(self):
        run(CHART + '''open('c:10',A); left('sales')
        v.spark.GetEffectiveScale=function() return 1 end
        v.spark.GetLeft=function() return 0 end
        function GetCursorPosition() return 480*5.5/7,0 end
        v.spark:GetScript('OnEnter')(v.spark)
        local s=v.chartTipText:GetText()
        assert(v.chartTip:IsShown() and s:find('80 units sold',1,true) and s:find(F.Util.exactMoney(600),1,true),s)
        function GetCursorPosition() return 480*.5/7,0 end
        v.spark:GetScript('OnUpdate')()
        assert(v.chartTipText:GetText():find('No observation',1,true))''')


class HintTests(unittest.TestCase):
    def test_a_tab_says_what_a_click_does(self):
        run(CHART + '''open('c:10',A)
        local lines={}
        GameTooltip.AddLine=function(_,t) lines[#lines+1]=t end
        local function hint(id) lines={}; tab[id].scripts.OnEnter(tab[id]); return table.concat(lines,'|') end
        assert(hint('sales'):find('Left-click: add this chart',1,true))
        assert(hint('history'):find('Left-click another chart',1,true), 'the only one cannot be removed')
        left('sales')
        assert(hint('sales'):find('Right-click: remove this chart.',1,true))
        F.Locale.current='uk'
        assert(hint('sales'):find('Правий клік: прибрати цей графік.',1,true))''')


if __name__ == '__main__':
    unittest.main()
