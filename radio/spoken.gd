class_name RadioSpoken
extends RefCounted
## From the words of a line to the way somebody says them: groups of figures, a breath, a "uh" while he looks for the word, quick when the
## frequency is full, slow at three in the morning, tense in an emergency, relieved after it. Only the sound changes: what the screens show and what
## the log keeps is the line of Phraseology, word for word.
##
##   feel(person, ac, load, waited)   the person with the mood of this moment: {.., mood, tempo, pitch, loudness}
##   line(text, person, plain)        {text with marks for RadioVoices.prepare(), who for RadioVoices.resolve()}
## The same text from the same mouth is decorated the same way for two minutes, so a line made ahead is the line that is played.
## How names and letters are pronounced stands in radio/sounds.txt and radio/words.txt, for every voice at once.

enum Mood { CALM, RUSH, TIRED, TENSE, EMERGENCY, RELIEVED }
##             tempo, pitch, dB,  breath, uh, commas kept
const HOW := {
	Mood.CALM: [0.95, 1.0, 0.0, 1.0, 1.0, 1.0], Mood.RUSH: [1.09, 1.008, 1.0, 0.0, 0.0, 0.45], Mood.TIRED: [0.86, 0.980, -1.5, 1.6, 1.5, 1.0],
	Mood.TENSE: [1.03, 1.0, 1.5, 1.3, 0.3, 0.8], Mood.EMERGENCY: [1.07, 1.0, 2.5, 3.0, 0.0, 1.0], Mood.RELIEVED: [0.90, 0.990, -0.5, 3.0, 0.6, 1.0]}
## s between the button and the first word, s between the last word and the button (the middle of what people do)
const BUTTON := {Mood.RUSH: [0.10, 0.07], Mood.EMERGENCY: [0.25, 0.30], Mood.TIRED: [0.24, 0.18]}
## Fear: how much higher the voice goes, and how much wider its melody. Made by the helper with the colour of the voice left alone (tools/voice_host/bend.h);
## `pitch` above only plays the clip a little faster, which sounds like a smaller person and not like a frightened one.
const FEAR := {Mood.EMERGENCY: [1.25, 1.10], Mood.TENSE: [1.10, 1.0]}
## How wide the melody of the newer voices is, 1 = as they come. They read lively, as for an advertisement; nobody talks like that on a frequency.
const MELODY := {Mood.CALM: 0.74, Mood.RUSH: 0.70, Mood.TIRED: 0.60, Mood.TENSE: 0.95, Mood.EMERGENCY: 1.10, Mood.RELIEVED: 0.80}
## s, the shortest and the longest pause between two groups of words
const REST := {Mood.CALM: [0.10, 0.25], Mood.RUSH: [0.05, 0.12], Mood.TIRED: [0.14, 0.32], Mood.TENSE: [0.08, 0.20], Mood.EMERGENCY: [0.20, 0.42], Mood.RELIEVED: [0.12, 0.30]}
const AIR := 0.03                 ## how loud a breath is on the radio; in an emergency 0.08
const LOOK_UP := ["information", "stand", "gate", "cargo", "on gate", "off gate", "on stand", "off stand", "I F R", "V F R", "IFR", "VFR", "clearance to", "through", "leaving", "level", "holding", "squawk", "expect", "flight level", "departure frequency", "wind", "traffic", "number"]
                                  ## what a piece of the sentence begins with when somebody has to look at a strip, a chart or a dial for it
const WPS := 2.95                 ## words a second at speed 1.0 (measured with the lines of a whole shift)
const NUMBERS := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner", "nine"]
const FIGURES := ["zero", "oh", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
	"twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
const FREEZE := 120.0
const KEEP := 160

static var _kept := {}            ## text|speaker|plain -> {t, line}

# ------------------------------------------------------------------ mood
static func mood_of(ac: Aircraft, load_: float, waited := -1.0) -> Mood:
	var crew := ac != null
	if crew and ac.emergency != "" and ac.emergency != "radio" or crew and ac.on_fire:
		if ac.on_ground and ac.gs < 45.0 and not ac.on_fire and ac.phase != Aircraft.Phase.LINED_UP and ac.phase != Aircraft.Phase.TAKEOFF_ROLL: return Mood.RELIEVED
		return Mood.TENSE if ac.emergency == "medical" and not ac.on_fire else Mood.EMERGENCY
	if crew and ac.phase == Aircraft.Phase.GO_AROUND: return Mood.TENSE
	if load_ > 0.66: return Mood.RUSH
	if crew and waited > 240.0: return Mood.TENSE                         # they have asked four minutes ago
	var h := fposmod(Sim.hour, 24.0)
	if h >= 1.0 and h < 5.5 and (not crew or Phraseology.roll(ac.callsign + "night", 100) < 60): return Mood.TIRED
	return Mood.CALM

static func feel(person: Dictionary, ac: Aircraft, load_ := 0.0, waited := -1.0) -> Dictionary:
	return in_mood(person, mood_of(ac, load_, waited))

static func in_mood(person: Dictionary, m: Mood) -> Dictionary:
	var h: Array = HOW[m]; var p := person.duplicate(); var part := 1.0
	if p.get("me", false) or not p.get("crew", false): part = 0.6           # controllers show less of it: that is their trade
	p.mood = m; p.tempo = float(p.tempo) * lerpf(1.0, h[0], part if m != Mood.CALM else 1.0); p.pitch = float(p.pitch) * lerpf(1.0, h[1], part); p.loudness = float(p.get("loudness", 0.0)) + h[2] * part
	p.breath = float(p.get("breath", 0.0)) * h[3]; p.uh = float(p.get("uh", 0.0)) * h[4]; p.commas = h[5]
	if FEAR.has(m): p["raise"] = lerpf(1.0, FEAR[m][0], part); p["range"] = FEAR[m][1]
	p.melody = MELODY[m] * lerpf(0.8, 1.0, inverse_lerp(0.6, 1.0, part))
	p.rest = REST[m]; p.air = 0.08 if m == Mood.EMERGENCY else AIR; return p

# ------------------------------------------------------------------ the line
static func line(text: String, person: Dictionary, plain := false) -> Dictionary:
	var k := "%s|%s|%s" % [text, person.get("speaker", 0), plain]; var now: float = Time.get_ticks_msec() / 1000.0
	if _kept.has(k) and now - _kept[k].t < FREEZE: return _kept[k].line
	if _kept.size() > KEEP:
		for x in _kept.keys():
			if now - _kept[x].t > FREEZE * 0.5 or _kept.size() > KEEP * 2: _kept.erase(x)
	var l := _make(text, person, plain); _kept[k] = {"t": now, "line": l}; return l

static func forget() -> void: _kept.clear()

## Clip of a message from the radio log, in the voice of whoever said it: the same clip as on the air when that was a moment ago. "" = cannot be spoken.
static func again(m: Dictionary, prio := 2) -> String:
	if Radio.voices == null or not Radio.voices.enabled or not Radio.voices.ready_to_speak or str(m.get("spoken", "")) == "": return ""
	var l := line(m.spoken, feel(RadioCast.of_message(m), null)); return Radio.voices.prepare(l.text, Radio.voices.resolve(l.who), prio)

static func _make(text: String, person: Dictionary, plain: bool) -> Dictionary:
	var who := person.duplicate(); var s := text
	if Radio.voices == null or Radio.voices.engine != RadioVoices.Synth.ESPEAK: s = join_letters(text)              # espeak would read ILS as a word
	who.tempo = snappedf(clampf(float(who.get("tempo", 1.0)), 0.7, 1.3), 0.02); who.pitch = snappedf(float(who.get("pitch", 1.0)), 0.005)
	if RadioCast.ABOUT.size() > int(who.speaker) and not RadioVoices.is_fresh(int(who.speaker)): who.tempo = snappedf(who.tempo * RadioCast.ABOUT[int(who.speaker)][1], 0.01)
	if plain or not who.has("mood"): return {"text": s, "who": who}
	var key := "%s|%s" % [text, who.speaker]; var words := text.split(" ", false).size(); var m: Mood = who.mood
	var fresh := RadioVoices.is_fresh(int(who.speaker))
	if m != Mood.RUSH and not fresh: s = group_figures(s)
	if who.commas < 1.0: s = fewer_commas(s, key, who.commas)
	if fresh: s = group_figures(s)                                # these voices need the groups to get every figure right, also in a hurry
	if fresh and who.get("crew", false) and m != Mood.EMERGENCY and m != Mood.TENSE: s = own_name(s)
	var room := Phraseology.duration(text) - 0.25 - words / (WPS * RadioVoices.NATURAL_TEMPO * float(person.tempo))       # s left over in the time the radio gives the line
	if m == Mood.EMERGENCY and s.begins_with("Mayday"): s = s.replace("Mayday, mayday, mayday, ", "Mayday, mayday, mayday! ")
	if who.uh > 0.0 and room > 0.45 and not "uh" in text.to_lower().replace(",", "").split(" ") and _roll(key + "uh") < who.uh:
		var with_uh := look_for_word(s, key)
		if with_uh != s: s = with_uh; room -= 0.45
	var deep: float = who.breath * (0.9 if words > 13 else (0.4 if words > 6 else 0.1))
	if room > 0.4 and _roll(key + "breath") < deep: s = "{breath}" + s; room -= 0.42
	if words > 24 and room > 0.4 and m != Mood.RUSH: s = breathe_between(s)
	return {"text": s, "who": who}

## "I L S" is one word of three letters: ILS.
static func join_letters(s: String) -> String:
	var w := s.split(" "); var out: PackedStringArray = []
	for x in w:
		var bare := x.trim_suffix(",").trim_suffix(".").trim_suffix("?"); var single := bare.length() == 1 and bare >= "A" and bare <= "Z"
		if single and not out.is_empty():
			var last := out[-1]
			if _letters(last) and (last.length() > 1 or not (last in ["A", "I"]) or bare != "A"): out[-1] = last + x; continue
		out.append(x)
	return " ".join(out)
static func _letters(s: String) -> bool:
	if s.is_empty() or s.length() > 4: return false
	for c in s: if c < "A" or c > "Z": return false
	return true

## Four figures in a row are said two and two ("four five, two one"), six three and three. Frequencies and runways stay in one piece, two
## values with a comma between them stay two, and "flight level three four zero one zero minutes" gets one.
static func group_figures(s: String) -> String:
	var w := s.split(" "); var i := 0
	while i < w.size():
		var n := 0
		while i + n < w.size() and _bare(w[i + n]) in NUMBERS and (n == 0 or not w[i + n - 1][-1] in [",", "."]): n += 1
		var next := w[i + n] if i + n < w.size() else ""
		if n > 3 and i > 1 and w[i - 1] == "level": w[i + 2] += ","
		elif (n == 4 or n == 6) and next != "point" and (i == 0 or w[i - 1] != "point") and not next.begins_with("hundred") and not next.begins_with("thousand"): w[i + n / 2 - 1] += ","
		elif n == 3 and i > 0 and w[i - 1] == "point": w[i] += ","      # "one three three point three, three five": the newer voices lose one of three equal figures otherwise
		i += maxi(n, 1)
	return " ".join(w)

static func _bare(w: String) -> String: return w.trim_suffix(",").trim_suffix(".").trim_suffix("?")
static func _value(w: String) -> bool: return _bare(w).to_lower() in FIGURES
## "Meridian two fourteen ..", "Tower one one eight .."
static func _named(piece: String) -> bool:
	var w := piece.split(" "); return w.size() > 1 and w[0] != w[0].to_lower() and (_value(w[1]) or w.size() > 2 and w[1] != w[1].to_lower() and _value(w[2]))

## In a hurry one comma after another disappears. The one after the first name stays, so do full stops, the comma in front of a callsign and the one between
## two figures: "two ninety, eight mile final" must not become "two ninety eight".
static func fewer_commas(s: String, key: String, keep: float) -> String:
	var p := s.split(", "); if p.size() < 3: return s
	var out := p[0] + ", " + p[1]
	for i in range(2, p.size()): out += (", " if _roll(key + "c%d" % i) < keep or p[i - 1].ends_with("mayday") or _named(p[i]) or _value(p[i].get_slice(" ", 0)) and _value(p[i - 1].get_slice(" ", p[i - 1].get_slice_count(" ") - 1)) else " ") + p[i]
	return out

## The own callsign at the end of an answer is said without thinking, a little faster and softer: {own} in front of it.
static func own_name(s: String) -> String:
	var at := s.rfind(", "); return s.left(at + 2) + "{own}" + s.substr(at + 2) if at > 0 and _named(s.substr(at + 2)) and not ". " in s.substr(at) else s

## "uh" while somebody looks something up: before the stand, the letter of the information, the altimeter, never before his own name and never inside a value.
static func look_for_word(s: String, key: String) -> String:
	var p := s.split(", "); var can := []
	for i in range(1, p.size()):
		if LOOK_UP.any(func(x: String) -> bool: return p[i].begins_with(x + " ")): can.append(i)
	if can.is_empty(): return s
	var at: int = can[Phraseology.roll(key + "where", can.size())]; p[at] = ("uh, " if Phraseology.roll(key + "which", 3) > 0 else "uh{0.15} ") + p[at]
	return ", ".join(p)

## Nobody says thirty words with one breath: a short one near the middle, after a full stop or a comma.
static func breathe_between(s: String) -> String:
	var mid := s.length() / 2; var best := -1
	for mark in [". ", ", "]:
		var at := s.find(mark)
		while at >= 0:
			var value := _value(s.left(at).get_slice(" ", s.left(at).get_slice_count(" ") - 1)) and _value(s.substr(at + 2).get_slice(" ", 0))      # the middle of a squawk
			if absi(at - mid) < mini(absi(best - mid), s.length() / 4) and not "mayday" in s.substr(at, 9) and not value: best = at
			at = s.find(mark, at + 1)
		if best >= 0: break
	return s if best < 0 else s.left(best + 2) + "{breath}" + s.substr(best + 2)

static func _roll(k: String) -> float: return Phraseology.roll(k, 997) / 997.0
