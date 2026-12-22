# UI rebuild asset pack

- Start with the [full UI rebuild specification](../ui-full-rebuild-spec.md).
- `Forever-Flip-Preview.html` is the frozen interactive visual reference. It contains mock data and must not be copied into addon runtime.
- `ui-asset-manifest.json` lists the source media files, roles, dimensions, compression and SHA-256 values.
- Runtime files are sourced from `addon/ForeverFlip/Media`. Keep them in the TOC and build pipeline. Do not copy preview-only SVG or CSS into the addon.
- Re-run the manifest generator when a binary asset changes, then run `./acx test test_theme_textures` and the visual scale matrix.

- Canonical handoff is `../ui-full-rebuild-spec.md`. All contains seven strategies. Crafting and Levelling remain dedicated pages.
- Runtime inventory is exactly 38 TGA, 8 TTF and 2 license files. License TXT files are packaged but never loaded by the game.
