# Promotion

How Forever Flip reaches players: where it is listed, what is posted with each release, and how
to tell whether it works. The addon sends nothing anywhere; every number here is public.

## Community link

Use the permanent invitation https://discord.gg/4GCQkCXE2S on GitHub, CurseForge, Wago and WoWInterface.

**EN**

[Join the Forever Flip Discord](https://discord.gg/4GCQkCXE2S) for help, auction strategies, shared scans and beta feedback.

**UA**

[Приєднуйся до Discord Forever Flip](https://discord.gg/4GCQkCXE2S), щоб отримати допомогу, обговорити стратегії аукціону, спільні скани й бета-тестування.

## Where to send a new player

The [first scan guide](first-scan.md) and [Ukrainian guide](first-scan-uk.md) work without
Sync or a purchase. Each links to a 25-second portrait video. Both use a 50 silver budget
and sample prices. Use these for questions about the numbers in Deals.

The [CurseForge gallery](https://www.curseforge.com/wow/addons/foreverflip/gallery) and
[Wago gallery](https://addons.wago.io/addons/foreverflip/gallery) each show seven examples.
[WoWInterface](https://www.wowinterface.com/downloads/info27314-ForeverFlip.html) has ten
images. Keep a copy of the old six if a future update needs space. Each description shows
Deals, the price check and Classic 3.5.

WowUp can identify the existing ZIP from [release.json](https://github.com/ErorNya/ForeverFlip/releases/download/v3.8.0/release.json).
For each release check the file name against the actual ZIP name and the game versions against
the TOC **inside that ZIP**. For 0x38 the interfaces are 16001, 120105 and 120107. The
[WowUp provider](https://github.com/WowUp/WowUp/blob/v2.26.0/wowup-electron/app/services/addon-providers/github-addon-provider.ts#L363-L415)
matches the flavor, the file name and the ZIP content type. Use the repository address in
WowUp. A full client install still needs a test.

## Addon sites (one-time setup, by the maintainer)

Every tagged release uploads to CurseForge, Wago and WoWInterface once the site is set up
(`.github/workflows/release.yml`, the BigWigs packager; CI packages it without uploading on every
push). For each site:

1. Create the project by hand with the description in `.github/catalog/` (`description.md` for
   CurseForge and Wago, `description.bbcode` for WoWInterface; both include the same questions and AI
   disclosure as the README), the logo (`.github/assets/logo.svg`, `social-preview.png` as the banner)
   and the screenshots of the shot list below.
2. GitHub → **Settings → Secrets and variables → Actions**:

   | Site        | Secret (token)    | Variable (project ID) | Where to get them                                  |
   |-------------|-------------------|-----------------------|----------------------------------------------------|
   | CurseForge  | `CF_API_KEY`      | `CF_PROJECT_ID`       | authors.curseforge.com → API tokens; the project's About box |
   | Wago        | `WAGO_API_TOKEN`  | `WAGO_PROJECT_ID`     | addons.wago.io → account → API keys; the project URL |
   | WoWInterface| `WOWI_API_TOKEN`  | `WOWI_PROJECT_ID`     | wowinterface.com → Author Portal → API tokens; the addon ID |

Where it stands (23 December 2026): CurseForge project [1814511](https://authors.curseforge.com/#/projects/1814511),
WoWInterface addon 27314 and Wago project `qGYBxzNg` exist. CurseForge and WoWInterface descriptions were
saved and verified publicly for the current promotion pass. Wago project `qGYBxzNg` was also updated and verified publicly after GitHub sign-in. Its logo, Auction & Economy category, Discord link and GPLv3 description now match. WoWInterface accepts the Forever 1.60.1 game
version, which is selected together with Retail 12.1.5. A refused token shows as `Error fetching game version info`
(CurseForge), `Incorrect api key` (WoWInterface) or `401` (Wago). Upload sites one at a time through the
workflow below.

A release reads the project IDs when its tag is pushed. A site set up later gets a future released version
through **Actions → Upload to the addon sites → Run workflow** (`.github/workflows/catalogs.yml`),
which sends the zip from the GitHub release:

```powershell
gh workflow run catalogs.yml -f version=X.Y.Z -f sites="wago"
```

A site without its token or ID is skipped, not failed. The TOC names the three IDs too, so addon managers
recognize an install from GitHub. The packager maps `## Interface: 16001` to
the *Forever* game version and `120105` and `120107` to Retail. WoWInterface shows both selected versions on the addon page.

## With every release

The stable `v3.8.0` release used **Forever Flip 0x38 + Sync 0xAF**. Its GitHub release notes,
bilingual Discord card and download links are already published. The release workflow sent the
Discord card once with HTTP 204. For a future release, preview the card before tagging and use the
commands below only after the new dated changelog section is ready.

```powershell
python tools\promo.py post --version X.Y.Z --channel reddit
python tools\promo.py post --version X.Y.Z --channel discord
python tools\promo.py post --version X.Y.Z --channel telegram
```

The drafts come from the changelog's bold headlines; read and edit before posting by hand. The
Telegram draft frames them in Ukrainian, the headlines stay English until translated.

| Channel | When | Note |
|---------|------|------|
| WoW Forever Discord | when channel rules allow | check the rules before publishing a single post |
| r/wowaddons | major updates | include screenshots, flair and AI disclosure after client checks |
| r/wowforever | at most once in seven days | author-written text and original gameplay only, with the required disclosure |
| r/woweconomy | when a guide answers a real question | give the full method in the post and disclose authorship |
| Ukrainian WoW Telegram/Discord groups | with each owner's permission | send the Ukrainian guide and an example in Ukrainian |
| GitHub Discussions → Announcements | every release | the full release notes |
| YouTube/Twitch gold-making creators | once, then on big features | the letter below |

## Letter to creators

> Would you spend 50 silver on a flip?
>
> I make Forever Flip for WoW Forever. Here’s a [two-lot example](https://github.com/ErorNya/ForeverFlip/blob/main/docs/first-scan.md)
> with sample prices. The hides show more profit, but only the wool fits a 50 silver budget.
> You can try the same comparison on your realm and check the price without buying anything.
> Would that be useful for a beginner video?

Send it personally, one creator at a time, and only to those who cover WoW Forever or flipping.

## Catalog copy in this checkout

Use the Markdown and BBCode files as templates. CurseForge and Wago host the examples on their own
CDNs. Keep those links when updating copy. WoWInterface uses the public GitHub images.

The new `deals-check-buy.gif` is an illustrated sequence made from the Deals simulator screenshot.
It helps explain the two protected buttons, but it is not an in-game recording. `classic-3.5.png`
is the current Classic 3.5 simulator render. Record real in-game versions before presenting them as
gameplay footage.

## Shot list

Short, without other addons' frames, UI scale 1. The repository keeps the simulator references in
`.github/assets/screenshots/` and the README:

- [x] Deals (`deals.png`), Crafting (`professions.png`), Selling → For sale (`selling.png`),
      Settings → Deals (`settings.png`), the Shopping list and the Journal in English and Ukrainian,
      the item tooltip and the Sync helper window.
- [x] Classic 3.5 (`classic-3.5.png`) and the illustrated live-check sequence
      (`deals-check-buy.gif`).

Still to record in the game (GIFs under 5 MB so GitHub shows them):

1. GIF, 10 s: a scan finishing and the Deals tab filling, sorted by Profit.
2. GIF, 8 s: **Check all** striking out a stale deal, then a buy with the live check.
3. Screenshot: Analytics → By strategy after a week of play.
4. Screenshot: Settings → Scanning with "N players share scans of this house" (after the next
   release).
5. Screenshot: Professions with a profitable recipe on top, and Selling with a Sure above 0%: the
   current ones show mostly losses and 0%, honest but not the best first impression.

The README opens with `scan-deals.gif`, a ten-second simulation. Replace it with a real scan
when the client version, layout, timing and result have been checked. Update its caption too.

## Measuring

```powershell
python tools\promo.py metrics
python tools\promo.py metrics --record "..\tmp\promo-0x37\metrics.jsonl" --step "After the next post"
```

Record each catalog's total and Discord membership at the time of a post and again after 24 and
72 hours. Count ZIPs separately because EXEs, metadata requests and verification downloads can
inflate release totals. Log overlapping releases or other promotions. A change in the count alone
cannot tell you which post led to an install.
