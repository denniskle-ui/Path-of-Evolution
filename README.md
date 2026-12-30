# Path of Evolution

Fantasy-Autobattler-RPG (Pixel-Art im FFTA-Stil) mit Klassenwechsel, Skill-Lernen über Items, Skill-Fusion, Vererbung und Missionen.
Engine: **Godot 4.8** (2D, Renderer „Compatibility“), Ziele: **[Web](https://denniskle-ui.github.io/Path-of-Evolution/)** (GitHub Pages) und **Android**.

**[Bild-Prompts öffnen](https://denniskle-ui.github.io/Path-of-Evolution/prompts/)** · Aktuelle Bilder ansehen, offene Varianten finden und Prompts kopieren.

## Projekt öffnen

1. [Godot 4.8](https://godotengine.org/download) installieren (Standard-Version, nicht .NET).
2. In Godot „Importieren“ → `project.godot` aus diesem Ordner wählen.
3. F5 startet den Prototyp (Tabs Team / Jagd / Hilfe).

## Prototyp Stufe 1: was drin ist

- 3 Charaktere (Aron, Edrin, Fenn), 3 Klassen (Krieger, Magier, Bogenschütze), freier Klassenwechsel
- Skills lernen über Waffen: nutzbar solange ausgerüstet, nach X Einsätzen dauerhaft gelernt; Skillstufen steigen durch Einsatz
- Passive Präzision lernt man über kritische Treffer mit dem Krummen Bogen
- Fusion: Hieb + Feuerball → Feuerhieb (Krieger), Starker Schuss + Feuerball → Feuerschuss (Bogenschütze); Grund-Skills merken sich ihre Stufe
- Autobattle auf 10×7-Kachelfeld, Grundskill ohne Abklingzeit + 5 aktive Slots, je mit Bedingung + Zielwahl, Abklingzeiten, kein Mana, kein Friendly Fire
- Stats = Grundwert(Charakterstufe) × Affinität × Klassen-Skalierung (+ Klassenstufen-Bonus) + Waffe
- Handwerk in der Stadt: Ausrüstung in 4 Qualitätsstufen aufwerten, Edelsteine einsetzen, Geräte, Tränke und Begleiter für die Jagd, Monsterbuch (`src/core/inventory/item_forge.gd`, `data/interiors/`, `balance.json` „forge“)
- Nebenquests: Leute in der Stadt vergeben 8 Aufträge, die Handwerksklassen und ihre Häuser öffnen (`data/quests/`, Tab Aufträge)
- Team-Ansicht: Charaktere mit Ausrüstung am Körperumriss, bis zu 3 Sets, mehrere Teams mit 3 Plätzen; auch unterwegs offen, Änderungen gelten nach der Rückkehr (`src/presentation/team/`)
- Stadt als Startseite: ziehen und zoomen, Bewohner, Tag und Abend nach Uhrzeit, gelbe Icons und Ortsliste öffnen Team, Inventar und Jagd (Daten in `data/town/`, Bilder in `assets/town/`)
- 4 Gebiete (Grünwald, Steinhügel, Strand, Vulkan), 13 Monster mit Element und Beute (Krähe und Fledermaus fliegen über Einheiten hinweg), Spielstand wird automatisch gespeichert

## Zahlen ändern ohne Code

Alle Werte liegen in `data/` (Details: [data/README.md](data/README.md)). Datei auf GitHub öffnen → Stift-Symbol → Zahl ändern → „Commit changes“.
Nach dem Merge auf `main` testet die Pipeline das Spiel und veröffentlicht die neue Web-Version automatisch auf GitHub Pages.

Tests lokal: `godot --headless --path . -s res://tests/run_tests.gd`

## Ordnerstruktur

```
data/                 Spielinhalte als JSON (Klassen, Skills, Fusionen, Items, Monster, Gebiete, ...)
data/balance.json     alle Stellschrauben (Formeln, Kurven, Elemente, Start-Inventar)
src/core/data/        DataRegistry: lädt data/ (Autoload)
src/core/character/   CharacterData: Zustand eines Charakters
src/core/stats/       StatCalculator: alle Formeln an einer Stelle
src/core/learning/    LearningSystem: Skill-XP, Lernen, Fusion
src/core/combat/      CombatSimulator, BattleRules (Bedingungen/Ziele), CombatantFactory, BattleLog
src/presentation/     Szenen und UI (spielt BattleLogs nur ab)
src/meta/             GameState, Missionen, Weltkarte, Speichern
assets/               Sprites, Tilesets, Fonts, Audio
tests/                Headless-Tests für CI
web/                  optionaler Server-Code für das Prompt-Tool und zugehörige Tests
```

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

Offene Aufgaben und wer woran arbeitet: [docs/AUFGABEN.md](docs/AUFGABEN.md)

## Build & Deployment (GitHub Actions)

Workflow `.github/workflows/build.yml` läuft bei jedem Push auf `main`, jedem Pull Request und manuell:

| Job | Ergebnis |
|---|---|
| Headless tests | prüft Daten-Verweise, Determinismus der Kampfsimulation, Formeln und das Prompt-Tool |
| Web export | erstellt und prüft Spiel, Bild-Prompts und das ZIP für Claude. Nur bei einem Push auf `main` lädt der Job den Build für Pages hoch. |
| Deploy to GitHub Pages | veröffentlicht Spiel und Bild-Prompts zusammen nach einem erfolgreichen Build auf `main`. Pull Requests und manuelle Läufe ändern die Website nicht. |
| Android export | Debug-APK (auf dem Handy installierbar), Release-APK sobald ein Keystore hinterlegt ist. Bei `main` liegt der neueste Build im Release `latest-apk`, ältere werden ersetzt; Pull Requests prüfen nur den Export |

Das neueste APK liegt unter [Releases, latest-apk](https://github.com/denniskle-ui/Path-of-Evolution/releases/tag/latest-apk).

### Einmalige manuelle Schritte

**1. GitHub Pages einrichten**

Im öffentlichen Repository unter *Settings → Pages → Build and deployment → Source* die Option **GitHub Actions** wählen. Der Workflow ist bereits enthalten und benötigt für Pages keine zusätzlichen Secrets.
Nach dem nächsten Push auf `main` zeigt die Umgebung `github-pages` den Link zum [Spiel](https://denniskle-ui.github.io/Path-of-Evolution/).

Pages liefert nur den Inhalt von `build/web/` aus. Im Godot-Exportprofil „Web“ bleibt die Thread-Unterstützung ausgeschaltet, damit der Browser das Spiel ohne spezielle HTTP-Header starten kann.

**2. Android-Release-Keystore (erst nötig für Play Store / signierte Releases)**
Debug-APKs funktionieren ohne diesen Schritt.
```
keytool -genkeypair -v -keystore release.keystore -alias pathofevolution -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.keystore   # Ausgabe kopieren
```
Secrets anlegen: `ANDROID_KEYSTORE_BASE64` (die base64-Ausgabe), `ANDROID_KEYSTORE_ALIAS` (`pathofevolution`), `ANDROID_KEYSTORE_PASSWORD`.
Den Keystore sicher aufbewahren und **nie** ins Repo legen. Geht er verloren, kann die App im Play Store nicht mehr aktualisiert werden.

### Optionales Prompt-Tool

**Im Alltag reicht ein Lesezeichen für [Bild-Prompts](https://denniskle-ui.github.io/Path-of-Evolution/prompts/).** Nach einem Merge aktualisiert GitHub die Seite zusammen mit dem Spiel. Unter dem Titel steht der Zeitpunkt des Builds. Die öffentliche Seite zeigt die Bilder aus dem Repository. Eigene Uploads, Notizen und selbst angelegte Monster bleiben in Claude.

**Einmalig für das bestehende Claude-Artefakt**

1. In der Webversion „Mit eigenen Bildern in Claude arbeiten“ aufklappen.
2. „Nachricht für Claude kopieren“ antippen und die Nachricht im bisherigen Chat von Bild-Prompts senden.
3. Nach dem Update das Artefakt öffnen und prüfen, ob die bisherigen Uploads noch da sind.

Beim Öffnen lädt das aktualisierte Artefakt neue Prompts, Status und Referenzbilder, sofern Claude den Zugriff auf die Projektseite erlaubt. Bei fehlender Verbindung zeigt es die mitgelieferte Version und einen Link zur Webversion. Änderungen an der Oberfläche im Artefakt brauchen ein erneutes Update. Das [ZIP](https://denniskle-ui.github.io/Path-of-Evolution/prompts/bild-prompts.zip) enthält auch eine Offline-Kopie.

**Für die Entwicklung** baut `python3 tools/prompt_tool.py --pages build/web/prompts` die öffentliche Seite mit Katalog und ZIP. `python3 tools/prompt_tool.py build/prompt-tool` baut eine lokale Kopie ohne Abgleich. Siehe [Checkliste für Figuren](AGENTS.md#wenn-du-figuren-oder-animationen-änderst).

Die Variante mit „Generieren“ benötigt einen eigenen Node.js-Server. `python3 tools/prompt_tool.py --site <ordner>` erzeugt dafür die Seite `prompts/index.html` und den Handler `api/prompt-tool.mjs` für `POST /api/prompt-tool`. Nur die Seite statisch ausliefern und `api/_data/` auf dem Server geschützt halten. `GEMINI_API_KEY` (Google AI Studio, kostenpflichtig) und `PROMPT_TOOL_PASSWORD` (mindestens 12 Zeichen) ausschließlich als Umgebungsvariablen auf dem Server setzen.

Tests ohne echten Gemini-Aufruf: `node --test web/tests/*.test.mjs`

## Godot-Version aktualisieren

`GODOT_VERSION` in `.github/workflows/build.yml` und `config/features` in `project.godot` anpassen.
