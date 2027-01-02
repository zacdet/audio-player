# Sync nur Metadaten, Erkennung über Inhalt statt Pfad

Später über iCloud synchronisiert werden nur Fortschritt, Lesezeichen, Bewertungen, Playlists, Korrekturen und Einstellungen (wenige Kilobyte); die Audiodateien bleiben lokal auf jedem Gerät, damit sie keinen iCloud-Speicher belegen. Weil dieselbe Datei auf zwei Geräten verschiedene Pfade hat, hängen alle Daten an einer Kennung aus dem Inhalt: ein Buch an Originalname (normalisiert) und Gesamtlänge (±1 min), ein Musiktitel an Künstler, Album, Titelnummer, Titel und Dauer. Dieselbe Kennung erhält die Daten auch, wenn eine Datei lokal umbenannt oder verschoben wird.

Nachtrag (#56): Seit der Originalname aus dem Album-Tag bzw. dem bereinigten Dateinamen kommt, heißen manche Bücher anders als vorher. Ihre Daten hängen noch an der früheren Kennung (Titel-Tag, sonst Dateiname ohne YouTube-ID). Ein Buch kennt deshalb auch seine frühere Kennung; findet sich unter der heutigen nichts, gilt der Eintrag unter der früheren, und die nächste Änderung zieht ihn auf die heutige um.

Nachtrag (#116): Die Sicherung ist da. SwiftData gleicht den einen Speicher der App über CloudKit mit der privaten iCloud-Datenbank ab. Die Regeln dazu:

- **Doppelte werden beim Lesen zusammengeführt, nie weggeräumt.** CloudKit kennt keine Eindeutigkeit; wer nach einer Neuinstallation hört, bevor die Sicherung ankommt, hat zu einem Buch zwei Einträge. Das Zusammenführen ist eine reine Funktion über die Menge der Einträge, also kommt jedes Gerät zum selben Ergebnis. Eine Änderung schreibt alle Doppelten gleich; nur bei den Einstellungen hat jede Installation ihre eigene Zeile und schreibt nur diese. Räumte jedes Gerät Doppelte auf, könnten zwei Geräte je den Eintrag des anderen löschen.
- **Beim Buch gilt der zuletzt gehörte Stand** (Stelle, Status). Tempo, Sterne und Korrekturen gelten je für sich, wie zuletzt geändert; ein leeres Feld verdeckt kein gesetztes. Lesezeichen werden vereinigt; dasselbe mit verschiedener Notiz gilt wie zuletzt geändert. Bei Titeln und Alben gilt die letzte Wahl, bei Playlists der letzte Name und die Titel aller Fassungen, bei Einstellungen je Einstellung der zuletzt gesetzte Wert. Playlists und Lesezeichen gelten nur bei gleicher `id` als dasselbe: Zwei Playlists mit gleichem Namen, etwa dieselbe `.m3u` auf zwei Geräten importiert, bleiben zwei.
- **Frühere Kennung:** Liegt nach dem Abgleich je ein Eintrag unter heutiger und früherer Kennung, werden sie nach dem Einlesen einer, außer ein anderes Buch der Bibliothek könnte den früheren meinen.
- **Gelöscht wird nur, was der Mensch löscht,** dann alle Doppelten und damit auch in iCloud. Eine fehlende Datei oder ein nicht erreichbarer Ordner löscht nichts.
- **Eine lokale Kopie gegen das Leeren:** Meldet sich jemand von iCloud ab, löscht iOS mit Absicht den ganzen abgeglichenen Speicher. Lauscher schreibt deshalb eine Kopie daneben (`default.store.kopie`). Ohne sie wird iCloud gar nicht erst eingeschaltet. Jede Installation hat ihre eigene Zeile in den Einstellungen, die nie jemand löscht; fehlt sie, war es iOS, und die Daten kommen aus der Kopie zurück. Nach einer Änderung aus iCloud wartet die Kopie, bis zehn Sekunden Ruhe ist, falls iOS gerade in mehreren Schritten leert. Verschwindet in dieser Zeit nach dem Zurückholen noch mehr, wird es wieder ergänzt, auch nach einem Neustart. Folgen: Meldet sich danach ein anderer Apple Account an, wandern die Daten in dessen Sicherung. Was ein anderes Gerät löscht, während dieses abgemeldet ist, kann nach dem Anmelden wiederkommen. Dasselbe gilt für eine Löschung, die genau in diesen Sekunden ankommt.
- **Auf dem Gerät bleiben** Einlesestand, Speicherort, Umzug, Audiodateien, Playlist-Cover und die Seite der Knöpfe für Linkshänder.
- **Nur im Release-Build.** Der Debug-Build hat keine iCloud-Berechtigung, außer `scripts/icloud/schema.sh` baut ihn (README, „iCloud-Sicherung“).

Verworfen: ein zweiter, eigener Speicher nur für iCloud (jede Löschung bräuchte einen Grabstein, damit sie nicht wie eine Leerung aussieht) und ein selbst gebauter Abgleich mit `CKSyncEngine` (mehr eigener Code für dasselbe Ergebnis).

## Consequences

Das Schema in der Produktion von CloudKit lässt sich nur ergänzen. Neue Felder brauchen einen Standardwert, und bestehende werden nie umbenannt. Neue Felder in der lokalen Kopie müssen optional sein, sonst gilt eine ältere Kopie als unlesbar.

Zwei Dateien mit gleichem Namen und gleicher Länge gelten als ein Buch. Ein Buch, dessen Länge sich ändert (z. B. neu umgewandelt mit anderen Kapiteln), verliert seinen Fortschritt.
