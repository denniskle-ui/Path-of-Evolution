# Aufgaben

Gemeinsame Liste für alle, die am Spiel arbeiten, auch für mehrere KI-Agenten gleichzeitig.

## So arbeiten wir parallel

1. **Übernehmen:** Vor dem Start die offenen Pull Requests ansehen. Eine Aufgabe ist vergeben, sobald ein Entwurfs-PR mit ihrer Nummer im Titel offen ist, zum Beispiel „A2: Gasthaus innen“.
2. **Bereich einhalten:** Bei jeder Aufgabe steht, welche Dateien sie ändert. Zwei Aufgaben mit denselben Dateien nicht gleichzeitig beginnen.
3. **Abhaken:** Der PR, der eine Aufgabe erledigt, setzt hier auch ihren Stand auf „fertig“.
4. **Fragen:** Fehlt eine Entscheidung, im PR nachfragen und nichts Unwiderrufliches tun.

Immer nur von einer Person zugleich ändern lassen:

- Stadtbild: `data/town/town.json` und `assets/town/town_*`. Die Dateien entstehen zusammen aus einem Bauskript, das noch nicht im Repository liegt (Aufgabe B1).
- Prompt-Tool: `tools/prompt_tool.py`, `tools/prompt_tool_template.html`, `tools/prompt_library.json`

## A. Festgelegt, Beginn ab Samstag, 2. Januar 2027

Aus elf Häusern werden fünf offene. Außen stehen die neuen Häuser schon in der Stadt, innen gibt es noch die elf alten Räume.

Für alle gilt:

- Jeder Bereich behält seine Person, seine Ausbaustufen, Kosten und Funktionen. Die Kennungen in `data/interiors/` bleiben, sonst passen Spielstände und Nebenquests nicht mehr.
- Noch nicht freigeschaltete Bereiche sieht man schon, zum Beispiel als abgedeckten Stand.
- Räume großzügig und zusammenhängend, nicht Zimmer an Zimmer. Treppen und mehrere Ebenen sind willkommen.
- Der Ausgang bleibt in jeder Stufe sichtbar. Gegenstände versperren keine Türen, und niemand läuft durch sie hindurch.

| Nr. | Aufgabe | Stand | Wer | Ändert vor allem |
|---|---|---|---|---|
| A1 | Offener Markt | offen | Stadt-Agent | Stadtbild, `src/presentation/town/`, `data/interiors/` (shop, tailor, tannery) |
| A2 | Gasthaus innen | offen | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (tavern, guild, healer) |
| A3 | Bücherei mit Kräuterhaus innen | offen | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (library, herbalist) |
| A4 | Handwerkerhof innen | offen | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (smithy, workshop) |

„Stadt-Agent“ ist der Claude-Agent, der die Stadt bisher gebaut hat. Bei ihm liegen die Bauskripte und ausgeschnittenen Einzelteile. Solange B1 offen ist, macht er A1 bis A4.

### A1 Offener Markt

- Das neue Bild ersetzt die jetzige Markthalle: `assets/terrain/source/town_market_court.jpg` mit drei Ausbaustufen. Grundriss: `guide_market_court.png` im selben Ordner, 8 × 4 Felder.
- Vier Plätze: Laden, Nähstube und Gerberei sind ansprechbar, dazu ein fahrender Händler nur fürs Auge. Als Figuren genügen vorhandene.
- Der Markt hat keinen Innenraum. Antippen öffnet Gespräch, Handel und Ausbau direkt in der Stadt.
- Nähstube und Gerberei werden einzeln freigeschaltet. Bis dahin ist nur ihr Platz abgedeckt.
- Die Theken zeigen zum Weg, der Hof bleibt begehbar. In der dritten Stufe sind die Flügel anders lang als in den ersten beiden, deshalb jede Stufe einzeln ausschneiden und einpassen.
- Fertig, wenn alle drei Bereiche vom Markt aus genauso viel können wie vorher in ihren Räumen.

### A2 Gasthaus innen

Taverne, Gilde und Heilhaus. Unten Schankraum, Küche und Auftragstisch, oben über eine Treppe die Schlafzimmer. Dort sieht man besiegte Teams, die sich erholen.

### A3 Bücherei mit Kräuterhaus innen

Unten der Lesesaal mit offenem Wintergarten, oben die Trankküche.

### A4 Handwerkerhof innen

Schmiede und Werkstatt. Ein halb offener Hof mit gemeinsamem Feuer, darüber das Lager.

## B. Vorarbeit

| Nr. | Aufgabe | Stand | Wer |
|---|---|---|---|
| B1 | Bauskripte und Einzelteile der Stadt und der Innenräume ins Repository holen, mit kurzer Anleitung und ohne feste Pfade | offen | Stadt-Agent |

## C. Ideen, erst nach Freigabe beginnen

Hier fehlt noch die Zusage oder eine Entscheidung. Wer eine Aufgabe übernehmen möchte, fragt vorher nach.

| Nr. | Aufgabe | Was noch fehlt |
|---|---|---|
| C1 | Häuser zeigen außen ihren wirklichen Ausbau (Stufe 1 bis 3 sind gezeichnet) | Zusage |
| C2 | Zweite Bedingung pro Skill-Platz, freigeschaltet durch Handwerksklassen | Welche Klassen, ab wann |
| C3 | Gezeichnete Skill-Bewegungen im Spiel abspielen | Zusage, welche Figuren zuerst |
| C4 | Gebiete ausbalancieren | Zielwerte |

## D. Gelieferte Bilder einbaufertig machen

Freigegeben. Alle Bilder liegen unverarbeitet unter `assets/inbox/`, ein Ordner je Paket. Jede Datei beginnt mit ihrem Kürzel, `bilder.json` nennt Titel, Schlüssel, Notizen und Größe. Regeln für den Eingang: [assets/inbox/README.md](../assets/inbox/README.md).

| Nr. | Paket | Ordner | Bilder | Stand | Wer |
|---|---|---|---|---|---|
| D1 | Wasserfallgrotte | `assets/inbox/WF/` | 9 | offen | Bilder-Agent |
| D2 | Berge | `assets/inbox/SH/` | 14 | offen | Bilder-Agent |
| D3 | Gluthöhlen | `assets/inbox/VU/` | 14 | offen | Bilder-Agent |
| D4 | Küste | `assets/inbox/ST/` | 14 | offen | Bilder-Agent |
| D5 | Truhe | `assets/inbox/UE/` | 1 | offen | Bilder-Agent |
| D6 | Schleime | `assets/inbox/MO-SL/` | 17 | offen | Bilder-Agent |
| D7 | Panzerkrabben | `assets/inbox/MO-KB/` | 21 | offen | Bilder-Agent |
| D8 | Drachenartige | `assets/inbox/MO-DR/` | 19 | offen | Bilder-Agent |
| D9 | Mimics | `assets/inbox/MO-MI/` | 7 | offen | Bilder-Agent |
| D10 | Pilze | `assets/inbox/MO-PI/` | 3 | offen | Bilder-Agent |
| D11 | Zonenbosse | `assets/inbox/BO/` | 18 | offen | Bilder-Agent |

- **Zuerst die Gebiete** (D1 bis D5), dann die Monster. Pro Paket ein PR.
- **Nach dem Einbau:** das Original mit `git mv` an seinen Platz verschieben und beim Eintrag in `bilder.json` `"moved": "<neuer Pfad>"` und `"imported": true` setzen. Das Prompt-Tool zeigt es dann als eingebaut.
- **Gebiete:** Originale nach `assets/terrain/source/<gebiet>_<art>.jpg`. Der Name steht in `bilder.json` als Schlüssel, zum Beispiel `waterfall_grotto_plants/0`. Vorlage zum Zuschneiden: `tools/shaft_tiles.py` mit `data/areas/collapsed_shaft.json`.
- **Monster:** Vorlage ist `tools/monster_import.py`. Jedes Monster hat Referenz, Grundbewegungen und Skills, dazu eigene Bilder als seltene Form und als Sub-Boss. Die Skill-Bogen kann das Spiel noch nicht abspielen (C3), sie werden vorerst nur abgelegt. Bogen mit vier Designs sind Entwürfe und kommen nicht ins Spiel.
- **Prompt-Tool nachführen:** gelieferte Bogen in `tools/prompt_library.json` unter `sources` eintragen.
- **Umfang:** zuschneiden, ablegen und testen. Neue Gebiete, Werte und Beute erst nach Rückfrage freischalten.
- Ist ein Bild unbrauchbar, im PR das Kürzel und den Grund nennen. Dann wird es neu erzeugt.

„Bilder-Agent“ ist der zweite Agent, der auch die Klassenfiguren eingebaut hat.
