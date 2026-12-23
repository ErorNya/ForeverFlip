"""One listener that fails does not keep an event from the others (Engine.emit)."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + """
local E=ForeverFlip.Engine
E.listeners={}
ForeverFlip.db.errors=nil
local seen={}
"""


class EventListenerTests(unittest.TestCase):
    def test_a_failing_listener_does_not_stop_the_others_or_the_queued_events(self):
        run(BASE + """
        E.listen('first',function() seen[#seen+1]='a'; E.emit('second',5) end)
        E.listen('first',function() error('listener broke') end)
        E.listen('first',function(x) seen[#seen+1]='c'..x end)
        E.listen('second',function(x) seen[#seen+1]='second'..x end)
        E.emit('first',1)
        assert(table.concat(seen,',')=='a,c1,second5',table.concat(seen,','))
        """)

    def test_the_error_is_reported_once_with_the_event(self):
        run(BASE + """
        E.listen('first',function() error('listener broke') end)
        E.emit('first'); E.emit('first')
        local errors=ForeverFlip.db.errors
        assert(#errors==1,#errors)
        assert(errors[1].message:find('first',1,true) and errors[1].message:find('listener broke',1,true))
        """)


if __name__ == '__main__':
    unittest.main()
