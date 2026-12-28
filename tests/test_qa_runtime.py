"""Use the registered frame scripts for integration checks. All clients in this file are simulations."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from test_addon import HERE, load_lua, lupa, runtime, toc_files
from test_classic_ui import classic
from test_share_packed import client as packed_client

sys.path.insert(0, str(HERE.parent / "tools"))
import qa_report
import build


SETUP = """
F = ForeverFlip
qa = function(s) SlashCmdList.FOREVERFLIP('qa ' .. s) end
frame = function(ms)
    now = now + ms / 1000
    F.frame:GetScript('OnUpdate')(F.frame, ms / 1000)
end
event = function(name, ...) F.frame:GetScript('OnEvent')(F.frame, name, ...) end
report = function() qa('export') return F.UI.exportFrame.box:GetText() end
"""


def read(lua):
    return json.loads(lua.eval("report()"))


class RuntimeTests(unittest.TestCase):
    def test_developer_stage_keeps_the_release_off_and_identifies_sources(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            digest = qa_report.stage(folder)
            self.assertEqual(digest, qa_report.fingerprint())
            with self.assertRaises(FileExistsError):
                qa_report.stage(folder)
            with self.assertRaises(ValueError):
                qa_report.stage(folder / "WTF")
            with patch.object(build, "ADDON", folder / "ForeverFlip"), self.assertRaises(SystemExit):
                build.check_sources(*build.read_toc())
            for staged in (False, True):
                lua = lupa.LuaRuntime(unpack_returned_tuples=True)
                load_lua(lua, HERE / "mock.lua")
                lua.execute("FOREVERFLIP_SIMULATION=nil")
                for path in toc_files():
                    if staged:
                        path = folder / "ForeverFlip" / path.relative_to(qa_report.SOURCE)
                    load_lua(lua, path)
                lua.execute(SETUP + """
                    event('ADDON_LOADED','ForeverFlip')
                    assert(not F.qaSession)
                    qa('run all')
                    assert(not F.qaSession)
                    qa('on')
                """)
                if not staged:
                    self.assertTrue(lua.eval("not F.qaSession and not F.QA.capture"))
                else:
                    self.assertEqual(read(lua)["sourceBuild"], digest)

    def test_all_uses_real_frame_scripts_and_does_not_infer_missing_capabilities(self):
        lua = runtime(open_ah=False)
        lua.execute(SETUP + """
            qa('on')
            qa('run all')
            for i=1,50 do frame(16) end
        """)
        data = read(lua)
        self.assertEqual(data["origin"], "simulated")
        self.assertEqual(data["automated"], "BLOCKED")
        self.assertEqual(data["frames"]["count"], 50)
        self.assertEqual(set(qa_report.review(data)["attention"]),
                         {"transfer.compression", "contracts.interface", "contracts.addon-messages"})
        self.assertNotIn("stress", {r["category"] for r in data["run"]["tests"]})
        self.assertEqual(data["run"]["done"], len(data["run"]["tests"]))

    def test_complete_simulation_cannot_qualify_as_observed_client_evidence(self):
        lua = packed_client()
        raw = lua.execute((SETUP + """
            GetBuildInfo = function() return 'test', '1', 'date', 16001 end
            C_ChatInfo = { SendAddonMessage = function() error('sent') end }
            qa('on') qa('run all')
            for i=1,45 do F.qaSession.tick(0.016,0.2) end
            return report()
        """).encode())
        data = json.loads(raw)
        self.assertEqual(qa_report.review(data)["automated"], "PASS")
        self.assertTrue(qa_report.review(data)["allSafe"])
        with tempfile.TemporaryDirectory() as tmp:
            report = Path(tmp) / "run.json"
            report.write_bytes(raw)
            proc = subprocess.run([sys.executable, qa_report.__file__, "review", report], capture_output=True)
            self.assertEqual(proc.returncode, 2, proc.stderr)
            self.assertEqual(json.loads(proc.stdout)["origin"], "simulated")
        data["run"]["tests"][0]["actual"] = "different"
        with self.assertRaises(ValueError):
            qa_report.review(data)

    def test_select_cancel_pause_and_resume_without_advancing_two_jobs(self):
        lua = runtime()
        lua.execute(SETUP + """
            qa('on') qa('run stress')
            InCombatLockdown = function() return true end
            for i=1,10 do F.qaSession.tick(0.05, 0) end
            qa('run smoke') qa('status')
            InCombatLockdown = function() return false end
            F.qaSession.tick(0.01, 0)
        """)
        data = read(lua)
        self.assertEqual(data["frames"]["inCombat"], 10)
        self.assertEqual(data["run"]["done"], 0)
        self.assertTrue(0 < data["run"]["tests"][0]["rows"] <= 128)
        lua.execute("qa('cancel') frame(40)")
        data = read(lua)
        self.assertEqual(data["run"]["state"], "cancelled")
        self.assertEqual(qa_report.review(data)["automated"], "NOT RUN")
        lua.execute("qa('run regression.stack-cut') frame(16)")
        data = read(lua)
        self.assertEqual(len(data["run"]["tests"]), 1)
        self.assertFalse(qa_report.review(data)["allSafe"])
        self.assertEqual(data["run"]["tests"][0]["actual"], 2495)
        lua.execute("qa('run stress') for i=1,700 do F.qaSession.tick(0.02,0.3) end")
        data = read(lua)
        self.assertEqual(qa_report.review(data)["automated"], "PASS")
        self.assertEqual([t['rows'] for t in data['run']['tests']], [256, 2048, 8192])

    def test_qa_off_clears_its_own_text_and_preserves_a_pending_import(self):
        for lua in (runtime(), classic("uk")):
            lua.execute(SETUP + """
                qa('on') qa('run regression') frame(20) qa('results') qa('metrics') qa('errors')
                assert(#report() > 0)
                qa('off')
                local w = F.UI.exportFrame
                assert(not F.qaSession and not w:IsShown() and w.box:GetText() == '')
                qa('on') qa('export')
                F.UI.showText('settings','private',function() end)
                qa('export') qa('off')
                assert(w:IsShown() and w.onImport and w.box:GetText() == 'private')
            """)

    def test_failed_checks_and_engine_errors_keep_only_diagnostic_fields(self):
        lua = runtime()
        lua.execute(SETUP + """
            F.Engine.report('attempt to index PrivateName.lua:35')
            qa('on')
            F.Market.net = function() error('attempt to call PrivateName') end
            debugstack = function() return 'Interface/AddOns/ForeverFlip/Core/QA.lua:111: PrivateName' end
            qa('run regression')
            for i=1,20 do F.qaSession.tick(.01, 0) end
            F.Engine.report('secret value PrivateName')
        """)
        data = read(lua)
        self.assertEqual(data["automated"], "FAIL")
        self.assertEqual(data["errorsBeforeStart"], 1)
        self.assertEqual(data["startup"][0]["stack"], [])
        self.assertIn("QA.lua:111", data["errors"][0]["stack"])
        self.assertNotIn("PrivateName", json.dumps(data))
        self.assertEqual(qa_report.review(data)["attention"]["regression.stack-cut"], "FAIL")
        self.assertEqual(data["run"]["state"], "complete")

    def test_bounded_monitor_uses_handler_time_and_only_counts_our_messages(self):
        lua = runtime(open_ah=False)
        lua.execute(SETUP + """
            qa('on')
            local t=0
            debugprofilestop = function() t=t+2 return t end
            for i=1,80 do
                event('CHAT_MSG_ADDON',i%2==0 and F.Share.PREFIX or 'Other','PrivatePayload','GUILD',nil)
                event('BAG_UPDATE',1)
            end
            event('ADDON_ACTION_BLOCKED','ForeverFlip','Example')
            F.qaSession.sent('wait')
            F.Log.load = function(passive) assert(passive) return {lua=now,kb=20,fps=60} end
            for i=1,48 do
                F.Scan.job={state='waiting'}
                now=now+31
                F.qaSession.tick(0.10, 0.75)
            end
            F.Scan.job.state='finishing'
            F.qaSession.tick(0.01, 1)
            F.Scan.job.state='reading'
            F.qaSession.tick(0.01, 1)
            F.Scan.job=nil
        """)
        data = read(lua)
        self.assertEqual(data["blockedActions"], 1)
        self.assertEqual(data["messages"]["received"], 40)
        self.assertEqual(data["messages"]["wait"], 1)
        self.assertNotIn("PrivatePayload", json.dumps(data))
        self.assertEqual(len(data["events"]), 48)
        self.assertEqual(data["handlers"]["BAG_UPDATE"]["count"], 80)
        self.assertGreater(data["handlers"]["BAG_UPDATE"]["totalMs"], 0)
        self.assertEqual(data["invariantFailures"], 1)
        self.assertEqual(len(data["transitions"]), 32)
        self.assertEqual(len(data["samples"]), 32)
        self.assertTrue(data["growthObserved"])
        self.assertEqual(data["frames"]["over50Ms"], 48)
        self.assertEqual(data["automated"], "FAIL")

    def test_unexpected_probe_results_cannot_copy_private_or_cyclic_tables(self):
        lua = runtime()
        lua.execute(SETUP + """
            qa('on')
            local bad = {name='PrivateName'}
            bad.loop = bad
            F.Market.net = function() return bad, 'PrivateName', true, bad, bad end
            qa('run regression.stack-cut')
            F.qaSession.tick(0.01, 0)
        """)
        data = read(lua)
        self.assertNotIn("PrivateName", json.dumps(data))
        self.assertEqual(data["run"]["tests"][0]["actual"], "table")
        self.assertEqual(qa_report.review(data)["automated"], "FAIL")

    def test_monitor_fault_detaches_without_stopping_the_addon(self):
        lua = runtime()
        lua.execute(SETUP + """
            qa('on') qa('run all')
            F.Log.load = function() error('bad argument') end
            frame(16)
            assert(not F.qaSession)
            frame(16)
        """)
        data = read(lua)
        self.assertEqual(data["monitor"], "FAIL")
        self.assertEqual(data["run"]["state"], "interrupted")
        self.assertEqual(data["errors"][0]["source"], "monitor")
