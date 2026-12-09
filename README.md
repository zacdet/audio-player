# Audio-Player

iPhone-App für Musik und Hörbücher. Arbeitstitel, Name steht noch nicht fest.

## Bisherige Entscheidungen (2026-12-09)

- **Eine App, zwei Bereiche:** gemeinsamer Kern (Dateien einlesen, Tags, Wiedergabe,
  Sperrbildschirm- und Kopfhörersteuerung, Hintergrundwiedergabe), darüber die Bereiche
  **Musik** und **Hörbücher** mit eigener Ansicht und eigenen Wiedergabe-Regeln.
- **Zwei Quellordner:** Der Speicherort entscheidet, was Musik und was Hörbuch ist, nicht eine
  Heuristik.
- **Plattform:** zuerst iPhone. Ein Sync (z. B. mit dem Mac) kommt vielleicht später; der Aufbau
  soll ihn nicht verbauen.

## Unterschiede Musik / Hörbuch

| | Musik | Hörbuch |
| --- | --- | --- |
| Einheit | Titel, Album, Künstler | Buch mit Kapiteln |
| Position | beginnt meist von vorn | wird pro Buch gemerkt |
| Springen | nächster Titel | ±15/30 s, Kapitel vor/zurück |
| Tempo | 1,0× | 0,8–2,5× ohne Tonhöhenänderung |
| Extras | Shuffle, Playlists, lückenlose Wiedergabe | Sleep-Timer, Lesezeichen, Fortschritt, „Weiterhören“ |

## Offene Fragen

- Woher kommen die Dateien aufs iPhone? (Dateien-App/iCloud Drive, Freigabe vom Mac, Import in
  die App, …)
- Hörbuch-Regel: ein Unterordner = ein Buch, oder eine `.m4b`-Datei mit Kapitelmarken? Beides?
- Welche Formate müssen laufen (MP3, M4A/M4B, FLAC, …)?
- Name der App
- Tracker: GitHub-Repo oder lokal unter `.scratch/`?
