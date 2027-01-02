# Lauscher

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

**Speicherort**:
Der eine Ordner, in dem beide Quellordner liegen. Standard ist der Ordner der App („Standardordner“); in den Einstellungen lässt sich ein eigener Ordner auf dem iPhone wählen, der auch nach dem Löschen der App bleibt. Fehlt der eigene Ordner, ist der Speicherort „nicht erreichbar“: Das ist etwas anderes als leer, und Lauscher vergisst dabei nichts. Der Eingang (`Inbox`) gehört nicht dazu, er liegt immer im Ordner der App.
_Avoid_: Basisordner, Pfad, Bibliotheksordner

**Umzug**:
Das Verschieben der vorhandenen Dateien von einem früheren Speicherort an den heutigen. Ein früherer Ort bleibt gemerkt, bis dort nichts mehr zu verschieben ist. In der App heißt es „Dateien verschieben“.
_Avoid_: Migration, Synchronisierung

**Einlesestand**:
Was Lauscher sich vom letzten Einlesen eines Quellordners merkt: je Datei die gelesenen Angaben samt Größe und Änderungsdatum. Beim Start erscheint daraus sofort die Bibliothek; geöffnet werden danach nur Dateien, die neu sind oder sich geändert haben. „Bibliothek neu einlesen“ in den Einstellungen liest trotzdem alles. Jeder Speicherort hat seinen eigenen. Er lässt sich jederzeit aus den Dateien neu bilden und gehört nicht zu den Daten, die an einer Kennung hängen.
_Avoid_: Cache, Zwischenspeicher, Index

**Sicherung**:
Die Bibliotheksdaten (Fortschritt, Lesezeichen, Bewertungen, Sterne, Playlists, Korrekturen, Einstellungen) liegen zusätzlich in der privaten iCloud-Datenbank des Menschen und kommen nach einer Neuinstallation von selbst zurück. Audiodateien und die Einstellung „Linkshänder“ gehören nie dazu.
_Avoid_: Backup, Sync, Cloud-Speicher

**Import**:
Eine Datei aus einem anderen Ort in einen Quellordner kopieren, nach der Frage „Musik oder Hörbuch?“. Was iOS beim Teilen im Eingang (`Inbox`) ablegt, wird verschoben statt kopiert, damit dort nichts liegen bleibt. Ausnahme ist der m3u-Import: Er liest eine `.m3u`-Datei einmalig, legt daraus eine Playlist an und kopiert nichts.
_Avoid_: Hinzufügen, Upload

**Korrektur**:
Eine Angabe, die du in der App änderst (Name, Autor, Serie, …) und die über den Angaben der Datei steht. Die Datei selbst bleibt unverändert.
_Avoid_: Override, Bearbeitung

**Buch**:
Ein Hörbuch als Ganzes. Jede einzelne Audiodatei im Quellordner `Hörbücher/` ist genau ein Buch.
_Avoid_: Hörbuch-Datei, Album

**Name**:
Wie ein Buch heißt: aus dem Album-Tag der Datei, sonst aus dem Titel-Tag (wenn dort nicht der Autor steht), sonst aus dem bereinigten Dateinamen, oder aus deiner Korrektur. Der **Originalname** ist der Name ohne Korrektur.
_Avoid_: Buchtitel, Titel (für Bücher)

**Autor**:
Wer ein Buch geschrieben hat: aus dem Interpreten der Datei, sonst Albuminterpret, Autor-Tag oder Komponist, sonst aus dem Dateinamen, oder aus deiner Korrektur.
_Avoid_: Künstler, Sprecher (für Bücher)

**Sprecher**:
Wer ein Buch liest: aus dem Tag `©nrt` der Datei (wie Apple Books), sonst `NARRATOR`. Ohne Tag hat ein Buch keinen Sprecher; er ist nicht der Autor.
_Avoid_: Vorleser, Narrator, Erzähler

**Kapitel**:
Ein Abschnitt eines Buches, festgelegt durch die Kapitelmarken der Datei. Ein Buch ohne Kapitelmarken ist ein einziges Kapitel.
_Avoid_: Track, Titel

**Tempo**:
Wie schnell ein Buch abgespielt wird, von 0,5× bis 3,0×; die Tonhöhe bleibt gleich. Jedes Buch merkt sein eigenes Tempo, Musik spielt immer mit 1,0×.
_Avoid_: Geschwindigkeit, Rate

**Lesezeichen**:
Eine gemerkte Stelle in einem Buch, optional mit Notiz. Ein Tipp darauf springt dorthin, langes Drücken öffnet ein Menü zum Ändern der Notiz und zum Löschen.
_Avoid_: Markierung, Bookmark

**Status**:
Wie weit ein Buch gehört ist: neu, angefangen oder gehört. Die App setzt ihn beim Hören selbst; du kannst ihn im „…“-Menü des Buchs ändern.
_Avoid_: Fortschritt (das ist der gehörte Anteil)

**Weiterhören**:
Das Buch, das zuletzt lief und angefangen ist, oben in der Hörbuchliste.
_Avoid_: Zuletzt gehört, Fortsetzen

**Serie**:
Mehrere Bücher in fester Reihenfolge, z. B. die Bände einer Reihe. Jeder Unterordner in `Hörbücher/`, der Bücher enthält, ist eine Serie; das `SERIES`-Tag oder deine Korrektur gehen dem Ordner vor. Hat eine Serie nur einen Band, zeigt die Hörbuchliste ihn als einzelnes Buch.
_Avoid_: Reihe, Sammlung

**Titel**:
Ein einzelnes Musikstück.
_Avoid_: Song, Track

**Album**:
Die Titel mit gleichem Album-Tag und gleichem Albumkünstler, geordnet nach CD- und Titelnummer. Ohne Album-Tag gilt der Ordner, in dem die Datei liegt. Sein **Erscheinungsjahr** ist das früheste Jahr aus dem Datums-Tag seiner Titel; ohne Tag hat es keins.
_Avoid_: Platte, Release

**Sterne**:
Deine Wertung eines Albums oder Hörbuchs, 0,5 bis 5 in halben Schritten; ohne Wertung keine Sterne. Ein Album behält sie über Albumkünstler und Namen, ein Buch über die Buchkennung. Nicht dasselbe wie die **Bewertung** eines Titels.
_Avoid_: Rating, Note

**Single**:
Ein Album, das unter „Singles“ statt „Alben“ steht: wenn der MusicBrainz-Typ oder der Albumname es sagt („… - Single“), sonst wenn alle Titel derselbe Song sind (ohne Zusätze in Klammern, nach „ - “ oder „feat.“), etwa ein Titel oder mehrere Versionen. Deine Wahl im Album-Menü geht vor.
_Avoid_: Einzeltitel

**Künstler**:
Wer einen Titel singt oder spielt, aus dem Künstler-Tag; ohne Tag „Unbekannt“. Der **Albumkünstler** steht für das ganze Album; unter ihm erscheint ein Album in der Bibliothek, ohne ihn unter dem Künstler.
_Avoid_: Interpret, Artist

**Gemeinschaftsalbum**:
Ein Album mehrerer Albumkünstler („A & B“, „A; B“); es erscheint unter jedem von ihnen, der zusammengesetzte Name ist kein eigener Künstler. `;` trennt immer. `, `, ` & `, ` feat. `, ` ft. `, ` featuring `, ` x ` und ` / ` (nur mit Leerzeichen, Groß- und Kleinschreibung egal) trennen nur, wenn einer der Teile selbst Albumkünstler ist oder Teil nach `;` eines Albumkünstlers; sonst gilt der Name als ein Künstler (Bandname wie „Angus & Julia Stone“). Hat ein Bandmitglied ein eigenes Album, zerfällt auch der Bandname.
_Avoid_: Kollaboration, Feature-Album

**Playlist**:
Eine Folge von Titeln in der App, selbst angelegt, einmalig aus einer `.m3u`-Datei importiert oder automatisch aus der Bewertung gebildet.
_Avoid_: Wiedergabeliste, Mix

**Folge**:
Die Titel, die nacheinander laufen, etwa ein Album oder alle Titel einer Liste ab dem gewählten; bei
Shuffle gemischt.
_Avoid_: Kontext, Wiedergabeliste

**Als Nächstes**:
Die Warteschlange: von Hand angehängte Titel (Wischen nach rechts), die nach dem laufenden Titel und
vor dem Rest der Folge spielen. Sie lässt sich umsortieren und leeren; ein gespielter Titel fällt heraus.
_Avoid_: Queue, Up Next

**Shuffle**:
Die Folge läuft gemischt, jeder Titel einmal; der laufende Titel bleibt beim Einschalten, wo er ist.
_Avoid_: Zufallsmodus

**Wiederholen**:
Aus, alle (nach dem letzten Titel der Folge wieder der erste) oder einer (der laufende Titel von vorn).
_Avoid_: Repeat, Schleife

**Überblenden**:
Beim Weiterspielen klingt der laufende Titel in seinen letzten Sekunden aus, während der nächste lauter
wird; bei „Weiter“ oder „Zurück“ von Hand höchstens 2 s. Die Dauer (0–12 s, 0 = aus) steht in den
Einstellungen. Nie zwischen direkt aufeinanderfolgenden Titeln desselben Albums (dort bleibt es
lückenlos) und nie bei Hörbüchern.
_Avoid_: Crossfade, Fade

**Bewertung**:
„Gefällt mir“ oder „Gefällt mir nicht“ für einen Titel; ohne Bewertung ist ein Titel neutral. Ein Titel
mit „Gefällt mir nicht“ ist **abgelehnt**: Die Folge überspringt ihn bei Shuffle, beim Weiterspielen und
bei Weiter/Zurück; gezielt gewählt oder unter „Als Nächstes“ spielt er.
_Avoid_: Like, Rating, Sterne

**Erscheinungsbild**:
Hell oder Dunkel: wie das iPhone (System) oder in den Einstellungen fest gewählt.
_Avoid_: Theme, Modus (das ist Musik oder Hörbücher)

**Akzentfarbe**:
Die Farbe für Knöpfe, Balken und alles Hervorgehobene: einer der sechs Vorschläge (Orange, Blau, Grün,
Violett, Rot, Schwarz) oder eine eigene aus dem Farbwähler des Systems. Schwarz erscheint im Dunkeln hell.
_Avoid_: Tint, Themenfarbe
