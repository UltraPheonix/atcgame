"""The regulars (four controllers, two technicians, the duty officer): who they are and what their bodies look like. Numbers are shape weights for make_people_base.py."""
import numpy as np
import make_people_base as B

CAST = [
    {   # the old hand: thirty years at the desk, heavy, grey beard, cardigan, reading glasses
        "id": "walter", "tall": 1.79, "name": "Walter Holm", "age": 61, "desk": "TWR",
        "macro": dict(gender=1.0, age=60, muscle=.46, weight=.66, height=.55, race={"caucasian": 1.0}, prop=.55),
        "detail": {"nose/nose-scale-horiz": .30, "nose/nose-volume": .30, "nose/nose-hump": .15, "ears/ear-scale": .35, "ears/ear-lobe": .5, "head/head-fat": .25, "eyes/eye-bag": .30, "neck/neck-double": .30, "stomach/stomach-tone": -.3, "chin/chin-width": .2, "eyebrows/eyebrows-trans": .1},
        "face": {"LeftUpperLidOpen": .35, "RightUpperLidOpen": .35, "SMILE": .22, "LeftCheekUp": .15, "RightCheekUp": .15},
        "hairline": {0: .092, 30: .104, 52: .070, 72: .036, 86: -.012, 100: .010, 125: -.03, 180: -.080}, "style": "parted", "style_args": {"top": .014, "side": .0065},
        "brow": {"y": .0215, "h": .0052, "arch": .003, "n": 420}, "beard": {"shell": .0085, "top": .030},
        "look": {"tone": (.80, .605, .515), "lips": (.66, .42, .38), "hair": (.60, .585, .56), "age": 61, "man": True, "blush": 1.3, "scalp": .30, "stubble": .75, "shadow": .15, "freckles": .25, "lash": .7},
        "wear": {"top": {"slot": "top", "sleeve": .90, "hem": -.085, "neck": .002, "ease": .013, "loose": .016, "open": .075, "grow": .055, "bend": .16, "gap": .009, "hempin": .4, "cuff": (.045, "rib", .004, .0022), "leash": .032}, "under": {"depth": .20, "v": .060}, "collar": {"gap": 15, "point": .068}, "placket": (.058,), "trousers": {"cut": .016, "waist": .05}, "headset": {"mic": -1}, "glasses": {}},
    },
    {   # calm, exact, mid forties, dark blond hair in a low bun, fine jumper over a shirt
        "id": "ingrid", "tall": 1.72, "name": "Ingrid Dahl", "age": 44, "desk": "APP",
        "macro": dict(gender=0.0, age=40, muscle=.52, weight=.50, height=.60, race={"caucasian": 1.0}, prop=.75, cup=.45, firm=.55),
        "detail": {"nose/nose-hump": .20, "nose/nose-scale-vert": .15, "cheek/cheek-bones": .35, "head/head-oval": .35, "chin/chin-prominent": .15, "mouth/mouth-scale-horiz": .12},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "SMILE": .22},
        "hairline": {0: .072, 35: .064, 55: .050, 72: .024, 86: -.006, 100: .008, 125: -.028, 180: -.060}, "style": "bun",
        "brow": {"y": .0205, "h": .0033, "arch": .0050, "n": 380},
        "look": {"tone": (.835, .655, .565), "lips": (.70, .40, .37), "hair": (.42, .30, .19), "age": 42, "man": False, "blush": .9, "scalp": .55, "freckles": .5, "nail": (.80, .55, .52)},
        "wear": {"top": {"slot": "top", "sleeve": .90, "hem": -.045, "neck": .016, "ease": .009, "loose": .010, "grow": .050, "bend": .10, "gap": .006, "collar": "crew", "hemband": True, "cuff": (.040, "rib", .003, .0018), "leash": .030, "vee": True}, "collar": {"gap": 17, "point": .060, "stand": .027, "slot": "shirt"}, "trousers": {"cut": .010, "waist": .06}, "headset": {"one": "L", "wide": .003}},
    },
    {   # thirties, tall and slim, white shirt with the sleeves turned up, lanyard, short beard
        "id": "samuel", "tall": 1.85, "name": "Samuel Osei", "age": 36, "desk": "GND",
        "macro": dict(gender=1.0, age=33, muscle=.60, weight=.47, height=.62, race={"african": 1.0}, prop=.8),
        "detail": {"head/head-oval": .30, "chin/chin-width": .15, "nose/nose-scale-horiz": -.15, "cheek/cheek-bones": .2},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "SMILE": .22},
        "hairline": {0: .070, 40: .067, 55: .045, 75: .020, 88: -.022, 100: .006, 125: -.03, 180: -.078}, "style": "crop",
        "brow": {"y": .0205, "h": .0042, "arch": .003, "n": 520}, "beard": {"count": 0, "len": .004, "top": .026},
        "look": {"tone": (.415, .262, .190), "lips": (.40, .235, .205), "hair": (.050, .040, .036), "age": 35, "man": True, "dark": 1.0, "blush": .5, "scalp": .85, "stubble": .95, "shadow": .35, "freckles": .1, "nail": (.60, .43, .38)},
        "wear": {"top": {"slot": "top", "sleeve": .30, "hem": .02, "neck": .004, "ease": .011, "loose": .015, "grow": .070, "bend": .06, "gap": .005, "hempin": 1.0, "turned": True, "cuff": (.036, "top", -.003, .0035), "leash": .038, "vee": True}, "collar": {"gap": 13, "point": .068}, "placket": (.040,), "trousers": {"cut": .012, "waist": .055, "belt": "belt"}, "headset": {"mic": 1}, "lanyard": {"drop": .33}, "watch": {"arm": "L"}},
    },
    {   # the new one, twenty six, chin length black hair, thick knitted jumper
        "id": "noor", "tall": 1.62, "name": "Noor Rahman", "age": 26, "desk": "DEL",
        "macro": dict(gender=0.0, age=26, muscle=.48, weight=.47, height=.46, race={"caucasian": .55, "asian": .30, "african": .15}, prop=.75, cup=.4, firm=.6),
        "detail": {"head/head-oval": .4, "eyes/eye-scale": .12, "mouth/mouth-lowerlip-volume": .15},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "SMILE": .22},
        "hairline": {0: .070, 35: .062, 55: .046, 72: .020, 86: -.010, 100: .006, 125: -.03, 180: -.070}, "style": "bob",
        "brow": {"y": .0215, "h": .0039, "arch": .0045, "n": 560},
        "look": {"tone": (.715, .520, .400), "lips": (.62, .345, .32), "hair": (.055, .042, .038), "age": 26, "man": False, "blush": .7, "scalp": .8, "freckles": .1, "nail": (.78, .56, .50)},
        "wear": {"top": {"slot": "top", "sleeve": .97, "hem": -.075, "neck": .010, "ease": .015, "loose": .020, "grow": .060, "bend": .22, "gap": .010, "collar": "crew", "hemband": True, "cuff": (.045, "rib", .005, .0030), "leash": .038}, "trousers": {"cut": .012, "waist": .06}, "headset": {"one": "R", "wide": .010}, "lanyard": {"drop": .30, "lift": .006}},
    },
    {   # technician, fifty, stocky, cropped hair that has moved back, moustache, orange vest over a polo shirt
        "id": "tomas", "tall": 1.74, "name": "Tomas Reyes", "age": 50, "desk": "",
        "macro": dict(gender=1.0, age=47, muscle=.49, weight=.70, height=.55, race={"caucasian": .72, "african": .28}, prop=.55),
        "detail": {"nose/nose-volume": .25, "nose/nose-hump": .30, "head/head-fat": .30, "chin/chin-width": .35, "ears/ear-scale": .15, "neck/neck-double": .15, "eyes/eye-bag": .15},
        "face": {"LeftUpperLidOpen": .20, "RightUpperLidOpen": .20, "SMILE": .30},
        "hairline": {0: .098, 25: .104, 48: .066, 72: .030, 86: -.014, 100: .008, 125: -.03, 180: -.078}, "style": "crop", "style_args": {"height": .0045},
        "brow": {"y": .0208, "h": .0050, "arch": .002, "n": 560}, "beard": {"shell": .0065, "top": -.2, "must": 1.0},
        "look": {"tone": (.665, .470, .360), "lips": (.56, .345, .31), "hair": (.115, .100, .092), "age": 50, "man": True, "dark": .3, "blush": .9, "scalp": .55, "stubble": .8, "shadow": .35, "freckles": .15, "nail": (.72, .52, .46)},
        "wear": {"top": {"slot": "top", "sleeve": -.15, "hem": .01, "neck": .004, "ease": .012, "loose": .016, "grow": .055, "bend": .10, "gap": .006, "hempin": 1.0, "cuff": (.018, "top", .002, .0022), "leash": .034, "vee": True}, "collar": {"gap": 15, "point": .062, "stand": .024}, "trousers": {"cut": .024, "waist": .050, "belt": "belt"}, "shoes": {"boot": .035}, "vest": True, "watch": {"arm": "L"}},
    },
    {   # technician, twenty nine, small and quick, ponytail, long sleeved work shirt under a yellow vest
        "id": "june", "tall": 1.60, "name": "June Park", "age": 29, "desk": "",
        "macro": dict(gender=0.0, age=28, muscle=.49, weight=.485, height=.46, race={"asian": 1.0}, prop=.75, cup=.4, firm=.6),
        "detail": {"cheek/cheek-bones": .25, "head/head-oval": -.0, "mouth/mouth-lowerlip-volume": .10, "chin/chin-prominent": .10},
        "face": {"LeftUpperLidOpen": .25, "RightUpperLidOpen": .25, "SMILE": .30},
        "hairline": {0: .072, 35: .064, 55: .048, 72: .022, 86: -.008, 100: .008, 125: -.028, 180: -.064}, "style": "bun", "style_args": {"tail": .17, "knot": (.022, .006), "thick_": .006},
        "brow": {"y": .0210, "h": .0036, "arch": .0035, "n": 460},
        "look": {"tone": (.810, .640, .520), "lips": (.70, .42, .385), "hair": (.040, .031, .029), "age": 29, "man": False, "blush": .8, "scalp": .8, "freckles": .05, "nail": (.82, .62, .56)},
        "wear": {"top": {"slot": "top", "sleeve": .92, "hem": -.03, "neck": .006, "ease": .012, "loose": .016, "grow": .055, "bend": .10, "gap": .007, "collar": "crew", "cuff": (.030, "rib", .003, .0020), "leash": .034}, "trousers": {"cut": .020, "waist": .055, "belt": "belt"}, "shoes": {"boot": .035}, "vest": True},
    },
    {   # duty officer, fifty seven, slim and upright, short silver hair, navy jacket over a white blouse
        "id": "helena", "tall": 1.74, "name": "Helena Marsh", "age": 57, "desk": "",
        "macro": dict(gender=0.0, age=57, muscle=.505, weight=.50, height=.62, race={"caucasian": 1.0}, prop=.75, cup=.45, firm=.5),
        "detail": {"nose/nose-scale-vert": .25, "nose/nose-hump": .10, "cheek/cheek-bones": .55, "head/head-oval": .20, "chin/chin-prominent": .25, "chin/chin-width": .10, "eyes/eye-bag": .25, "ears/ear-lobe": .3},
        "face": {"LeftUpperLidOpen": .18, "RightUpperLidOpen": .18, "SMILE": .26},
        "hairline": {0: .080, 30: .076, 52: .060, 72: .028, 86: -.016, 100: -.004, 125: -.034, 180: -.074}, "style": "swept",
        "brow": {"y": .0212, "h": .0032, "arch": .0050, "n": 340},
        "look": {"tone": (.815, .630, .540), "lips": (.66, .34, .33), "hair": (.62, .61, .60), "age": 56, "man": False, "blush": 1.0, "scalp": .30, "freckles": .3, "lash": .8, "nail": (.62, .22, .24)},
        "wear": {"top": {"slot": "top", "sleeve": .93, "hem": -.115, "neck": .004, "ease": .015, "loose": .010, "open": .115, "grow": .030, "bend": .30, "gap": .009, "hempin": .5, "edge": ("top", .012), "cuff": (.014, "top", .001, .0025), "leash": .026}, "under": {"depth": .24, "v": .085}, "collar": {"gap": 24, "point": .062, "stand": .024}, "trousers": {"cut": .011, "waist": .055}, "lanyard": {"drop": .34, "lift": .006}, "watch": {"arm": "L", "r": .0145}},
    },
]


def shape(src, p):
    v = src.v.copy(); m = dict(p["macro"]); B.macro(src, v, **m); B.detail(src, v, p["detail"])
    v[:, 1] -= v[:13380, 1].min(); return v * (p["tall"] / v[:13380, 1].max()) if "tall" in p else v
