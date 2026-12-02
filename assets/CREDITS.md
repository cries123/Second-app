# Asset credits

## Characters and animations

`assets/characters/*.glb` and `assets/animations/*.glb` come from the
[Mesh2Motion](https://github.com/scottpetrovic/mesh2motion-app) project
(`static/assets/human`). Its art assets (models, rigs, animations) are
released under **CC0 1.0 Universal** (public domain).

The files were converted for Godot: meshopt compression removed and vertex
data de-quantized with glTF-Transform. No other changes.

## Sound effects, city materials and level geometry

Generated in code at runtime; no asset files.

## Scanned surfaces and props (showcase scene)

`assets/polyhaven/` holds textures and models from [Poly Haven](https://polyhaven.com),
all released under **CC0 1.0 Universal** (public domain). They are fetched by
`tools/fetch_polyhaven.py`, which lists every asset by name.
