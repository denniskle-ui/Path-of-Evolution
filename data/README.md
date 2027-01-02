# Spieldaten

Alle Inhalte (Klassen, Skills, Fusionen, Items, Traits, Inherent-Effekte) liegen hier als JSON.
Jeder Ordner ist eine Kategorie; jede `.json`-Datei darin enthält ein Array von Einträgen mit eindeutiger `id`.
Neue Inhalte = neue Einträge oder neue Dateien, **kein Code nötig**. `DataRegistry` lädt alles beim Start.

| Ordner | Inhalt |
|---|---|
| `classes/` | Klassen inkl. Stat-Skalierung, Waffentypen, Slots |
| `skills/` | Basis-Skills (aktiv/passiv), Skalierung, Reichweite, Fläche |
| `fusions/` | Fusionsrezepte (2 Skills → klassengebundener Fusions-Skill) |
| `items/` | Ausrüstung und Items; `teaches` = Skills, die man darüber lernt. `samples.json` = Test-Items (nur über Einstellungen) |
| `item_categories/` | Filterbaum des Inventars: Gruppe → Untergruppe (`parent`) → Typ. Items zeigen per `weapon_type` / `item_type` auf einen Typ. `stack`, `color`, `icon` werden vererbt |
| `races/` | Rassen: `figures` / `figure` = Figur je Klasse / für alle übrigen Klassen. Noch ohne Regeln |
| `traits/` | Persönlichkeits-Traits (1 pro Charakter) |
| `inherent/` | Inherent-Effekte (3 Slots, via Vererbung/Mutation/Events), noch ohne Wirkung |
| `monsters/` | Gegner: Stat-Skalierung, Element, Angriff, eigener Skill, EP, Beute-Tabelle |
| `areas/` | Jagdgebiete: Stufenbereich, Gegnergruppen mit Gewichtung; mit `explore` fortlaufende Erkundung (Gruppen je Karte, Gruppengröße, Truhen, `secret_*`: versteckte Schalter mit Geheimkammer, öfter mit Klassen mit `finds_secrets`); `place: hole` = im Loch; `terrain.surroundings.front` = Boden zum Betrachter hin (Meer, Lava). Alle fünf Gebiete lassen sich fortlaufend erkunden |
| Boss (`monsters/bosses.json`, `skills/bosses.json`) | Monster mit `boss`: `break` = Anteil der LP, der als Schaden beim Ausholen den großen Skill abbricht. Betäuben, Festhalten und Bannen kosten Bosse nur Zeit (`balance.json` → `combat/boss/held`). Gebiet `boss`: `monster`, `level`, `map` (letzte Gruppe dieser Karte), `first` (einmalige Belohnung) |
| `characters/` | Start-Team: Name, Klasse, Waffe, Affinität |
| `sprite_layers/` | Grafik-Ebenen (vom Import-Skript erzeugt): id + Zeichenreihenfolge `z` |
| `town/` | Stadt: Gebäude (`opens` = Reiter, der sich öffnet, `marker`, `door`), Bewohner, Tiere, Lichter, Uhrzeiten für den Abend, begehbare Felder (`grid`, halbe Kacheln), Verkäufer an den Ständen (`vendors`), Brücken (`bridges`: Mitte und halbe Größe), Gehege (`paddock`: eigenes Feld in Vierteln, `rooms` = offene Unterstände, `gates` = dunkle Eingänge). Bilder in `assets/town/` |
| `quests/` | Nebenquests: `giver` (Haus), `after` (vorherige Quests), `items` zum Abgeben, `finds` (Fundstücke je Gebiet mit Chance, `escort` = geht bei einer Niederlage verloren), Belohnung: `class`, `opens` (Haus), `reward` (Item) |
| `interiors/` | Gebäude von innen: je Ausbaustufe ein Bild des ganzen Hauses (`assets/town/interior/<id>_<Stufe>.png` mit Tiefenbild), begehbare Felder, Feuer, Räume (`views`), Platz der Person (`keeper`) und ihre Möglichkeiten (`actions`: buy, sell, team, talk, cook, devices, potions, companions, forge, gems, book). `class` = Handwerksklasse des Hauses, `options` = Vorrat für die nächsten Jagden (`stage`, `items`, `hunts`, `bonus`, `immune`, `rules`, `mods`; `one` = nur einmal je Team), `forge` = was hier aufgewertet wird (`kinds`) und das Material je Schritt (`items`). Aufgewertete Items haben eigene Ids wie `old_sword+2x1:ruby` (Qualität, Zusatzplätze, Edelsteine), siehe `ItemForge` |
| `sounds/` | Klang: je Ort das Musikstück (`piece`, ohne eigenes das von `like`) und das Hintergrundgeräusch (`ambience`), je Effekt Dateien aus `assets/sounds/` und Lautstärke. Erzeugt von `tools/sounds.py` aus `tools/sound_library.json`, nicht von Hand ändern |
| `credits/` | Autoren und Lizenzen der Grafiken (vom Import-Skript erzeugt) |
| `i18n/` | **Alle Texte** auf Englisch (`en`) und Deutsch (`de`), siehe unten |
| `balance.json` | **eine** Datei (kein Array) mit allen Formeln und Kurven, Kommentare in `_info` |

## Die wichtigsten Stellschrauben

| Was | Wo |
|---|---|
| Stat-Zuwachs pro Charakterstufe | `balance.json` → `character.base_stat_per_level` |
| EP-Kurven (Charakter, Klasse, Skill) | `balance.json` → `xp_first_level`, `xp_growth` |
| Bonus durch Klassenstufe | `balance.json` → `class_level.bonus_factor` |
| Treffer, Krit, Verteidigung | `balance.json` → `combat` |
| Element-Vorteile | `balance.json` → `elements.matrix` |
| Fusion übernimmt X % XP | `balance.json` → `learning.fusion_xp_inherit` |
| Skill-%, Reichweite, Fläche, Abklingzeit (in Takten) | `skills/*.json` → `scaling`, `range`, `area`, `cooldown` |
| Gewicht eines Skills (Wartezeit danach) | `skills/*.json` → `weight`: `light`, `medium` (Standard), `heavy`, `master` (holt vorher aus). Grundskills sind leicht |
| Zeitleiste: Takt, Wartezeiten, Tempo-Grenzen, Ausholen | `balance.json` → `combat/timeline` |
| Einsätze bis gelernt | `skills/*.json` → `learn.count` |
| Klassen-Skalierung, Waffen, Start-Slots | `classes/*.json` |
| Monster-Stärke und Drop-Chancen | `monsters/*.json` → `stat_scaling`, `hp_multiplier`, `loot` |
| Tempo von Stufen und Skills, Chance auf Ausrüstung je Monster | `balance.json` → `progress`, `learning`, `loot`, messen mit `tools/measure_progress.gd` |

Grundskill: jede Klasse hat mit `basic_skill` einen schwachen, neutralen Skill ohne Abklingzeit (`skills/basic.json`, `kind: basic`),
der nicht zu den 5 Slots zählt. Waffen verändern ihn über `items` → `attack`: `power` multipliziert den Skill-%, `range` ersetzt
die Reichweite, ein `element` ungleich `physical` färbt ihn ein (Köcher: `arrow_element`). Bei Monstern ist `attack` der Grundskill selbst.

Monster-Skills (`skills/monsters.json`, `kind: monster`, nicht lernbar): `monsters` → `skills` nennt Skill-IDs oder
`{ "skill", "condition", "value", "target" }`. Zusätzliche Skill-Felder, die auch Klassen-Skills nutzen können:

| Feld | Wirkung |
|---|---|
| `leap: true` | springt erst auf ein freies Feld neben dem Ziel (`range` = Sprungweite) |
| `hits: 2` | mehrere Schläge hintereinander, jeder würfelt Treffer und Krit einzeln |
| `drain: 0.6` | heilt den Angreifer um 60 % des Schadens |
| `center: "self"` | Fläche liegt um den Angreifer statt um das Ziel |
| `status` | `{ "id", "rounds", "stat", "pct" oder "add" }` ändert einen Wert, `{ "id", "rounds", "damage": 0.25 }` kostet pro Takt 25 % des Skill-Werts (z. B. STR) an LP. `rounds` = Dauer in Takten, gleicher Status stapelt nicht. Name: `i18n` → `status.<id>` |

`passives` eines Monsters: `{ "<name>": { "rules", "mods" } }`, immer aktive Eigenheiten, Format wie bei Klassen.

Gebiet `explore.monsters`: `[ID, Gewicht]` oder `[ID, Gewicht, { "levels": [min, max], "off": [Skills oder Eigenheiten] }]`.
`levels` ersetzt für dieses Monster die Stufen des Gebiets, `off` schaltet etwas nur in diesem Gebiet ab.

`slot_rule` (`condition`, `value`, `target`) = Regel, mit der ein Skill beim Anlegen des Items in einen freien Slot gesetzt wird.
Klassen-Skills stehen in `skills/stage1_class.json`; `teaches` wirkt bei Waffen und Nebenhand-Items (Giftköcher).

Projektile (`effects/`) mit `per_tile: true` fliegen auf jedes Feld der Fläche (Pfeilregen).

Unterstützung und Sonderfälle (`skills/stage1_class2.json`):

| Feld | Wirkung |
|---|---|
| `targets: "allies"` / `"self"` | Ziel sind Verbündete (inkl. sich selbst) bzw. nur der Anwender statt Gegner. Bedingungen und Zielwahl der Slots gelten dann für sie |
| `heal: true` | heilt um Skill-% × Stat statt Schaden; nur, wenn das Ziel verletzt ist |
| `reach: true` | Stangenwaffe: Nahkampf über mehrere Felder. Reichweite = die größere von Skill und Waffe (`items` → `attack.range`, Speer `[1, 2]`, Pike `[1, 3]`) |
| `area: "line"` | trifft alle Felder in gerader Linie bis zur Reichweite, Ziel muss in derselben Reihe oder Spalte stehen |
| `crit_bonus: 0.25` | zusätzliche Krit-Chance |
| `steal: 0.35` | Chance pro Treffer, einem Monster ein Item seiner Beute-Tabelle zu stehlen (einmal pro Monster) |
| `status.counter: 1.0` | Riposte: schlägt nach jedem körperlichen Angriff in Reichweite mit 100 % zurück |
| `hit_bonus: -0.15` | zusätzliche Trefferchance (negativ = trifft seltener) |
| `status.taunt` | Provozieren: das Ziel darf nur noch den Anwender angreifen (Flächen treffen weiter alle) |
| `status.cover: 0.4` | Deckung: der Anwender übernimmt 40 % des Schadens, solange er direkt neben dem Geschützten steht |
| `trap: true`, `trap_range: 3` | legt eine Falle auf den Laufweg des Ziels, höchstens 3 Felder entfernt. Wer hineinläuft, bleibt stehen und wird getroffen. Flieger und Verbündete nicht |
| `requires_offhand: ["shield"]` | nur mit passender Zweithand nutzbar. Klassen mit `auto_offhand` legen sie beim Wechsel selbst an |
| `status.per_level` | Zuwachs von `counter`, `cover`, `taken`, `dealt`, `ward`, `mark`, `parry_spell` bzw. `pct` pro Skillstufe |

Folgeklassen (`classes/stage2_spec*.json`, `skills/stage2_spec*.json`, Logik `src/core/learning/class_rules.gd`):

| Feld | Wirkung |
|---|---|
| Klasse `parents` | Vorgänger. Die Klasse darf deren gebundene Skills und Fusionen mitbenutzen |
| Klasse `requires` | `classes` (Klassenstufe je Vorgänger), `skills` (einmal gelernt oder fusioniert), `deed` (`id`, `count`): Taten aus Kämpfen, Texte `deed.<id>`. Ohne `requires` ist die Klasse von Anfang an offen |
| Klasse `trait` | Eigenheit, Wirkung in `combat_simulator.gd`: `wide_blade`, `oath`, `changing_arrow`, `echo`, `blood_price`, `charged_blade`; Texte `class_traits.<id>` |
| `learn: {type: "deed", deed, count}` | passiver Skill, der durch Taten in der aktiven Klasse gelernt wird |
| Passiv `effect` | `push` (Chance wegzustoßen), `hit_aura` (Trefferchance für Nachbarn), `vs_weakened`, `vs_weakness`, `self_heal`, `flow` (Zauber kürzt die Abklingzeit der Klingenskills) |
| `area: "sweep"` | Ziel und die beiden Felder daneben |
| `chain: 0.5` | springt mit 50 % auf einen Gegner neben dem Ziel über, bei Nässe auf zwei |
| `targets_max: 3` | je ein Schuss auf bis zu drei Gegner in Reichweite |
| `pierce`, `strip` | ignoriert Verteidigung, entfernt Schutz (Deckung, weniger Schaden, Verteidigungs-Boni) |
| `avenge: 0.5` | stärker, wenn das Ziel gerade einen Verbündeten angegriffen hat |
| `cost_hp: 0.06` | kostet Lebenspunkte |
| `element: "last"` | Element des eigenen letzten Zaubers |
| `status.mods` / `dealt` / `taken` | mehrere Stats auf einmal / mehr oder weniger Schaden verursacht / erlitten |
| `status.ward` / `mark` / `silence` / `parry_spell` | Schutz gegen das zuletzt erlittene Element / Angreifer heilen sich / nur Grundskill / schwächt den nächsten Zauber und lädt die Klinge |
| `opens`, `spends: 0.35` | Blößen (Merkmal `openings`, `duel`): Stiche öffnen bis zu 3, ein Abschluss verbraucht sie und wird je Blöße 35 % stärker |
| `lone`, `vs_flying`, `in_shadow` | stärker gegen allein stehende Ziele, gegen Flieger, wenn Anwender oder Ziel im Schatten steht |
| `payback`, `knockback`, `heal_weakest`, `drain_missing` | Schaden zurückgeben, den man für andere genommen hat; wegstoßen; schwächsten Verbündeten heilen; sich heilen je nach fehlenden LP |
| `cleanse`, `spread`, `duel`, `shade`, `others` | negativen Zustand lösen; Gifte überspringen lassen; Zweikampf; Schatten legen; nur Verbündete ohne den Anwender |
| `area: "behind"` / `"diamond_2"` / `"shadows"` | Ziel und das Feld dahinter / alles bis 2 Felder / alle eigenen Schattenfelder |
| `status.untargetable` / `bite` / `grow` / `jealous` / `once` | nicht angreifbar / Schaden bei jedem eigenen Angriff / `pct` wächst jeden Takt / doppelt, wenn jemand anderes angegriffen wird / Deckung nur für einen Treffer |

Alle übrigen Klassen (`*/stage3.json`, `minions/minions.json`, Logik `src/core/combat/battle_effects.gd`): Merkmale, passive und aktive Skills sind Daten aus Regeln, nicht eigener Code.

| Feld | Wirkung |
|---|---|
| Klasse / passiver Skill `rules` | `[{ "on": Ereignis, "if": {Bedingungen}, "do": [Aktionen] }]`. Ereignisse: `start`, `beat`, `hit`, `crit`, `kill`, `hurt`, `dodge`, `miss`, `block`, `skill`, `fall`, `ally_fall`, `ally_hurt`, `death`, `push`, `spawn`, `save`, `stole` |
| Klasse / Skill `mods` | `{ "add", "as": dmg / def / hit / dodge / crit / heal, "if", "per", "cap", "aura": beside / team }`. `per` zählt z. B. `minions`, `hostile`, `dist`, `walked`, `missing`, `charge:<name>`, `stack:<name>` |
| `if` | u. a. `el`, `kind` (basic, skill, spell, weapon, shot, thrust, support, attack), `has` / `self_has` (Zustand), `hp`, `t_hp`, `near`, `allies_near`, `dist`, `still`, `contact`, `fallen`, `beats`, `charge`, `charge_below`, `minions`, `in_zone`, `t_zone`, `crit`, `chance`, `once`, `per_beat`, `every`. Bereiche als `[von, bis]` |
| Aktion `do` | `status`, `unstatus`, `cleanse`, `heal`, `shield`, `hit`, `reflect`, `charge`, `spend`, `stack`, `cooldown`, `turn`, `delay_turn`, `push`, `pull`, `swap`, `zone`, `summon`, `dismiss`, `together`, `betray`, `tame`, `steal_buff`, `dispel`, `extend`, `spread_status`, `echo`, `copy`, `opening`, `blade`, `drain`, `share_damage`, `pick`, `grow`, `rise`. Ziel über `to`: `self`, `t`, `allies`, `weakest`, `near`, `near_t`, `enemies`, `minions`, `with:<Zustand>` ... |
| Skill `also` / `on_hit` / `pre` | Aktionen nach dem Einsatz / je Treffer / davor |
| Skill `zone` | Feld auf dem Boden: `kind`, `rounds`, `x` (Schaden je Takt), `heal`, `status` (Gegner), `buff` (Verbündete), `spread`, `once` (löst beim Betreten aus) |
| Skill `summon` | `minion` (`data/minions`), `n`, `max`, `rounds`, `power`, `hp`. Wer nur noch Helfer hat, hat verloren |
| Skill `area: wilds`, `windup` | `wilds` = alles im Umkreis außer neben Bäumen, Felsen und Wänden, die Felder werden beim Ausholen rot markiert. `windup` = eigene Ausholzeit in Takten |
| Skill `needs` | wird nur eingesetzt, solange die Bedingungen gelten |
| Skill `delay` | schlägt erst nach so vielen Takten ein, das Feld ist vorher markiert |
| `element: "weakest"` | nimmt ein Element, gegen das das Ziel schwach ist |
| `status` | zusätzlich `acc`, `crit`, `easy` (wird leichter getroffen), `healing`, `sealed`, `wakes`, `taunts`, `hunted`, `spent`, `max` + `full` (Schichten), `rules` |
| `class_bound` | eine Klasse oder eine Liste |
| Klasse `requires.any` | eine der Klassenstufen genügt |
| Klasse `move`, `slow_hands`, `follow`, `craft` | mehr Schritte / längere Pausen / verzögerte Schläge folgen dem Ziel / Handwerksklasse |

Nebenwirkungen und Regeln wachsen je Skillstufe um 5 %. Die Werte sind Startwerte aus Probekämpfen, die Handwerksklassen öffnen sich über die Nebenaufträge.
Platzhalter-Figuren `standin_<klasse>` teilen sich vorhandene Bilder; `recolor` in `sprite_layers` färbt sie beim Laden um. Bilder der Helfer: `tools/minion_art.py`.

Merkmale der Basisklassen: `steadfast`, `focus`, `steady_hand`, `overflow`, `keep_away`, `bare_hands`, `opportunity`, `herb_pouch`, `shield_wall`, `axe_lore`, `patience`.
Blocken: Schilde haben `block` (Chance, 0.05 bis 0.15), dazu kommen die passiven Wirkungen `block`, `firm_stance` und `spikes`. Ein Block senkt körperlichen Schaden um 60 %, höchstens 60 % Chance. `unblockable` (Skill), `status.no_block` und `status.shield_up` steuern Ausnahmen, die Tat `block` zählt mit.
Weitere Merkmale: `openings`, `duel`, `high_jump`, `giving_hands`, `poison_mix`, `bodyguard`, `shadow_trail`. Weitere passive Wirkungen: `kill_heal`, `landing`, `calm`, `long_poison`, `second_wind`, `silent`.

Klassen-Felder: `figure` = Figur (`sprite_layers`) für alle ohne eigenes `alt_sprites`-Bild dieser Klasse;
`unarmed: true` = kämpft auch ohne Waffe voll (Faustkämpfer). Platzhalter-Figuren und -Waffen erzeugt `tools/standin_art.py`.

Flächen: `single`, `square_3x3`, `plus`, `line`, `diamond_3` (3 Felder Umkreis). Bedingungen und Zielwahl der Slots stehen in `src/core/combat/battle_rules.gd`.

Die Einträge sind Platzhalter für Stufe 1, Werte sind nicht balanciert.
`tests/run_tests.gd` prüft, dass alle Verweise (Fusionen, `teaches`, Beute, Gegnergruppen, Start-Slots) auf existierende IDs zeigen.
Ein Tippfehler in einer ID lässt also den CI-Lauf rot werden, statt still im Spiel zu fehlen.

## Waffen-Bilder (KI)

Waffen haben ein eigenes Bild, getrennt von der Figur (`items` → `art`): `sprite` = Bild in der Hand (1:1, diagonal,
Griff unten links), `icon` = Inventar-Symbol, `size`, `grip` = erster Schätzwert des Griffpunkts in Pixeln,
Bögen zusätzlich `drawn` (gespannte Sehne). Import aus einem KI-Sheet (Magenta-Hintergrund, Items in Reihen):
`python3 tools/ai_weapon_import.py <sheet.jpg> <namen> --size 22 [--grip bow]` (Stäbe und Speere `--grip diagonal:0.4`, Laternen `top`;
Leuchtränder in Magenta entfernt das Skript selbst), Quellbilder in `assets/sprites/weapons/source/`.

## Texte und Sprachen (i18n)

Kein spielerseitiger Text steht im Code oder in den Datendateien, alles liegt in `i18n/*.json`:
`{ "id": "<schlüssel>", "en": "...", "de": "..." }`. Englisch ist Standard, umschaltbar im Tab Einstellungen
(wird im Spielstand gespeichert).

- Namen von Inhalten folgen dem Schema `<ordner>.<id>`, z. B. `skills.slash`, Beschreibungen `<ordner>.<id>.desc`,
  Monster-Angriffe `monsters.<id>.attack`. Neuer Skill = Eintrag in `skills/` **und** Name in `i18n/content.json`.
- Oberfläche, Kampflog und Meldungen: `i18n/ui.json`, Hilfe-Tab: `i18n/help.json`.
- Platzhalter in geschweiften Klammern (`{name}`, `{level}`) werden vom Code gefüllt und dürfen in der Übersetzung umgestellt werden.
- Weitere Sprache: Spalte (z. B. `"fr"`) ergänzen und in `src/core/i18n/loc.gd` → `LANGUAGES` eintragen.
- Die Tests prüfen, dass jeder Schlüssel beide Sprachen hat und jeder Inhalt einen Namen.

## Figuren-Grafik (Baukasten)

Jede Figur wird aus Ebenen zusammengesetzt (`src/core/character/appearance.gd`):
Körper + Kopf (`characters/*.json` → `body`), Haare (`characters` → `hair`), Kleidung der aktiven Klasse
(`classes` → `outfit.male` / `outfit.female`) und Waffe (`items` → `sprite`). Neue Klasse = neue Outfit-Liste, kein Code.

Neue Ebenen kommen aus dem [LPC Character Generator](https://github.com/LiberatedPixelCup/Universal-LPC-Spritesheet-Character-Generator):
Eintrag in `tools/lpc_manifest.json` ergänzen, dann `python3 tools/lpc_import.py <Pfad zum LPC-Checkout>`.
Das Skript schreibt die PNGs nach `assets/sprites/lpc/` und aktualisiert `sprite_layers/` und `credits/`.
Lizenz: CC-BY-SA 3.0 / OGA-BY 3.0 / GPL 3.0, Autoren müssen genannt werden (passiert im Tab Hilfe).

## Rüstungsfarben (KI-Figuren)

Rüstungen (`item_type` heavy_armor / light_armor / robe, erlaubt über `armor_types` der Klasse) färben
die KI-Figur um, statt eigene Sheets zu brauchen. Das Battle-Sheet in `data/sprite_layers` nennt seine
Farbgruppen als HSV-Bereiche (`"color_groups": { "armor": { "hue": [von, bis], "sat": [..], "val": [..] } }`),
das Item sagt, was damit passiert: `"art": { "recolor": { "armor": { "hue": 0.12, "sat": 1.0, "sat_add": 0.45, "val": 1.1 } } }`
(hue = neuer Farbton 0-1, sat/val = Faktoren, sat_add = Sättigung dazu, nötig für graues Metall).
Ohne `recolor` bleiben die gezeichneten Farben. Umsetzung: src/core/character/sprite_recolor.gd.
