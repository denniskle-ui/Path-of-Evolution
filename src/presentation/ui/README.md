# UI (Präsentation)

- `inventory_panel.gd`, `inventory_grid.gd`: Tab Inventar. Gelbe Ecke = angelegt, oranger Rahmen = liegt in einem inaktiven Set. `InventoryGrid.draw_item` / `draw_type` zeichnen Items und Platzhalter auch für andere Fenster.
- `paper_page.gd`: gemeinsame Grundlage der hellen Seiten (Team, Inventar): Größen, Texte, Knöpfe, Fenster von unten.
- `../archive/archive_view.gd`: Tab Archiv (Klassen nach Familien, Skills mit Filtern, Monster). Wie viel es verrät, entscheidet `src/core/learning/archive.gd`: Schatten, Hinweis, genaue Bedingungen, entdeckt. Die Klassenauswahl im Team richtet sich danach.
- Die Team-Ansicht liegt in `../team/` (siehe dort).
