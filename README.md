# Path of Evolution

Fantasy-Autobattler-RPG (Pixel-Art im FFTA-Stil) mit Klassenwechsel, Skill-Lernen über Items, Skill-Fusion, Vererbung und Missionen.
Engine: **Godot 4.8** (2D, Renderer „Compatibility“), Ziele: **Web** (Vercel) und **Android**.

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
Nach dem Merge auf `main` baut die Pipeline automatisch die Web-Version neu.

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
web/                  Vercel-Konfiguration, abgeschaltete Gemini-Funktion des Prompt-Tools
```

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## Build & Deployment (GitHub Actions)

Der Workflow [Build & Deploy](.github/workflows/build.yml) läuft bei jedem Push auf `main`, bei Pull Requests und auf manuellen Aufruf. Pull Requests und Pushes bauen das Spiel ohne Vercel-Zugriff. Beiträge brauchen daher keinen eigenen Vercel-Zugang.

| Job | Ergebnis |
|---|---|
| Headless tests | prüft Daten-Verweise, Determinismus der Kampfsimulation, Formeln |
| Web export | Baut die HTML5-Version und prüft die WebAssembly-Datei. Nur ein ausdrücklich angeforderter manueller Lauf veröffentlicht das Spiel auf Vercel. |
| Android export | Debug-APK (auf dem Handy installierbar), Release-APK sobald ein Keystore hinterlegt ist. Bei `main` liegt der neueste Build im Release `latest-apk`, ältere werden ersetzt; Pull Requests prüfen nur den Export |

Das neueste APK liegt unter [Releases, latest-apk](https://github.com/denniskle-ui/Path-of-Evolution/releases/tag/latest-apk).

### Webversion veröffentlichen

1. Als Inhaber des Repos auf GitHub **Actions → Build & Deploy → Run workflow** öffnen.
2. Den Branch `main` wählen und **Deploy to Vercel production** aktivieren. Das Häkchen ist standardmäßig aus.
3. **Run workflow** starten. Nach den Tests und dem Web-Export steht die Produktions-URL in der Zusammenfassung. Dieser Lauf lässt das Android-Release unverändert.

Bei privaten Repos prüft [Vercel Hobby](https://vercel.com/docs/git#using-hobby-teams) auch den Autor des zu veröffentlichenden Commits. Dafür muss der Inhaber des Vercel-Teams den Commit mit seinem verknüpften GitHub-Konto erstellt haben. Bei Beiträgen anderer kann der Inhaber den Pull Request mit **Create a merge commit** zusammenführen und anschließend diesen Merge-Commit veröffentlichen.

### Einmalige manuelle Schritte

**1. Vercel-Token (nur für die manuelle Veröffentlichung)**
1. Auf <https://vercel.com/account/settings/tokens> einen Token erstellen (Scope: dein Team „denniskahlmeyer-9959's projects“).
2. Im Repo unter *Settings → Secrets and variables → Actions → New repository secret* anlegen: Name `VERCEL_TOKEN`, Wert = Token.
3. Bei der ersten Veröffentlichung legt der Workflow das Vercel-Projekt `path-of-evolution` bei Bedarf an. Fehlt der Token, schlägt nur die angeforderte Veröffentlichung fehl.

Die `vercel.json` im Hauptordner schaltet nur Vercels eigenes Git-Deployment ab. Es würde bei jedem Push zusätzlich das rohe Repo hochladen und Speicher verbrauchen. Das Spiel kommt allein aus dem Workflow.

**2. Android-Release-Keystore (erst nötig für Play Store / signierte Releases)**
Debug-APKs funktionieren ohne diesen Schritt.
```
keytool -genkeypair -v -keystore release.keystore -alias pathofevolution -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.keystore   # Ausgabe kopieren
```
Secrets anlegen: `ANDROID_KEYSTORE_BASE64` (die base64-Ausgabe), `ANDROID_KEYSTORE_ALIAS` (`pathofevolution`), `ANDROID_KEYSTORE_PASSWORD`.
Den Keystore sicher aufbewahren und **nie** ins Repo legen. Geht er verloren, kann die App im Play Store nicht mehr aktualisiert werden.

**3. Gemini für das Prompt-Tool (aus, optional)**
In Gebrauch ist das Prompt-Tool zum Kopieren mit Referenzbildern zum Herunterladen (Claude-Artifact, gebaut mit `python3 tools/prompt_tool.py <ordner>`).
Die Variante mit „Generieren“ ist fertig, wird aber nicht ausgeliefert. Zum Einschalten:
1. In Vercel (*Settings → Environment Variables*, Production) `GEMINI_API_KEY` (Google AI Studio, kostenpflichtig) und `PROMPT_TOOL_PASSWORD` (mindestens 12 Zeichen) anlegen. Beides nie ins Repo.
2. In GitHub die Repository-Variable `PROMPT_TOOL_GEMINI` auf `on` setzen und neu deployen. Die Seite liegt dann unter `/prompts/`.

Tests ohne echten Gemini-Aufruf: `node --test web/tests/*.test.mjs`

## Godot-Version aktualisieren

`GODOT_VERSION` in `.github/workflows/build.yml` und `config/features` in `project.godot` anpassen.
