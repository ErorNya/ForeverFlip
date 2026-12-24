"""The quick scan judges a browse row of gear by the ending its item key names."""

import unittest

from test_addon import run

BASE = """
local F=ForeverFlip
local S,D,U=F.Sniper,F.Deals,F.Util
enableBrowse(50)
GetMoney=function() return 10^9 end
F.db.settings.autoVerify=false
F.db.settings.vendorMargin=0
addItem(80,'Club',20000,'gear')
F.db.gearEndings[80]={[101]='club of one',[102]='club of two',[103]='club of three'}
U.endingsChanged()
D.scope=F.Engine.scope()
local history=F.Data.market(F.db,D.scope).history
local function sold(price)
    return {scan={at=now,market=price},sales={at=now,pairs=6,hours=24,watched=24,b={1,20,price}}}
end
history['g:80:#101']=sold(1000000)
history['g:80:#102']=sold(30000)
history['g:80:#103']=sold(9000000)
local function row(suffix,price)
    return {id=80,minPrice=price,qty=1,itemKey={itemID=80,itemLevel=12,itemSuffix=suffix}}
end
local function judged()
    local out={}
    for key in pairs(S.judged) do out[#out+1]=key end
    table.sort(out)
    return table.concat(out,' ')
end
"""


class QuickEndingTests(unittest.TestCase):
    def test_a_row_is_judged_only_against_its_own_ending(self):
        run(BASE + """
        assert(S.startQuick())
        S.read({row(101,400000)})
        assert(judged()=='g:80:#101',judged())
        assert(S.found==1 and #S.candidates==1 and S.candidates[1].key=='g:80:#101')
        local d=D.get('g:80:#101')
        assert(d and not d.anyEnding and d.quick,'listed under its own ending')
        """)

    def test_a_dear_ending_does_not_make_a_find_of_a_cheap_one(self):
        # 400000 is a bargain for 101 and 103 but far above what 102 sells for.
        run(BASE + """
        assert(S.startQuick())
        S.read({row(102,400000)})
        assert(judged()=='' and S.found==0 and #S.candidates==0,judged())
        """)

    def test_each_ending_keeps_its_own_find(self):
        run(BASE + """
        assert(S.startQuick())
        S.read({row(101,400000),row(103,400000)})
        assert(judged()=='g:80:#101 g:80:#103',judged())
        assert(S.found==2 and D.get('g:80:#101') and D.get('g:80:#103'))
        """)

    def test_an_unknown_ending_still_tries_every_known_one(self):
        run(BASE + """
        assert(S.startQuick())
        S.read({row(999,5000)})
        assert(judged()=='g:80:#101 g:80:#102 g:80:#103',judged())
        assert(S.found==1)
        """)
        run(BASE + """
        assert(S.startQuick())
        S.read({row(0,5000)})
        assert(judged()=='g:80:#101 g:80:#102 g:80:#103',judged())
        """)

    def test_an_ending_no_scan_has_seen_is_judged_by_its_vendor_price(self):
        run(BASE + """
        history['g:80:#103']=nil
        assert(S.startQuick())
        S.read({row(103,5000)})
        assert(judged()=='g:80:#103',judged())
        assert(D.get('g:80:#103').mode=='vendor')
        """)

    def test_the_shopping_list_finds_its_ending_and_no_other(self):
        run(BASE + """
        F.db.settings.vendorMargin=nil
        items[80].vendor=1
        history['g:80:#103']=nil
        F.Shopping.add('g:80:#103',50000)
        F.Shopping.add('g:80:club of two',50000)
        assert(S.startQuick())
        S.read({row(101,40000)})
        assert(not judged():find('103') and not judged():find('two'),judged())
        S.read({row(103,40000)})
        assert(judged():find('g:80:#103',1,true),judged())
        S.read({row(102,40000)})
        assert(judged():find('g:80:club of two',1,true),judged())
        """)

    def test_the_other_endings_histories_are_not_read(self):
        run(BASE + """
        for n=200,260 do
            F.db.gearEndings[80][n]='club of n'..n
            history['g:80:#'..n]=sold(1000000)
        end
        U.endingsChanged()
        local asked,usual=0,F.Market.usual
        F.Market.usual=function(...) asked=asked+1 return usual(...) end
        assert(S.startQuick())
        S.read({row(102,400000)})
        F.Market.usual=usual
        assert(asked<=2,asked..' histories read for one row')
        """)


if __name__ == "__main__":
    unittest.main()
