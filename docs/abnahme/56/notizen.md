# Abnahme #56: Titel und Autor zuverlässig erkennen

Simulator iPhone 17 (iOS 27.2), Debug-Build vom Branch `feat/56-titel-autor`, 2026-12-10.

Testdateien: die sieben Dateien aus `Kern/Tests/KernTests/Fixtures/Tags` (je 1 s Stille), lose in
`Hörbücher/` gelegt, neben den Fixtures, die dort schon lagen.

| Datei | Tags | Erwartet | Bild |
| --- | --- | --- | --- |
| `Track 01.mp3` | Album „Das Buch im Album“, Titel „Kapitel 1“, Interpret | Das Buch im Album / Bernd Buchmann | 1 |
| `Weg.m4b` | Titel = Album „Der lange Weg“ | Der lange Weg / Anna Autorin | 1 |
| `Der stille See.mp3` | Titel = Interpret „Clara Clausen“ | Der stille See / Clara Clausen | 1 |
| `Dora Dichter - Die Nachtreise.mp3` | keine | Die Nachtreise / Dora Dichter | 1 |
| `Albuminterpret.mp3` | Album, nur Albuminterpret (TPE2) | Fremde Ufer / Fritz Fährmann | 1, 2 |
| `Komponist.m4b` | Titel, nur Komponist | Gesang der Steine / Greta Gräber | 1, 2 |
| `Gespräche im Wald   Hörbuch Emil Erzähler (128 kbps).mp3` | keine | Gespräche im Wald / Emil Erzähler | 2 |

Alle Zeilen zeigen oben den Titel, darunter „Autor · Dauer“.

## Autor ändern

3. „…“-Menü (langes Drücken) mit dem neuen Eintrag „Autor ändern…“.
4. Abfrage, vorbelegt mit dem heutigen Autor; der Hinweis nennt den Autor aus der Datei.
5. Direkt nach „Sichern“, ohne weitere Eingabe: „Ida Ingwer“ unter „Das Buch im Album“ (davor ebenso
   „Hans Horn“ unter „Der stille See“).
6. Die Suche nach „horn“ findet das Buch über den korrigierten Autor.

Nicht im Simulator geprüft: das Übernehmen alter Daten unter der früheren Kennung. Das deckt
`FruehereKennungTests` ab, auch mit der echten SwiftData-Ablage.
