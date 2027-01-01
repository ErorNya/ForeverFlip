# Forever Flip addon

Copyright (c) 2026 Forever Flip contributors

The project distributes this version of its original addon code, supporting tools, tests and
documentation under **GNU General Public License version 3 only** (SPDX `GPL-3.0-only`).
See [LICENSE](LICENSE) for permission to use, study, modify and redistribute this code
and the terms for distributing modified versions. This software comes without warranty.
The source and build scripts are in [Forever Flip](https://github.com/ErorNya/ForeverFlip).
Use the source revision corresponding to the distributed build.

## Additional permission under GNU GPL version 3 section 7

The copyright holders of the covered code grant additional permission to link or combine it
with the World of Warcraft client through its addon interfaces and with the unmodified
LibDataBroker-1.1 library, and to convey the resulting combination to the extent permitted
by the respective rightsholders. This permission grants no rights in the game client or
library. The client is distributed separately. The GPL continues to apply to the covered
code. You may remove this additional permission from your version under section 7.

## Separate components

Paths below are relative to the installed ForeverFlip folder. In the source repository
the runtime files are in `ForeverFlip/`.

- LibStub is public domain. LibAHTab retains its MIT terms in `Libs/LibAHTab/LICENSE`.
- CallbackHandler-1.0 retains the Ace3 BSD terms in `Libs/CallbackHandler-1.0/LICENSE.txt`.
- LibDataBroker-1.1 is embedded unchanged under the author's instructions. See
  `Libs/LibDataBroker-1.1/NOTICE.txt`. Its copyright holder reserves all rights.
- Inter and the Codex fonts derived from it use SIL OFL 1.1 in `Media/Inter-OFL.txt`.
  Cascadia Mono uses `Media/Cascadia-OFL.txt`. The renderer's Carlito fonts use
  `Media/Carlito-OFL.txt` in the source tree.
- The icon atlas includes Lucide and Feather artwork. See `LICENSE-lucide.txt` in the
  package or `tools/icons/svg/LICENSE-lucide.txt` in the repository for the ISC and MIT notices.
- `Data/PlacesForever.lua` and `Data/TradersForever.lua` are made by `tools/make_places.py` from the world database of
  [CMaNGOS Classic](https://github.com/cmangos/classic-db) (GPL-3.0, with its own notes in `COPYRIGHT.md` there): places of ore and herbs, merchants, their goods and how often
  limited goods come back. The merchants' goods are checked against the world database of
  [VMaNGOS](https://github.com/vmangos/core) (GPL-2.0 or later). What players of WoW Forever recorded, goods and places alike, comes from the recordings of
  [forever-db](https://github.com/foreverfraddons/forever-db) (GPL-3.0) and from ForeverDB (GPL-3.0). Data from ForeverDB.net (https://foreverdb.net).
  Merchants and zones added by WoW Forever come from
  [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (Copyright (c) 2026 AllTheThings WoW Addon, under the
  MIT terms printed below). Sizes of zones, flight points and names come from the
  game's own tables, read through [wago.tools](https://wago.tools/db2).
- Data from [Efficient Games](https://efficient.games), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
  The [EG Link records for WoW Forever](https://github.com/JIVESCORP/eg-link-output-wowf/tree/047c5fb4abc02137e358b51b2865c0157aef1915)
  were filtered, matched to maps and skills, and combined with the sources above. Farm uses merged positions,
  estimates of cloth drops and herb yields, examples of catches and hides, median flight times and checks on merchants' stock.
- Data from the [WoW Forever Community Data Pack v43](https://wowaddons.gg/data) by WowAddons and its contributors,
  copyright (c) 2026 Solar Beam Studio and the Petit Oeil community contributors, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
  Forever Flip filters positions by profession and object, combines nearby reports with EG Link and compares limited stock with other records.
- Fishing hints use the [Polestar Recorder catch clusters](https://github.com/Polestar-Guides/polestar/blob/faf271e1798a8e984bcf1983a5a5deb93d971d59/tools/lib/professions/gathering/fishing-waters.json)
  under the Polestar licence below. Only recorded catches are used. Coordinates in the older map frame need a matching EG Link observation.
- Both `Data/PlacesForever.lua` and `Data/PlacesRetail.lua` include gathering reports from
  [VoidLayer by Vede](https://github.com/bughatti/voidlayer/blob/4800490e7a71041f3f703223737afb512396aa10/Gather/Seed.lua),
  under [GPL-3.0](https://github.com/bughatti/voidlayer/blob/4800490e7a71041f3f703223737afb512396aa10/LICENSE).
  Forever Flip filters the two lists separately, matches the names to materials and combines nearby reports.
  Retail fishing areas, water types and beast lure items come from the client's Spell, SpellName and ItemSparse tables via wago.tools.
- Additional checks on existing merchant and item pairs use [Polestar's recorded data](https://github.com/Polestar-Guides/polestar/blob/faf271e1798a8e984bcf1983a5a5deb93d971d59/data/codex/recorded.json).
  Copyright (c) 2026 The Polestar authors. Licensed under [GPL-3.0](https://github.com/Polestar-Guides/polestar/blob/faf271e1798a8e984bcf1983a5a5deb93d971d59/LICENSE).
- `Data/WalkForever.lua` is made by `tools/walk` from the terrain, water, buildings and rocks of an installed WoW Forever client, the stops of its ships in `TaxiPathNode`, and creatures' places of CMaNGOS Classic
  as proof of which ground is used. It says which squares can be walked and how high they are. No model, picture or other file of the game is in it.
- Places and merchants of GatherMate2, GatherLite and Questie are read from those addons while they are installed.
  None of their data is in this package, and Forever Flip does not save or send it.
- `Data/PlacesRetail.lua` and `Data/TradersRetail.lua` are made by `tools/make_places.py` from AllTheThings under the same MIT terms and from the game's own tables. The merchants are compared
  with the world database of [TrinityCore](https://github.com/TrinityCore/TrinityCore) (GPL-2.0). It decides who is left out and what is marked as seen. No names, places or prices are taken from it.
- Generated game tables in `Data/` draw on Goldwright, game files and Battle.net.
  The source-code license does not convey rights in third-party data or artwork.
  The community price data and official price packs have separate provenance.

## Names and artwork

No trademark rights are granted. A modified build must not be presented as an official release.
Descriptive references to Forever Flip and uses permitted by law remain unaffected.
World of Warcraft belongs to Blizzard Entertainment. This project is independent and
has no endorsement from Blizzard.

## Earlier MIT material

Earlier releases used MIT. Rights already granted under MIT continue for the material
covered by those grants. The copyright line below applies to those versions.

    MIT License

    Copyright (c) 2026 ForeverFlip contributors

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
