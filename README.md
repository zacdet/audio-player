# Lauscher

App für Musik und Hörbücher, für iPhone und [Android](#android), später auch für den Mac.
Begriffe: [GLOSSARY.md](GLOSSARY.md).

## Entscheidungen (Stand 2026-12-09)

- **Eine App, zwei Modi:** gemeinsamer Kern (Dateien einlesen, Tags, Wiedergabe, Sperrbildschirm- und
  Kopfhörersteuerung, Hintergrundwiedergabe), darüber die Modi **Musik** und **Hörbücher** mit eigener
  Ansicht und eigenen Wiedergabe-Regeln. Immer ist genau ein Modus aktiv, und auch die Suche findet nur
  Inhalte dieses Modus.
- **Umschalter:** Der Titel oben („Musik ⌄“) schaltet den Modus um (Mockup-Variante C), weil selten
  gewechselt wird. Die App öffnet sich im zuletzt benutzten Modus.
- **Wiedergabe:** Es läuft nie Musik und Hörbuch gleichzeitig.
- **Dateien:** Jeder Modus hat einen Quellordner (`Musik/`, `Hörbücher/`) am Speicherort, sichtbar in
  der Dateien-App und im Finder. Dazu kommt der Import über „Teilen“ und den Dateiauswahl-Dialog.
  Der Quellordner entscheidet, ob etwas Musik oder Hörbuch ist.
- **Speicherort:** Standard ist der Ordner der App; er verschwindet mit ihr. In den Einstellungen lässt sich
  freiwillig ein eigener Ordner unter „Auf meinem iPhone“ wählen: Lauscher legt darin `Musik/` und `Hörbücher/`
  an und spielt direkt von dort, und die Dateien bleiben auch nach dem Löschen der App. Nach einer
  Neuinstallation wählt man ihn einmal neu. Ist er nicht erreichbar, erscheint ein Hinweis statt einer leeren
  Bibliothek, und nichts wird vergessen. Ordner in iCloud Drive, bei anderen Anbietern, auf Sticks und der
  Ordner der App selbst werden abgelehnt. Beim Wechsel hält die Wiedergabe an.
- **Umzug:** Nach dem Wechsel bietet Lauscher an, die vorhandenen Dateien mitzunehmen; später geht das in den
  Einstellungen. Jede Datei wird kopiert, die Kopie geprüft und erst dann das Original gelöscht. Nach einem
  Abbruch geht es beim nächsten Mal weiter. Überschrieben wird nichts: Gibt es am neuen Ort eine andere Datei
  desselben Namens, bekommt die verschobene eine Nummer; hinge ihr Fortschritt am Dateinamen (keine Tags),
  bleibt sie liegen und wird genannt.
- **Apple Music:** nicht in Version 1. Später als eigene Quelle nur für Musik, abgespielt an Ort und
  Stelle (nur lokale Titel ohne DRM; Abo- und Cloud-Titel gehen technisch nicht).
- **Formate:** was iOS selbst abspielt (MP3, AAC/M4A, M4B, ALAC, FLAC, WAV, AIFF). Andere Dateien
  erscheinen als „nicht abspielbar“. Android spielt zusätzlich OGG und Opus, aber kein AIFF; ALAC nur, wenn
  das Handy es kann.
- **Plattform:** zuerst iPhone, SwiftUI. Der Kern bleibt plattformneutral, damit eine Mac-App folgen kann.
- **iCloud-Sicherung:** Nur Fortschritt, Lesezeichen, Bewertungen, Playlists, Korrekturen und Einstellungen
  liegen zusätzlich in der privaten iCloud-Datenbank, wenige Kilobyte (siehe unten). Die Audiodateien
  bleiben lokal auf jedem Gerät. Ein Buch gilt auf zwei Geräten als dasselbe, wenn der Originalname
  (normalisiert) gleich ist und die Gesamtlänge höchstens 1 Minute abweicht.
- **Verteilung:** bezahlter Apple-Developer-Account, Installation über Xcode bzw. TestFlight für dich und
  einzelne Freunde. Kein App Store, solange es nicht ausdrücklich ansteht.
- **Buch = eine Datei:** Jede Audiodatei in `Hörbücher/` ist ein Buch, M4B mit Kapitelmarken ist der
  Normalfall. Bücher aus vielen Dateien werden vorher in M4B umgewandelt. Buchangaben kommen aus den Tags
  (Album bzw. Titel, Autor, Sprecher `©nrt` bzw. `NARRATOR`, Cover, `SERIES`, `PART`); keine Hilfsdateien. Der Player
  zeigt den Sprecher als „gelesen von …“ unter dem Titel, die Suche findet Bücher auch über ihn.
- **Moduswechsel pausiert nichts.** Der Mini-Player zeigt immer, was gerade läuft, auch aus dem anderen
  Modus; läuft nichts, das zuletzt Gespielte des aktuellen Modus. Play im neuen Modus pausiert das andere.
- **CarPlay:** zwei Tabs (Hörbücher, Musik), der zuletzt benutzte Modus vorn. Hörbücher mit
  „Weiterhören“ oben, darunter Serien und Bücher; Musik mit Playlists, Alben, zuletzt gespielt.
- **Serien:** Ein Unterordner in `Hörbücher/` mit Büchern ist eine Serie, benannt nach dem Ordner, in dem
  die Dateien direkt liegen. Reihenfolge: zuerst die Bände in deiner Reihenfolge aus der App, dahinter
  `PART`-Tag, sonst Nummer am Anfang des Dateinamens, sonst natürliche Sortierung. Vorrang: Korrektur in
  der App (Serie zuordnen, aus Serie nehmen, umsortieren), dann `SERIES`-Tag, dann Ordner.
- **Musik:** geordnet nur nach Tags (Album, Albumkünstler, Künstler, Titelnummer, eingebettetes Cover).
  Gemeinschaftsalben („Tom MacDonald & Adam Calhoun“, „Serj Tankian; Serart“) stehen bei jedem
  Beteiligten; Bandnamen mit „&“ bleiben ganz, solange keiner der Teile ein eigenes Album hat.
  Ohne Tags: Dateiname als Titel, Künstler „Unbekannt“, Ordnername als Album. Playlists werden in der App
  angelegt. Eine `.m3u`-Datei lässt sich einmalig als Playlist importieren: Die App sucht die Titel in der
  vorhandenen Bibliothek (relativer Pfad, sonst Dateiname) und kopiert dabei keine Audiodateien; danach
  ist es eine normale App-Playlist, die `.m3u` wird nicht weiter beachtet.
- **Bewertung:** Jeder Titel kann „Gefällt mir“ oder „Gefällt mir nicht“ sein (Knöpfe neben dem Titel im
  Player, kleines Symbol rechts in Listen). Dazu gibt es zwei automatische Playlists. „Gefällt mir nicht“
  überspringt den Titel bei Zufallswiedergabe und beim automatischen Weiterspielen; gezielt gewählt spielt er.
- **Version 1, Musik:** Alben, Künstler, Titel, Playlists, Shuffle, Wiederholen, „Als Nächstes“,
  lückenlose Wiedergabe, Überblenden (Crossfade) 0–12 s in den Einstellungen, standardmäßig aus; nicht
  zwischen direkt aufeinanderfolgenden Titeln eines Albums. Nicht: Equalizer, Songtexte, Statistiken.
- **Version 1, Hörbücher:** Tempo 0,5×–3,0× in 0,25-Schritten mit Vorschlägen 1×, 2×, 3×, pro Buch
  gemerkt; Lesezeichen mit optionaler, änderbarer Notiz; Status neu / angefangen / gehört (automatisch, änderbar);
  nach über einer Stunde Pause 10 s zurück. Kein Sleep-Timer in Version 1.
- **Wischgesten (Musik):** In Titellisten fügt Wischen nach links den Titel zu einer Playlist hinzu,
  Wischen nach rechts hängt ihn an „Als Nächstes“ an.
- **Titel aus einer Playlist nehmen:** In einer eigenen Playlist über „Bearbeiten“ und das rote Minus oder
  lange drücken und „Aus Playlist entfernen“. Die Datei bleibt; „Datei löschen“ steht im Menü abgesetzt darunter.
- **Hörbuch-Player:** Der Balken zum Spulen zeigt das aktuelle Kapitel. Darüber zeigt ein schmaler grauer
  Balken den Fortschritt im ganzen Buch, mit Lücken zwischen den Kapiteln, nur als Anzeige. Die Kapitelliste öffnet sich über „Kapitel 12 von 38“.
- **Darstellung:** Hell und Dunkel folgen dem System oder werden in den Einstellungen fest gewählt.
  Die Akzentfarbe ist dort wählbar: sechs Vorschläge und „+“ für eine eigene Farbe aus dem
  Farbwähler des Systems.
- **Löschen:** Bücher (im „…“-Menü), einzelne Titel und ganze Alben (Kontextmenü, Albumansicht) lassen
  sich nach einer Rückfrage löschen. Die Audiodatei verschwindet aus dem Quellordner, mit ihr Fortschritt,
  Tempo, Lesezeichen, Bewertung, Korrekturen und die Einträge in Playlists und „Als Nächstes“; läuft sie
  gerade, hält die Wiedergabe vorher an. Ein Album-Ordner, in dem danach nur Cover-Dateien liegen,
  verschwindet mit; andere leere Ordner bleiben. Ganze Serien und Künstler lassen sich nicht löschen.
- **Cover:** eingebettet, bei Musik sonst `cover.jpg`/`folder.jpg` im Ordner, sonst eine ruhige Farbfläche
  mit dem Titel. Beim Album-Cover hat das Ordnercover Vorrang: Eine Kompilation zeigt so ein gemeinsames
  Bild, und jeder Titel behält im Player sein eigenes.
- **Playlist-Cover:** Eine eigene Playlist bekommt über „Cover wählen…“ (Kontextmenü, „…“-Menü) ein Bild
  aus der Fotoauswahl. Es wird quadratisch zugeschnitten, auf höchstens 600 × 600 verkleinert und im
  Speicher der App abgelegt, nicht im Quellordner. „Cover entfernen“ zeigt wieder die Farbfläche; mit der
  Playlist verschwindet auch ihr Cover. Playlist-Cover bleiben auf dem Gerät, sie gehören nicht zur iCloud-Sicherung.
- **Korrekturen** (Serie, Umbenennen, Autor, …) liegen in den Bibliotheksdaten der App, die Dateien
  bleiben unverändert. Als Name eines Buchs gilt das Album-Tag der Datei, sonst das Titel-Tag (wenn dort
  nicht der Autor steht), sonst der bereinigte Dateiname. Als Autor gilt der Interpret, sonst der
  Albuminterpret, sonst das Autor-Tag, sonst der Komponist. Dateien ohne Tags werden am Namen erkannt:
  „Autor - Titel“ und „Titel Hörbuch Autor“; YouTube-IDs und Zusätze wie „(Hörbuch)“ oder „(128 kbps)“
  fallen weg.
  Umbenennen und „Autor ändern…“ liegen im „…“-Menü eines Buchs, nicht offen sichtbar.
- **CarPlay** muss funktionieren. Dafür braucht es das Entitlement `com.apple.developer.carplay-audio`,
  das bei Apple beantragt wird.
- **Design:** schlicht und aufgeräumt, angelehnt an BookPlayer und Spotify. Mockup:
  <https://claude.ai/artifact/2Hh78Y1XnoPFP74nUMWU6G>

## Unterschiede Musik / Hörbuch

| | Musik | Hörbuch |
| --- | --- | --- |
| Einheit | Titel, Album, Künstler | Buch mit Kapiteln, optional in einer Serie |
| Position | beginnt meist von vorn | wird pro Buch gemerkt |
| Springen | nächster Titel | ±15/30 s, Kapitel vor/zurück |
| Tempo | 1,0× | 0,5–3,0× in 0,25-Schritten, ohne Tonhöhenänderung |
| Extras | Shuffle, Playlists, lückenlose Wiedergabe | Lesezeichen, Fortschritt, „Weiterhören“ |

## Offene Fragen

- Name der App

## Entwickeln

- `bash pruefe.sh`: Tests des Kern-Pakets (`swift test`) und Build der App für den iOS-Simulator.
- Xcode-Projekt: Quelle ist `project.yml`; nach Änderungen `xcodegen generate`. Das erzeugte
  `AudioPlayer.xcodeproj` liegt im Repo, damit Xcode allein reicht.
- Test-Fixtures: `bash scripts/fixtures/erzeuge.sh` (braucht ffmpeg und python3) schreibt kleine
  stille Audiodateien nach `Kern/Tests/KernTests/Fixtures/Quellordner/`.

- `pruefe.sh` prüft nur Swift. Die Android-App (`Android/`) baut und testet GitHub bei jedem PR.

Tickets: GitHub Issues in `zacdet/audio-player`.

## Aufs iPhone (ohne bezahlten Developer-Account)

Mit dem kostenlosen Apple-Konto gilt das Profil der App nur 7 Tage. `scripts/aufspielen/einrichten.sh`
richtet einen launchd-Job ein, der täglich um 3 Uhr prüft, ob das Profil in höchstens 2 Tagen abläuft,
und dann `origin/main` neu signiert und per WLAN aufs iPhone spielt (Log:
`~/Library/Logs/lauscher-aufspielen.log`, Fehler als Mitteilung). Skript und ein eigener Klon liegen
unter `~/Library/Application Support/lauscher/`, weil launchd-Jobs nicht in `~/Documents` lesen dürfen;
nach Änderungen an `aufspielen.sh` das Einrichten wiederholen. Sofort neu aufspielen:
`bash scripts/aufspielen/aufspielen.sh --jetzt`. Abschalten: `einrichten.sh --entfernen`.

## TestFlight (für Freunde)

`bash scripts/testflight/hochladen.sh` baut `origin/main` als Release, signiert die App und lädt sie zu
App Store Connect hoch. Die Buildnummer entsteht aus Datum und Uhrzeit, im Repo ändert sich nichts. Mit
`--pruefen` baut und prüft das Skript nur, ohne Account und ohne Upload. Log:
`~/Library/Logs/lauscher-testflight.log`.

Einmalig vorher:

1. Xcode → Einstellungen → Accounts: Apple Account mit der bezahlten Mitgliedschaft anmelden. Steht
   dort weiter „(Personal Team)“, obwohl die Mitgliedschaft auf
   [developer.apple.com/account](https://developer.apple.com/account) aktiv ist, das Skript mit der
   Team-ID von dort starten: `TESTFLIGHT_TEAM=<Team-ID> bash scripts/testflight/hochladen.sh`.
2. iPhone anschließen und die App einmal aus Xcode mit diesem Team starten. Das registriert das Gerät,
   ohne das Xcode kein Entwicklungsprofil anlegt.
3. [App Store Connect](https://appstoreconnect.apple.com): offene Verträge annehmen, dann unter „Apps“
   eine neue App anlegen (iOS, Bundle-ID `io.github.zacdet.audioplayer`). Der Name muss im ganzen
   App Store frei sein.
4. Nach dem ersten Upload unter „TestFlight“ eine externe Gruppe anlegen, die Testangaben ausfüllen, den
   Build hinzufügen und den öffentlichen Link einschalten. Den ersten Build prüft Apple.
5. Vor dem ersten Build mit iCloud-Sicherung (ab 1.1): die Schritte unter „iCloud-Sicherung“.

Danach bei jedem Update: Skript starten, dann den neuen Build in App Store Connect der Gruppe hinzufügen.
Ein Build läuft nach 90 Tagen ab, spätestens dann braucht es einen neuen.

Auf dem eigenen iPhone nicht beides mischen: Der tägliche Job aus dem Abschnitt oben signiert mit dem
kostenlosen Team. Vor der Installation über TestFlight den Job mit `einrichten.sh --entfernen` abschalten
und Musik und Hörbücher sichern. Verweigert iOS die Installation über die vorhandene App, muss sie vorher
gelöscht werden, und dabei gehen auch Fortschritt und Playlists verloren.

## Android

Eigene App in Kotlin unter `Android/`, mit denselben Funktionen wie auf dem iPhone, für Handys ab Android 10.
`Android/kern` ist die Übertragung von `Kern/` nach Kotlin samt Tests, `Android/app` die Oberfläche. Ändert
sich das Verhalten in einem der beiden Kerne, gehört die Änderung auch in den anderen.

**Herunterladen:** Die fertige APK hängt am neuesten
[Release](https://github.com/zacdet/audio-player/releases), die Schritte stehen dort. Ein Update wird einfach
darüber installiert, Bibliothek und Fortschritt bleiben.

**Anders als auf dem iPhone:**

- Beim ersten Start wählst du einen Ordner auf dem Handy; darin legt die App `Musik/` und `Hörbücher/` an.
- Kein Umzug: Wählst du später einen anderen Ordner, bleiben die Dateien im alten liegen.
- Kein CarPlay und kein Android Auto.
- Nach einem Anruf oder wenn eine andere App spielt, bleibt die Wiedergabe angehalten.

**Neue Version veröffentlichen:** `git tag android-v1.2.3 origin/main` und den Tag pushen. GitHub baut die APK,
signiert sie und legt das Release an. Der Signaturschlüssel liegt als GitHub-Secret im Repo und als Sicherung
unter `~/Library/Application Support/lauscher/android/`. Geht er verloren, lassen sich installierte Apps nicht
mehr aktualisieren.

**Prüfungen auf GitHub** (`.github/workflows/android.yml`): Tests des Kerns, Build mit Lint und ein Rundgang, der
die App im Emulator mit einer erfundenen Bibliothek bedient. Die Bilder davon hängen als `rundgang` am Lauf.

## Lizenz

[GNU General Public License, Version 3](LICENSE) (GPL-3.0). Du darfst Lauscher nutzen, ändern und weitergeben.
Gibst du eine geänderte Fassung weiter, gehört ihr Quelltext unter derselben Lizenz dazu.

## iCloud-Sicherung

Bibliotheksdaten (Fortschritt, Lesezeichen, Bewertungen, Sterne, Playlists, Korrekturen, Einstellungen)
liegen zusätzlich in der privaten iCloud-Datenbank des Menschen (ADR 0002). Audiodateien, Einlesestand,
Speicherort, Playlist-Cover und die Einstellung „Linkshänder“ bleiben auf dem Gerät.

- **Schalter:** `ICLOUD_SICHERUNG` in `project.yml`, an nur im Release-Build. Der Debug-Build (Xcode,
  Simulator, `scripts/aufspielen/`) hat keine iCloud-Berechtigung und sichert nichts; nur
  `scripts/icloud/schema.sh` schaltet sie für seine Hilfs-App ein.
- **Im Simulator ansehen:** mit `-configuration Release` bauen. Ohne Anmeldung im Simulator arbeitet die
  App nur lokal.

Einmalig vor dem ersten Upload mit Sicherung, danach nach jeder Änderung am Datenmodell. Das macht ein
Mensch, denn Container und Schema der Produktion lassen sich nicht mehr löschen:

1. iPhone anschließen und entsperren, dann `bash scripts/icloud/schema.sh <iPhone> <Team-ID>`. Das legt das
   Schema in der Entwicklungsumgebung an. Beim ersten Mal meldet der Bau „doesn't match … icloud-container-identifiers“,
   weil Xcode den Container nicht selbst anlegt: dann unter Identifiers den Container
   `iCloud.io.github.zacdet.audioplayer` anlegen (Apple setzt „iCloud.“ selbst davor), ihn der App-ID
   `io.github.zacdet.audioplayer.schema` zuordnen und das Skript erneut starten.
2. [CloudKit Console](https://icloud.developer.apple.com) → Container → „Schema“, „Record Types“: Es gibt
   acht Typen, die mit `CD_Gespeichert…` beginnen, bei `CD_GespeicherteBuchdaten` mit dem Feld
   `CD_geaendert`.
3. Dort „Deploy Schema Changes…“ → Production. **Nicht umkehrbar:** Typen und Felder lassen sich in der
   Produktion danach nur noch ergänzen, nie umbenennen oder löschen.
4. [Identifiers](https://developer.apple.com/account/resources/identifiers/list) →
   `io.github.zacdet.audioplayer`: „iCloud“ (mit CloudKit und dem Container) und „Push Notifications“
   einschalten.
5. Hochladen mit `scripts/testflight/hochladen.sh`. Es bricht ab, wenn der Signatur eine Berechtigung fehlt.
