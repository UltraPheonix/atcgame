class_name PeopleBlob
extends RefCounted
## The soft shadow under a person: the baked light of the rooms knows nothing about people.
static var _t: Texture2D
static func tex() -> Texture2D:
	if _t == null:
		var i := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64: for x in 64: var r := Vector2(x - 31.5, y - 31.5).length() / 31.5; i.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.6)))
		i.generate_mipmaps(); _t = ImageTexture.create_from_image(i)
	return _t
