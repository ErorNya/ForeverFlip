"""A release tag can point to a commit that never ran the checks on main."""

import unittest
from pathlib import Path


class ReleaseGateTests(unittest.TestCase):
    def test_tag_runs_addon_tests_before_building_the_helper(self):
        workflow = Path(__file__).resolve().parents[1] / '.github/workflows/release.yml'
        helper = workflow.read_text(encoding='utf-8').split('\n  helper:\n', 1)[1].split('\n  signpath:\n', 1)[0]
        steps = helper.split('\n      - ')
        install = next(i for i, step in enumerate(steps) if 'pip install --require-hashes' in step)
        package = next(i for i, step in enumerate(steps) if 'python tools/build.py ' in step)
        build = next(i for i, step in enumerate(steps) if 'python sync/tools/build_sync_helper.py ' in step)
        self.assertIn('working-directory: addon', steps[package])
        self.assertNotIn('--skip-tests', steps[package])
        self.assertNotIn('continue-on-error:', steps[package])
        self.assertLess(install, package)
        self.assertLess(package, build)

    def test_both_assistants_can_reach_the_same_native_procedure(self):
        root = Path(__file__).resolve().parents[1]
        for name in ('AGENTS.md', 'CLAUDE.md'):
            instructions = (root / name).read_text(encoding='utf-8')
            for path in ('docs/ai/AI_WORKFLOW.md', 'docs/qa/QA_PROTOCOL.md', 'docs/qa/WOW_RUNTIME_TESTING.md'):
                self.assertIn(path, instructions, name)
                self.assertTrue((root / path).is_file(), path)
        for name in ('TEST_STRATEGY', 'PERFORMANCE_TESTING', 'RELEASE_CHECKLIST', 'QUALITY_GATES',
                     'BUG_REPORT_TEMPLATE'):
            self.assertTrue((root / 'docs' / 'qa' / (name + '.md')).is_file(), name)
