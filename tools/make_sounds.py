"""make_sounds.py LEXICON_DIR: writes radio/sounds.txt, how the natural voices say what their own dictionary does not know.

The engine (sherpa-onnx 2) has no rules for unknown words: it leaves them out without a word of warning. Missing in its dictionary are
names (Halden, Aurelia), "niner", "Juliett" and also thousands of ordinary forms (gets, carries, radios, opened). This tool looks at every
sentence of the game, builds the ordinary forms by rule and takes the names from the list below.
LEXICON_DIR holds lexicon-us-en.txt and lexicon-gb-en.txt of kokoro-multi-lang-v1_0. Prints what is still unknown.
"""
import os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
V = "ɑɐɒæəɚɛɜiɪuʊʌoeɔaAIOQWYᵻᵊ"

# American sounds; the British ones follow by rule unless they are given after a bar.
NAMES = """
the ðə|ðə
the+ ði|ði
a ɐ|ɐ
an ən|ən
to tə|tə
to+ tʊ|tʊ
to. tˈu|tˈuː
i ˌI|ˌI
and ænd|ənd
niner nˈInəɹ
alfa ˈælfə
juliett ʤˌuliˈɛt
uh ʌ|əː
um ʌm|əm
halden hˈɔldən
ils ˌIˌɛlˈɛs
atis ˈAɾɪs
ifr ˌIˌɛfˈɑɹ
vfr vˌiˌɛfˈɑɹ
rnav ˈɑɹnˌæv
rvr ˌɑɹvˌiˈɑɹ
atr ˌAtˌiˈɑɹ
crj sˌiˌɑɹʤˈA
ups jˌupˌiˈɛs
vor vˌiˌOˈɑɹ
ga ʤˌiˈA
apu ˌApˌijˈu
skyhawk skˈIhˌɔk
northcoast nˈɔɹθkˌOst
ridgeline ɹˈɪʤlˌIn
harborlink hˈɑɹbəɹlˌɪŋk
sunterra sʌntˈɛɹə
aurelia ɔɹˈiljə
novus nˈOvəs
corvane kˈɔɹvˌAn
silverline sˈɪlvəɹlˌIn
westmarch wˈɛstmˌɑɹʧ
embraer ˈɛmbɹˌAəɹ
cessna sˈɛsnə
winder wˈɪndəɹ
telecom tˈɛləkˌɑm
localizer lˈOkəlˌIzəɹ
readback ɹˈidbˌæk
callsign kˈɔlsˌIn
glideslope ɡlˈIdslˌOp
glidepath ɡlˈIdpˌæθ
taxilane tˈæksilˌAn
turnround tˈɜɹnɹˌWnd
marshaller mˈɑɹʃələɹ
overflight ˈOvəɹflˌIt
loudspeaker lˈWdspˌikəɹ
subtitle sˈʌbtˌIɾəl
stopbar stˈɑpbˌɑɹ
overdrawn ˌOvəɹdɹˈɔn
icer ˈIsəɹ
squelch skwˈɛlʧ
ingrid ˈɪŋɡɹɪd
zoe zˈOi
noor nˈʊɹ
rahman ɹˈɑmən
osei OsˈA
bea bˈi
tomas tOmˈɑs|tQmˈɑːs
evan ˈɛvən
ava ˈAvə
jamie ʤˈAmi
halvard hˈælvɑɹd
norrby nˈɔɹbi
brandt bɹˈænt
novak nˈOvæk
lindqvist lˈɪndkvɪst
okafor ˌOkəfˈɔɹ
doyle dˈYl
reyes ɹˈAəs
olav ˈOlɑv
elif ɛlˈif
jonas ʤˈOnəs
emil ˈAmil
fiona fiˈOnə
oskar ˈɑskəɹ
priya pɹˈijə
carla kˈɑɹlə
hugo hjˈuɡO
pavel pˈɑvəl
yusuf jˈusʊf
callum kˈæləm
dina dˈinə
gustav ɡˈʊstɑv
hana hˈɑnə|hˈɑːnə
joana ʤOˈænə
karim kəɹˈim
una ˈunə
viktor vˈɪktəɹ
kaur kˈWəɹ
moreau məɹˈO
keller kˈɛləɹ
larsen lˈɑɹsən
sato sˈɑtO|sˈɑːtQ
bjorn bjˈɔɹn
farid fəɹˈid
keiko kˈAkO
leon lˈiɑn
olivia Olˈɪviə
quinn kwˈɪn
umar ˈumɑɹ
wesley wˈɛsli
ximena hɪmˈAnə
marcus mˈɑɹkəs
rafael ɹˌɑfIˈɛl
willa wˈɪlə
abbott ˈæbət
castell kæstˈɛl
eriksen ˈɛɹɪksən
ferreira fəɹˈAɹə
haddad hədˈæd
ivers ˈIvəɹz
jansen ʤˈænsən
petrov pˈɛtɹɔv
tanaka tənˈɑkə|tənˈɑːkə
ueda uˈAdə
yilmaz jˈɪlmɑz
zeller zˈɛləɹ
boateng bwˈɑtɛŋ
conti kˈɑnti
engel ˈɛŋɡəl
fischer fˈɪʃəɹ
gallo ɡˈælO
ibarra ɪbˈɑɹə
joshi ʤˈOʃi
mbeki əmbˈɛki
nyberg nˈIbəɹɡ
thorne θˈɔɹn
varga vˈɑɹɡə
walsh wˈɔlʃ
rita ɹˈiɾə
valdez vældˈɛz
walt wˈɔlt
jennings ʤˈɛnɪŋz
dana dˈAnə
marcy mˈɑɹsi
whitfield wˈɪtfild
ines inˈɛs
tessari tɛsˈɑɹi
theo θˈiO
dorsey dˈɔɹsi
nadia nˈɑdiə
ruzic ɹˈuzɪʧ
kim kˈɪm
rowland ɹˈOlənd
calder kˈɔldəɹ
senn sˈɛn
agnes ˈæɡnəs
jory ʤˈɔɹi
marlow mˈɑɹlO
kenji kˈɛnʤi
arata əɹˈɑtə
mele mˈAlA
tuiasau tˌuiəsˈW
stefan stˈɛfən
vrba vˈɜɹbə
irina ɪɹˈinə
solano səlˈɑnO
bruno bɹˈunO
paula pˈɔlə
paul pˈɔl
demir dəmˈɪɹ
harriet hˈæɹiət
voss vˈɔs
marchetti mɑɹkˈɛɾi
emmett ˈɛmət
aydin ˈIdɪn
marta mˈɑɹtə
aziz əzˈiz
moen mˈOən
hoff hˈɔf
ruiz ɹuˈiz
pohl pˈOl
reis ɹˈIs
ellis ˈɛlɪs
dunn dˈʌn
los lˌɔs
angeles ˈænʤələs
las lˌɑs
de də
syracuse sˈɪɹəkjˌus
myers mˈIəɹz
juan wˈɑn
cancun kænkˈun
providenciales pɹˌɑvɪdˌɛnsiˈælɪs
hong hˈɔŋ
kong kˈɔŋ
o'hare Ohˈɛɹ
hopkins hˈɑpkɪnz
niagara nIˈæɡɹə
hancock hˈænkˌɑk
hartsfield hˈɑɹtsfild
sint sˈɪnt
pearson pˈɪɹsən
trudeau tɹudˈO
stanfield stˈænfild
gaulle ɡˈɔl
schiphol skˈɪphˌOl
gardermoen ɡˈɑɹdəɹmˌuən
fiumicino fjˌumiʧˈinO
barajas bəɹˈɑhəs
narita nəɹˈiɾə
incheon ˈɪnʧˌʌn
taoyuan tˌWjuˈɑn
pudong pˌudˈɔŋ
"""
SKIP = set("rwy cs gets_ fac tx nm ft kt gnd twr app del ctr twy stby mhz fl ms st spd freq sqk khdb emg khz ii iii altim hdg wx kw hz kwh kv hw fps loc sid gd px int minf ca km sz ssm dft ts fg br clr apch depg srunway mb lrc typ fmt uk roundi str dir py wp uv fx args neo gb hb wi fi slnc bfl sbound talpha hwlamp vis skl suvs kp interactable presets rocko noelle moira joelle isha serena aman stephanie nathan allison catherine gordon sangeeta neel fri oct multi".split())

def british(p):
    p = p.replace("ɾ", "t").replace("ᵻ", "ɪ").replace("O", "Q").replace("æ", "a")
    out = ""; i = 0; n = lambda k: p[k:k + 1]; after = lambda k: p[k:].lstrip("ˈˌ")[:1]
    pairs = {"ɜɹ": "ɜː", "ɔɹ": "ɔː", "ɑɹ": "ɑː", "ɪɹ": "ɪə", "ɛɹ": "ɛː", "əɹ": "ə", "ʊɹ": "ʊə"}
    while i < len(p):
        two = p[i:i + 2]
        if two in pairs:
            v = after(i + 2) in V and after(i + 2) != ""
            out += pairs[two] + ("ɹ" if v else ""); i += 2; continue
        c = p[i]
        if c == "i" and i and p[i - 1] in "ˈˌ" or c == "i" and len(out) > 1 and out[-2] in "ˈˌ": out += "iː"
        elif c == "u" and n(i + 1) != "ː": out += "uː"
        elif c == "ɑ" and n(i + 1) != "ː": out += "ɒ" if after(i + 1) not in V and after(i + 1) else "ɑː"
        elif c == "ɔ" and n(i + 1) != "ː": out += "ɔː" if n(i + 1) in "lk" or not after(i + 1) else "ɒ"
        else: out += c
        i += 1
    return out

def plural(s, gb): return s + ("s" if s[-1] in "ptkfθ" else (("ɪ" if gb else "ᵻ") + "z" if s[-1] in "szʃʒʧʤ" else "z"))
def past(s, gb):
    if s[-1] in "pkfθʃsʧ": return s + "t"
    if s[-1] == "d": return s + ("ɪ" if gb else "ᵻ") + "d"
    if s[-1] != "t": return s + "d"
    return (s[:-1] + "ɾᵻd") if not gb and s[-2:-1] in V else s + ("ɪ" if gb else "ᵻ") + "d"
def ing(s, gb): return (s[:-1] + "ɾɪŋ") if not gb and s[-1] == "t" and s[-2:-1] in V else s + "ɪŋ"

def read(path):
    d = {}
    for l in open(path, encoding="utf-8"):
        w, _, p = l.rstrip("\n").partition(" "); d.setdefault(w, p.replace(" ", ""))
    return d

def build(word, d, gb):
    """An ordinary form of a word that is known: gets, carries, radio's, opened, taxiing."""
    def st(*l): return next((d[x] for x in l if x in d), None)
    w = word.replace("’", "'")
    if w.endswith("'s"): s = st(w[:-2]) or build(w[:-2], d, gb); return plural(s, gb) if s else None
    if w.endswith("s'"): return d.get(w[:-1]) or build(w[:-1], d, gb)
    if w.endswith("ies"):
        s = st(w[:-3] + "y")
        if s: return plural(s, gb)
    if w.endswith("s") and not w.endswith("ss"):
        s = st(w[:-1], w[:-2]) or build(w[:-1], d, gb)
        if s: return plural(s, gb)
    if w.endswith("ied"):
        s = st(w[:-3] + "y")
        if s: return past(s, gb)
    if w.endswith("ed"):
        s = st(w[:-1], w[:-2], w[:-3] if w[-3:-2] == w[-4:-3] else w[:-2])
        if s: return past(s, gb)
    if w.endswith("ing"):
        s = st(w[:-3], w[:-3] + "e", w[:-4] if w[-4:-3] == w[-5:-4] else w[:-3])
        if s: return ing(s, gb)
    for pre in ("re", "un", "over", "stand"):
        if w.startswith(pre) and len(w) > len(pre) + 3 and w[len(pre):] in d and pre in d: return d[pre].replace("ˈ", "ˌ") + d[w[len(pre):]]
    return None

def sentences():
    for dp, dn, fn in os.walk(ROOT):
        dn[:] = [x for x in dn if x not in (".git", ".godot", "tests", "tools", "assets", "vendor", "build", "docs")]
        for f in sorted(fn):
            if not f.endswith((".gd", ".json")): continue
            for m in re.finditer(r'"((?:[^"\\\n]|\\.)*)"', open(os.path.join(dp, f), encoding="utf-8", errors="replace").read()):
                t = m.group(1)
                if "://" in t or ("_" in t and " " not in t) or (" " not in t and not (t[:1].isupper() and t[1:].islower())): continue
                yield re.sub(r"\{[^}]*\}|\\.|%[-+0-9.]*[a-zA-Z]", " ", t)

def main(lex):
    us, gb = read(lex + "/lexicon-us-en.txt"), read(lex + "/lexicon-gb-en.txt")
    out = {}
    for l in NAMES.split("\n"):
        if l.strip():
            w, _, p = l.partition(" "); a, _, b = p.partition("|"); out[w] = (a, b or british(a))
    ud = dict(us); gd = dict(gb)
    for w, (a, b) in out.items(): ud.setdefault(w, a); gd.setdefault(w, b)
    unknown = {}
    for s in sentences():
        for w in re.findall(r"[A-Za-z][A-Za-z']*", s):
            w = w.lower().strip("'")
            if len(w) < 2 or w in SKIP or w in out or (w in us and w in gb): continue
            a = us.get(w) or build(w, ud, False); b = gb.get(w) or build(w, gd, True)
            if a and not b: b = british(a)
            if b and not a: a = b.replace("ː", "").replace("Q", "O").replace("ɒ", "ɑ")
            if a: out[w] = (a, b)
            else: unknown[w] = unknown.get(w, 0) + 1
    known = set(open(lex + "/tokens.txt", encoding="utf-8").read().split()) if os.path.exists(lex + "/tokens.txt") else None
    for w, p in out.items():
        bad = {c for c in p[0] + p[1] if known and c not in known}
        if bad: sys.exit("not a sound of the engine: %s %s" % (w, bad))
    head = """# How the natural voices say the words that their own dictionary does not have. Made by tools/make_sounds.py; change it there.
# word, a tab, American sounds, a tab, British sounds (Misaki letters, as Kokoro 1.0 wants them). These lines come before the dictionary.
# The engine leaves out a word it does not know, silently. "the+" and "to+" stand before a word that begins with a vowel, "to." before a pause.
"""
    path = os.path.join(ROOT, "radio", "sounds.txt")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(head)
        for w in sorted(out): f.write("%s\t%s\t%s\n" % (w, *out[w]))
    print(len(out), "words written, unknown:", " ".join("%s:%d" % x for x in sorted(unknown.items(), key=lambda x: -x[1])))

if __name__ == "__main__": main(sys.argv[1])
