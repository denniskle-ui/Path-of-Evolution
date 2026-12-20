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
| `inherent/` | Inherent-Effekte (3 Slots, via Vererbung/Mutation/Events) |

Die Einträge sind Platzhalter für Stufe 1, Werte sind nicht balanciert.
`tests/run_tests.gd` prüft, dass alle Verweise (z. B. Fusions-Inputs, `teaches`) auf existierende IDs zeigen.
