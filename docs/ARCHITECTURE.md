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
| Daten | `data/`, `src/core/data/` | Inhalte als JSON, Laden + ID-Prüfung | lädt Platzhalter für Stufe 1 |
| Charakter | `src/core/character/` | Zustand: Klasse, Affinität, Skills, Slots, Trait, Inherent, Kampfregeln | nur Felder |
| Stat-Rechner | `src/core/stats/` | alle Formeln (Affinität × Klassen-Skalierung, Skill-Multiplikator) | Platzhalter-Formeln |
| Lernen & Fusion | `src/core/learning/` | Skill-Nutzung → XP → Lernen/Level, Fusionen | Schnittstellen |
| Kampfsimulation | `src/core/combat/` | deterministischer Autobattler auf Kacheln, Ausgabe BattleLog | Gerüst |
| Präsentation | `src/presentation/` | Szenen, UI, Kampf-Wiedergabe | Startbildschirm |
| Meta | `src/meta/` | Missionen (Entsendung + Jagd), Weltkarte, Speichern | Platzhalter |

Regeln für Erweiterungen:
- Neue Inhalte gehören nach `data/`, nicht in Code.
- Core-Skripte erben von `RefCounted`/`Resource`, nie von `Node`, und greifen nicht auf Szenen zu.
- Zufall nur über einen übergebenen Seed (Determinismus wird in `tests/` geprüft).
- Präsentation liest nur, sie verändert keine Spielregeln.
