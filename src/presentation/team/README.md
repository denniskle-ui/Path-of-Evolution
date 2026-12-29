# Team-Ansicht

`TeamView` ist der Tab Team und öffnet sich mit `overlay` auch über Kampf und Erkundung (Knopf „Team“, das Bild pausiert).

- **Charaktere**: Leiste aller Figuren, darunter Ausrüstung (`EquipmentFigure`), Skills (`TeamSkills`) und Werte.
- **Teams**: Plus und Minus, Formation, welches Team loszieht. Plätze: `data/balance.json` `team/slots` (3, Ende bei `slots_max` 5).
- **Plätze an der Figur**: Die Nebenhand hat zwei Orte, die freie Hand (Schild, Foliant, Handarmbrust, Paradedolch) und den Rücken (Köcher, Umhang, `anchor: back` in `data/item_categories`). Eine Zweihandwaffe belegt auch die freie Hand.
- **Auswahl**: nur was zu Klasse und Platz passt, auch Getragenes anderer mit Name und Set (`GameState.slot_choices`, `take`).
- **Sets**: eins am Anfang, je Handwerksklasse auf Stufe `team/set_craft_level` eins mehr für alle, höchstens 3 (`GameState.set_count`). Klassen mit `swaps_sets` (Waffenmeister) kämpfen mit den Waffen aller Sets.
- **Unterwegs**: `GameState.set_out()` merkt sich den Stand beim Aufbruch, das Team kämpft damit weiter. Erst `come_home()` macht Änderungen und geplante Fusionen wirksam.
