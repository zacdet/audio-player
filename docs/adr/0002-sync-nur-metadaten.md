# Sync nur Metadaten, Erkennung über Inhalt statt Pfad

Später über iCloud synchronisiert werden nur Fortschritt, Lesezeichen, Bewertungen, Playlists, Korrekturen und Einstellungen (wenige Kilobyte); die Audiodateien bleiben lokal auf jedem Gerät, damit sie keinen iCloud-Speicher belegen. Weil dieselbe Datei auf zwei Geräten verschiedene Pfade hat, hängen alle Daten an einer Kennung aus dem Inhalt: ein Buch an Originalname (normalisiert) und Gesamtlänge (±1 min), ein Musiktitel an Künstler, Album, Titelnummer, Titel und Dauer. Dieselbe Kennung erhält die Daten auch, wenn eine Datei lokal umbenannt oder verschoben wird.

Nachtrag (#56): Seit der Originalname aus dem Album-Tag bzw. dem bereinigten Dateinamen kommt, heißen manche Bücher anders als vorher. Ihre Daten hängen noch an der früheren Kennung (Titel-Tag, sonst Dateiname ohne YouTube-ID). Ein Buch kennt deshalb auch seine frühere Kennung; findet sich unter der heutigen nichts, gilt der Eintrag unter der früheren, und die nächste Änderung zieht ihn auf die heutige um.

## Consequences

Zwei Dateien mit gleichem Namen und gleicher Länge gelten als ein Buch. Ein Buch, dessen Länge sich ändert (z. B. neu umgewandelt mit anderen Kapiteln), verliert seinen Fortschritt.
