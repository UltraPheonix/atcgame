"""The four regulars: who they are and what their bodies look like. Numbers are shape weights for make_people_base.py."""
import numpy as np
import make_people_base as B

CAST = [
    {   # the old hand: thirty years at the desk, heavy, grey, cardigan, reading glasses
        "id": "walter", "name": "Walter Holm", "age": 61, "desk": "TWR",
        "macro": dict(gender=1.0, age=60, muscle=.46, weight=.66, height=.55, race={"caucasian": 1.0}, prop=.55),
        "detail": {"nose/nose-scale-horiz": .30, "nose/nose-volume": .30, "nose/nose-hump": .15, "ears/ear-scale": .35, "ears/ear-lobe": .5, "head/head-fat": .25, "eyes/eye-bag": .30, "neck/neck-double": .30, "stomach/stomach-tone": -.3, "chin/chin-width": .2, "eyebrows/eyebrows-trans": .1},
    },
    {   # calm, exact, mid forties, dark blond hair tied back, jumper over a shirt
        "id": "ingrid", "name": "Ingrid Dahl", "age": 44, "desk": "APP",
        "macro": dict(gender=0.0, age=40, muscle=.52, weight=.50, height=.60, race={"caucasian": 1.0}, prop=.75, cup=.45, firm=.55),
        "detail": {"nose/nose-hump": .20, "nose/nose-scale-vert": .15, "cheek/cheek-bones": .35, "head/head-oval": .35, "chin/chin-prominent": .15, "mouth/mouth-scale-horiz": .12},
    },
    {   # thirties, tall and slim, white shirt with the sleeves rolled up, lanyard, short beard
        "id": "samuel", "name": "Samuel Osei", "age": 36, "desk": "GND",
        "macro": dict(gender=1.0, age=33, muscle=.60, weight=.47, height=.66, race={"african": 1.0}, prop=.8),
        "detail": {"head/head-oval": .30, "chin/chin-width": .15, "nose/nose-scale-horiz": -.15, "cheek/cheek-bones": .2},
    },
    {   # the new one, twenty six, shoulder length black hair, knitted jumper
        "id": "noor", "name": "Noor Rahman", "age": 26, "desk": "DEL",
        "macro": dict(gender=0.0, age=26, muscle=.48, weight=.47, height=.42, race={"caucasian": .55, "asian": .30, "african": .15}, prop=.75, cup=.4, firm=.6),
        "detail": {"head/head-oval": .4, "eyes/eye-scale": .12, "mouth/mouth-lowerlip-volume": .15},
    },
]


def shape(src, p):
    v = src.v.copy(); m = dict(p["macro"]); B.macro(src, v, **m); B.detail(src, v, p["detail"])
    v[:, 1] -= v[:13380, 1].min(); return v
