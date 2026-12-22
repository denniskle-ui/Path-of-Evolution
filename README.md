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
- Autobattle auf 10×7-Kachelfeld, 5 aktive Slots mit Bedingung + Zielwahl, Abklingzeiten, kein Mana, kein Friendly Fire
- Stats = Grundwert(Charakterstufe) × Affinität × Klassen-Skalierung (+ Klassenstufen-Bonus) + Waffe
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
web/                  Vercel-Konfiguration und Funktion des Prompt-Tools
```

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## Build & Deployment (GitHub Actions)

Workflow `.github/workflows/build.yml` läuft bei jedem Push auf `main`, jedem Pull Request und manuell:

| Job | Ergebnis |
|---|---|
| Headless tests | prüft Daten-Verweise, Determinismus der Kampfsimulation, Formeln |
| Web export | HTML5-Build als Artefakt `web` |
| Deploy to Vercel | `main` → Produktion, Pull Requests → Vorschau-URL (in der Job-Zusammenfassung) |
| Android export | Debug-APK als Artefakt `android` (auf dem Handy installierbar), Release-APK sobald ein Keystore hinterlegt ist |

Artefakte findest du im Actions-Tab beim jeweiligen Lauf unter „Artifacts“.

### Einmalige manuelle Schritte

**1. Vercel-Token (für automatisches Deployment)**
1. Auf <https://vercel.com/account/settings/tokens> einen Token erstellen (Scope: dein Team „denniskahlmeyer-9959's projects“).
2. Im Repo unter *Settings → Secrets and variables → Actions → New repository secret* anlegen: Name `VERCEL_TOKEN`, Wert = Token.
3. Fertig. Der Workflow legt das Vercel-Projekt `path-of-evolution` beim ersten Lauf selbst an. Ohne Token wird der Deploy-Schritt einfach übersprungen.

**2. Android-Release-Keystore (erst nötig für Play Store / signierte Releases)**
Debug-APKs funktionieren ohne diesen Schritt.
```
keytool -genkeypair -v -keystore release.keystore -alias pathofevolution -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.keystore   # Ausgabe kopieren
```
Secrets anlegen: `ANDROID_KEYSTORE_BASE64` (die base64-Ausgabe), `ANDROID_KEYSTORE_ALIAS` (`pathofevolution`), `ANDROID_KEYSTORE_PASSWORD`.
Den Keystore sicher aufbewahren und **nie** ins Repo legen. Geht er verloren, kann die App im Play Store nicht mehr aktualisiert werden.

**3. Gemini für das Prompt-Tool (`/prompts/`)**
Die Seite <https://path-of-evolution.vercel.app/prompts/> schickt Bild-Prompts samt Referenzbildern an Gemini (Nano Banana 3, kostenpflichtig pro Bild).
In Vercel unter *Project → Settings → Environment Variables* für **Production** anlegen, danach neu deployen:
- `GEMINI_API_KEY`: Schlüssel aus Google AI Studio (Projekt mit Guthaben)
- `PROMPT_TOOL_PASSWORD`: eigenes Passwort mit mindestens 12 Zeichen. Die Spielseite ist öffentlich, das Passwort schützt das Guthaben.

Beides gehört nie ins Repo. Funktion: `web/api/prompt-tool.mjs`, Seite: `tools/prompt_tool_template.html`, Prompts und Referenzen: `tools/prompt_library.json`.
Tests ohne echten Gemini-Aufruf: `node --test web/tests/*.test.mjs`

## Godot-Version aktualisieren

`GODOT_VERSION` in `.github/workflows/build.yml` und `config/features` in `project.godot` anpassen.
