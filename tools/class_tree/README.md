# Klassenbaum-Editor

Seite: https://claude.ai/artifact/XSpgMrd96ZwCbuKKMV4Nsr

Den sortiert dort Klassen, legt Skills, Fusionen, Waffen und Bedingungen fest. Die Daten liegen in der Datenbank der Seite
(Sammlungen `classes`, `skills`, `weapons`, ein Dokument je Eintrag). IDs aus `data/` sind dieselben wie im Spiel,
neu angelegte Einträge haben zufällige IDs (`n…`) und brauchen beim Übernehmen ins Spiel eine sprechende.

- Bauen: `python3 tools/class_tree/build.py <Ordner>`, dann `index.html` und `figures.png` veröffentlichen.
- `seed/` ist nur für eine leere Datenbank. Nie über Dens Stand schreiben.
- Das Tool ändert das Spiel nicht. Übernehmen heißt: Sammlungen auslesen und `data/` anpassen.
