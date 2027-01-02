# Klassenbaum-Editor

Seite: https://claude.ai/artifact/XSpgMrd96ZwCbuKKMV4Nsr

Den sortiert dort Klassen, legt Skills, Fusionen, Waffen und Bedingungen fest. Die Daten liegen in der Datenbank der Seite
(Sammlungen `classes`, `skills`, `weapons`, `monsters`, `mskills`, `elements`, `areas`, ein Dokument je Eintrag). IDs aus `data/` sind dieselben wie im Spiel,
neu angelegte Einträge haben zufällige IDs (`n…`) und brauchen beim Übernehmen ins Spiel eine sprechende.

- Für neue Figuren mit `python3 tools/class_tree/build.py <Ordner> --figures-only` die Seite und den Bildstreifen aus den Spieldaten bauen. Dann `index.html`, `figures.png` und `monsters.webp` zusammen veröffentlichen.
- Ohne `--figures-only` baut das Skript zusätzlich die Startdaten.
- `seed/` ist nur für eine leere Datenbank. Nie über Dens Stand schreiben.
- Das Tool ändert das Spiel nicht. Übernehmen heißt: Sammlungen auslesen und `data/` anpassen.

## Monster und Animationstypen

- `monsters`: Arten (`rank: family`, IDs `fam_…`) und ihre Formen (`normal`, `rare`, `boss`, Feld `family`). `mskills`: Monster-Skills mit `owners`.
  Formen erben die Skills ihrer Art.
- Jeder Skill hat einen Animationstyp (`anim`, Liste `ANIMS` in `index.html`). Die Prompts richten sich nur nach diesen Typen.
- Abgleich mit den Prompts nur auf Dens Wunsch oder nach Empfehlung: Sammlungen exportieren, `python3 tools/class_tree/anims.py <Ordner>`,
  danach `anims` mit Datum (`at`) als Dokument `sync/last` speichern. Der Editor zeigt dann, was seitdem dazukam.

## Gewicht der Skills

`weight` an Skills und Monster-Skills (Liste `WEIGHTS` in `index.html`): `light`, `medium`, `heavy`, `master`. Es bestimmt, wie lange eine Figur
nach dem Skill auf der Zeitleiste wartet; `master` (Meisterfusionen) hat zusätzlich eine Ausholzeit. Ohne Wert gelten Grundskills als `light`,
alle anderen aktiven Skills als `medium` (`weightOf`). Dauern und Abklingzeiten in den Texten zählen in Takten, nicht in Runden.

## Elemente

`elements`: `vs` = Schadensfaktor gegen andere Elemente (fehlt = 1), entspricht `elements.matrix` in `data/balance.json`.
`mix` = Ausgangselemente eines Mischelements. Leeres `element` an Skills und Monstern = neutral oder physisch.

## Jagdgebiete

`areas`: ein Dokument je Gebiet. `levels` = Stufen des Gebiets, `spawns` = Monster darin: `m` Monster, `w` Gewicht (wie in `explore.monsters`),
`levels` eigene Stufen oder `null`, `off` hier abgeschaltete Skills, `src` Herkunft (`plan`, `platz`, `claude`, `den`), `why` Grund. `log` = Verlauf.
`game` = Stand in `data/areas/`, `null` = Gebiet noch nicht gebaut. `monsters.suggest` = Claudes Gebietsvorschlag (`area`, `why`).

- Übernehmen ins Spiel nur, wenn Den „Gebiete übernehmen“ schreibt: `areas` auslesen, mit `data/areas/` vergleichen, Vorher und Nachher in den PR. Nach dem Merge `game` nachtragen.
- Eigene Stufen und abgeschaltete Skills: dritter Wert in `explore.monsters`, siehe [data/README.md](../../data/README.md). Stand aller Gebiete: [docs/MONSTER_GEBIETE.md](../../docs/MONSTER_GEBIETE.md).
- `monsters.webp` kommt aus den Spielbildern und `assets/inbox/MO-*`. „Nur Referenzbild“ heißt, dass die Grundbewegungen noch fehlen.

## Navigation

Jede Ebene (Baum, gewählte Klasse, Linien, Detailseite) ist ein eigener Eintrag im Browserverlauf, damit Zurück im Browser eine Ebene zurückgeht. In der Claude-App für Android schließt die Zurück-Taste trotzdem die ganze Seite (Test von Den, 28.12.2026). Deshalb gibt es unten den Knopf „Zurück“, und die Seite öffnet sich wieder an der letzten Stelle. Neue Ansichten deshalb über `go()` öffnen, Wechsel auf derselben Ebene (Tabs, Gruppen/Linien) über `swap()`. Ist ein Dialog offen, schließt Zurück nur den Dialog.
