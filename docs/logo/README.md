# Logo „Lauscher“: Hörschnecke

Eine Spirale wie die Hörschnecke im Innenohr. Quellen als SVG (1024 × 1024) und gerenderte PNGs.

| Datei | Aussehen | Stand |
| --- | --- | --- |
| `hoerschnecke-orange` | Spirale und Punkt in Creme (#FFF4E6) auf Orange (#D9531E) | **aktuelles App-Icon** |
| `hoerschnecke-creme` | dunkle Spirale (#1F2638) auf Creme, Punkt in Orange | ursprünglicher Entwurf |
| `hoerschnecke-creme-dunkel` | Spirale in Creme auf #1F2638, Punkt in Orange | dunkle Variante zum ursprünglichen Entwurf |

## Umstellen auf den ursprünglichen Entwurf

1. `hoerschnecke-creme.png` nach `App/Ressourcen/Assets.xcassets/AppIcon.appiconset/AppIcon.png` kopieren.
2. Optional `hoerschnecke-creme-dunkel.png` als `AppIcon-dunkel.png` daneben legen und in `Contents.json` als zweites Bild mit
   `"appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ]` eintragen.

Neu rendern: `rsvg-convert -w 1024 -h 1024 <datei>.svg -o <datei>.png`. Das Icon darf keinen Alphakanal haben, alle SVGs haben eine volle Hintergrundfläche.
