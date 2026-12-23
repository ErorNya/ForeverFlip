"""tools/promo.py: release posts drafted from the changelog and the public numbers read offline."""

import importlib.util
import json
import pathlib
import tempfile
import unittest
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parent.parent

CHANGELOG = '''# Changelog

## [Unreleased]

## [9.0.0] - 2026-01-01

### Added

- **A new page.** It does things.
- **Another thing**, described.

### Fixed

- **Bug one is gone.** Details.

### Development

- **Not for players.** Hidden.

[9.0.0]: https://example.invalid
'''


def tool():
    spec = importlib.util.spec_from_file_location('promo', ROOT / 'tools' / 'promo.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class PromoToolTests(unittest.TestCase):
    def setUp(self):
        self.promo = tool()

    def test_the_headlines_of_added_and_fixed_are_taken_and_development_is_left_out(self):
        news = self.promo.headlines(self.promo.render(CHANGELOG, '9.0.0', 'o/r'))
        self.assertEqual(news, {'Added': ['A new page', 'Another thing'], 'Fixed': ['Bug one is gone']})

    def test_every_channel_links_the_release_and_names_the_news(self):
        for channel in self.promo.CHANNELS:
            text = self.promo.post(CHANGELOG, '9.0.0', channel, 'o/r')
            self.assertIn('https://github.com/o/r/releases/tag/v9.0.0', text, channel)
            self.assertIn('A new page', text, channel)
            self.assertNotIn('Not for players', text, channel)
        with self.assertRaises(ValueError):
            self.promo.post(CHANGELOG, '9.0.0', 'fax', 'o/r')

    def test_stable_announcement_titles_match_the_paired_download(self):
        for channel in self.promo.CHANNELS:
            text = self.promo.post(CHANGELOG.replace('9.0.0', '3.6.0'), '3.6.0', channel)
            self.assertEqual(text.splitlines()[0].strip('#* '), 'Forever Flip 0x36 + Sync 0xAD')

    def test_the_discord_draft_counts_one_fix_in_the_singular(self):
        self.assertIn('…and 1 fix.', self.promo.post(CHANGELOG, '9.0.0', 'discord', 'o/r'))

    def test_release_drafts_keep_the_disclosure_and_limit_the_headlines(self):
        long_notes = CHANGELOG.replace('- **A new page.**', '\n'.join(f'- **Change {i}.**' for i in range(60)))
        for channel in self.promo.CHANNELS:
            text = self.promo.post(long_notes, '9.0.0', channel)
            self.assertIn('ШІ' if channel == 'telegram' else 'AI Disclaimer:', text)
            self.assertIn('Change 0', text)
            self.assertNotIn('Change 4', text)
            self.assertIn('/ff bug', text)
        reddit = self.promo.post(long_notes, '9.0.0', 'reddit')
        self.assertIn('Classic 3.5', reddit)
        self.assertIn('without Sync', reddit)

    def test_catalogs_use_the_combined_release_and_public_help_links(self):
        for ext in ('md', 'bbcode'):
            text = (ROOT / '.github' / 'catalog' / ('description.' + ext)).read_text(encoding='utf-8')
            self.assertIn(f'https://github.com/{self.promo.REPO}/releases/latest', text)
            self.assertNotIn('ForeverFlipSync/releases/', text)
            self.assertNotIn('Danissemo/', text)
            for phrase in ('discord.gg/4GCQkCXE2S', 'Classic 3.5', 'Simple mode', 'AI Disclaimer'):
                self.assertIn(phrase, text)

    def test_readings_append_separate_zip_counts_and_distinguish_missing_from_zero(self):
        first = [{'tag_name': f'v{i}', 'assets': [{'name': 'addon.zip', 'download_count': 2},
                                                 {'name': 'helper.exe', 'download_count': 1}]} for i in range(100)]
        last = [{'tag_name': 'v100', 'assets': [{'name': 'addon.zip', 'download_count': 5}]}]
        with tempfile.TemporaryDirectory() as folder:
            log = pathlib.Path(folder) / 'metrics.jsonl'
            replies = [first, last, {'markets': {'A': {'uploaders': 1, 'published': 2}}}, last, OSError('offline')]
            with patch.object(self.promo, 'fetch_json', side_effect=replies) as fetch:
                self.promo.metrics(log, 'After listing', discord=0, wago=None)
                self.assertIn('page=2', fetch.call_args_list[1].args[0])
                self.assertIn('not read', self.promo.metrics(log, 'Next day'))
            one, two = map(json.loads, log.read_text(encoding='utf-8').splitlines())
            self.assertEqual((one['github_assets'], one['github_zips']), (305, 205))
            self.assertEqual(one['markets'], [['A', 1, 2]])
            self.assertEqual(one['discord'], 0)
            self.assertNotIn('wago', one)
            self.assertEqual(two['step'], 'Next day')
            self.assertIsNone(two['markets'])

    def test_downloads_count_every_asset_and_skip_drafts(self):
        releases = [{'tag_name': 'v2', 'assets': [{'download_count': 3}, {'download_count': 4}]},
                    {'tag_name': 'v1', 'draft': True, 'assets': [{'download_count': 9}]}]
        self.assertEqual(self.promo.downloads(releases), [('v2', 7)])

    def test_houses_read_the_sharing_players_from_status_json(self):
        status = {'markets': {'B-Horde': {'uploaders': 3, 'published': 12}, 'A-Alliance': {}}}
        self.assertEqual(self.promo.houses(status), [('A-Alliance', 0, 0), ('B-Horde', 3, 12)])


if __name__ == '__main__':
    unittest.main()
