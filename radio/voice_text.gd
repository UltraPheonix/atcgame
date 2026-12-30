class_name VoiceText
extends RefCounted
## Text as people say it, for the natural voices: figures become words. The radio writes its numbers as words already (Phraseology);
## this is for the telephone, the loudspeaker and people in the room: "Stand 14 at 09:05, runway 27L, 3,000 ft".

const ONES := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
const TENS := ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
const SIDES := {"L": "left", "R": "right", "C": "center"}
const UNITS := {"m": "meters", "km": "kilometers", "ft": "feet", "nm": "miles", "kt": "knots", "kts": "knots", "kg": "kilos", "kW": "kilowatts", "kV": "kilovolts", "V": "volts", "Hz": "hertz", "min": "minutes", "MHz": "megahertz", "hPa": "hectopascals"}
static var _rx: RegEx

static func say(text: String) -> String:
	if _rx == null: _rx = RegEx.create_from_string("\\{[^{}]*\\}|\\$?(?:(?<![A-Za-z0-9])-)?\\d[\\d,]*(?:[.:]\\d+)*(?:\\s?(?:kts?|km|kg|kW|kV|MHz|Hz|hPa|min|ft|nm|[mV])\\b(?!['’])|[LRC]\\b)?|\\b[A-Z]\\d{1,2}\\b")
	var out := ""; var at := 0
	for m in _rx.search_all(text):
		var w := m.get_string()
		if w[0] == "{": continue                       # a pause mark
		var before := text.substr(at, m.get_start() - at); out += before; at = m.get_end()
		var last := out.right(1)
		if last in ["-", "/"]: out = out.left(out.length() - 1) + " "
		elif last.to_lower() != last.to_upper(): out += " "              # B737
		out += _one(w)
		if at < text.length() and text[at].to_lower() != text[at].to_upper(): out += " "
	return out + text.substr(at)

static func _one(w: String) -> String:
	if w[0] >= "A" and w[0] <= "Z": return w[0] + " " + cardinal(int(w.substr(1)))          # stand A 7, gate B12
	var money := w.begins_with("$"); if money: w = w.substr(1)
	var minus := w.begins_with("-"); if minus: w = w.substr(1)
	var n := 0
	while n < w.length() and (w[n] in [",", ".", ":"] or w[n] >= "0" and w[n] <= "9"): n += 1
	var num := w.left(n); var unit := w.substr(n).strip_edges(); var tail := ""
	while num != "" and num.right(1) in [",", ".", ":"]: tail = num.right(1) + tail; num = num.left(num.length() - 1)
	var out := ""
	if SIDES.has(unit) and num.length() == 2: return digits(num) + " " + SIDES[unit]
	if num.contains(":"):
		var p := num.split(":"); out = cardinal(int(p[0]))
		out += " " + ("o'clock" if p[1] == "00" else ("zero " + ONES[int(p[1])] if p[1].length() == 2 and int(p[1]) < 10 else cardinal(int(p[1]))))
	elif num.contains("."):
		var p := num.replace(",", "").split("."); out = cardinal(int(p[0])) if p[0].length() < 3 else digits(p[0])
		for i in range(1, p.size()): out += " point " + digits(p[i])
	elif num.contains(","): out = cardinal(int(num.replace(",", "")))
	elif num.length() > 1 and num[0] == "0": out = digits(num)
	else: out = spoken_number(num)
	if money: out += " dollars"
	elif unit != "": out += " " + String(UNITS.get(unit, unit))
	if unit != "" and num == "1": out = out.trim_suffix("s") if unit != "ft" else "one foot"
	return ("minus " if minus else "") + out + tail

## Three and four figures are said in groups: 214 "two fourteen", 1405 "fourteen zero five", 2300 "twenty three hundred".
static func spoken_number(s: String) -> String:
	var n := int(s)
	if s.length() == 3 and n % 100 != 0: return ONES[n / 100] + " " + _pair(n % 100)
	if s.length() == 4 and n % 1000 != 0: return cardinal(n / 100) + " " + ("hundred" if n % 100 == 0 else _pair(n % 100))
	return cardinal(n) if s.length() < 8 else digits(s)

static func _pair(n: int) -> String:
	return "zero " + ONES[n] if n < 10 else cardinal(n)

static func digits(s: String) -> String:
	var out: PackedStringArray = []
	for c in s: if c >= "0" and c <= "9": out.append(ONES[int(c)])
	return " ".join(out)

static func cardinal(n: int) -> String:
	if n < 20: return ONES[maxi(n, 0)]
	if n < 100: return TENS[n / 10] + ("" if n % 10 == 0 else " " + ONES[n % 10])
	if n < 1000: return ONES[n / 100] + " hundred" + ("" if n % 100 == 0 else " " + cardinal(n % 100))
	if n < 1000000: return cardinal(n / 1000) + " thousand" + ("" if n % 1000 == 0 else " " + cardinal(n % 1000))
	return cardinal(n / 1000000) + " million" + ("" if n % 1000000 == 0 else " " + cardinal(n % 1000000))
