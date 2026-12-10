# Abnahme #49: Überblenden

Simulator iPhone 17 (iOS 27.2), Debug-Build vom Branch `feat/49-crossfade`, 2026-12-10.

Testdateien: vier Sinustöne à 2:29 (AAC, mit Tags), zwei Alben:

- „Abendalbum“ (Kapelle Abend): 1 Abend Eins, 2 Abend Zwei
- „Morgenalbum“ (Kapelle Morgen): 1 Morgen Eins, 2 Morgen Zwei

Hören lässt sich der Simulator hier nicht. Beleg ist deshalb das Debug-Protokoll der Engine
(`Logger`, Subsystem „Lauscher“, Kategorie „Ueberblenden“), mitgeschnitten mit
`xcrun simctl spawn <Gerät> log stream --level debug --predicate 'subsystem == "Lauscher"'`.
Gespult wurde jeweils auf 15–20 s vor das Ende. Den Übergang hat die Wiedergabe selbst erreicht,
nicht ein Sprung.

## Ergebnisse

| Fall | Einstellung | Erwartet | Protokoll |
| --- | --- | --- | --- |
| Abend Eins → Abend Zwei (gleiches Album, direkt folgend) | 6 s | lückenlos | `20:38:48 Lückenlos weiter` |
| Abend Zwei → Morgen Eins („Als Nächstes“, anderes Album) | 6 s | 6 s überblenden | `20:39:26 Automatisch: Überblenden 6.0 s, Ausklingen 5.98 s`, `20:39:32 Ausgeklungen` |
| Morgen Eins → Morgen Zwei per „Weiter“ (gleiches Album) | 6 s | keine Überblendung | kein Eintrag (harter Wechsel wie bisher) |
| Morgen Zwei → „ohne tags“ per „Weiter“ (anderes Album, Titel 2 s lang) | 6 s | kurz, höchstens 2 s, hier halbe Länge | `20:40:32 Weiter von Hand: Überblenden 1.03 s`, `20:40:33 Ausgeklungen` |
| kurze Fixture-Titel nacheinander (1–2 s) | 6 s | gekürzt auf die halbe Länge des kürzeren | `Automatisch: Überblenden 0.5 s` / `0.48 s` |
| Morgen Zwei → „ohne tags“ (anderes Album) | 0 (Aus) | lückenlos | `20:42:18 Lückenlos weiter` |

### Zweiter Lauf nach Nachbesserung der Engine

Morgenalbum mit „Wiederholen alle“: Morgen Zwei → Morgen Eins steht nicht direkt hintereinander,
also wird übergeblendet.

| Fall | Erwartet | Protokoll |
| --- | --- | --- |
| Sprung auf 3,5 s vor das Ende (mitten ins Zeitfenster) | Ausklingen und Einblenden beide über die Restzeit, kein Lautstärkeloch | `20:49:18 … Ausklingen 3.47 s`, `20:49:22 Ausgeklungen` (die neue Datei blendet seit der Nachbesserung ebenfalls über die Restzeit ein) |
| Pause 0,7 s nach Beginn der Überblendung | Blende endet sofort, der neue Titel steht in voller Lautstärke | `20:49:51 Automatisch: Überblenden 6.0 s`, `20:49:52 Blende sofort beendet` |
| Fortsetzen nach dieser Pause | Morgen Eins läuft normal weiter | Anzeige 0:00 → 0:03 nach 3 s |

Bei der automatischen Überblendung springt die Anzeige zu Beginn der Überblendung auf den neuen
Titel (Bild 3 → 4: bei −0:07 noch Abend Zwei, kurz darauf Morgen Eins bei 0:01).

## Bilder

1. `1-einstellung-aus.png`: Einstellungen › Musik › Überblenden, Standard „Aus“
2. `2-einstellung-6s.png`: Schieberegler auf 6 s
3. `3-abend-zwei-7s-vor-ende.png`: Abend Zwei kurz vor der Überblendung, „Als Nächstes · 1 Titel“
4. `4-ueberblendet-zu-morgen-eins.png`: Morgen Eins läuft, Abend Zwei klingt aus
5. `5-einstellung-zurueck-auf-aus.png`: wieder auf „Aus“
6. `6-aus-morgen-zwei-7s-vor-ende.png`: Morgen Zwei kurz vor dem Ende, bei „Aus“ ohne Überblendung

Nicht im Simulator geprüft: Hörbücher. Dort ruft die Steuerung die Überblendung nie auf; das deckt
der Kern-Test „Hörbücher blenden nie über“ ab.
