# Spieldaten

Alle Inhalte (Klassen, Skills, Fusionen, Items, Traits, Inherent-Effekte) liegen hier als JSON.
Jeder Ordner ist eine Kategorie; jede `.json`-Datei darin enthält ein Array von Einträgen mit eindeutiger `id`.
Neue Inhalte = neue Einträge oder neue Dateien, **kein Code nötig**. `DataRegistry` lädt alles beim Start.

| Ordner | Inhalt |
|---|---|
| `classes/` | Klassen inkl. Stat-Skalierung, Waffentypen, Slots |
| `skills/` | Basis-Skills (aktiv/passiv), Skalierung, Reichweite, Fläche |
| `fusions/` | Fusionsrezepte (2 Skills → klassengebundener Fusions-Skill) |
| `items/` | Ausrüstung; `teaches` = Skills, die man darüber lernt |
| `traits/` | Persönlichkeits-Traits (1 pro Charakter) |
| `inherent/` | Inherent-Effekte (3 Slots, via Vererbung/Mutation/Events), noch ohne Wirkung |
| `monsters/` | Gegner: Stat-Skalierung, Element, Angriff, EP, Beute-Tabelle |
| `areas/` | Jagdgebiete: Stufenbereich, Gegnergruppen mit Gewichtung |
| `characters/` | Start-Team: Name, Klasse, Waffe, Affinität |
| `balance.json` | **eine** Datei (kein Array) mit allen Formeln und Kurven, Kommentare in `_info` |

## Die wichtigsten Stellschrauben

| Was | Wo |
|---|---|
| Stat-Zuwachs pro Charakterstufe | `balance.json` → `character.base_stat_per_level` |
| EP-Kurven (Charakter, Klasse, Skill) | `balance.json` → `xp_first_level`, `xp_growth` |
| Bonus durch Klassenstufe | `balance.json` → `class_level.bonus_factor` |
| Treffer, Krit, Verteidigung | `balance.json` → `combat` |
| Element-Vorteile | `balance.json` → `elements.matrix` |
| Fusion übernimmt X % XP | `balance.json` → `learning.fusion_xp_inherit` |
| Skill-%, Reichweite, Fläche, Abklingzeit | `skills/*.json` → `scaling`, `range`, `area`, `cooldown` |
| Einsätze bis gelernt | `skills/*.json` → `learn.count` |
| Klassen-Skalierung, Waffen, Start-Slots | `classes/*.json` |
| Monster-Stärke und Drop-Chancen | `monsters/*.json` → `stat_scaling`, `hp_multiplier`, `loot` |

Flächen: `single`, `square_3x3`, `plus`. Bedingungen und Zielwahl der Slots stehen in `src/core/combat/battle_rules.gd`.

Die Einträge sind Platzhalter für Stufe 1, Werte sind nicht balanciert.
`tests/run_tests.gd` prüft, dass alle Verweise (Fusionen, `teaches`, Beute, Gegnergruppen, Start-Slots) auf existierende IDs zeigen.
Ein Tippfehler in einer ID lässt also den CI-Lauf rot werden, statt still im Spiel zu fehlen.
