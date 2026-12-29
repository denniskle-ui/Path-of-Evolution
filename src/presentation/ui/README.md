# UI (Präsentation)

- `inventory_panel.gd`, `inventory_grid.gd`: Tab Inventar. Gelbe Ecke = angelegt, oranger Rahmen = liegt in einem inaktiven Set. `InventoryGrid.draw_item` / `draw_type` zeichnen Items und Platzhalter auch für andere Fenster.
- `paper_page.gd`: gemeinsame Grundlage der hellen Seiten (Team, Inventar): Größen, Texte, Knöpfe, Fenster von unten.
- `../archive/archive_view.gd`: Tab Archiv (Klassen nach Familien, Skills mit Filtern, Monster). Wie viel es verrät, entscheidet `src/core/learning/archive.gd`: Schatten, Hinweis, genaue Bedingungen, entdeckt. Die Klassenauswahl im Team richtet sich danach.
- Die Team-Ansicht liegt in `../team/` (siehe dort).
- `../main/nav_bar.gd`: Leiste unten (Stadt, Jagd, Team, Tasche, Archiv). Aufträge und Einstellungen (mit Hilfe) öffnen sich aus der Stadt.
- `PaperPage.show_diff` zeigt den Unterschied aus `src/core/inventory/gear_diff.gd` (Ausrüstung, Inventar, Klassenwechsel). `skill_icon.gd`, `unknown_tile.gd`: Bild eines Skills, schwarzes Feld mit Fragezeichen.
