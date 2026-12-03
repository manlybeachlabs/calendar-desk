# Calendar Desk — icon assets

Vector redraw of the selected reference: upright calendar frame, lightning mark, curled lower-right corner, and a matching date icon. Light is the default appearance. Dark uses the same geometry and purple hue with higher contrast.

## Files
- `svg/`: four editable 1024 × 1024 SVGs, transparent outside the rounded tile. Date SVGs retain editable text with IDs `weekday`, `day`, `month`.
- `png/`: each variant in 16, 32, 48, 64, 128, 256, 512 and 1024 px (RGBA).
- `macos/`: light and dark static logo ICNS files. Select appearance in your own app or build pipeline; these are separate files, not an automatic appearance-switching asset.
- `generate.py`: standard-library Python generator for the four SVGs. Example: `python3 generate.py --date 2026-12-02 --out svg`. To use a different locale, supply weekday/month directly to the `svg()` function.
- `preview.png`: visual overview.

The date example is Wednesday, December 2, 2026. The application must update the date at runtime; SVG and PNG files alone do not update automatically. Date SVG text uses Inter with Arial and sans-serif fallbacks; rasterized appearance may differ with local fonts.

## Palette
- Light purple gradient: #6450D5 to #34218F
- Dark purple gradient: #7961E3 to #4D36B6
- Light tile: #FFFFFF to #EDEDF5
- Dark tile: #282736 to #15151F

The SVGs are a hand-reconstructed vector interpretation, not pixel-identical traces of the supplied raster artwork. No external fonts are bundled.
