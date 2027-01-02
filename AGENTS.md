# Hinweise für die Arbeit an Path of Evolution

## Wenn du Figuren oder Animationen änderst

Nach einem erfolgreichen Build auf `main` veröffentlicht GitHub Pages das Spiel und [Bild-Prompts](https://denniskle-ui.github.io/Path-of-Evolution/prompts/) zusammen. Das bestehende Claude-Artefakt kann nach [einmaliger Einrichtung](README.md#optionales-prompt-tool) den öffentlichen Katalog beim Öffnen lesen. Der Klassenbaum bleibt separat.

1. **Lieferumfang festhalten.** Nenne pro Klasse, Rasse und Geschlecht die gelieferten Bilder und die offenen Schritte. Die vier Grundbilder sind Referenz, Laufen, Kampf von vorn und Kampf von hinten. Zusätzliche Skill-Sheets und die andere Geschlechtsvariante zählen separat.
2. **Einbau prüfen.** Gleiche die Quellen in `assets/sprites/custom/source/` mit den Ebenen in `data/sprite_layers/` und der Zuordnung in `data/classes/` bzw. `data/races/` ab. Prüfe bei neuen Posen auch die Griffpunkte für Waffen und Schilde. Ein Platzhalter kann im Spiel sichtbar sein, obwohl das Original noch fehlt.
3. **Bild-Prompts abgleichen.** Prüfe in `tools/prompt_library.json` die Felder `sources`, `check.layers` und `note`. Entferne veraltete Platzhaltertexte. `tools/prompt_tool.py` erzeugt Rassenvarianten und nach vier männlichen Grundbildern auch fehlende weibliche Prompts für Menschen. Behalte vorhandene IDs und Schrittindizes bei, weil Uploads unter `<id>/<index>` gespeichert sind.
4. **Export testen.** Baue mit `python3 tools/prompt_tool.py --pages build/web/prompts` in einem frischen Ordner und führe `node --test web/tests/*.test.mjs` aus. Öffne eine geänderte Figur in der exportierten Seite. Vergleiche Status und herunterladbare Bilder mit den Quellen. `have` zählt Dateien im Repository. Die Eingaben eines Prompts können andere Bilder zeigen, etwa Aron als Stilvorlage bei `HE-M.1`.
5. **Übergabe im PR festhalten.** Nenne die geprüften Kürzel, den Umfang und die offenen Varianten. Für neue Bilder und Prompts genügt bei eingerichtetem Abgleich der Link zur Webversion. Änderungen an der Oberfläche oder am Datenformat können ein Update des Artefakts erfordern. Gib dann an, ob das Update noch aussteht. Das ZIP enthält `index.html` und `refs/`.

Halte `catalog-v1.json` mit installierten Versionen kompatibel. Auf Pages gehören nur Daten aus dem öffentlichen Repository. Erhalte im Claude-Artefakt die Assets, die Sammlungen `images` und `monsters` sowie die Funktionen `assets`, `db` und `downloads`. Markiere einen Upload erst nach dem Import als `taken`. Der optionale Gemini-Server (`--site`) bleibt getrennt.

Bei neuen Klassenbildern auch den [Klassenbaum](tools/class_tree/README.md) mit `python3 tools/class_tree/build.py build/tree --figures-only` prüfen. Veröffentliche dort `index.html`, `figures.png` und `monsters.webp` zusammen. Spiele keine Startdaten über die vorhandene Datenbank. Den Abgleich von `tools/skill_anims.json` separat mit Den abstimmen.
