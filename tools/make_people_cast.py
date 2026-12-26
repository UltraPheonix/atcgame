"""The four regulars: who they are and what their bodies look like. Numbers are shape weights for make_people_base.py."""
import numpy as np
import make_people_base as B

CAST = [
    {   # the old hand: thirty years at the desk, heavy, grey beard, cardigan, reading glasses
        "id": "walter", "name": "Walter Holm", "age": 61, "desk": "TWR",
        "macro": dict(gender=1.0, age=60, muscle=.46, weight=.66, height=.55, race={"caucasian": 1.0}, prop=.55),
        "detail": {"nose/nose-scale-horiz": .30, "nose/nose-volume": .30, "nose/nose-hump": .15, "ears/ear-scale": .35, "ears/ear-lobe": .5, "head/head-fat": .25, "eyes/eye-bag": .30, "neck/neck-double": .30, "stomach/stomach-tone": -.3, "chin/chin-width": .2, "eyebrows/eyebrows-trans": .1},
        "face": {"LeftUpperLidOpen": .35, "RightUpperLidOpen": .35, "MouthLeftPullUp": .16, "MouthRightPullUp": .14, "LeftCheekUp": .15, "RightCheekUp": .15},
        "hairline": {0: .092, 30: .104, 52: .070, 72: .036, 86: -.012, 100: .010, 125: -.03, 180: -.080}, "style": "parted", "style_args": {"length": .050, "count": 340, "thin": .35},
        "brow": {"y": .0215, "h": .0052, "arch": .003, "bushy": 90, "n": 420}, "beard": {"count": 620, "len": .0125, "top": .030},
        "look": {"tone": (.80, .605, .515), "lips": (.66, .42, .38), "hair": (.60, .585, .56), "age": 61, "man": True, "blush": 1.3, "scalp": .30, "stubble": .75, "shadow": .15, "freckles": .25, "lash": .7},
        "wear": {"top": {"slot": "top", "sleeve": .90, "hem": -.085, "neck": .002, "ease": .013, "loose": .016, "open": .075, "grow": .055, "bend": .16, "gap": .009, "hempin": .4, "cuff": (.045, "rib", .004, .0022), "leash": .032}, "under": {"depth": .20, "v": .060}, "collar": {"gap": 15, "point": .068}, "placket": (.058,), "trousers": {"cut": .016, "waist": .05}, "headset": {"mic": -1}, "glasses": {}},
    },
    {   # calm, exact, mid forties, dark blond hair in a low bun, fine jumper over a shirt
        "id": "ingrid", "name": "Ingrid Dahl", "age": 44, "desk": "APP",
        "macro": dict(gender=0.0, age=40, muscle=.52, weight=.50, height=.60, race={"caucasian": 1.0}, prop=.75, cup=.45, firm=.55),
        "detail": {"nose/nose-hump": .20, "nose/nose-scale-vert": .15, "cheek/cheek-bones": .35, "head/head-oval": .35, "chin/chin-prominent": .15, "mouth/mouth-scale-horiz": .12},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "MouthLeftPullUp": .14, "MouthRightPullUp": .16},
        "hairline": {0: .072, 35: .064, 55: .050, 72: .024, 86: -.006, 100: .008, 125: -.028, 180: -.060}, "style": "bun",
        "brow": {"y": .0205, "h": .0033, "arch": .0050, "n": 380},
        "look": {"tone": (.835, .655, .565), "lips": (.70, .40, .37), "hair": (.42, .30, .19), "age": 42, "man": False, "blush": .9, "scalp": .55, "freckles": .5, "nail": (.80, .55, .52)},
        "wear": {"top": {"slot": "top", "sleeve": .90, "hem": -.045, "neck": .016, "ease": .009, "loose": .010, "grow": .050, "bend": .10, "gap": .006, "collar": "crew", "hemband": True, "cuff": (.040, "rib", .003, .0018), "leash": .030, "vee": True}, "collar": {"gap": 17, "point": .060, "stand": .027}, "trousers": {"cut": .010, "waist": .06}, "headset": {"one": "L", "wide": .003}},
    },
    {   # thirties, tall and slim, white shirt with the sleeves turned up, lanyard, short beard
        "id": "samuel", "name": "Samuel Osei", "age": 36, "desk": "GND",
        "macro": dict(gender=1.0, age=33, muscle=.60, weight=.47, height=.62, race={"african": 1.0}, prop=.8),
        "detail": {"head/head-oval": .30, "chin/chin-width": .15, "nose/nose-scale-horiz": -.15, "cheek/cheek-bones": .2},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "MouthLeftPullUp": .16, "MouthRightPullUp": .16},
        "hairline": {0: .070, 40: .067, 55: .045, 75: .020, 88: -.022, 100: .006, 125: -.03, 180: -.078}, "style": "crop",
        "brow": {"y": .0205, "h": .0042, "arch": .003, "n": 520}, "beard": {"count": 0, "len": .004, "top": .026},
        "look": {"tone": (.415, .262, .190), "lips": (.40, .235, .205), "hair": (.050, .040, .036), "age": 35, "man": True, "dark": 1.0, "blush": .5, "scalp": .85, "stubble": .95, "shadow": .35, "freckles": .1, "nail": (.60, .43, .38)},
        "wear": {"top": {"slot": "top", "sleeve": .30, "hem": .02, "neck": .004, "ease": .011, "loose": .015, "grow": .070, "bend": .06, "gap": .005, "hempin": 1.0, "turned": True, "cuff": (.036, "top", -.003, .0035), "leash": .038, "vee": True}, "collar": {"gap": 13, "point": .068}, "placket": (.040,), "trousers": {"cut": .012, "waist": .055, "belt": "belt"}, "headset": {"mic": 1}, "lanyard": {"drop": .33}, "watch": {"arm": "L"}},
    },
    {   # the new one, twenty six, chin length black hair, thick knitted jumper
        "id": "noor", "name": "Noor Rahman", "age": 26, "desk": "DEL",
        "macro": dict(gender=0.0, age=26, muscle=.48, weight=.47, height=.46, race={"caucasian": .55, "asian": .30, "african": .15}, prop=.75, cup=.4, firm=.6),
        "detail": {"head/head-oval": .4, "eyes/eye-scale": .12, "mouth/mouth-lowerlip-volume": .15},
        "face": {"LeftUpperLidOpen": .30, "RightUpperLidOpen": .30, "MouthLeftPullUp": .18, "MouthRightPullUp": .18},
        "hairline": {0: .070, 35: .062, 55: .046, 72: .020, 86: -.010, 100: .006, 125: -.03, 180: -.070}, "style": "bob",
        "brow": {"y": .0215, "h": .0039, "arch": .0045, "n": 560},
        "look": {"tone": (.715, .520, .400), "lips": (.62, .345, .32), "hair": (.055, .042, .038), "age": 26, "man": False, "blush": .7, "scalp": .8, "freckles": .1, "nail": (.78, .56, .50)},
        "wear": {"top": {"slot": "top", "sleeve": .97, "hem": -.075, "neck": .010, "ease": .015, "loose": .020, "grow": .060, "bend": .22, "gap": .010, "collar": "crew", "hemband": True, "cuff": (.045, "rib", .005, .0030), "leash": .038}, "trousers": {"cut": .012, "waist": .06}, "headset": {"one": "R", "wide": .010}, "lanyard": {"drop": .30, "lift": .006}},
    },
]


def shape(src, p):
    v = src.v.copy(); m = dict(p["macro"]); B.macro(src, v, **m); B.detail(src, v, p["detail"])
    v[:, 1] -= v[:13380, 1].min(); return v
