# Eingang für neue Bilder

Hier liegen gelieferte Bilder unverändert, bis jemand sie ins Spiel einbaut. Godot überspringt den Ordner (`.gdignore`), er landet also nicht im Spiel.

- Ein Ordner je Paket: Gebiet (`WF`, `SH` …), Monsterart (`MO-KB` …) oder Zonenbosse (`BO`). Welches Paket wer einbaut, steht in [docs/AUFGABEN.md](../../docs/AUFGABEN.md), Abschnitt D.
- Dateiname: `<Kürzel>_<Schlüssel>.jpg`. Kürzel und Schlüssel stammen aus dem Prompt-Tool.
- `bilder.json` listet jedes Bild mit Titel, Notiz, Maßen, Größe und Prüfsumme.

## Einbauen

1. Das Original mit `git mv` an seinen endgültigen Platz verschieben, zum Beispiel nach `assets/terrain/source/`.
2. Beim Eintrag in `bilder.json` `"moved": "<neuer Pfad>"` setzen und `"imported": true`, sobald das Spiel das Bild nutzt. Den Eintrag stehen lassen, `key` und `size` nicht ändern. Daran erkennt das Prompt-Tool das Bild.

## Neue Bilder

Den lädt Bilder im Prompt-Tool hoch. Sein Claude-Agent legt sie danach hier ab. Eine neue Fassung zum selben Schlüssel ersetzt die alte.
