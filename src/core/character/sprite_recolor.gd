class_name SpriteRecolor
extends RefCounted
## Armour colours on AI battle sheets: instead of a sheet per armour, the armour item tints the
## figure's clothing. The sheet (data/sprite_layers battle_sheet) names its colour groups by HSV
## ranges, e.g. "color_groups": { "armor": { "hue": [0.5, 0.9], "sat": [0, 0.4], "val": [0.3, 1] } }
## (hue wraps around when from > to). The item's art.recolor says what to do with each group:
## "recolor": { "armor": { "hue": 0.12, "sat": 1.0, "sat_add": 0.45, "val": 1.1 } }
## hue = new absolute hue (left out: keep), sat/val = factors, sat_add = added saturation (needed to
## colour grey metal). Shading survives because only hue is replaced and sat/val are scaled.


static var _made := {}


## The texture tinted by "recolor", computed once per sheet and colour scheme.
static func texture(path: String, tex: Texture2D, groups: Dictionary, recolor: Dictionary) -> Texture2D:
	var key := path + JSON.stringify(recolor)
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(apply(tex.get_image(), groups, recolor))
	return _made[key]


static func apply(src: Image, groups: Dictionary, recolor: Dictionary) -> Image:
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var cache := {}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var key := c.to_rgba32()
			if not cache.has(key):
				cache[key] = map_color(c, groups, recolor)
			img.set_pixel(x, y, cache[key])
	return img


static func map_color(c: Color, groups: Dictionary, recolor: Dictionary) -> Color:
	for group in recolor:
		if groups.has(group) and _in_group(c, groups[group]):
			var r: Dictionary = recolor[group]
			var h := float(r.get("hue", c.h))
			var s := clampf(c.s * float(r.get("sat", 1.0)) + float(r.get("sat_add", 0.0)), 0.0, 1.0)
			var v := clampf(c.v * float(r.get("val", 1.0)), 0.0, 1.0)
			return Color.from_hsv(fposmod(h, 1.0), s, v, c.a)
	return c


static func _in_group(c: Color, g: Dictionary) -> bool:
	var hr: Array = g.get("hue", [0.0, 1.0])
	var sr: Array = g.get("sat", [0.0, 1.0])
	var vr: Array = g.get("val", [0.0, 1.0])
	var h := c.h
	var in_hue := (h >= float(hr[0]) and h <= float(hr[1])) if float(hr[0]) <= float(hr[1]) else (h >= float(hr[0]) or h <= float(hr[1]))
	return in_hue and c.s >= float(sr[0]) and c.s <= float(sr[1]) and c.v >= float(vr[0]) and c.v <= float(vr[1])
