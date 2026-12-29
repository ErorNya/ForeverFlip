"""Accounting from auction mail: invoices, failed posts, sale rate and the learned cut."""

import unittest

from test_addon import SETUP, run

MAIL = SETUP + '''local F=ForeverFlip
local c=F.Data.char(F.db,F.Engine.owner())
'''


class InvoiceTests(unittest.TestCase):
    def test_invoice_books_a_sale_posted_outside_the_addon(self):
        run(MAIL + '''F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        inbox={{sender='Auction House',subject='Auction successful: Linen Bag',money=28500,
          invoice={kind='seller',item='Linen Bag',bid=30000,cut=1500,deposit=100,count=1}}}
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE');F.Mail.start();for _=1,10 do run(0.1) end
        assert(not c.positions['i:30'],'stock sold')
        local e=c.journal[#c.journal];assert(e.kind=='sell' and e.amount==28500 and e.profit==8500,e.amount)
        assert(c.rates['linen bag'].sold==1)''')

    def test_seller_invoice_is_booked_when_the_mail_is_read_before_it_is_taken(self):
        run(MAIL + '''F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        inbox={{sender='Auction House',subject='Auction successful: Linen Bag',money=28500,
          invoice={kind='seller',item='Linen Bag',bid=30000,cut=1500,count=1}}}
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE')
        assert(not c.positions['i:30'],'stock sold from the visible invoice')
        local e=c.journal[#c.journal];assert(e.kind=='sell' and e.amount==28500 and e.profit==8500,e.amount)
        assert(c.rates['linen bag'].sold==1 and not inbox[1].taken,'the mail remains available')''')

    def test_a_failed_visible_invoice_booking_is_retried(self):
        run(MAIL + '''F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        inbox={{sender='Auction House',subject='Auction successful: Linen Bag',money=28500,
          invoice={kind='seller',item='Linen Bag',bid=30000,cut=1500,count=1}}}
        local real=F.Trade.onInvoice;F.Trade.onInvoice=function() error('temporary invoice failure') end
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE');assert(#c.journal==0,'failed booking is not marked done')
        F.Trade.onInvoice=real;fire('MAIL_INBOX_UPDATE')
        assert(#c.journal==1 and c.journal[1].kind=='sell','invoice retried')''')

    # A /reload or a new login leaves F.Mail.snap empty. The game lists no letters yet at MAIL_SHOW.
    AGAIN = MAIL + '''
    local function letter(days) return {sender='Auction House',subject='Auction successful: Copper Bar (5)',money=900,days=days,
      invoice={kind='seller',item='Copper Bar',bid=1000,cut=50,count=5}} end
    local function visit(letters,relog)
      if relog then F.Mail.snap={} end
      inbox={};fire('MAIL_SHOW');inbox=letters;fire('MAIL_INBOX_UPDATE') end
    local function held() local p=c.positions['c:10'];return p and p.qty or 0 end
    addItem(10,'Copper Bar',5,'commodity');F.Data.addPosition(c,'c:10','Copper Bar',20,2000,'flip',nil,now)
    '''

    def test_a_letter_left_in_the_mailbox_is_booked_once(self):
        run(self.AGAIN + '''visit({letter(29.5)});assert(held()==15 and #c.invoices==1,held())
        visit({letter(29.5)},true);assert(held()==15 and #c.invoices==1,'after a relog '..held())
        now=now+86400;visit({letter(28.5)},true);assert(held()==15,'a day later '..held())
        visit({letter(28.5)});assert(held()==15,'the second visit of a session '..held())
        assert(#c.mailBooked==1,#c.mailBooked)''')

    def test_another_sale_with_the_same_figures_is_booked(self):
        run(self.AGAIN + '''visit({letter(29.5)});visit({letter(29.6),letter(29.5)},true)
        assert(held()==10 and #c.invoices==2,'one of two is new '..held())
        now=now+7200;visit({letter(29.9)},true)
        assert(held()==5,'sold after both letters were taken '..held())''')

    def test_the_same_sale_minutes_after_its_letter_was_taken_is_booked(self):
        run(self.AGAIN + '''visit({letter(30)});inbox={};fire('MAIL_INBOX_UPDATE')
        assert(c.mailBooked==nil,'the letter is gone')
        now=now+600;visit({letter(30)},true);assert(held()==10,held())''')

    def test_a_letter_a_full_mailbox_does_not_list_is_remembered(self):
        run(self.AGAIN + '''visit({letter(29)});local real=GetInboxNumItems
        GetInboxNumItems=function() return #inbox,#inbox+1 end
        visit({{sender='Friend',subject='Hi',days=30}},true);assert(#c.mailBooked==1,'it can be behind the listed ones')
        GetInboxNumItems=real;visit({letter(29)},true);assert(held()==15,held())
        visit({{sender='Friend',subject='Hi',days=30}});assert(c.mailBooked==nil,'taken')''')

    # Two sales with the same figures: A came a day before B.
    TWINS = AGAIN + '''
    local function A() return letter(28.5) end
    local function B() return letter(29.5) end
    local function sold() return (20-held())/5 end
    local function ends() local out={}
      for _,b in ipairs(c.mailBooked or {}) do out[#out+1]=math.floor((b.ends-now)/86400+0.5) end
      table.sort(out);return table.concat(out,',') end
    '''

    def test_two_letters_with_the_same_figures_keep_their_own_times(self):
        for order in ('A(),B()', 'B(),A()'):
            with self.subTest(order=order):
                run(self.TWINS + '''visit({A()});inbox={%s};fire('MAIL_INBOX_UPDATE')
                assert(sold()==2 and ends()=='29,30',ends())
                visit({B(),A()},true);assert(sold()==2,'after a relog '..sold())
                visit({A()},true);assert(sold()==2 and ends()=='29',ends())''' % order)

    def test_only_the_letter_taken_is_forgotten(self):
        run(self.TWINS + '''visit({B(),A()});assert(sold()==2)
        table.remove(inbox,1);fire('MAIL_INBOX_UPDATE');assert(ends()=='29',ends())
        visit({A()},true);assert(sold()==2)''')

    def test_a_letter_behind_a_full_mailbox_is_another_sale(self):
        # The mailbox lists B only. A comes into view as B leaves, in the same update or in a later one.
        for gap in ('', "fire('MAIL_INBOX_UPDATE');"):
            with self.subTest(gap=gap):
                run(self.TWINS + '''local total=2
                GetInboxNumItems=function() return #inbox,total end
                visit({B()});mailEvents=false;assert(F.Mail.start());local job=F.Mail.job
                run(0.1);assert(#mailTaken==1 and #inbox==0 and job.taking)
                total=1;%sinbox={A()};fire('MAIL_INBOX_UPDATE')
                assert(sold()==2 and job.gold==900,sold()..' '..job.gold)
                run(0.5);assert(#mailTaken==2);total=0;fire('MAIL_INBOX_UPDATE')
                assert(sold()==2 and job.gold==1800 and c.mailBooked==nil,job.gold)''' % gap)

    def test_an_invoice_missing_for_a_moment_changes_nothing(self):
        for change in ('invoice=nil', 'invoice.item=nil', 'invoice.cut=0'):
            with self.subTest(change=change):
                run(self.TWINS + '''visit({A()});local l=A();l.%s
                inbox={l};fire('MAIL_INBOX_UPDATE');inbox={A()};fire('MAIL_INBOX_UPDATE')
                assert(sold()==1 and #c.mailBooked==1,sold())
                visit({l},true);visit({A()});assert(sold()==1,'after a relog '..sold())''' % change)

    def test_a_refused_take_is_not_counted_when_the_invoice_goes_missing(self):
        run(self.TWINS + '''visit({A()});mailEvents=false
        TakeInboxMoney=function() end
        assert(F.Mail.start());local job=F.Mail.job;run(0.1);assert(job.taking)
        inbox[1].invoice=nil;fire('MAIL_INBOX_UPDATE')
        assert(job.gold==0 and job.taking and sold()==1,job.gold)''')

    def test_invoice_does_not_book_twice_after_the_auction_list(self):
        run(MAIL + '''F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        c.listings={{key='i:30',name='Linen Bag',qty=1,price=30000,at=now,ids={7},open=1,auctions=1}}
        owned={{auctionID=7,itemKey={itemID=30},quantity=1,buyoutAmount=30000,status=1}}
        fire('OWNED_AUCTIONS_UPDATED');assert(not c.positions['i:30'])
        local n=#c.journal
        inbox={{subject='Auction successful: Linen Bag',money=28500,
          invoice={kind='seller',item='Linen Bag',bid=30000,cut=1500,count=1}}}
        fire('MAIL_SHOW');F.Mail.record(1);assert(#c.journal==n,'already booked')''')

    def test_expired_mail_lowers_the_sale_rate_and_the_trust(self):
        run(MAIL + '''F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now)
        inbox={}
        for i=1,3 do inbox[i]={subject='Auction expired: Linen Bag',items=1} end
        inbox[4]={subject='Auction successful: Linen Bag',money=100,invoice={kind='seller',item='Linen Bag',bid=100,count=1}}
        fire('MAIL_SHOW');for i=1,4 do F.Mail.record(i) end
        local rate=F.Trade.rate('Linen Bag');assert(rate==0.25,rate)
        local t=F.Deals.trust('i:30',now);assert(t==0.5,t)''')

    def test_count_is_the_eleventh_value_and_a_stack_sale_books_every_unit(self):
        run(MAIL + '''F.Data.addPosition(c,'c:2592','Wool Cloth',5,300,'flip',103,now-3600)
        inbox={{subject='Auction successful: Wool Cloth (5)',money=490,
          invoice={kind='seller',item='Wool Cloth',bid=515,cut=25,count=5}}}
        fire('MAIL_SHOW');F.Mail.record(1)
        assert(not c.positions['c:2592'] and c.rates['wool cloth'].sold==5)
        assert(c.invoices[1].qty==5)''')

    def test_missing_count_comes_from_the_subject(self):
        run(MAIL + '''F.Data.addPosition(c,'c:2592','Wool Cloth',5,300,'flip',103,now-3600)
        inbox={{subject='Auction successful: Wool Cloth (5)',money=490,
          invoice={kind='seller',item='Wool Cloth',bid=515,cut=25,count=0}}}
        fire('MAIL_SHOW');F.Mail.record(1)
        assert(c.rates['wool cloth'].sold==5 and not c.positions['c:2592'])''')

    def test_invoices_saved_without_a_count_are_booked_once(self):
        run(MAIL + '''F.Data.addPosition(c,'g:9781:bandit pants of the monkey','Bandit Pants of the Monkey',1,3400,'flip',8800,now-86400)
        F.Data.addPosition(c,'c:2593','Flask of Stormwind Tawny',3,300,'flip',198,now-86400)
        c.listings={{key='g:9781:bandit pants of the monkey',name='Bandit Pants of the Monkey',qty=1,price=8800,at=now-80000,ids={1},open=1,auctions=1},
          {key='c:2593',name='Flask of Stormwind Tawny',qty=3,price=198,at=now-80000,ids={2},open=3,auctions=1}}
        c.invoices={{at=now-100,item='Bandit Pants of the Monkey',qty=0,net=8360,cut=440},
          {at=now-200,item='Flask of Stormwind Tawny',qty=0,net=565,cut=29}}
        assert(F.Trade.repairInvoices()==2)
        assert(not c.positions['g:9781:bandit pants of the monkey'] and not c.positions['c:2593'])
        local s=c.stats['g:9781:bandit pants of the monkey'];assert(s.sold==1 and s.profit==4960,s.profit)
        assert(c.rates['flask of stormwind tawny'].sold==3 and c.invoices[2].qty==3)
        local n=#c.journal;assert(F.Trade.repairInvoices()==0 and #c.journal==n,'once')''')

    def test_each_mail_is_booked_once(self):
        run(MAIL + '''inbox={{subject='Auction expired: Linen Bag (5)',items=1}}
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE');F.Mail.record(1);F.Mail.record(1)
        assert(c.rates['linen bag'].failed==5)''')

    def test_neutral_cut_is_learned_from_an_invoice(self):
        run(MAIL + '''inbox={{subject='Auction successful: X',money=8500,invoice={kind='seller',item='X',bid=10000,cut=1500,count=1}}}
        fire('MAIL_SHOW');F.Mail.record(1)
        assert(math.abs(F.db.cuts['Realm-Neutral']-0.15)<1e-9 and not F.db.cuts['Realm-Alliance'])''')


    def test_a_cancelled_auction_mailed_with_a_buyer_invoice_is_no_purchase(self):
        run(MAIL + '''local me = UnitName('player')
        F.Data.addPosition(c,'i:30','Linen Bag',3,3000,'flip',1500,now-3600)
        inbox={{sender='Auction House',subject='Linen Bag',items=1,
          invoice={kind='buyer',item='Linen Bag',player=me,bid=4500,count=3}}}
        local n = #c.journal
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE');F.Mail.start();for _=1,10 do run(0.1) end
        assert(c.positions['i:30'].qty == 3, 'no units added: ' .. c.positions['i:30'].qty)
        for i = n + 1, #c.journal do assert(c.journal[i].kind ~= 'buy', 'booked as a purchase') end''')


    def test_a_buyer_invoice_after_the_sale_is_no_second_purchase(self):
        # Bought, sold; the sale's mail read before the purchase's own mail (the seller invoice is
        # the one that arrives first). That mail must not book the purchase a second time: it used
        # to add stock that was never paid for, a lot that stayed open for good and a duplicate row.
        run(MAIL + '''F.Trade.awaitBuyerInvoice('Linen Bag', 1)
        F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        F.Data.log(c,{at=now-3600,kind='buy',key='i:30',name='Linen Bag',qty=1,amount=20000,mode='flip'})
        assert(c.awaitMail['linen bag'].n == 1, 'the purchase waits for its mail')
        inbox={{sender='Auction House',subject='Auction successful: Linen Bag',money=28500,
          invoice={kind='seller',item='Linen Bag',bid=30000,cut=1500,count=1}}}
        fire('MAIL_SHOW');F.Mail.record(1)
        assert(not c.positions['i:30'] and c.awaitMail['linen bag'].n == 0, 'the sale settles the purchase')
        local n = #c.journal
        F.Trade.onBuyerInvoice({item='Linen Bag',count=1,bid=20000}, link(30,'Linen Bag'))
        assert(not c.positions['i:30'], 'no stock from an already sold purchase')
        assert(#c.journal == n, 'no second purchase row')
        local lots = F.Data.lots(c)
        assert(#lots == 1 and lots[1].left == 0, 'one lot, fully sold')''')

    def test_a_purchase_still_waiting_is_matched_not_booked_again(self):
        # The other side of the same rule: a purchase whose sale has not happened yet, still waiting
        # for its own mail, is matched by that mail — not booked a second time.
        run(MAIL + '''F.Trade.awaitBuyerInvoice('Linen Bag', 1)
        F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now-3600)
        F.Data.log(c,{at=now-3600,kind='buy',key='i:30',name='Linen Bag',qty=1,amount=20000,mode='flip'})
        local n = #c.journal
        F.Trade.onBuyerInvoice({item='Linen Bag',count=1,bid=20000}, link(30,'Linen Bag'))
        assert(#c.journal == n, 'its own mail books nothing: the purchase already was')
        assert(c.positions['i:30'].qty == 1, 'stock unchanged')''')

    def test_subject_patterns_are_built_once_and_match_literally(self):
        run(MAIL + '''local U=F.Util
        local p=U.globalPattern('Auction won: %s (x.%)')
        assert(p==U.globalPattern('Auction won: %s (x.%)'),'same pattern again')
        assert(('Auction won: Linen Bag (x.%)'):match(p)=='Linen Bag')
        assert(not ('Auction won: Linen Bag (xy%)'):match(p),'the dot is literal')
        assert(U.globalPattern(nil)==nil)''')


if __name__ == '__main__':
    unittest.main()
