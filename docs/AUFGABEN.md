# Aufgaben

Gemeinsame Liste für alle, die am Spiel arbeiten, auch für mehrere KI-Agenten gleichzeitig.

## So arbeiten wir parallel

1. **Übernehmen:** Vor dem Start die offenen Pull Requests ansehen. Eine Aufgabe ist vergeben, sobald ein Entwurfs-PR mit ihrer Nummer im Titel offen ist, zum Beispiel „A2: Gasthaus innen“.
2. **Bereich einhalten:** Bei jeder Aufgabe steht, welche Dateien sie ändert. Zwei Aufgaben mit denselben Dateien nicht gleichzeitig beginnen.
3. **Abhaken:** Der PR, der eine Aufgabe erledigt, setzt hier auch ihren Stand auf „fertig“.
4. **Fragen:** Fehlt eine Entscheidung, im PR nachfragen und nichts Unwiderrufliches tun.

Immer nur von einer Person zugleich ändern lassen:

- Stadtbild: `data/town/town.json` und `assets/town/town_*`. Die Dateien entstehen zusammen aus den Bauskripten in [`tools/town_build/`](../tools/town_build/README.md). Ändere dort und baue neu, statt einzelne Dateien von Hand zu bearbeiten.
- Prompt-Tool: `tools/prompt_tool.py`, `tools/prompt_tool_template.html`, `tools/prompt_library.json`

## A. Festgelegt, Beginn ab Samstag, 2. Januar 2027

Aus elf Häusern werden fünf offene. Außen stehen die neuen Häuser schon in der Stadt, innen gibt es noch die elf alten Räume.

Für alle gilt:

- Jeder Bereich behält seine Person, seine Ausbaustufen, Kosten und Funktionen. Die Kennungen in `data/interiors/` bleiben, sonst passen Spielstände und Nebenquests nicht mehr.
- Noch nicht freigeschaltete Bereiche sieht man schon, zum Beispiel als abgedeckten Stand.
- Räume großzügig und bündig in einem Bild, nicht Zimmer an Zimmer. Die Grundrisse dürfen sich je Haus unterscheiden. Jedes Haus deutet seine Eingangstür an.
- Der Ausgang bleibt in jeder Stufe sichtbar. Gegenstände versperren keine Türen, und niemand läuft durch sie hindurch.

| Nr. | Aufgabe | Stand | Wer | Ändert vor allem |
|---|---|---|---|---|
| A1 | Offener Markt | fertig | Stadt-Agent | Stadtbild, `src/presentation/town/`, `data/interiors/` (shop, tailor, tannery) |
| A2 | Gasthaus innen | fertig | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (tavern, guild, healer), `data/houses/`, `assets/town/houses/` |
| A3 | Bücherei mit Kräuterhaus innen | fertig | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (library, herbalist) |
| A4 | Handwerkerhof innen | fertig | Stadt-Agent | `data/interiors/`, `assets/town/interior/` (smithy, workshop) |
| A5 | Altstadt: weiterer Häuserring, Gebäude passend zur Umgebung | fertig | Stadt-Agent | Stadtbild |

„Stadt-Agent“ ist der Claude-Agent, der die Stadt bisher gebaut hat. Die Bauskripte liegen seit B1 im Repository, deshalb können jetzt beide Agenten an der Stadt arbeiten.

### A1 Offener Markt

- Stufe 2 des offenen Marktes steht seit A5 im Stadtbild, mit Figuren an allen vier Plätzen. Seit A1 folgt das Gebäude dem Ausbau des Ladens. Nähstube und Gerberei zeigen ihre eigene Stufe und sind vorher abgedeckt. Daten: `data/town/town.json` „market“, Bilder: `assets/town/market/`.
- Das Bild dafür: `assets/terrain/source/town_market_court.jpg` mit drei Ausbaustufen. Grundriss: `guide_market_court.png` im selben Ordner, 8 × 4 Felder.
- Vier Plätze: Laden, Nähstube und Gerberei sind ansprechbar, dazu ein fahrender Händler nur fürs Auge. Als Figuren genügen vorhandene.
- Der Markt hat keinen Innenraum. Antippen öffnet Gespräch, Handel und Ausbau direkt in der Stadt.
- Nähstube und Gerberei werden einzeln freigeschaltet. Bis dahin ist nur ihr Platz abgedeckt.
- Die Theken zeigen zum Weg, der Hof bleibt begehbar. In der dritten Stufe sind die Flügel anders lang als in den ersten beiden, deshalb jede Stufe einzeln ausschneiden und einpassen.
- Fertig, wenn alle drei Bereiche vom Markt aus genauso viel können wie vorher in ihren Räumen.

### A2 Gasthaus innen

Gilde, Taverne und Heilhaus als ein zusammenhängendes Bild über zwei Ebenen, nach Dens Vorgaben vom 2. Januar:

- Die Gilde ist der Haupteingang und der größte Raum, mit mehreren Auftragstafeln, Tischen, Stühlen und Abenteurern.
- Seitlich führt eine Treppe über die ganze Wandhöhe hinauf. Dort schließen die Schlafräume direkt an, mit 3, 6 und 9 Betten je Ausbaustufe.
- Rechts von der Gilde geht es in die Taverne, die größer ist als die Küche. Die Küche liegt dahinter und ist über einen kleinen Durchgang seitlich in der Rückwand erreichbar.
- Neue Bilder dafür im Prompt-Tool: IN-TR, IN-EG, IN-RT und IN-SG. Der Umbau geht auch ohne sie.
- Gebaut: `data/houses/inn.json` beschreibt das Haus, `HouseView` zeigt es. Jeder Bereich hat eigene Bilder je Ausbaustufe, die übereinander liegen. A3 (`library.json`) und A4 (`craft_yard.json`) sind genauso gebaut, Bereiche auf Stufe 0 stehen unter Tüchern. Die Personen kommen aus den Bögen `people_*.jpg` (IN-PA bis IN-PE) über `tools/people_import.py`.

### A3 Bücherei mit Kräuterhaus innen

Alles auf einer Ebene. Vorn die große Bücherei mit dem Eingang, nach hinten erweitert sie sich ins Archiv. Seitlich führt ein breiter Übergang ins Kräuterhaus und von dort in den Garten mit den Kräuterbeeten, der zum Innenraum gehört.

### A4 Handwerkerhof innen

Schmiede, Werkstatt und Schleifraum nebeneinander auf einer Ebene, mit Raumteilern und breiten Durchgängen. Der Eingang führt vom Hof in die Schmiede.

### A5 Altstadt

Wunsch von Den am 31.12.2026. Kommt vor A1, weil beide das Stadtbild neu erzeugen.

- Ein weiterer Häuserring um die Stadt.
- Gebäude stehen dort, wo ihr Zweck hinpasst: der Handwerkerhof mit der Schmiede Richtung Berg, die Kräuter Richtung Wald. Bücherei und Kräuterhaus teilen sich ein Haus und ziehen deshalb gemeinsam um.
- Häuser müssen weder symmetrisch noch bündig stehen. Einzelne Seitenwege dürfen zu vereinzelten Häusern führen.
- Die Stadt soll lebendig wirken, mit dem Charme einer historischen Altstadt.
- Es bleibt dabei: Türen frei, jedes Haus an einem Weg, Fest und Marktstände vor allem in der Mitte, gelbe Gebäudesymbole wie bisher.
- Vor dem Einbau Den einen Lageplan zeigen.

## B. Vorarbeit

| Nr. | Aufgabe | Stand | Wer |
|---|---|---|---|
| B1 | Bauskripte und Einzelteile der Stadt und der Innenräume ins Repository holen, mit kurzer Anleitung und ohne feste Pfade | fertig | Stadt-Agent |

## C. Ideen, erst nach Freigabe beginnen

Hier fehlt noch die Zusage oder eine Entscheidung. Wer eine Aufgabe übernehmen möchte, fragt vorher nach.

| Nr. | Aufgabe | Was noch fehlt |
|---|---|---|
| C1 | Häuser zeigen außen ihren Ausbau, jeder Teil eines Hauses für sich | fertig |
| C2 | Zweite Bedingung pro Skill-Platz, freigeschaltet durch Handwerksklassen | Welche Klassen, ab wann |
| C3 | Gezeichnete Skill-Bewegungen im Spiel abspielen | fertig für die 26 Monster im Spiel, deren Skill-Bogen geliefert ist (`tools/monster_skills.py`). Für Helden gibt es noch keine Bilder |
| C4 | Gebiete ausbalancieren | Zielwerte |

## E. Kampfansicht überarbeiten, vor den neuen Gebieten

Festgelegt von Den am 30.12.2026. E1 bis E3 kommen vor den neuen Kampfgebieten (D1 bis D4), damit diese gleich im neuen Stil entstehen.

| Nr. | Aufgabe | Stand | Wer | Ändert vor allem |
|---|---|---|---|---|
| E1 | Kampfkarten ruhiger und plastischer | fertig: Grünwald (PR 84), übrige fünf Gebiete (PR 86) | Claude (Thread Monster und Gebiete) | `src/presentation/battle/battle_view.gd`, `explore_view.gd`, `data/areas/`, `src/core/combat/battle_map.gd` |
| E2 | Wege mit Kurven und Abzweigungen | gebaut (PR 84) | Claude (Thread Monster und Gebiete) | `src/core/exploration/`, `src/core/combat/battle_map.gd`, `mini_map.gd` |
| E3 | Bedienung im Kampf im Stil des Spiels | fertig (Leiste unten, PR 86) | Claude (Thread Monster und Gebiete) | `src/presentation/battle/battle_screen.gd`, `explore_screen.gd` |
| E4 | Statvergleiche nur als Differenz | fertig | Stadt-Agent | `src/presentation/ui/paper_page.gd`, `src/core/inventory/gear_diff.gd` |
| E5 | Langsamerer Fortschritt | fertig | Stadt-Agent | `data/balance.json`, `src/core/stats/stat_calculator.gd`, `src/core/learning/` |
| E6 | Ausrüstung fällt viel seltener | fertig | Stadt-Agent | `data/monsters/`, `data/balance.json`, `src/meta/game_state.gd` |
| E7 | Laden führt immer eine Waffe je Basisklasse | fertig | Stadt-Agent | `src/core/economy/shop_model.gd`, `data/items/`, `tests/` |

E4 bis E7 warten auf nichts und können sofort beginnen.

### E1 Kampfkarten ruhiger und plastischer

- Vorbild ist der Umbau der Stadt: einheitliches Licht, weiche Schatten unter und neben Objekten, sichtbare Tiefe an Kanten und Höhenstufen, bewusst gesetzte statt verstreute Objekte.
- Viele Objekte sind erlaubt, aber nicht viele Einzelheiten auf der Kampffläche. Dichtes gehört in Gruppen an den Rand. Wo gekämpft wird, bleibt der Boden ruhig, mit wenigen Bodenarten je Karte.
- Figuren, Lebensbalken und Zielfelder heben sich auf dem Handy immer klar vom Untergrund ab.
- Zuerst nur Grünwald umbauen und Den ein Vorher-Nachher-Bild zeigen. Nach seiner Zusage folgen Steinhügel, Strand, Vulkan und Einsturzschacht.
- So geht es: Farben des Gebiets in `tools/calm_ground.py` unter `AREAS` eintragen und ausführen, im Gebiet `terrain.calm` anlegen (`as` = was aus welcher Kachel wird), `ground_deco` mit `edge` und `middle`, Hindernisse mit hohem `rim`. Schatten und Kantenlicht kommen dann von selbst. Vorlage: Grünwald in `data/areas/stage1.json`.

### E2 Wege mit Kurven und Abzweigungen

- Bisher hängt `trail.gd` jede Karte in derselben Richtung an die vorige. Künftig darf der Weg auch abknicken, sich winden und über Höhen führen.
- Bleibt wie gehabt: höchstens drei Karten gleichzeitig, kein Zurücklaufen, nahtloser Übergang, ebene Startflächen für Formationen und ein garantiert freier Weg. Die Minikarte zeigt die Richtung.
- Nicht jede Karte braucht eine Kurve. Eine Abzweigung ist hier eine Sackgasse am Weg, zum Beispiel mit Truhe. Eine Wahl der Route durch den Spieler wäre eine neue Regel, dafür erst fragen.
- Gebaut: `terrain.trail` in `data/areas/` steuert je Gebiet, wie oft eine Karte abbiegt (`turn`), sich windet (`wind`) und eine Sackgasse hat (`branch`). Der Weg führt nach rechts unten oder links unten, nie zurück. Truhen sind weiter selten (1 von 200 Begegnungen); wird eine ausgewürfelt, steht sie nach Möglichkeit am Ende der Sackgasse.

### E3 Bedienung im Kampf im Stil des Spiels

- Die Knöpfe am oberen Rand sind auf dem Handy schlecht erreichbar und passen nicht zum übrigen Spiel.
- Ersatz mit den Formen und Farben der übrigen Oberfläche, im Bereich des Daumens, ohne Figuren, Leisten und Zugfolge zu verdecken. Seltene Funktionen nicht dauerhaft zeigen.
- Vor dem Einbau einen Entwurf zeigen, da er für Einzelkampf und Erkundung gilt.
- Gebaut nach Dens Wahl „Leiste unten“: `battle_bar.gd` (Leiste), `battle_sheet.gd` (Menü hinter dem Siegel, Kampfbericht, Beute), Bilder aus `tools/battle_ui.py`. Wenn G3 gemeinsame Bausteine bringt, diese Bilder dadurch ersetzen.

### E4 Statvergleiche nur als Differenz

- Überall, wo sich Werte ändern (Ausrüstung, Klassenwechsel, Tasche), steht nur noch der Unterschied, zum Beispiel „Stärke +6“ in Grün oder „Ausweichen −2“ in Rot. Kein Vorher und Nachher, unveränderte Werte weglassen.
- Fast alle Stellen nutzen `show_diff`. Prüfen, ob Schmiede und Edelsteine eigene Vergleiche zeigen.

### E5 Langsamerer Fortschritt

- Charakterstufen, Klassenstufen und das Lernen und Steigern von Skills sollen langsamer gehen. Von Den bestätigt: Die Klassenstufe wird stärker gebremst als die Charakterstufe, denn heute läuft sie voraus (Charakterstufe 10 entspricht etwa Klassenstufe 13) und öffnet Folgeklassen sehr früh. Startwert zum Ausprobieren, noch nicht bestätigt: Charakterstufe etwa halb so schnell wie jetzt.
- Neue Skills sollen eine Belohnung sein und nichts Selbstverständliches, Vorbild ist Final Fantasy Tactics Advance.
- Vorher messen, wie viele Kämpfe eine Stufe und ein Skill heute brauchen, und beides im PR gegenüberstellen.
- Stufen werden aus den gesammelten Punkten berechnet. Höhere Schwellen würden bestehende Figuren zurückstufen. Deshalb weniger Punkte vergeben oder alte Spielstände umrechnen.
- Danach prüfen, ob die späteren Gebiete noch zu schaffen sind (siehe C4).

### E6 Ausrüstung fällt viel seltener

- Vorgabe von Den: Die Chance auf irgendein Ausrüstungsstück liegt je besiegtem Monster insgesamt bei 2 bis 5 %. Richtwert ist ein neues Stück alle 20 bis 25 Monster, also 4 bis 5 %. Neue Ausrüstung soll nur durch Ausdauer kommen.
- Bisher würfelt `_apply_results` jeden Eintrag einzeln, zusammen über 0,65 bis 1,7 Stücke je Monster (im Schnitt etwa 0,9). Besser: einmal je Monster auf die Gesamtchance würfeln (Wert in `balance.json`), dann ein Stück nach den Gewichten der Liste ziehen. Neue Einträge erhöhen die Menge dann nicht mehr.
- Material, Kräuter und Edelsteine sind nicht gemeint, sie bleiben zunächst wie bisher. Bosse und Truhen getrennt behandeln und Den die Werte vorschlagen.
- Das Buch im Spiel zeigt Chancen aus der Liste, es muss die neue Rechnung zeigen.
- Achtung: 243 der 329 Gegenstände lehren Skills. Seltenere Ausrüstung bremst also auch das Lernen und die Klassen, die Skills voraussetzen. Bei 4,5 % und den heutigen Gewichten braucht ein bestimmtes Stück im Mittel rund 640 Siege über das passende Monster. E5 und E6 deshalb gemeinsam messen und nicht doppelt bremsen. Monster sind nur einer von vielen Wegen zu Ausrüstung, neben Laden, Nebenquests, Truhen und Bossen.

### E7 Laden führt immer eine Waffe je Basisklasse

- Vom Spielbeginn an steht für jede der 23 Basisklassen mindestens eine passende Waffe im Laden. So ist ein Wechsel jederzeit möglich, wenn das Geld reicht.
- Stand heute: In der ersten Ausbaustufe (Preisgrenze 150) gilt das für alle außer dem Axtkämpfer, die Holzfälleraxt kostet 165. Die Regel ausdrücklich im Laden festhalten, statt sie vom Preis abhängen zu lassen, und mit einem Test absichern.

## F. Bilder für beschworene und gezähmte Wesen, ab Samstag, 2. Januar 2027

| Nr. | Aufgabe | Stand | Wer | Ändert vor allem |
|---|---|---|---|---|
| F1 | Bild-Prompts für verbündete Wesen, zum Beispiel den Prismaschleim | Prompts fertig, Bilder fehlen | Stadt-Agent | Prompt-Tool, danach `data/minions/` |

- Gemeint sind die Helfer aller Klassen, die beschwören, zähmen, erwecken oder bauen: Beschwörer, Bestienzähmer, Schleimhirte, Golembeschwörer, Totenbeschwörer, Falkner und weitere. Heute gibt es dafür 36 Einträge in `data/minions/minions.json`.
- Viele davon sind einfache Platzhalter mit einem einzigen Bild (Golem, Elementar, Wichtel, Totem, Kristall). 14 leihen sich die Bilder feindlicher Monster (Falke, Phönix, Jungdrache, Schleimling, Schimäre, Leibgarde).
- Verbündete müssen auf einen Blick von Feinden zu unterscheiden sein: freundlicherer Ausdruck, eigene Farben oder ein gemeinsames Zeichen. Den hat am 02.01.2027 gewählt: Alle tragen ein blaues Band mit goldenem Stern (`ALLY_SIGN` in `tools/prompt_format.py`).
- Prompts im Werkzeug unter Layout, „Verbündete Wesen“ (`VB`): 6 Referenzen mit je 2 bis 4 verwandten Wesen, 20 Bewegungsbögen, 5 Bögen für Feststehendes und Schwebendes. Das Trugbild braucht keins, es kopiert den Zauberer. Zuerst die Referenz erzeugen, dann die Bewegungen.
- Bewegliche Wesen brauchen Referenz, Grundbewegungen und Angriff wie die Monster, feststehende wie Totem oder Geschütz nur Ruhe und Auslösen. Verwandte Wesen teilen sich einen Bogen.

## G. Skills, Klassenwechsel und neuer Menüstil

G1 und G2 hat Den am 30.12.2026 zugesagt. Den Stil für G3 hat er am 31.12.2026 gewählt.

| Nr. | Aufgabe | Stand | Wer | Ändert vor allem |
|---|---|---|---|---|
| G1 | Skills anlegen über Leiste und Vorrat | fertig | Stadt-Agent | `src/presentation/team/team_skills.gd`, `team_view.gd` |
| G2 | Klassenrad mit Baum | fertig | Stadt-Agent | `src/presentation/team/class_ring.gd`, `team_view.gd` |
| G3 | Neuer Menüstil für das ganze Spiel | fertig, Kampf folgt mit E3 | Stadt-Agent | `src/presentation/town/paper_box.gd`, `src/presentation/main/nav_bar.gd`, `src/presentation/ui/` |
| G4 | Weltkarte mit reisenden Teams | fertig | Stadt-Agent | `src/presentation/main/`, `src/meta/game_state.gd`, `data/areas/` |
| G5 | Figuren den Plätzen der Formation zuordnen | fertig | Stadt-Agent | `src/presentation/team/team_view.gd`, `src/meta/game_state.gd`, `src/core/combat/formation.gd` |

### G1 Skills anlegen über Leiste und Vorrat

- [Skizze](entwuerfe/skills_und_klassenbaum.png), Teile A und B: oben die Leiste mit den belegten Plätzen, darunter der Vorrat. Antippen legt auf den nächsten freien Platz, Ziehen tauscht. Einzelheiten nur zum gewählten Skill.
- Passive Skills genauso bedienen. Was noch zu lernen oder zu verschmelzen ist, steht im eigenen Reiter „Lernen“.
- So gebaut: Der Grundskill liegt grau am rechten Ende der Leiste, weil er kommt, wenn kein Platz bereit ist. „Auffüllen“ belegt nur freie Plätze und ändert keine Regeln.
- Eigene Symbole je Skill kommen später. Bis dahin Waffensymbole.

### G2 Klassenrad mit Baum

- [Skizze](entwuerfe/klassenrad_mit_baum.png): Oben dreht sich das Rad mit den Basisklassen. Bleibt es auf einer Klasse stehen, erscheint darunter ihr Baum mit Folgeklassen und verbundenen Klassen. Er wechselt mit jeder Drehung. Ersetzt Teil C der älteren Skizze.
- Ansehen wechselt noch nichts. Antippen eines Baumplatzes wählt die Klasse, der große Knopf unten führt den Wechsel aus oder nennt, was noch fehlt. Dazu nur die Unterschiede der Werte (E4).
- Der Wechsel in jede freigeschaltete Klasse geht direkt, ohne Umweg über die Basisklasse. Das können die Regeln schon.
- Es gilt die Regel des Archivs: Nur die nächste Stufe wird mit Hinweisen gezeigt, alles dahinter bleibt schwarz mit Fragezeichen.
- Klassen mit zwei Eltern stehen in beiden Bäumen.
- So gebaut: Jede Reihe zeigt nur die Folgeklassen der Klasse, die in der Reihe darüber gewählt ist. Breite Bäume (Naturmagier hat elf Folgeklassen) bleiben so lesbar und lassen sich seitlich wischen.

### G3 Neuer Menüstil für das ganze Spiel

Maßgeblich ist der [gemeinsame Entwurf](entwuerfe/menue_stil_final.jpg). Den hat dafür am 31.12.2026 aus den [Abwandlungen des Kartentischs](entwuerfe/kartentisch_varianten.jpg) gewählt:

- **Team und alle übrigen Menüs** wie B, „Holztisch mit Blättern“: Holzrahmen, Landkarte, angeheftete Papierblätter mit runden Ecken, runde Fächer. Die Farbe des Fachs zeigt die Art: Waffen rot, Rüstung blau, Schmuck grün. Gegenstände bekommen eine helle Kontur.
- **Untere Leiste** wie A, „Gemalte Karte“: helles Papier, gemalte Symbole, der aktive Bereich tritt als rotes Siegel hervor.
- **Klassenwechsel** als eigenes, auffälliges Feld, getrennt vom Namensblatt. Es zeigt Klasse und Klassenstufe und öffnet das Klassenrad mit Baum (G2).
- Die gelben Gebäudesymbole in der Stadt bleiben, wie sie sind.
- Die Erfahrungsleiste ist dick, dunkel umrandet und trägt Zahlen. Text steht nur auf ruhigem Grund mit starkem Kontrast.
- Zuerst Stadt, untere Leiste und Team umbauen, dann die übrigen Seiten. E3 übernimmt denselben Stil. Bis G4 gebaut ist, bekommt die Jagd die einfache Karte aus A.

### G4 Weltkarte mit reisenden Teams

Von Den am 31.12.2026 gewünscht, ausdrücklich für später. Im gemeinsamen Entwurf die mittlere und die rechte Ansicht.

- Die Jagd zeigt eine weiter herausgezoomte Weltkarte. Anordnung nach der älteren Weltskizze: rechts die Stadt mit dem Loch, davor der Grünwald, dahinter Berge und Flachland, links Küste und Frosthöhle. Der Fluss läuft durch den Wald zum Loch. „Im Loch“ bleibt eine eigene Ansicht.
- Auf der Karte stehen je Gebiet nur Symbol, Name und Stufenbereich. Unentdecktes bleibt schwarz mit Fragezeichen.
- Teams müssen zu entfernteren Gebieten reisen. Man sieht sie auf der Karte wandern, auch auf dem Heimweg. Erkundet ein Team ein Gebiet, sieht man es dort.
- Antippen öffnet ein Fenster mit dem erkundenden Team, Monstern, Boss und Beute. Monster, Boss und Beute erscheinen erst, wenn sie entdeckt sind.
- Dafür nötig: gespeicherte Entdeckungen je Gebiet und eine Reisephase in `trips`.
- Reisezeiten in der Pilotversion (von Den bestätigt): 5 Sekunden zum Grünwald, 10 Sekunden zur Küste, Berge dazwischen. Für die fertige Fassung denkt er an etwa 30 Sekunden und 4 Minuten, das wird später noch einmal überarbeitet. Die Zeiten gehören deshalb in `data/balance.json` oder `data/areas/`.
- Von Den am 02.01.2027 entschieden: Der Vulkan liegt als Gluthöhlen im Loch. Teams reisen auch bei geschlossenem Spiel weiter, kommen an und warten, gekämpft wird erst wieder bei offenem Spiel.
- Gebaut: `world_map.gd`, `hunt_panel.gd`, `depart` und `call_home` in `game_state.gd`. Reisezeiten in `data/balance.json` „travel“, Ort und Weg je Gebiet (`map_at`, `way`) in `data/areas/`, Bilder aus `tools/menu_style.py`.

### G5 Figuren den Plätzen der Formation zuordnen

- Wunsch von Den am 31.12.2026. Heute bestimmt die Reihenfolge im Team den Platz: Mitglied 1 steht auf Platz 1 und so weiter. Ändern lässt sich das nur durch Entfernen und neues Hinzufügen.
- Auf der Teamseite die Formation groß von oben zeigen, vorn deutlich markiert. Figur auf einen Platz ziehen oder erst Figur, dann Platz antippen. Ist der Platz besetzt, tauschen beide.
- Die Zuordnung wird je Team gespeichert. Beim Wechsel der Formation oder eines Mitglieds behalten die übrigen möglichst ihre Reihe. Alte Spielstände übernehmen die bisherige Reihenfolge.
- Boni eines Platzes (`bonus.slots`) dort anzeigen, sobald es welche gibt. Für ein Team, das unterwegs ist, gilt eine Änderung erst nach der Rückkehr.

## H. Musik und Soundeffekte

Alle Orte, Effekte und Prompts stehen in `tools/sound_library.json`. Dens Auswahl und die Steckbriefe seiner Stücke liegen in der Sammlung `sounds` des Prompt-Tools.

| Nr. | Aufgabe | Stand | Wer |
|---|---|---|---|
| H1 | Tonausgabe im Spiel: Musik je Ort mit weichem Übergang, Effekte, Lautstärke getrennt einstellbar | fertig am 02.01.2027: 46 von 48 Effekten mit freien CC0-Dateien belegt, nach Dateinamen und Länge gewählt, Den hört sie im Reiter „Klang“ durch. Musik bleibt stumm, bis Stücke freigegeben sind. Auf dem Handy noch nicht getestet | Stadt-Agent |
| H2 | Reiter „Klang“ im Prompt-Tool: Liste aller Stücke und Effekte, Prompt zum Kopieren, Stand | fertig am 02.01.2027: Musik nach Ort mit Prompts, Effekte zum Anhören und Bewerten, Steckbriefe für Dens Stücke mit Stammbaum | Stadt-Agent |
| H3 | Audioprüfung Gemini: Darf Musik aus Gemini im öffentlichen Repository liegen und mit dem Spiel weitergegeben werden? Nutzungsbedingungen lesen, Ergebnis mit Link hier eintragen | geprüft am 02.01.2027: Google [beansprucht kein Eigentum](https://policies.google.com/terms) an erzeugten Inhalten, ein Verbot der Weitergabe wurde nicht gefunden, eine ausdrückliche Erlaubnis für Musik aus der App auch nicht. Den entschied am 02.01.2027: Seine MP3s bleiben privat im Projektordner und kommen erst nach geklärter Rechtslage und seiner Zusage ins Repository | Stadt-Agent |

- Das Artefakt nimmt keine Audiodateien an. Dens MP3s liegen privat im Projektordner. Nach der Freigabe kommen sie nach `assets/music/`, mit Eintrag unter `pieces` in `tools/sound_library.json`, danach `python3 tools/sounds.py`.
- Das Repository ist öffentlich. Es dürfen nur Dateien hinein, die einzeln weitergegeben werden dürfen. Quelle und Lizenz je Datei notieren.
- Der Browser spielt Ton erst nach der ersten Berührung ab. Die Webversion lädt Musik erst bei Bedarf als eigene Datei (`MusicDeck`), damit der Start schnell bleibt.

## D. Gelieferte Bilder einbaufertig machen

Freigegeben. Alle Bilder liegen unverarbeitet unter `assets/inbox/`, ein Ordner je Paket. Jede Datei beginnt mit ihrem Kürzel, `bilder.json` nennt Titel, Schlüssel, Notizen und Größe. Regeln für den Eingang: [assets/inbox/README.md](../assets/inbox/README.md).

| Nr. | Paket | Ordner | Bilder | Stand | Wer |
|---|---|---|---|---|---|
| D1 | Wasserfallgrotte | `assets/terrain/source/waterfall_grotto_*.jpg` | 9 | gebaut, von Den am 02.01.2027 vorgezogen | Claude |
| D2 | Berge | `assets/inbox/SH/` | 14 | wartet auf E1 bis E3 | Bilder-Agent |
| D3 | Gluthöhlen | `assets/inbox/VU/` | 14 | wartet auf E1 bis E3 | Bilder-Agent |
| D4 | Küste | `assets/inbox/ST/` | 14 | wartet auf E1 bis E3 | Bilder-Agent |
| D5 | Truhe | `assets/inbox/UE/` | 1 | offen | Bilder-Agent |
| D6 | Schleime | `assets/inbox/MO-SL/` | 18 | offen | Bilder-Agent |
| D7 | Panzerkrabben | `assets/inbox/MO-KB/` | 21 | offen | Bilder-Agent |
| D8 | Drachenartige | `assets/inbox/MO-DR/` | 19 | offen | Bilder-Agent |
| D9 | Mimics | `assets/inbox/MO-MI/` | 7 | offen | Bilder-Agent |
| D10 | Pilze | `assets/inbox/MO-PI/` | 17 | offen | Bilder-Agent |
| D11 | Zonenbosse | `assets/inbox/BO/` | 21 | offen | Bilder-Agent |
| D12 | Knochenwächter | `assets/inbox/MO-KN/` | 20 | offen | Bilder-Agent |
| D13 | Rankenwesen | `assets/inbox/MO-RA/` | 13 | offen | Bilder-Agent |
| D14 | Schatten | `assets/inbox/MO-SC/` | 13 | offen | Bilder-Agent |
| D15 | Steinwesen | `assets/inbox/MO-ST/` | 13 | offen | Bilder-Agent |
| D16 | Wölfe | `assets/inbox/MO-WO/` | 8 | offen | Bilder-Agent |
| D17 | Spinnen | `assets/inbox/MO-SP/` | 5 | offen | Bilder-Agent |
| D18 | Krähen | `assets/inbox/MO-KR/` | 5 | offen | Bilder-Agent |
| D19 | Molche | `assets/inbox/MO-LU/` | 13 | offen | Bilder-Agent |
| D20 | Käfer | `assets/inbox/MO-KF/` | 4 | offen | Bilder-Agent |
| D21 | Horntiere | `assets/inbox/MO-HT/` | 7 | offen | Bilder-Agent |
| D22 | Harpien | `assets/inbox/MO-HA/` | 10 | offen | Bilder-Agent |
| D23 | Hippogreife | `assets/inbox/MO-HG/` | 7 | offen | Bilder-Agent |
| D24 | Chimären | `assets/inbox/MO-CH/` | 7 | offen | Bilder-Agent |
| D25 | Dryaden | `assets/inbox/MO-DY/` | 4 | offen | Bilder-Agent |
| D26 | Basilisken | `assets/inbox/MO-BL/` | 7 | offen | Bilder-Agent |
| D27 | Sahuagin | `assets/inbox/MO-SA/` | 7 | offen | Bilder-Agent |
| D28 | Mottenartige | `assets/inbox/MO-MT/` | 7 | offen | Bilder-Agent |

- **Zuerst Truhe, Monster und Zonenbosse** (D5 bis D28). D1 ist gebaut, mit ruhigem Boden und Dichtem am Rand wie in E1 beschrieben (`data/areas/waterfall_grotto.json`, `tools/grotto_tiles.py`). Die Gebiete D2 bis D4 warten auf E1 bis E3. Pro Paket ein PR.
- **Nach dem Einbau:** das Original mit `git mv` an seinen Platz verschieben und beim Eintrag in `bilder.json` `"moved": "<neuer Pfad>"` und `"imported": true` setzen. Das Prompt-Tool zeigt es dann als eingebaut.
- **Gebiete:** Originale nach `assets/terrain/source/<gebiet>_<art>.jpg`. Der Name steht in `bilder.json` als Schlüssel, zum Beispiel `waterfall_grotto_plants/0`. Vorlage zum Zuschneiden: `tools/shaft_tiles.py` mit `data/areas/collapsed_shaft.json`.
- **Monster:** Vorlage ist `tools/monster_sheets.py`. Jedes Monster hat Referenz, Grundbewegungen und Skills, dazu eigene Bilder als seltene Form und als Sub-Boss. Die Skill-Bogen schneidet `tools/monster_skills.py` zu: Dort eintragen, welche der drei Bewegungen zum Skill gehört. Das Spiel spielt sie dann von selbst ab. Bogen mit vier Designs sind Entwürfe und kommen nicht ins Spiel.
- **Prompt-Tool nachführen:** gelieferte Bogen in `tools/prompt_library.json` unter `sources` eintragen.
- **Noch unvollständig:** Von Knochenfahne (KN22), Knochenschild (KN23) und Knochenhexer (KN24) gibt es erst die Referenz. Bei Wolf, Krähe und Spinne ist der Skill-Bogen neu, die Grundbewegungen sind schon im Spiel.
- **Hinweise von Den:** Bei der Löwenchimäre (CH1.3) fehlt in manchen Posen der zweite Kopf (Ziege), nur Posen mit Ziegenkopf verwenden. Bei der Turmchimäre (CH3.2) sind in manchen Posen die Hände vertauscht oder der Schild fehlt, diese Posen auslassen.
- **Schon eingebaut:** Keiler (HT1), Hornkäfer (KF1), Lamellenpilz (PI4), Pfützenschleim (SL5), Staubmotte (MT1), Wurzelschreck (RA3), Geröllwesen (ST1), Blitzwidder (HT2), Steinblick-Basilisk (BL1), Feldhippogreif (HG1), Klippenharpyie (HA1), Ertrunkener Matrose (KN4), Sturmmöwe (KR4), Felskrabbe (KB1), Sandkrabbe (KB4), Anglerpriester (SA2), Glutechse (DR1), Feuermolch (LU4), Grottenmolch (LU1), Turmchimäre (CH3) und Kugelfischwache (SA3), jeweils die normale Form. Zuordnung, Reihenfolge und Anleitung: [MONSTER_GEBIETE.md](MONSTER_GEBIETE.md). Den hat diese Zuordnung am 02.01.2027 freigegeben.
- **Umfang:** zuschneiden, ablegen und testen. Neue Gebiete, Werte und Beute erst nach Rückfrage freischalten.
- Ist ein Bild unbrauchbar, im PR das Kürzel und den Grund nennen. Dann wird es neu erzeugt.

„Bilder-Agent“ ist der zweite Agent, der auch die Klassenfiguren eingebaut hat.
