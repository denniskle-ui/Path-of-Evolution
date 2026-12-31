# Kampfdarstellung (Präsentation)

Spielt ein `BattleLog` auf der Tile-Map ab (Reichweiten/AoE als Kachel-Markierungen). Enthält keine Kampfregeln.

- `mini_map.gd` folgt der Gruppe (blauer Kristall). Antippen wechselt zur Übersicht aller geladenen Wegabschnitte und zurück. Ein Totenkopf steht für eine wartende Gruppe, eine Krone für den Boss. Im Kampf zeigen rote Punkte die einzelnen Gegner. Versteckte Truhen erscheinen erst beim Öffnen des Durchgangs.
- `mini_map_art.gd` setzt Gelände und Weg aus den Bildern von `ExploreView` zusammen. Wenn sich das Gelände ändert, muss die Ansicht `revision` erhöhen. Bewegung, Truhen und Zoom verwenden dasselbe Kartenbild weiter.
- `battle_view.gd`: Karte, Figuren, Effekte. Die Kamera zeigt immer alle lebenden Figuren und wählt den Zoom selbst (ganze Bildschirmpixel).
- `turn_bar.gd` liest die letzte Zugfolge aus `turn` oder `beat`. Die Füllung zeigt den Anteil der Wartezeit seit dem letzten eigenen Zug. Sie folgt der Kampfzeit, auch bei höherem Wiedergabetempo. Die Vorschau kann sich etwa durch einen Konter oder eine Unterbrechung ändern. Porträts unten öffnen dieselben Details wie die Seitenleisten.
  Beim Zugwechsel gleiten die Porträts von der zuletzt gezeichneten Position zum neuen Platz. Die Klickflächen wandern mit. Das Teamfenster hält den Übergang an. Die Wiedergabe wartet nie auf die Leiste.
- `battle_screen.gd`: Vollbild-Kampf mit Icons, Reihenfolge, Tempo, Auto und Ergebniskarte. `hunt_panel.gd`: Tab Jagd mit den Gebieten im Umland und im Loch, Wahl des Teams und Textprotokoll. Beim Erkunden bleibt ein Team im Gebiet, wenn man das Bild verlässt (`GameState.trips`, ein Team je Gebiet), und zieht allein weiter; `Zuschauen` öffnet es wieder (`Expedition.snapshot`).
- `unit_column.gd`: Icons einer Seite mit LP, Status und Element. `turn_bar.gd`: Reihenfolge der nächsten Züge mit Takten. `unit_icon.gd`: Porträts dafür.

## Angriffe ankündigen

Der Balken in `enemy_cast.gd` folgt den Zugzeiten des Gegners. Bei „Zorn des Waldes“ liefert der Simulator die bedrohten Felder als `zone` mit `kind: warning` und der `uid` des Angreifers. Dreieck und Schild zeigen die aktuelle Position der Figur im Verhältnis zu diesem Angriff. Deckung sucht das Team selbst. Ohne feste Fläche, etwa beim Festmahl, bleibt es beim Balken.

Zeichne die Felder in beiden Ansichten über dem Boden und unter den Figuren. Bei der Jagd bleiben die Bodenbilder im Cache, die Warnung muss sich bei jedem Bild ändern können. Beende sie bei `zone_end`, auch wenn alle ausgewichen sind und kein `action` folgt. Eigene verzögerte Angriffe können gleichzeitig dieselben Felder markieren.

`warning_field.gd` erzeugt die Lichtverläufe einmal für beide Ansichten. Benachbarte Felder gleicher Höhe bilden eine Fläche. Der Rand leuchtet nur an der Außenseite, an Lücken und an Höhenstufen. Die Lichtwelle läuft auch bei vierfachem Spieltempo in Echtzeit. Nur die Warntextur wird weich gefiltert, damit die Pixelgrafik scharf bleibt.

Mit Godot 4.8 und dem optionalen Godot Agent lässt sich die Szene mit Deckung und Unterbrechung über `godot-agent scenario . --renderer gl_compatibility` nachspielen. Die regulären Tests prüfen die Ereignisse auch ohne das Zusatzwerkzeug.
