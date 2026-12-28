# Kampfdarstellung (Präsentation)

Spielt ein `BattleLog` auf der Tile-Map ab (Reichweiten/AoE als Kachel-Markierungen). Enthält keine Kampfregeln.

- `battle_view.gd`: Karte, Figuren, Effekte. Die Kamera zeigt immer alle lebenden Figuren und wählt den Zoom selbst (ganze Bildschirmpixel).
- `battle_screen.gd`: Vollbild-Kampf mit Icons, Reihenfolge, Tempo, Auto und Ergebniskarte. `hunt_panel.gd`: Tab Jagd mit Gebietswahl und Textprotokoll.
- `unit_column.gd`: Icons einer Seite mit LP, Status und Element. `turn_bar.gd`: Reihenfolge der nächsten Züge mit Takten. `unit_icon.gd`: Porträts dafür.
