# Stadt und Häuser neu bauen

Diese Skripte erzeugen das Stadtbild und die Innenräume aus den Originalbildern in `assets/terrain/source/`. Ein Neubau ohne Änderung ergibt genau die Dateien, die schon im Spiel liegen.

```
pip install numpy scipy pillow
python3 tools/town_build/build.py town     # Stadt, etwa 6 Minuten
python3 tools/town_build/build.py outside  # nur die Ausbaustufen der großen Häuser, etwa 2 Minuten
python3 tools/town_build/build.py inn      # Gasthaus, beim ersten Mal etwa 2 Minuten
python3 tools/town_build/build.py lib      # Bücherei mit Kräuterhaus
python3 tools/town_build/build.py craft    # Handwerkerhof
```

Mit `--repo <Ordner>` landet das Ergebnis woanders, zum Beispiel zum Vergleichen. Für die Stadt muss dort schon `data/town/town.json` liegen.

Zwischenstände und Vorschaubilder liegen in `build/town_build/` (nicht im Repository, mit `TOWN_WORK` änderbar). Sie werden nur neu erzeugt, wenn sie fehlen. **Wenn du ein Originalbild austauschst, lösche diesen Ordner vorher.** Die Stadt braucht viel Arbeitsspeicher, deshalb laufen höchstens zwei Teile gleichzeitig.

## Stadt (`town/`)

| Datei | Inhalt |
|---|---|
| `lay.py` | alle Koordinaten: Platz, Wege, Bäche, Häuser, Stände |
| `town.py` | legt Boden, Häuser, Deko und Licht an; `town.py tag` oder `abend` schreibt eine Vorschau |
| `big.py`, `court.py`, `variants.py`, `crane.py` | schneiden die großen Häuser, den Markt und den Lastenaufzug zu |
| `bake.py`, `market.py` | Bilder, Tiefenbild, begehbare Felder, Türen, Lichter, Flammen |
| `stages.py`, `outside.py`, `outside_togame.py` | Gasthaus, Bücherei und Handwerkerhof von außen: jeder Teil (z. B. Gilde, Heilhaus) in seiner Ausbaustufe, nur die Pixel, die vom Stadtbild abweichen (`assets/town/outside/`) |
| `togame.py` | schreibt `data/town/town.json` und `assets/town/` |

- Felder im Spiel sind Felder im Skript plus 10.
- Nach dem Bau zeigt `build/town_build/ways.png` rot, wo man laufen kann.
- `togame.py` übernimmt Spaziergänger, Tiere, Abendlicht und Öffnungsregeln aus der vorhandenen `town.json`. Diese Werte änderst du direkt dort. Alles andere wird überschrieben.
- Das Bild ist 4096 Pixel breit. Mehr schaffen viele Handys nicht.

## Häuser (`houses/`)

| Datei | Inhalt |
|---|---|
| `kit.py`, `plate.py`, `mask.py`, `mask2.py` | leerer Raum und Masken der Möbel aus den Raumbildern |
| `plans.py`, `more.py` | Namen der Möbel und ihre Ausschnitte |
| `house.py`, `flat.py`, `flat2.py`, `deco.py` | Böden, Wände, Möbel, Sitzplätze und die Prüfung |
| `inn3.py`, `house3.py` | Grundrisse: Gasthaus, Bücherei, Handwerkerhof (`inn2.py` und `house2.py` enthalten die Möbelgruppen dazu) |
| `togame.py` | schreibt `data/houses/` und `assets/town/houses/` |

- Jede Ausbaustufe hat einen eigenen Grundriss in derselben Funktion.
- Vorschau und Prüfung ohne Änderung am Spiel: `python3 tools/town_build/houses/inn3.py inn,lib,craft 123`. Die Bilder liegen danach in `build/town_build/`. Gemeldet werden Überschneidungen, zu enge Gänge und verdeckte Gegenstände.

## Neue Bilder

Lege das Original in `assets/terrain/source/` ab und trage das Kürzel in `paths.py` ein. Personen schneidet `tools/people_import.py` zu, nicht diese Skripte.
