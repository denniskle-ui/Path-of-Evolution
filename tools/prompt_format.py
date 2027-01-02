"""One format for all image prompts: the same sections in the same order, every rule stated once.

  TASK            what to draw, one or two sentences
  IMAGES          what each attached image is for (Image 1, Image 2 ...) and what must not be taken from it
  RACE            race features and rules (races only; first the body, then the clothes)
  CLASS           class, mood, outfit; in the sheets only what has to stay the same
  MONSTER         kind of monster, what the designs have in common (monsters only, instead of RACE and CLASS)
  CHANGES         corrections and alternative designs only
  HER LOOK        female figures only
  {traits}        properties picked on the page (tools/prompt_traits.json)
  HANDS           hand pose, no weapon
  VIEWS / SHEET   the two views of a reference, or the rows and cells of a sheet
  SIDES           which arm is on which side of the image
  SIZE            proportions and height
  STYLE           the same text everywhere
  BACKGROUND      the same text everywhere

Monsters: TASK, IMAGES, MONSTER, CHANGES or CONTENT, {traits}, VIEWS or SHEET, SIZE, STYLE, BACKGROUND.
Items and map objects: TASK, IMAGES, CONTENT, SHEET, SHAPE, SIZE, STYLE, BACKGROUND.
The data comes from tools/prompt_library.json ("prompt" of a class, item or map entry; race texts), tools/race_ideas.json.
"""
import re

ORDER = ["TASK", "IMAGES", "RACE", "CLASS", "MONSTER", "CHANGES", "HER LOOK", "MY OWN CHOICES", "CONTENT", "HANDS", "VIEWS", "SHEET", "SIDES", "SHAPE", "SIZE", "STYLE", "BACKGROUND"]
TRAITS = "{traits}"

PIXELS = "classic 16-bit pixel art, detailed shading, dark outline"
GRID = "STRICT PIXEL GRID: every pixel is a perfect square block on one strict grid, no anti-aliasing, no blur."
STYLE = PIXELS + ", isometric 3/4 view from above. " + GRID
STYLE_ITEMS = PIXELS + ". " + GRID
BACKGROUND = "one plain flat magenta (#FF00FF) without floor tile, shadow, glow, motion lines, effects or text."

GRIP = "RIGHT hand: a closed fist with a small gap, as if gripping an invisible handle. LEFT hand: relaxed and empty."
SAME_AS_REFERENCE = "Look, clothes, colors, size and proportions stay exactly as in Image 1."
FEMALE_LOOK = "her own friendly, confident face, slightly softer features and a slightly longer hairstyle that stays BEHIND the shoulders"


def build(sections: dict) -> str:
    """{section: text} -> prompt in the fixed order. Lists are lines that start with "- "."""
    unknown = set(sections) - set(ORDER)
    if unknown:
        raise ValueError("unknown section: " + ", ".join(unknown))
    out = []
    for head in ORDER:
        text = sections.get(head)
        if text:
            out.append(text if head == "MY OWN CHOICES" else head + ": " + text)
    return "\n".join(out).replace(TRAITS + "\n", TRAITS)  # the page fills it with whole lines


def lines(first: str, *points: str) -> str:
    return "\n".join([first] + ["- " + p for p in points if p])


def images(*texts: str) -> str:
    return "\n".join([""] + ["- Image %d%s" % (n, t) for n, t in enumerate(texts, 1)])


# ---------------------------------------------------------------- figures

def hands(cls: dict, sheet: bool, back: bool = False) -> str:
    text = (cls.get("back", {}) if back else {}).get("hands") or cls.get("hands", GRIP)
    seen = "Both hands are clearly visible%s and never hidden by body, sleeves or hair." % ("" if sheet else ", slightly away from the body,")
    return (text + " " + seen + " He holds NOTHING: no " + cls["no"] + ", not in the hands and not on the back."
            + (" Where a row in SHEET describes another hand pose, the row counts." if sheet else ""))


def class_text(cls: dict, race: dict | None) -> str:
    """The class in a design prompt. Races get the outfit without the parts that would hide or contradict their features."""
    human_head = race is None or race.get("human_head")
    leave_out = (race or {}).get("leave_out", []) + ([] if race is None else ["headgear"])
    outfit = [cls["outfit"]] + [cls[k] for k in ("headgear", "gloves", "shoes") if cls.get(k) and k not in leave_out]
    return lines(("a young " if race is None else "an adult ") + cls["title"] + ", " + cls["mood"] + ".",
                 "Look: " + cls["look"] + "." if human_head else "",
                 "Outfit: " + ", ".join(outfit) + ".",
                 "" if race is None else "The clothing is made by his people: keep the kind of clothing and the main colors of the class, but change cut, material and ornaments so that they fit the body and the home of the race.",
                 "Readable as this class at small size: clear silhouette, 3 to 4 main colors.")


def race_text(race: dict) -> str:
    return lines(race["design"],
                 "" if race.get("human_head") else "First build the body from these features, then dress it. The race must be recognizable by its outline alone: make the features big and bold in head, body and limbs, never a human in a costume.",
                 "Where race and outfit clash, the race wins: nothing covers the head and its features, hats and helmets of the class are left out, hoods lie down behind the neck, bare feet stay bare.",
                 "He is a person with a mind of his own in posture, clothing and look, NOT a wild animal or a monster. His hands have clear, separate fingers.",
                 "Anything that shines is drawn with brighter solid pixels only. No pink or magenta on the figure, not even at the edges.",
                 "Original design, not a copy of any existing game character.")


def style_image(race: dict | None) -> str:
    """What Aron's picture is for: humans share his build, races must not be traced from him."""
    if race is None:
        return " (Aron, the warrior): use it ONLY for pixel size, outline, shading, palette, body height and proportions. The new character is a clearly different person from the same game."
    if race.get("human_head"):
        return " (Aron, the warrior, a human): use it ONLY for pixel size, outline, shading, palette and the two viewing directions. Do NOT reuse his face, hair or clothes."
    return " (Aron, the warrior, a human): use it ONLY for pixel size, outline, shading, palette and the two viewing directions. Do NOT trace or reuse his body, legs, face, skin, hair or armor."


SECOND = {
    "people": " (if attached, another person of the same people): copy race features, body shape, size and proportions exactly, but NOT face, clothes, bag or accessories.",
    "human": " (if attached, the human version of this class): it only shows the job and the main colors. Do NOT copy body, face or the cut of the clothes.",
    "earlier": " (if attached, my earlier design): do NOT copy it, the new design must look different at first glance.",
}


def views(them: str = "him") -> str:
    return lines("draw %s twice side by side in the same relaxed ready pose. Left: facing down-right. Right: facing up-right, seen from behind." % them,
                 "Both views show the same person: head, body and clothes have the same shapes and colors, both arms have the same pose.",
                 "Everything worn on one side of the body (bag, pouch, strap, knot, shoulder plate) stays on that side: what is on the LEFT side of the image in the front view is on the RIGHT side of the image in the back view.")


def size_design(race: dict | None) -> str:
    body = (race or {}).get("body")
    if not body:
        return "about 3 heads tall, same total height as the character in Image 1."
    return body["heads"][0].lower() + body["heads"][1:] + ". " + body["height"][0].upper() + body["height"][1:] + "."


def size_sheet(race: dict | None) -> str:
    body = (race or {}).get("body")
    return (body["sheet"][0].lower() + body["sheet"][1:] if body else "about 3 heads tall, proportions exactly as in Image 1") + ", the same size in every cell."


def finish(sections: dict, size: str) -> str:
    return build({**sections, "SIZE": size, "STYLE": STYLE, "BACKGROUND": BACKGROUND})


def design(cls: dict, race: dict | None, second: str = "") -> str:
    return finish({
        "TASK": "Design a NEW original character: one %s%s, shown in two views." % (cls["title"], " of the race described below" if race else ""),
        "IMAGES": images(style_image(race), *([SECOND[second]] if second else [])),
        "RACE": race and race_text(race), "CLASS": class_text(cls, race), "MY OWN CHOICES": TRAITS,
        "HANDS": hands(cls, False), "VIEWS": views()}, size_design(race))


def alternative(cls: dict, race: dict | None) -> str:
    return finish({
        "TASK": "Design an ALTERNATIVE original character: one %s%s, shown in two views." % (cls["title"], " of the race described below" if race else ""),
        "IMAGES": images(style_image(race), SECOND["earlier"]),
        "RACE": race and race_text(race),
        "CLASS": class_text(cls, race).replace("- Outfit:", "- Outfit, only the first idea:", 1).replace("- Look:", "- Look, only the first idea:", 1),
        "CHANGES": lines("", "Keep the class%s and the mood." % (", the race" if race else ""),
                         "Change clearly: " + ("" if race and not race.get("human_head") else "face, hairstyle, ") + "cut and layers of the clothing, main colors and accessories.",
                         "My wishes, they win over the first idea: {wish}"),
        "MY OWN CHOICES": TRAITS, "HANDS": hands(cls, False), "VIEWS": views()}, size_design(race))


def redraw(cls: dict) -> str:
    """A finished figure gets a reference without weapon."""
    return finish({
        "TASK": "Redraw the attached character WITHOUT any weapon, shown in two views.",
        "IMAGES": images(" (the finished character): keep face, hair, clothes, colors, size and proportions exactly."),
        "CLASS": cls["title"] + ".", "MY OWN CHOICES": TRAITS, "HANDS": hands(cls, False), "VIEWS": views()},
        "about 3 heads tall, same total height as the character in Image 1.")


def correction(cls: dict, race: dict, fixes: list, keep: str = "", third: str = "") -> str:
    """Repairs a delivered design; with "keep" everything except that is designed anew."""
    if keep:
        task = "Redraw the attached design as a clearly NEW version, shown in two views."
        first = "KEEP exactly: " + keep + ". REDESIGN boldly every point of this list, the old look of these parts must be gone:"
    else:
        task = "Redraw the attached design as a CORRECTED version, shown in two views."
        first = "keep face, expression, clothes, colors and both views exactly. Change ONLY the points of this list:"
    return finish({
        "TASK": task,
        "IMAGES": images(" (my design): the character to redraw.",
                         " (Aron, the warrior, a human): use it ONLY to compare body height and pixel size, copy nothing else from it.",
                         *([" (a second design): " + third] if third else [])),
        "CLASS": cls["title"] + ".",
        "CHANGES": first + "\n" + "\n".join("%d) %s" % (n, f) for n, f in enumerate(fixes, 1)),
        "MY OWN CHOICES": TRAITS if keep else "", "HANDS": hands(cls, False), "VIEWS": views()},
        "same total height as in Image 1." if not keep else "same total height as in Image 1, body build as described in CHANGES.")


CELLS = "Same size in every cell, feet on one line (except when jumping, kneeling or lying), even spacing, figures never touch."
FIRST_CELL = "Cell 1 of every row is the standing pose%s, the frames of the row follow from cell 2. Unused cells stay empty."


def right_arm(view: str) -> str:
    return "his RIGHT arm is on the %s side of the image, his LEFT arm on the %s side." % (("LEFT", "RIGHT") if view == "front" else ("RIGHT", "LEFT"))


def same_figure(cls: dict, details: str) -> str:
    return lines(cls["title"] + ". " + SAME_AS_REFERENCE, *([details.replace("\n", " ")] if details else []))


def walk(cls: dict, race: dict | None, details: str = "") -> str:
    return finish({
        "TASK": "Create a WALK animation sheet of the attached character.",
        "IMAGES": images(" (the character reference): the exact look in both views."),
        "RACE": race and race["frames"], "CLASS": same_figure(cls, details), "MY OWN CHOICES": TRAITS, "HANDS": hands(cls, True),
        "SHEET": lines("4 rows with 5 cells each, one figure per cell. Cell 1 of every row is the standing pose from Image 1, cells 2 to 5 are one walk cycle.",
                       "Row 1: walking down-right (variant A).", "Row 2: walking down-right (variant B, same motion).",
                       "Row 3: walking up-right, seen from behind (variant A).", "Row 4: walking up-right, seen from behind (variant B, same motion).", CELLS),
        "SIDES": lines("never swap the arms between frames.", "Rows 1 and 2: " + right_arm("front"), "Rows 3 and 4: " + right_arm("back"))}, size_sheet(race))


def combat_rows(attack: str, skill: str) -> list:
    return ["Row 1: " + attack, "Row 2: " + skill, "Row 3: getting hit: 2 frames (flinch back, recover).", "Row 4: knocked out: 3 frames (stagger, kneel, lying on the ground)."]


def combat_front(cls: dict, race: dict | None, details: str = "") -> str:
    return finish({
        "TASK": "Create a COMBAT animation sheet of the attached character, all frames facing down-right.",
        "IMAGES": images(" (the character reference): the exact look, use the front view."),
        "RACE": race and race["frames"], "CLASS": same_figure(cls, details), "MY OWN CHOICES": TRAITS, "HANDS": hands(cls, True),
        "SHEET": lines("4 rows with up to 5 cells, one figure per cell. " + FIRST_CELL % " from Image 1", *combat_rows(cls["attack"], cls["skill"]), CELLS),
        "SIDES": "never swap the arms between frames. In the standing pose " + right_arm("front")}, size_sheet(race))


def combat_back(cls: dict, race: dict | None, details: str = "") -> str:
    """Image models trace an attached front sheet and only hide the face (happened twice with the Puschel).
    So the walk sheet, whose back rows show the right look, is attached, and the text alone describes the movements."""
    back = {**cls, **cls.get("back", {})}
    return finish({
        "TASK": "Create a COMBAT animation sheet of the attached character seen from BEHIND, all frames facing up-right, attacks go toward the upper right.",
        "IMAGES": images(" (the character reference): the exact look, use the back view.",
                         " (the walk sheet): its two lower rows show him correctly from behind. Use ONLY these rows as template for the body."),
        "RACE": race and race["frames"], "CLASS": same_figure(cls, details), "MY OWN CHOICES": TRAITS, "HANDS": hands(cls, True, True),
        "SHEET": lines("4 rows with up to 5 cells, one figure per cell. " + FIRST_CELL % " seen from behind", *combat_rows(back["attack"], back["skill"]), CELLS,
                       "EVERY FRAME IS A TRUE BACK VIEW, also when flinching, kneeling and lying: redraw the whole body from behind in every pose. We see the back of the head, his back, the back of the clothes and the heels.",
                       "NEVER visible: chest, buttons or the front of an apron, coat or belt. Of the face no more than the back view in Image 1 shows.",
                       "Before you finish, compare every cell with cell 1 of its row and redraw every cell that shows the front of the body."),
        "SIDES": "never swap the arms between frames. " + (back.get("sides") or "He faces up-right and is seen from behind, so " + right_arm("back"))}, size_sheet(race))


SHEET_TEXTS = [walk, combat_front, combat_back]  # steps 2 to 4


# ---------------------------------------------------------------- female figures

def to_her(text: str) -> str:
    for he, she in (("he", "she"), ("He", "She"), ("his", "her"), ("His", "Her"), ("him", "her")):
        text = re.sub(r"\b%s\b" % he, she, text)
    return text


HER_HANDS = "EXACTLY as in Image 1%s. She holds NOTHING: no %s, not in the hands and not on the back. Sleeves and hair never cover the hands."


def her_race(race: dict | None, step: int) -> str:
    if not race:
        return ""
    text = race["frames"]
    for his, hers in race.get("female_frames", []):
        if his not in text:
            raise ValueError("female_frames: text not found: " + his)
        text = text.replace(his, hers)
    text = to_her(text)
    if step == 0:
        text = text.replace("in EVERY frame", "in both views").replace("the next cell", "the other view")
    return text


def her_class(cls: dict, details: str) -> str:
    return lines(cls["title"] + ". Outfit design and colors stay exactly as in Image 1.", *([to_her(details).replace("\n", " ")] if details else []))


def her_look(race: dict | None, look: str) -> str:
    return look.removeprefix("with ") + ". Only these points differ from the man; where another line says something else, these points win." + ("" if race and "NO hair" in look else " Long hair stays BEHIND the shoulders.")


def female_design(cls: dict, race: dict | None, look: str, details: str = "") -> str:
    return finish({
        "TASK": "Draw the FEMALE counterpart of the attached man: an adult woman of the same %s, shown in two views." % ("people and class" if race else "class"),
        "IMAGES": images(" (the man): exact template for pose, foot and hand position, size, proportions, outfit, colors and pixel style."),
        "RACE": her_race(race, 0), "CLASS": her_class(cls, details), "HER LOOK": her_look(race, look), "MY OWN CHOICES": TRAITS,
        "HANDS": HER_HANDS % (", the same fists with the same small gap", cls["no"]), "VIEWS": views("her")}, size_design(None) if not race or not race.get("body") else size_sheet(race).replace(", the same size in every cell", ""))


def female_sheet(cls: dict, race: dict | None, look: str, details: str = "") -> str:
    return finish({
        "TASK": "Redraw the WHOLE attached sheet with the female character instead of the man.",
        "IMAGES": images(" (his sheet): exact POSE TEMPLATE. Same grid, same rows and cells, and in every cell the same pose, arm, hand and foot position and size.",
                         " (the female reference): her look, copy it exactly."),
        "RACE": her_race(race, 1), "CLASS": her_class(cls, details).replace("Image 1", "Image 2"), "HER LOOK": her_look(race, look), "MY OWN CHOICES": TRAITS,
        "HANDS": HER_HANDS % (", in every cell the same hand pose, fists with the same small gap", cls["no"]), "SHEET": "exactly the grid of Image 1, one figure per cell, unused cells stay empty, figures never touch."}, size_sheet(race))


# ---------------------------------------------------------------- skill sheets

# One motion per animation type (tools/skill_anims.json). Many skills share a type, the effects are drawn in code.
SKILL_MOVES = {
    "strike": {"hero": "heavy strike: 4 frames (right fist raised behind the head, step forward, powerful blow down to the front, recover).",
               "monster": "heavy strike: 4 frames (wind up with the whole body, lunge, hit or bite forward with full force, recover)."},
    "thrust": {"hero": "thrust: 4 frames (right fist pulled back beside the hip, deep lunge with the right arm fully stretched forward, hold, recover).",
               "monster": "thrust: 4 frames (pull back, shoot forward in a straight line with its longest pointed part, hold, recover)."},
    "shoot": {"hero": "throw or shot: 4 frames (right fist pulled back behind the head, arm swings forward, arm stretched forward with the hand open, recover).",
              "monster": "shot: 4 frames (lean back and gather, open mouth or raise its shooting part, jerk forward at the moment of the shot, recover). The projectile itself is NOT drawn."},
    "cast": {"hero": "casting: 4 frames (right fist raised to the chest, right fist high above the head, both arms stretched forward, recover).",
             "monster": "casting: 4 frames (duck and tense up, rise to full height, hold the raised pose with eyes wide open, recover). The magic itself is NOT drawn."},
    "leap": {"hero": "leaping attack: 4 frames (deep crouch, airborne with bent knees and raised right fist, landing in a wide step with the fist down in front, recover).",
             "monster": "leaping attack: 4 frames (crouch low, airborne and stretched forward, landing on the target with full weight, recover)."},
    "spin": {"hero": "attack all around: 4 frames (twist the body with the right arm far back, turn with the right arm stretched out sideways, end of the turn with a wide stance, recover).",
             "monster": "attack all around: 4 frames (rise up, slam down or whirl around on the spot, widest pose pressed to the ground, recover)."},
    "guard": {"hero": "gathering strength: 4 frames (wide stance, both fists clenched in front of the chest, chest out with the head raised, recover).",
              "monster": "gathering strength: 4 frames (make itself small, puff up to its biggest shape, hold the threatening pose, recover)."},
}
SKILL_GRID = "{skill_rows}"  # the page writes the rows of the chosen types here: each type from the front, then from behind
SKILL_BACK = "Rows seen from BEHIND are true back views in every cell: redraw the whole body from behind. Of the face no more than the reference's back view shows."


def skill_sheet(cls: dict, race: dict | None, details: str = "") -> str:
    return finish({
        "TASK": "Create a SKILL animation sheet of the attached character.",
        "IMAGES": images(" (the character reference): the exact look in both views.",
                         " (the walk sheet): it shows him correctly from the front and from behind. Use it only as template for the body, not for the movements."),
        "RACE": race and race["frames"], "CLASS": same_figure(cls, details), "HANDS": hands(cls, True), "MY OWN CHOICES": TRAITS,
        "SHEET": lines(SKILL_GRID, SKILL_BACK, CELLS),
        "SIDES": lines("never swap the arms between frames.", "Rows facing down-right: " + right_arm("front"), "Rows seen from behind: " + right_arm("back"))}, size_sheet(race))


# ---------------------------------------------------------------- monsters

NO_FX = "Everything on the figure is drawn with solid opaque pixels, also jelly, wings and shine. No pink or magenta on the figure. Original design, not a copy of any existing game."


def monster_text(m: dict) -> str:
    return lines(m["kind"] + ": " + m["look"] + "." if m["kind"] else m["look"] + ".", "Expression: " + m["mood"] + ".", NO_FX)


SEEN = " and all further images (design sheets of this monster that exist already): look at them ONLY to see what has been drawn. The four new designs repeat NONE of them: other body plans, other silhouettes, other heads."

# What makes four designs four monsters. Without it a kind comes out as one body in four colors.
DIFFERENT = ["The four are four different characters, NOT one body in four colors or elements. If all four were painted plain black, each one must still be recognized by its outline alone.",
             "Between any two of them at least four of these differ: body plan and posture, build (thin, round, tall, flat), head shape, number and shape of limbs, equipment or what it carries, role in a fight."]


def monster_designs(m: dict, more: bool = False) -> str:
    """Four designs side by side. more: a further sheet that must not repeat the earlier ones; the page writes the four
    ideas of the sheet (tools/monster_ideas.json) in place of {four}. A zone boss has no list of ideas ("vary"): the four
    are different looks for this one boss."""
    boss = "vary" not in m
    if boss:
        content = lines("four different looks for this ONE boss. Every one fits the description under MONSTER, but has its own silhouette, its own main color and its own most striking feature. Number them in your mind from left to right.", *DIFFERENT)
    else:
        content = lines("four ordinary monsters. Every one has its own silhouette and its own main color, so that they can be told apart at small size.", *DIFFERENT) + (
            "\n{four}" if more else "\n- From left to right:" + "".join("\n%d) %s" % (n, v) for n, v in enumerate(m["vary"], 1)))
    return build({
        "TASK": ("Design FOUR clearly different looks for one new boss monster" if boss else "Design FOUR clearly different NEW monsters" + (" of one family" if more else " of the same kind")) + (": " + m["kind"] if m["kind"] else "") + ".",
        "IMAGES": images(" (a finished %s from the same game): use it ONLY for pixel size, outline, shading and viewing angle. Do NOT copy its body, colors or details." % ("monster of this kind" if m.get("in_game") else "monster"),
                         *([SEEN] if more else [m["twin"]["text"]] if "twin" in m else [])),
        "MONSTER": monster_text(m),
        "CONTENT": content,
        "MY OWN CHOICES": TRAITS,
        "VIEWS": "all four side by side in one row with wide gaps, each one complete, in a calm standing pose (flying monsters in the air), facing down-right.",
        "SIZE": m["size"] + ".", "STYLE": STYLE, "BACKGROUND": BACKGROUND})


def monster_boss(m: dict) -> str:
    return finish({
        "TASK": "Design ONE new boss monster, shown in two views.",
        "IMAGES": images(" (a finished ordinary monster from the same game): use it ONLY for pixel size, outline, shading and viewing angles. The boss is a new, far more impressive design."),
        "MONSTER": monster_text(m), "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()},
        m["size"] + ". Big clear shapes, a silhouette that is recognized at once, no tiny details.")


def monster_views() -> str:
    return lines("draw it twice side by side in the same calm pose. Left: facing down-right. Right: facing up-right, seen from behind.",
                 "Both views show the same monster with the same shapes and colors. From behind the face is not visible.",
                 "What is on the LEFT side of the image in the front view is on the RIGHT side of the image in the back view.")


def monster_reference(m: dict, design: int | str) -> str:
    """design: number of the design, or "{n}", which the page fills in."""
    return finish({
        "TASK": "Redraw ONE of the four attached monster designs in two views.",
        "IMAGES": images(" (four designs side by side): use ONLY design number %s, counted from the left. Keep its shape, colors, details and pixel size exactly. Ignore the other three." % design),
        "MONSTER": monster_text(m), "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, "same size and proportions as design number %s in Image 1." % design)


def monster_alternative(m: dict) -> str:
    """Another design in place of the reference picture that is there already."""
    return finish({
        "TASK": "Design an ALTERNATIVE look of the attached monster, shown in two views.",
        "IMAGES": images(" (its present design): use it for pixel size, outline, shading, viewing angles and the arrangement of the two views. The new design is the same kind of monster, but clearly another one."),
        "MONSTER": monster_text(m),
        "CHANGES": lines("not the same body in new colors or with another element: another body plan or posture, another build, another head and face, other equipment or natural weapons, and another main color.",
                         "Painted plain black, it must still be told apart from Image 1 by its outline alone."),
        "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, "same total height as the monster in Image 1.")


def monster_refresh(m: dict, look: str) -> str:
    """A monster that is in the game already gets a new, better look."""
    return finish({
        "TASK": "Design a NEW, better look of the attached monster, shown in two views.",
        "IMAGES": images(" (its present animation sheet): it must stay recognizable by its main color and basic shape. Improve everything else: a stronger silhouette, clearer details, more character. Draw only the two views, no sheet."),
        "MONSTER": monster_text(m) + ("\n- " + look + "." if look else ""), "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, m["size"] + ".")


def monster_single(m: dict) -> str:
    """A monster that Den adds himself: his name and words say what it is."""
    return finish({
        "TASK": "Design ONE NEW monster" + (" of this kind: " + m["kind"] if m["kind"] else "") + ", shown in two views. Its (German) name says what it is: \"{name}\".",
        "IMAGES": images(" (a finished monster from the same game): use it ONLY for pixel size, outline, shading and viewing angles. Do NOT copy its colors or details."),
        "MONSTER": monster_text(m), "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, m["size"] + ".")


# Row 4 of the basic sheet for monsters that Den makes himself: 3 frames in cells 2 to 4.
BASIC_ATTACKS = {"strike": "it winds up with its arm, weapon, claw or jaws, strikes forward with full force and returns",
                 "thrust": "it pulls back, thrusts its longest pointed part or weapon straight forward and returns",
                 "shoot": "it leans back, shoots or throws forward (the projectile itself is NOT drawn) and returns",
                 "cast": "it tenses up, raises its arms, staff or head for a spell (the magic itself is NOT drawn) and lowers them"}


def monster_stays(m: dict) -> str:
    return lines((m["kind"] + ". " if m["kind"] else "") + "Shape, colors, details, size and proportions stay exactly as in Image 1.", "Expression: " + m["mood"] + ", grimmer when attacking.")


def monster_sheet(m: dict) -> str:
    """The same grid as the monsters in the game, so the importer can cut it."""
    return finish({
        "TASK": "Create an animation sheet of the attached monster.",
        "IMAGES": images(" (the monster reference): the exact look in both views."),
        "MONSTER": monster_stays(m),
        "SHEET": lines("6 rows with up to 5 cells, one figure per cell. Cell 1 of every row is the standing pose, unused cells stay empty.",
                       "Row 1: standing, facing down-right: 3 frames in cells 1 to 3 (%s)." % m.get("sheet_idle", "calm breathing or its idle motion"),
                       "Row 2: moving, facing down-right, cells 2 to 5: " + m["walk"] + ".",
                       "Row 3: the same motion as row 2, facing up-right, seen from behind.",
                       "Row 4: basic attack, facing down-right, cells 2 to 4: " + m["attack"] + ".",
                       "Row 5: the same attack as row 4, facing up-right, seen from behind.",
                       "Row 6: hit and defeat, facing down-right, cells 2 to 5: flinches back, " + m["down"] + ", lies still, dissolves into a few small solid pixel pieces.",
                       SKILL_BACK, CELLS)}, "exactly as in Image 1, the same size in every cell.")


def monster_skills(m: dict) -> str:
    return finish({
        "TASK": "Create a SKILL animation sheet of the attached monster.",
        "IMAGES": images(" (this monster, as reference or as finished animation sheet): the exact look from the front and from behind. Do not copy its grid."),
        "MONSTER": monster_stays(m),
        "SHEET": lines(SKILL_GRID, SKILL_BACK, CELLS)}, "exactly as in Image 1, the same size in every cell.")


FORMS = {
    "rare": ("RARE form", "the same body, pose and proportions as the basic form, but at first glance something precious and seldom.",
             "Clearly different main colors than the basic form.", "same size and proportions as the basic form in Image 1."),
    "boss": ("SUB-BOSS form", "the same kind of monster grown much stronger: recognizable as the basic form, but heavier, older and more dangerous.",
             "The same color family as the basic form, darker and with stronger contrast. Grim, threatening expression.",
             "drawn as large as the basic form in Image 1 (it is made bigger later). Its strength shows in the build: bulkier body, bigger natural weapons. Big clear shapes, no tiny details."),
}


def monster_form(m: dict, form: str) -> str:
    title, idea, colors, size = FORMS[form]
    return finish({
        "TASK": "Design the %s of the attached monster, shown in two views." % title,
        "IMAGES": images(" (the basic form, as reference or as finished animation sheet): the starting point for body, pixel size and viewing angles. Draw only the two views, no sheet."),
        "MONSTER": monster_text(m if form == "rare" else {**m, "mood": "grim and threatening"}),
        "CHANGES": lines(idea, "Add: " + m[form] + ".", colors.replace(" Grim, threatening expression.", ""), "Number and position of legs, arms, wings and eyes stay the same, so that it can move like the basic form."),
        "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, size)


def monster_form_alternative(m: dict, form: str) -> str:
    """Another design in place of the rare or sub-boss picture that is there already."""
    title, idea, colors, size = FORMS[form]
    return finish({
        "TASK": "Design an ALTERNATIVE %s of the attached monster, shown in two views." % title,
        "IMAGES": images(" (the basic form, as reference or as finished animation sheet): the starting point for body, pixel size and viewing angles. Draw only the two views, no sheet.",
                         " (the present %s): do NOT repeat it. Other colors, other added parts, other pattern." % title),
        "MONSTER": monster_text(m if form == "rare" else {**m, "mood": "grim and threatening"}),
        "CHANGES": lines(idea, "Choose yourself what is added, clearly different from Image 2.", colors.replace(" Grim, threatening expression.", ""), "Number and position of legs, arms, wings and eyes stay the same, so that it can move like the basic form."),
        "MY OWN CHOICES": TRAITS, "VIEWS": monster_views()}, size)


def monster_redraw(m: dict, form: str) -> str:
    return finish({
        "TASK": "Redraw the WHOLE attached sheet with the %s instead of the basic form." % FORMS[form][0],
        "IMAGES": images(" (sheet of the basic form): exact POSE TEMPLATE. Same grid, same rows and cells, and in every cell the same pose and position.",
                         " (the %s): its look, copy it exactly in every cell." % FORMS[form][0]),
        "MONSTER": (m["kind"] + ". " if m["kind"] else "") + "Shape, colors and details stay exactly as in Image 2.",
        "SHEET": "exactly the grid of Image 1, one figure per cell, unused cells stay empty, figures never touch."}, "as large as in Image 1, the same size in every cell.")


# ---------------------------------------------------------------- items, map objects, ideas

def item(p: dict, refs: list) -> str:
    """"what", "grid", "items", "view" (how every item is drawn), "size", "no" (extra things that must not appear)."""
    return build({
        "TASK": "Create a sheet of " + p["what"] + ", as separate items.",
        "IMAGES": images(*[" (" + r["en"] + "): use it ONLY for pixel size, outline, shading, palette and to compare sizes." for r in refs]) if refs else "none needed.",
        "CONTENT": p["items"],
        "SHEET": p["grid"].rstrip(".") + ". One item per cell, lots of empty space between them, items never touch.",
        "SHAPE": "every item is drawn the SAME WAY: " + p["view"] + ". No character, no hand" + (", " + p["no"] if "no" in p else "") + ".",
        "SIZE": p["size"] + ".", "STYLE": STYLE_ITEMS, "BACKGROUND": BACKGROUND})


MAP_IMAGE = {
    "area": " (the tile sheet of this area): use it for style, palette and scale.",
    "ground": " (the finished ground blocks of this area): use them for style, palette and scale.",
    "like": " (a finished sheet of this area): use it for style, materials, palette, pixel size and scale.",
    "style": " (a tile sheet of ANOTHER area of the same game): use it ONLY for block shape, scale, pixel size, outline and viewing angle. Do NOT copy its colors or motifs.",
}


MAP_GUIDE = (" (size guide, plain blocks with a character of the game): use it ONLY for viewing angle, proportions and free space. "
             "The objects have to be this high and this open, so that the character fits in. Do NOT draw the character, the grid lines, the grey ground or the flat block look.")


def map_sheet(p: dict, image: str = "area", guide: bool = False) -> str:
    """guide: a second image shows the size with a figure standing in a plain block model."""
    return build({
        "TASK": "Create a sheet of " + p["what"] + " for {desc}.",
        "IMAGES": images(MAP_IMAGE[image].replace("palette, pixel size and scale", "palette and pixel size, NOT for height and shape") if guide else MAP_IMAGE[image], *([MAP_GUIDE] if guide else [])),
        "CONTENT": p["items"],
        "SHEET": p["grid"] + ". One object per cell in clean rows, lots of empty space between them, objects never touch. If CONTENT names fewer objects than there are cells, fill the rest with clear variations of them.",
        "SHAPE": p["shape"] + " No characters, no frame. Light is drawn with solid pixels only, thin details (spider webs, twigs) thick and bold.",
        "SIZE": ("height, width and free space as in Image 2" if guide else "same scale as Image 1") + ", the same viewing angle for all objects.", "STYLE": STYLE, "BACKGROUND": BACKGROUND})


def people_sheet(p: dict) -> str:
    """People of the town who stay at their place: one person per row, seen as in the picture of who they are."""
    return build({
        "TASK": "Create a sheet of " + p["what"] + " for a fantasy role-playing game.",
        "IMAGES": images(" (the people as they look so far, from left to right): " + p["ref"]),
        "CONTENT": p["items"],
        "SHEET": p["grid"] + ". One figure per cell, feet or seat on one line within a row, lots of empty space between them, figures never touch.",
        "SHAPE": p["shape"] + " Nobody holds a weapon or wears plate armor. No furniture, no frame, no writing.",
        "SIZE": "about 3 heads tall, pixel size and proportions as in Image 1, all figures in one scale.", "STYLE": STYLE, "BACKGROUND": BACKGROUND})


# What tells helpers of the heroes from enemies. One place, so that every sheet says the same.
ALLY_SIGN = "a royal-blue cloth ribbon with a small golden four-pointed star in front. Creatures wear it around the neck or chest, things without a neck have it tied around the body. It is the same blue and the same star on every ally, clearly visible at small size"
ALLY_MOOD = "friendly, loyal and attentive, brave when attacking, never evil or grim"


def ally_sheet(p: dict) -> str:
    """Helpers that heroes call, tame or build. "sheet": "reference" = related beings side by side from both sides, "moves" =
    the grid of monster_sheet for one of them, "objects" = things that stay at their place, one per row."""
    if p["sheet"] == "reference":
        n = len(p["beings"])
        return finish({
            "TASK": "Design %d new companions of the heroes in one common style. Each one is shown in two views." % n,
            "IMAGES": images(" (an enemy from the same game): use it ONLY for pixel size, outline, shading and viewing angles. Do NOT copy its body, colors or expression."),
            "CONTENT": lines("from left to right:", *["%d) %s: %s." % (i, b["en"], b["look"]) for i, b in enumerate(p["beings"], 1)]),
            "CHANGES": lines("they are ALLIES and must be told apart from enemies at first glance.", "Sign of all allies: " + ALLY_SIGN + ".", "Expression: " + ALLY_MOOD + "."),
            "SHEET": lines("%d columns x 2 rows, one companion per column, wide gaps, nothing touches." % n, "Row 1: calm standing pose (flying ones in the air), facing down-right.", "Row 2: the same companions in the same order and pose, facing up-right, seen from behind. The ribbon runs around, the star is not visible from behind.")},
            p["size"] + ". All in one scale.")
    if p["sheet"] == "moves":
        m = {"kind": p["en"], "look": p["look"], "mood": ALLY_MOOD, "walk": p["walk"], "attack": p["attack"], "down": p["down"]}
        text = monster_sheet(m).replace("attached monster", "attached companion", 1)
        return text.replace(images(" (the monster reference): the exact look in both views."),
                            images(" (%d companions side by side, front views above, back views below): use ONLY number %d, counted from the left. Keep its shape, colors, details and its blue ribbon with the golden star exactly. Ignore the others." % (p["of"], p["number"]))).replace(", grimmer when attacking", "")
    return finish({
        "TASK": "Create a sheet of %d things that heroes set up or call in battle." % len(p["rows"]),
        "IMAGES": images(" (an enemy from the same game): use it ONLY for pixel size, outline, shading and viewing angle."),
        "CONTENT": lines("one thing per row, always facing down-right:", *["Row %d, %s" % (i, r) for i, r in enumerate(p["rows"], 1)]),
        "CHANGES": lines("they are ALLIES and must be told apart from enemies at first glance.", "Sign of all allies: " + ALLY_SIGN + ".", "Faces look " + ALLY_MOOD + "."),
        "SHEET": lines("4 columns x %d rows, one figure per cell, nothing touches." % len(p["rows"]), "Cells 1 and 2: at rest, two frames of a small idle motion.", "Cells 3 and 4: the trigger, first half done, then complete.", "Same size and same place on the ground in all cells of a row.")},
        "about half as tall as a human figure, all in one scale.")


def class_ideas(p: dict) -> str:
    return finish({
        "TASK": "Design FOUR clearly different NEW original characters of the class %s." % p["title"],
        "IMAGES": images(style_image(None).replace("The new character is a clearly different person", "The new characters are clearly different people")),
        "CLASS": "four young adults with different hair, colors and silhouettes, each clearly readable as this class at small size.\n" + "\n".join("%d) %s" % (n, i) for n, i in enumerate(p["ideas"], 1)),
        "HANDS": p["hands"], "VIEWS": "all four side by side in one row, evenly spaced, standing, facing down-right."}, "about 3 heads tall, all the same size.")
