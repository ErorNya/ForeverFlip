"""devflow check: luacheck reads the addon's Lua before the tests, when it is installed."""

import subprocess
import unittest
from unittest.mock import patch

from test_release import tool


class LuaCheckStepTests(unittest.TestCase):
    def check(self, linter, returncode=0):
        """devflow.check() with only the linter left real: its result, the commands it ran and whether
        it went on to the tests."""
        devflow, ran = tool('devflow'), []

        def run(command, **_):
            ran.append(command)
            return subprocess.CompletedProcess(command, returncode)

        with patch.object(devflow, 'staged_code', return_value=True), \
                patch.object(devflow, 'stylua', return_value=None), \
                patch.object(devflow, 'luacheck', return_value=linter), \
                patch.object(devflow, 'pyflakes', return_value=0), \
                patch.object(devflow, 'run_tests', return_value=0) as tests, \
                patch.object(devflow.subprocess, 'run', run), \
                patch.object(devflow, 'say'):
            return devflow.check(), ran, tests.called

    def test_a_warning_stops_the_commit_before_the_tests(self):
        self.assertEqual(self.check('luacheck', returncode=1), (1, [['luacheck', 'ForeverFlip', '-q']], False))

    def test_a_clean_addon_goes_on_to_the_tests(self):
        self.assertEqual(self.check('luacheck'), (0, [['luacheck', 'ForeverFlip', '-q']], True))

    def test_without_luacheck_the_check_goes_on(self):
        self.assertEqual(self.check(None), (0, [], True))


if __name__ == '__main__':
    unittest.main()
