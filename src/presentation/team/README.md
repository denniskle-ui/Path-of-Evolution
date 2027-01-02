# Team-Ansicht

`TeamView` ist der Tab Team und öffnet sich mit `overlay` auch über Kampf und Erkundung (Knopf „Team“, das Bild pausiert).

- **Charaktere**: Liste mit einer Zeile je Figur, Filter nach Team und Klasse, Sortierung, ausgelegt für mehr als 20 Figuren. Ein Tippen öffnet die Figur mit Ausrüstung (`EquipmentGrid`), Skills (`TeamSkills`) und Werten.
- **Teams**: `TeamStage` zeigt jedes Team vor der Stadt am Abend (`assets/town/team_scenes.png`, aus `tools/team_scenes.py`), Figuren mit heller Kontur (`RimmedPicture.rim`, auch im Klassenring, in der Charakterliste, beim offenen Charakter und im Archiv). Ein Tippen auf den Wimpel ändert den Namen (`GameState.set_team_name`, überall angezeigt über `team_name`). Plus und rotes Minus, Formation, welches Team loszieht. Plätze: `data/balance.json` `team/slots` (3, Ende bei `slots_max` 5).
- **Ausrüstung**: feste Kacheln nach Körperlage. Die zweite Hand nimmt Schild, Foliant und Ähnliches auf, bei einer Zweihandwaffe nur, was auf dem Rücken sitzt (Köcher, Umhang, `anchor: back` in `data/item_categories`).
- **Auswahl**: nur was zu Klasse und Platz passt, auch Getragenes anderer mit Name und Set (`GameState.slot_choices`, `take`).
- **Sets**: eins am Anfang, je Handwerksklasse auf Stufe `team/set_craft_level` eins mehr für alle, höchstens 3 (`GameState.set_count`). Klassen mit `swaps_sets` (Waffenmeister) kämpfen mit den Waffen aller Sets.
- **Unterwegs**: `GameState.set_out()` merkt sich den Stand beim Aufbruch, das Team kämpft damit weiter. Erst `come_home()` macht Änderungen und geplante Fusionen wirksam.
- `class_ring.gd`: Klassenwechsel als Rad mit Baum. Auf dem Rad stehen die Grundklassen, darunter wächst der Baum der vorderen. Jede Reihe zeigt, was aus der gewählten Klasse der Reihe darüber wird (`followers`). Drehen und Antippen schaut nur an, der große Knopf wechselt oder nennt, was fehlt. Klassen der nächsten Stufe sind schwarze Figuren mit Fragezeichen (`Archive`), eine Kachel mit Fragezeichen steht für weiter entfernte.
- `formation_board.gd`: Die Formation groß auf der Karte jedes Teams, Gegner rechts. Figur auf einen Platz ziehen oder erst Figur, dann Platz antippen. Besetzte Plätze tauschen (`GameState.set_place`).
- `team_skills.gd`: Reiter Aktiv, Passiv und Lernen. Oben die Leiste mit den belegten Plätzen, in der Mitte der gewählte Skill mit Wann und Auf wen, unten der Vorrat. Antippen legt auf den nächsten freien Platz, Ziehen tauscht oder legt ab. Der Grundskill liegt grau am Ende der Leiste.
- Bewegte Figuren auf Seiten: `../sprites/figure_sprite.gd`.
