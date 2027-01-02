"""Deleting a run on the Run page and in My runs, and bringing it back (Modules/Farm.lua, Modules/FarmView.lua)."""

import unittest

from test_farm_map_page import on_map

RUNS = '''
function names() local out={} for _,b in ipairs(UI.farmState.page.buttons) do out[#out+1]=b.label end return table.concat(out,', ') end
function finished(stock) begin() loot('GameObject',1731,stock) run(1) return P.finish() end
'''


class DropTests(unittest.TestCase):
    def test_an_empty_run_leaves_the_run_page(self):
        # The maintainer's case: a run of a minute with nothing looted stayed the only row.
        on_map(RUNS + '''
        begin() run(5) P.finish() local p=open('run')
        assert(p.rows[1].session==P.result and p.say:find('Nothing was looted',1,true),p.say)
        p=button('Delete run') assert(#p.rows==0 and P.result==nil and p.say:find('No run yet',1,true),p.say)
        assert(names()=='Undo',names()) p=button('Undo')
        assert(p.rows[1].session==P.result and names()=='Delete run',names())
        ''')

    def test_a_finished_run_leaves_my_runs_and_keeps_what_it_taught(self):
        on_map(RUNS + '''
        local a=finished({{2770,3}}) world.time=(world.time or 0)+120 local b=finished({{2770,5}})
        local list=P.saved().sessions local rates=P.saved().rates[1429] local n=#list
        assert(n>=2 and list[1]==b and list[2]==a)
        open('runs') V.chosen.runs='r:'..a.at local p=page() assert(p.on.session==a)
        p=button('Delete run') assert(#list==n-1 and list[1]==b and P.saved().rates[1429]==rates,'the rate stays')
        for _,r in ipairs(p.rows) do assert(r.session~=a) end
        p=button('Undo') assert(#list==n and list[2]==a and p.on.session==a,'back in its place and chosen')
        ''')

    def test_the_run_under_way_ends_without_a_result(self):
        on_map(RUNS + '''
        local r=begin() loot('GameObject',1731,{{2770,3}}) run(1) open('run')
        assert(names()=='Map, Pause, Delete run',names()) local n=#P.saved().sessions
        button('Delete run') assert(P.run()==nil and #P.saved().sessions==n and P.result==nil and not T.trail)
        local p=button('Undo') assert(P.run()==nil and P.saved().held[1]==r and r.paused=='held' and p.on.run==r)
        main() assert(P.run()==r and not r.paused and r.loot[next(r.loot)]==3,'Resume takes it up with its loot')
        ''')

    def test_one_that_waits_goes_and_the_other_runs_on(self):
        on_map(RUNS + '''
        local a=begin() loot('GameObject',1731,{{2770,3}}) run(1)
        local b=P.start({map=1436,what='ore'}) assert(P.saved().held[1]==a and P.run()==b)
        open('run') V.runAt='a:'..a.at page() button('Delete run')
        assert(#P.saved().held==0 and P.run()==b and not b.paused)
        assert(names()=='Map, Pause, Delete run, Undo',names())
        button('Undo') assert(P.saved().held[1]==a)
        ''')

    def test_only_a_run_of_the_lists_is_deleted(self):
        on_map(RUNS + '''
        assert(P.drop(nil)==false and P.drop({})==false and not P.canUndrop() and P.undrop()==nil)
        for i=1,P.UNDROP+5 do begin() P.drop(P.run()) end
        local n=0 while P.undrop() do n=n+1 end assert(n==P.UNDROP,n)
        ''')


if __name__ == '__main__':
    unittest.main()
