"""The quick filter of the Deals page: how its text is read (DealFilter) and what the page then shows."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

PARSE = SETUP + '''local D=ForeverFlip.DealFilter
local figures={profit=60000,cost=100000,each=5000,qty=20,roi=60,saleChance=53,day=3}
local asked
local function passes(text,name)
    local f=D.parse(text)
    asked=''
    return f==nil or D.matches(f,function()
        asked=asked..'name '
        return name or 'Silk Cloth Resale'
    end,function(k)
        asked=asked..k..' '
        return figures[k]
    end)
end
'''

PAGE = SETUP + '''local F,UI=ForeverFlip,ForeverFlip.UI
fullScan()
UI.show('deals:all')
local function names()
    local out={}
    for _,d in ipairs(UI.dealSorted) do local n=UI.shared.nameOf(d.key,d.link);out[#out+1]=F.Util.linkName(n) or n end
    return out
end
local function type_(text) UI.dealSearch:SetText(text);UI.dealSearch:GetScript('OnTextChanged')(UI.dealSearch) end
local all=#names()
assert(all>0,'deals to filter')
'''
# Five more deals that pay at a merchant.
VENDOR_PAGE = PAGE.replace('fullScan()', '''for i=71,75 do
    addItem(i,'Ribbon '..i,100+i,'commodity');addAuction(i,60,15)
end
fullScan()''')


class ParseTests(unittest.TestCase):
    def test_words_are_looked_for_in_any_order_and_case(self):
        run(PARSE + '''assert(D.parse('')==nil and D.parse('   ')==nil)
        assert(passes('silk') and passes('CLOTH silk') and passes('resale') and not passes('wool'))''')

    def test_a_bare_comparison_is_the_profit(self):
        run(PARSE + '''assert(passes('>5g') and not passes('>6g') and passes('>=6g') and passes('<6g1s'))''')

    def test_named_figures(self):
        run(PARSE + '''assert(passes('roi>30 chance>=53 qty<=20 day<4 cost<11g each<1g'))
        assert(not passes('roi>30 chance>60') and passes('roi>30%'))''')

    def test_ukrainian_names_and_coins(self):
        run(PARSE + '''assert(passes('прибуток>5з') and not passes('Сума<5з50с') and passes('шанс>50 ціна<51с'))''')

    def test_an_unknown_figure_never_passes_and_an_unreadable_one_is_a_word(self):
        run(PARSE + '''figures.saleChance=nil
        assert(not passes('chance<99'),'not known is not low')
        assert(not passes('colour>3') and not passes('roi>many'))''')

    def test_sale_chance_and_day_are_evaluated_after_the_other_filters(self):
        run(PARSE + '''assert(not passes('day>2 chance>50 qty>90') and asked=='qty ',asked)
        assert(not passes('chance>50 wool qty>1') and asked=='qty name ',asked)
        assert(passes('day>2 silk qty>1') and asked=='qty name day ',asked)''')

    def test_a_filter_of_figures_alone_asks_for_no_name(self):
        run(PARSE + '''assert(passes('qty>1 >5g') and asked=='qty profit ',asked)''')


class PageTests(unittest.TestCase):
    def test_the_list_shows_only_what_passes_and_comes_back(self):
        body = '''local first=names()[1]
        type_(first)
        assert(#names()>=1 and #names()<=all,first..' '..#names()..' '..all)
        for _,n in ipairs(names()) do assert(n==first,n) end
        type_('nothing is called this')
        assert(#names()==0,#names())
        local said=UI.dealView().empty:GetText()
        assert(said and said:find('passes your filter',1,true),tostring(said))
        type_('')
        assert(#names()==all,'the whole list is back')'''
        run(PAGE + body)
        lua = classic()
        lua.execute(PAGE[len(SETUP):] + body)
        clean(lua)

    def test_a_new_text_drops_the_selected_deal(self):
        run(PAGE + '''UI.selectDeal(UI.dealSorted[1].key,true)
        assert(UI.selected)
        type_('nothing is called this')
        assert(UI.selected==nil,'a hidden deal cannot stay ready to buy')''')

    def test_buy_first_steps_aside_while_a_part_is_shown(self):
        run(PAGE + '''UI.show('deals:vendor');UI.refresh()
        assert(UI.runButton:IsShown(),'it buys down the page')
        type_('>1c')
        UI.refresh()
        assert(not UI.runButton:IsShown())
        type_('');UI.refresh()
        assert(UI.runButton:IsShown())''')

    def test_no_button_or_key_buys_a_deal_the_filter_hides(self):
        body = '''local D,T,E=F.Deals,F.Trade,F.Engine
        UI.show('deals:vendor');UI.refresh()
        local whole=T.runTargets()
        assert(#whole>1 and T.runCount()==#whole,#whole)
        local keep=whole[#whole]
        local name=UI.shared.nameOf(keep.key,keep.link);name=F.Util.linkName(name) or name
        type_(name);UI.refresh()
        assert(names()[1]==name and #names()<#whole,name..' / '..tostring(names()[1])..' '..#names()..' of '..#whole)
        local left={}
        for _,d in ipairs(UI.dealSorted) do left[d.key]=true end
        assert(T.runCount()<#whole and T.runCount()==#T.runTargets(),T.runCount())
        for _,d in ipairs(T.runTargets()) do assert(left[d.key],d.key) end
        assert(left[T.runTargets(true)[1].key] and left[D.best('vendor').key] and left[D.best('all').key])
        E.keyBuyNext()
        assert(T.run and left[T.run.key],'the key runs down what is shown')
        T.runStop()
        type_('nothing is called this');UI.refresh()
        assert(T.runCount()==0 and not D.best('all') and not D.best('vendor'))
        -- Another page and a hidden window have no filter on screen.
        UI.show('stats');UI.refresh()
        assert(D.best('all'),'the filter is of the Deals page')
        UI.show('deals:vendor');UI.refresh();UI.frame:Hide()
        assert(D.best('all') and T.runCount()==#whole)
        UI.frame:Show()
        type_('');UI.refresh()
        assert(T.runCount()==#whole)'''
        run(VENDOR_PAGE + body)
        lua = classic()
        lua.execute(VENDOR_PAGE[len(SETUP):] + body)
        clean(lua)

    def test_a_deal_opened_from_its_banner_or_the_advisor_is_on_the_list(self):
        body = '''local key=UI.dealSorted[1].key
        local function listed()
            for _,d in ipairs(UI.dealSorted) do if d.key==key then return true end end
        end
        -- The game tells the box of its new text on the next frame.
        deferText=true
        type_('nothing is called this')
        nextFrame()
        assert(#names()==0)
        assert(UI.openNoticeDeal(key))
        nextFrame();UI.refresh()
        assert(UI.dealSearch:GetText()=='' and listed(),'its row is there')
        assert(UI.selected==key,'and stays chosen: '..tostring(UI.selected))
        type_('nothing is called this')
        nextFrame()
        assert(UI.selected==nil)
        UI.show('advisor:plan');UI.refresh()
        local row=UI.advisorTables.plan.rows[1]
        row.action,row.stockKey,row.fastKey=nil,nil,key
        row:Click()
        nextFrame();UI.refresh()
        assert(UI.section=='deals' and UI.selected==key and listed(),tostring(UI.selected))'''
        run(PAGE + body)
        lua = classic()
        lua.execute(PAGE[len(SETUP):] + body)
        clean(lua)


if __name__ == '__main__':
    unittest.main()
