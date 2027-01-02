# UI (Präsentation)

- **Menüstil:** `style_art.gd` zeichnet die gemalten Teile aus `assets/ui/style/` in jeder Größe: `sheet`, `strip`, `desk`, `map` (Papier), `leather`, `leather_red`, `leather_brown`, dazu einzelne Bilder mit `StyleArt.stamp`: `seal` (rotes Siegel), `medal`, `round_*` und `field_*` (Fächer), `pin`. `sheet`, `strip` und `leather` sind weiß und bekommen ihre Farbe über `tint`. Farben, Schriften und Knöpfe stehen in `../town/paper_box.gd` (`GOLD` = rotes Leder, `LEATHER` = braunes Leder, `BUTTON` = Papier). Eine neue Seite beginnt mit `PaperPage`, Text kommt auf `sheet_in` oder `card_box`. Teile ändern: `tools/menu_style.py`.
- `world_map.gd`: gemalte Karten der Jagdseite, Umland und Loch. Ein Gebiet erscheint dort mit `map_at` und dem Weg dorthin (`way`) in `data/areas/` und einem Bild `area_<id>.png` (aus `tools/menu_style.py`). Reisende Teams laufen auf dem Weg mit.
- `inventory_panel.gd`, `inventory_grid.gd`: Tab Inventar. Gelbe Ecke = angelegt, oranger Rahmen = liegt in einem inaktiven Set. `InventoryGrid.draw_item` / `draw_type` zeichnen Items und Platzhalter auch für andere Fenster.
- `paper_page.gd`: gemeinsame Grundlage der hellen Seiten (Team, Inventar): Größen, Texte, Knöpfe, Fenster von unten.
- `../archive/archive_view.gd`: Tab Archiv (Klassen nach Familien, Skills mit Filtern, Monster). Wie viel es verrät, entscheidet `src/core/learning/archive.gd`: Schatten, Hinweis, genaue Bedingungen, entdeckt. Die Klassenauswahl im Team richtet sich danach.
- Die Team-Ansicht liegt in `../team/` (siehe dort).
- `../main/nav_bar.gd`: Leiste unten (Stadt, Jagd, Team, Tasche, Archiv). Aufträge und Einstellungen (mit Hilfe) öffnen sich aus der Stadt.
- `PaperPage.show_diff` zeigt den Unterschied aus `src/core/inventory/gear_diff.gd` (Ausrüstung, Inventar, Klassenwechsel). `skill_icon.gd`, `unknown_tile.gd`: Bild eines Skills, schwarzes Feld mit Fragezeichen.
