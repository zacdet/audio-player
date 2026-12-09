# Audio-Player

Eine App zum Hören eigener Audiodateien: Musik und Hörbücher, je mit eigenen Regeln.

## Language

**Modus**:
Musik oder Hörbücher. Immer ist genau ein Modus aktiv, und alles, was die App zeigt, gehört zu ihm.
_Avoid_: Bereich, Tab, Medium

**Mini-Player**:
Die Leiste unten mit dem, was gerade läuft, auch aus dem anderen Modus; läuft nichts, das zuletzt Gespielte des aktiven Modus. Ein Tipp darauf öffnet den Player.
_Avoid_: Wiedergabeleiste, Now Playing

**Quellordner**:
Der Ordner, dessen Inhalt einem Modus gehört: `Musik/` oder `Hörbücher/`. Wo eine Datei liegt, entscheidet, ob sie Musik oder Hörbuch ist.
_Avoid_: Bibliotheksordner, Library

**Import**:
Eine Datei aus einem anderen Ort in einen Quellordner kopieren.
_Avoid_: Hinzufügen, Upload

**Korrektur**:
Eine Angabe, die du in der App änderst (Titel, Serie, …) und die über den Angaben der Datei steht. Die Datei selbst bleibt unverändert.
_Avoid_: Override, Bearbeitung

**Buch**:
Ein Hörbuch als Ganzes. Jede einzelne Audiodatei im Quellordner `Hörbücher/` ist genau ein Buch.
_Avoid_: Hörbuch-Datei, Album

**Name**:
Wie ein Buch heißt: aus dem Titel-Tag der Datei, sonst aus dem bereinigten Dateinamen, oder aus deiner Korrektur. Der **Originalname** ist der Name ohne Korrektur.
_Avoid_: Buchtitel, Titel (für Bücher)

**Kapitel**:
Ein Abschnitt eines Buches, festgelegt durch die Kapitelmarken der Datei. Ein Buch ohne Kapitelmarken ist ein einziges Kapitel.
_Avoid_: Track, Titel

**Tempo**:
Wie schnell ein Buch abgespielt wird, von 0,5× bis 3,0×; die Tonhöhe bleibt gleich. Jedes Buch merkt sein eigenes Tempo, Musik spielt immer mit 1,0×.
_Avoid_: Geschwindigkeit, Rate

**Lesezeichen**:
Eine gemerkte Stelle in einem Buch, optional mit Notiz. Ein Tipp darauf springt dorthin.
_Avoid_: Markierung, Bookmark

**Status**:
Wie weit ein Buch gehört ist: neu, angefangen oder gehört. Die App setzt ihn beim Hören selbst; du kannst ihn im „…“-Menü des Buchs ändern.
_Avoid_: Fortschritt (das ist der gehörte Anteil)

**Weiterhören**:
Das Buch, das zuletzt lief und angefangen ist, oben in der Hörbuchliste.
_Avoid_: Zuletzt gehört, Fortsetzen

**Serie**:
Mehrere Bücher in fester Reihenfolge, z. B. die Bände einer Reihe. Jeder Unterordner in `Hörbücher/`, der Bücher enthält, ist eine Serie.
_Avoid_: Reihe, Sammlung

**Titel**:
Ein einzelnes Musikstück.
_Avoid_: Song, Track

**Album**:
Die Titel mit gleichem Album-Tag und gleichem Albumkünstler, geordnet nach CD- und Titelnummer. Ohne Album-Tag gilt der Ordner, in dem die Datei liegt.
_Avoid_: Platte, Release

**Künstler**:
Wer einen Titel singt oder spielt, aus dem Künstler-Tag; ohne Tag „Unbekannt“. Der **Albumkünstler** steht für das ganze Album; unter ihm erscheint ein Album in der Bibliothek, ohne ihn unter dem Künstler.
_Avoid_: Interpret, Artist

**Playlist**:
Eine Folge von Titeln in der App, selbst angelegt, einmalig aus einer `.m3u`-Datei importiert oder automatisch aus der Bewertung gebildet.
_Avoid_: Wiedergabeliste, Mix

**Bewertung**:
„Gefällt mir“ oder „Gefällt mir nicht“ für einen Titel; ohne Bewertung ist ein Titel neutral.
_Avoid_: Like, Rating, Sterne
