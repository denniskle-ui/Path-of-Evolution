# Architektur

Grundsatz: **Regeln, Daten und Darstellung sind getrennt.** Die Spiellogik läuft ohne Szenen/Grafik (headless),
damit sie testbar ist und Offline-Hochrechnung dieselben Regeln nutzt wie der sichtbare Kampf.

```
            data/*.json
                 │  (DataRegistry)
                 ▼
 ┌──────────── Core (headless, ohne Nodes) ────────────┐
 │ CharacterData ─► StatCalculator ◄─ LearningSystem    │
 │        │                 ▲                           │
 │        └──► CombatSimulator ──► BattleLog            │
 └──────────────────────────┬───────────────────────────┘
                            │
          ┌─────────────────┴──────────────┐
          ▼                                ▼
  Presentation                      Meta (GameState)
  spielt BattleLog ab               Missionen, Weltkarte,
  (Tile-Map, UI)                    Speichern, Offline-Hochrechnung
```

| Modul | Ort | Aufgabe | Stand |
|---|---|---|---|
| Daten | `data/`, `src/core/data/` | Inhalte als JSON, Laden + ID-Prüfung; Core liest über `DB` | Stufe 1 |
| Charakter | `src/core/character/` | Zustand: Klasse, Affinität, Skills, Slots je Klasse, Passive, Waffe | Stufe 1 |
| Stat-Rechner | `src/core/stats/` | alle Formeln (Stats, Schaden, Treffer, Krit, EP-Kurven) | Stufe 1 |
| Lernen & Fusion | `src/core/learning/` | Waffe lehrt Skill → Einsätze → gelernt → XP/Level; Fusion | Stufe 1 |
| Kampfsimulation | `src/core/combat/` | deterministischer Autobattler auf Kacheln, Ausgabe BattleLog inkl. Nutzungszähler | Stufe 1 |
| Präsentation | `src/presentation/` | Tabs Team / Jagd / Hilfe, Kampf-Wiedergabe | Platzhalter-Grafik |
| Meta | `src/meta/` | Team, Inventar, Jagd-Ablauf, Belohnungen, Speichern | Jagd ja, Entsendung/Weltkarte später |

Regeln für Erweiterungen:
- Neue Inhalte gehören nach `data/`, nicht in Code.
- Core-Skripte erben von `RefCounted`/`Resource`, nie von `Node`, und greifen nicht auf Szenen zu.
- Core-Skripte lesen Daten über `DB` (statisch), nicht über den Autoload-Namen `DataRegistry`,
  damit sie auch in den headless Tests kompilieren.
- Zufall nur über einen übergebenen Seed (Determinismus wird in `tests/` geprüft).
- Präsentation liest nur, sie verändert keine Spielregeln.
