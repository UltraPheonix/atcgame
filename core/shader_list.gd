extends Resource
## Every kind of surface of the game, once each: the shader files and the ready-made materials that only scripts create. The real one is core/shaders.tres; "--suite=shader_list --write" makes it again.
## 1. The export finds the graphics programs of a game only through materials in files. Nearly all materials here are made by scripts, so without this list hardly any would be in the package.
## 2. Loading it at the start makes the graphics card's programs in the background, all at the same time, while the airport is still being built (core/main.gd).
@export var materials: Array[Material] = []
