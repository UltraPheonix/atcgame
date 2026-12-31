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
	Mood.CALM: [0.95, 1.0, 0.0, 1.0, 1.0, 1.0], Mood.RUSH: [1.09, 1.008, 1.0, 0.3, 0.0, 0.45], Mood.TIRED: [0.86, 0.980, -1.5, 1.6, 1.5, 1.0],
	Mood.TENSE: [1.03, 1.015, 1.5, 1.3, 0.3, 0.8], Mood.EMERGENCY: [1.07, 1.035, 2.5, 3.0, 0.0, 1.0], Mood.RELIEVED: [0.90, 0.990, -0.5, 3.0, 0.6, 1.0]}
## s between the button and the first word, s between the last word and the button (the middle of what people do)
const BUTTON := {Mood.RUSH: [0.10, 0.07], Mood.EMERGENCY: [0.25, 0.30], Mood.TIRED: [0.24, 0.18]}
const WPS := 2.95                 ## words a second at speed 1.0 (measured with the lines of a whole shift)
const NUMBERS := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner", "nine"]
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
	var m := mood_of(ac, load_, waited); var h: Array = HOW[m]; var p := person.duplicate(); var part := 1.0
	if p.get("me", false) or not p.get("crew", false): part = 0.6           # controllers show less of it: that is their trade
	p.mood = m; p.tempo = float(p.tempo) * lerpf(1.0, h[0], part if m != Mood.CALM else 1.0); p.pitch = float(p.pitch) * lerpf(1.0, h[1], part); p.loudness = float(p.get("loudness", 0.0)) + h[2] * part
	p.breath = float(p.get("breath", 0.0)) * h[3]; p.uh = float(p.get("uh", 0.0)) * h[4]; p.commas = h[5]; return p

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
	if RadioCast.ABOUT.size() > int(who.speaker): who.tempo = snappedf(who.tempo * RadioCast.ABOUT[int(who.speaker)][1], 0.01)
	if plain or not who.has("mood"): return {"text": s, "who": who}
	var key := "%s|%s" % [text, who.speaker]; var words := text.split(" ", false).size(); var m: Mood = who.mood
	if m != Mood.RUSH: s = group_figures(s)
	if who.commas < 1.0: s = fewer_commas(s, key, who.commas)
	var room := Phraseology.duration(text) - 0.25 - words / (WPS * RadioVoices.NATURAL_TEMPO * float(person.tempo))       # s left over in the time the radio gives the line
	if m == Mood.EMERGENCY and s.begins_with("Mayday"): s = s.replace("Mayday, mayday, mayday, ", "Mayday, mayday, mayday! ")
	if who.uh > 0.0 and room > 0.45 and not "uh" in text.to_lower().replace(",", "").split(" ") and _roll(key + "uh") < who.uh:
		var with_uh := look_for_word(s, key)
		if with_uh != s: s = with_uh; room -= 0.45
	var deep: float = who.breath * (0.9 if words > 13 else (0.4 if words > 6 else 0.1))
	if room > 0.4 and _roll(key + "breath") < deep: s = "{breath}" + s; room -= 0.42
	if words > 24 and room > 0.4: s = breathe_between(s)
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

## Four figures in a row are said two and two ("four five, two one"), six three and three. Frequencies and runways stay in one piece.
static func group_figures(s: String) -> String:
	var w := s.split(" "); var i := 0
	while i < w.size():
		var n := 0
		while i + n < w.size() and (w[i + n] in NUMBERS or n > 0 and w[i + n].trim_suffix(",").trim_suffix(".") in NUMBERS and not w[i + n - 1][-1] in [",", "."]): n += 1
		var next := w[i + n] if i + n < w.size() else ""
		if (n == 4 or n == 6) and next != "point" and (i == 0 or w[i - 1] != "point") and not next.begins_with("hundred") and not next.begins_with("thousand"): w[i + n / 2 - 1] += ","
		i += maxi(n, 1)
	return " ".join(w)

## In a hurry one comma after another disappears; the one after the first name and full stops stay.
static func fewer_commas(s: String, key: String, keep: float) -> String:
	var p := s.split(", "); if p.size() < 3: return s
	var out := p[0] + ", " + p[1]
	for i in range(2, p.size()): out += (", " if _roll(key + "c%d" % i) < keep or p[i - 1].ends_with("mayday") else " ") + p[i]
	return out

## "uh" where people look for a word: before a piece of the sentence that starts with a word, never inside a value and never before a figure.
static func look_for_word(s: String, key: String) -> String:
	var p := s.split(", "); var can := []
	for i in range(1, p.size()):
		var first := p[i].get_slice(" ", 0).trim_suffix("."); if not first in NUMBERS and not first in ["mayday", "good", "g'day", "morning", "please", "thank", "cheers"] and (i > 1 or p[0].begins_with("Halden") == false): can.append(i)
	if can.is_empty(): return s
	var at: int = can[Phraseology.roll(key + "where", can.size())]; p[at] = ("uh, " if Phraseology.roll(key + "which", 3) > 0 else "uh{0.15} ") + p[at]
	return ", ".join(p)

## Nobody says thirty words with one breath: a short one near the middle, after a full stop or a comma.
static func breathe_between(s: String) -> String:
	var mid := s.length() / 2; var best := -1
	for mark in [". ", ", "]:
		var at := s.find(mark)
		while at >= 0:
			if absi(at - mid) < mini(absi(best - mid), s.length() / 4) and not "mayday" in s.substr(at, 9): best = at
			at = s.find(mark, at + 1)
		if best >= 0: break
	return s if best < 0 else s.left(best + 2) + "{breath}" + s.substr(best + 2)

static func _roll(k: String) -> float: return Phraseology.roll(k, 997) / 997.0
