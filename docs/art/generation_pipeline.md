# Generated assets: concept image -> sculpted mesh -> game asset

> **Note (2026-12-09).** The figure half of this pipeline is history: the generated and realistic figures, `tools/ronin/`,
> `tools/gen/rig_figure.py` and `art/ronin_look.gd` were removed when the game settled on the cel-shaded swordsmen.
> The prop half (`tools/gen/prop_from_image.py`, `tools/gen/view_mesh.py`) is still how the town props in
> `assets/world/gen/` are made; those props are not in the repository (see the licence line below and `CREDITS.md`).

Set up and proven on 2026-12-02. This replaced hand-coded geometry for the fighters and is the route for town
props. Everything runs locally on the RTX 5070 (12 GB); nothing is uploaded.

## Tools (all outside the project)

| What | Where |
|---|---|
| Hunyuan3D 2.1 (official repo, Python 3.10 venv, torch 2.11 cu128) | `C:\Users\galwi\Projects\_tools\hunyuan3d` (`.venv`) |
| Run scripts | `C:\Users\galwi\Projects\_tools\hy_run\` |
| Model weights | `%USERPROFILE%\.cache\hy3dgen` (shape model, about 7 GB) and `C:\Users\galwi\Projects\_tools\hf_cache` (Stable Diffusion XL base, about 7 GB). Set `HF_HOME=C:/Users/galwi/Projects/_tools/hf_cache` |
| Blender 4.5 | `C:\Users\galwi\Projects\_tools\blender-4.5.10-windows-x64\blender.exe` |

Run every script with the venv's Python: `C:\Users\galwi\Projects\_tools\hunyuan3d\.venv\Scripts\python.exe`.

## Steps

1. **Concept image of our own design** (never a frame or character from an existing game):
   `hy_run/gen_image.py <out prefix> <count> <seed> <w> <h> "<prompt>" "<negative>"` (figures, 768x1344 or 832x1216),
   `hy_run/batch_images.py <dir> <seeds per prompt>` (the town prop list is inside the script). About 15 s per image.
   Prompts are cut at 77 tokens: keep them short. Words like "model sheet" produce multi-figure sheets: avoid.
2. **Make a figure symmetric** if a hand rests on the body (it must hang clear for rigging):
   `hy_run/mirror.py <in.png> <out.png> left|right`.
3. **Shape**: `hy_run/gen_shape.py <image.png> <out.glb> [steps=50] [octree=380] [seed]` or
   `hy_run/batch_shapes.py <out dir> <images...>`. Measured: 60 to 120 s per mesh, 7.7 GB peak graphics memory,
   0.3 to 1.5 million triangles. The batch script cuts the subject out itself (`hy_run/cutout.py` plus the matting
   model); the stock background remover alone deletes dark roofs on grey backgrounds.
4. **Look at it** before using it: `blender -b --python tools/gen/view_mesh.py -- <mesh.glb> <out.png> clay|tex 0,90,180,270 [persp]`
   writes `<out>.v0.png ...` (join with ffmpeg hstack).
5. **Figure -> rigged character**: `blender -b --python tools/gen/rig_figure.py -- <gen.glb> <cut-out.png> C:/out/base_body.blend C:/out/drifter.blend assets/characters/ronin/figure.glb [save.blend]`.
   It reduces to 150k triangles, scales to the body (constants `SHOULDER_TOP`, `GEN_SHOULDER`, `SLIM`, `HAT` at the
   top: `GEN_SHOULDER` is the shoulder height on the generated mesh in its own -1..1 units, read it off
   `C:/out/patches/measure.py`-style slices), colours it from the concept (front projection, per vertex), bakes fold
   shading into alpha, poses the skeleton like the sculpt, copies and smooths skin weights (arms separated from the
   body by a slanted line, everything above the neck on the head bone), un-poses to the rest pose, and keeps only
   the cloak from the built outfit (`drifter.blend`, made by `tools/ronin/build_ronin.py ... drifter`, which also
   owns the cloak's cloth bones). Then re-import: delete `.godot/imported/figure.glb-*`, run `--headless --import`;
   the `.import` must keep the bone map (`bonemap_mpfb.tres`).
6. **Prop -> static asset in two levels of detail**: `blender -b --python tools/gen/prop_from_image.py -- <gen.glb> <cut-out.png> assets/world/gen/<name> <height m> <hi tris> <lo tris>`.
   Finds the angle the concept looks down from, colours what the picture sees, mirrors colour to the unseen side,
   bakes shade into alpha, seats it on the ground. Vertex colours only (no UVs).

In Godot the figure uses the `FIGURE` shader in `art/ronin_look.gd` (vertex colour as albedo, alpha as baked shade,
tri-planar cloth weave, `recolor` for the opponent). Props need a material that reads vertex colour the same way.

## Limits found

- **Textures work since 2026-12-02 (evening).** The owner installed the CUDA Toolkit 12.8; the Windows SDK headers
  came from Microsoft's NuGet packages (`_tools\winsdk`); `hy_run/build_paint.bat` builds the two native parts (the
  rasteriser source needed three small Windows fixes, originals kept as `*.orig`). Run
  `hy_run/gen_paint.py <mesh.glb> <concept.png> <out dir> [views=6] [res=512]`: about 7 minutes, 13.4 GB peak (it
  spills a little past the card's 12 GB into system memory and still finishes). Output: `textured_mesh.obj` with
  albedo, roughness and metallic maps and UVs, about 20k vertices. Give that `.obj` to `tools/gen/rig_figure.py` in
  place of the raw `.glb`: UVs and maps are carried through, the game's `FIGURE` shader reads them (`painted`).
  Props are not re-textured yet.
- **Faces and hands** come out as blank plates and mitts at this resolution. The face is masked by design; hands
  need a separate pass (keep the base body's hands, or generate hands separately).
- **Proportions follow the concept.** Painterly concepts give stocky figures; `SLIM` and `HAT` correct it. A leaner
  concept is the better fix.
- **One fused surface.** Anything that must move on its own (cloak, ribbons, hair) has to be a separate cloth piece.
- **Licence**: Tencent Hunyuan 3D 2.1 Community License. Not licensed in the EU, UK or South Korea; outputs may not
  be used there or to train other models; over 1 million monthly users needs a separate licence. Stable Diffusion XL
  base is CreativeML Open RAIL++-M. Record both in CREDITS.md before any release.
