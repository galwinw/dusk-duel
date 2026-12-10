# Environment realism plan: from blocks to a believable dusk town

Written 2026-12-01 for Godot 4.7.2, Forward+, target about 60 fps on an RTX 5070.
Assets referred to are listed in `assets/world/ASSETS.md`. Scene code today: `world/dusk_town.gd`
(built by `world/meadow.gd`).

**How to read the evidence marks**

- **[V]** checked today against the Godot stable documentation (which is the 4.7 branch); pages are listed
  in section 13.
- **[P]** read from this project's files (code, `.import` files, downloaded assets).
- **[E]** my estimate or craft judgement. Not measured, because no Godot window was run tonight. Every
  number marked [E] needs a measurement before it is relied on.

---

## 1. Why the town reads as blocks, and what the reference does instead

Seen in `C:\out\dusk_0.png` and `world/dusk_town.gd` [P]:

| Today | In the reference frames |
|---|---|
| A roof is one `PrismMesh`: straight slope, no overhang depth, no ridge, no tile rows | Hip-and-gable roofs with a sagging slope, deep eaves, raised ridges, and parallel tile rows that catch the low sun |
| Walls are one `BoxMesh` with a flat pastel colour | Timber frame, plaster infill, a stone plinth, dark eave shadow under every roof |
| Trees are spheres | Irregular leafy crowns, drooping willows, light coming through the leaves |
| Every block is the same 22 m square on a grid | Compounds around courtyards, a main street, a canal with bridges, fields, a wall |
| Colour is painted into the albedo (violet walls, pink earth) | Neutral materials; the colour is in the light, the haze and the final grade |
| No shadows from the town, no ambient occlusion at that distance | Long sunset shadows across streets, dark contact where buildings meet ground |
| Water is black with emissive spots | A real reflective surface breaking the sun into glitter |

The order of the list is also the order of visual gain. Three things carry most of the reference look:
roof silhouettes with tile rows, real tree shapes, and coloured light on neutral materials.

**One fact that simplifies everything:** the camera lives on a 15 x 15 m terrace [P]. The nearest house is
24 m away and 15 m below. Level of detail can therefore be chosen once, at build time, by distance from the
terrace centre. No runtime LOD switching is needed for the town.

---

## 2. Detail rings (LOD chosen at build time)

| Ring | Distance from terrace centre | What it gets |
|---|---|---|
| Hero | 0 to 12 m (the terrace itself, parapet, anything the fighters touch) | Real geometry for every tile and slab, parallax where flat, 2K textures |
| Near | 24 to 80 m | Full building modules, cover-tile ridges as geometry, ridge and eave detail, mesh trees, props, shadows |
| Mid | 80 to 180 m | Curved roof shell with normal-mapped tiles, simple walls with texture, card trees, shadows |
| Far | 180 to 320 m | Merged low-poly roofs and walls, one material, cross-quad trees, no shadow casting |
| Backdrop | beyond 320 m | Town wall, fields, hills and treeline as a few large meshes or in the sky shader; haze does the rest |

Rough house counts with today's density (about 3.4 houses per 22 m block, 80 % of blocks built) [E]:
near 110, mid 480, far 1050.

---

## 3. Roofs

The roof is what the player looks at; from the terrace about 70 % of every building is roof [E].

### 3.1 Shape: one generator, four types

Write `world/roof_builder.gd` (static functions returning `ArrayMesh` through `SurfaceTool`). Parameters:
`width`, `depth`, `rise`, `overhang`, `sag`, `corner_lift`, `type`, `lod`.

- **Types:** gable with overhang (common houses), hip-and-gable (halls, the signature East-Asian shape),
  hip (gates, large halls), pyramid (pavilions, tower storeys).
- **Sagging slope.** A straight slope is what makes the prism look like a toy. Sample the slope in 6 to 8
  segments (3 at mid, 1 or 2 at far) along a curve that is steep at the ridge and flat at the eave:
  `y(t) = rise * pow(1.0 - t, p)`, `t` = 0 at the ridge and 1 at the eave, `p` = 1.3 to 1.6. [E]
- **Deep eaves.** `overhang` 0.9 to 1.4 m past the wall on halls, 0.5 to 0.8 m on houses. Give the eave a
  thickness: a fascia strip 0.12 to 0.20 m tall and a flat underside. The dark band under the eave is a
  large part of the look.
- **Corner lift.** On hip and hip-and-gable types raise the eave near the corners:
  `lift = corner_lift * pow(smoothstep(0.55, 1.0, abs(u)), 2.0) * smoothstep(0.5, 1.0, t)`, `u` = -1..1 along
  the eave, `corner_lift` 0.15 to 0.45 m. Keep it subtle on houses, stronger on halls and the tower.
- **UVs follow the slope.** U runs along the eave, V runs down the slope **by arc length**, both in metres
  divided by the texture's tile size (2.5 m for `clay_roof_tiles_02`). Tile rows then run straight down
  every slope and meet at the hips, as on a real roof. Call `SurfaceTool.generate_normals()` and
  `generate_tangents()`; normal maps need tangents.

### 3.2 Tiles: three tiers

1. **Near ring: cover-tile ridges as geometry.** Lay a half-round rib down the slope every 0.24 to 0.28 m,
   4 radial segments, following the sag curve. An 8 x 6 m roof needs about 60 ribs, roughly 4 000
   triangles [E]. This gives true silhouette ripples at the eave and real self-shadowing at sunset, which
   no normal map can give at a grazing sun. The pan between ribs uses the tile texture.
2. **Mid ring: curved shell, textured.** Albedo, normal and ORM from the tile sets. No ribs.
3. **Far ring: shell with 1 or 2 slope segments.** Same texture; mipmaps reduce it to a tone with a faint
   grain. Raise roughness with distance in the shader to stop specular sparkle.

Height (parallax) mapping: use it only on the hero terrace surfaces. Deep parallax is "much more expensive
on the GPU" and height mapping does not work together with triplanar mapping [V]. It adds no silhouette, so
geometry ribs are better where the eave edge is visible [E].

### 3.3 Ridges, eave ends, ornaments

- **Main ridge:** a raised bar (box with a half-round cap, 0.25 to 0.35 m tall) along the top, ends turned
  up by 0.1 to 0.3 m. Hip ridges run down each hip. Part of the roof mesh in the mid ring; omitted in the
  far ring.
- **Ridge and eave-end tiles (near ring only):** one small half-round tile mesh and one round end-cap disc,
  placed by `MultiMesh` along ridges and eaves. One `MultiMeshInstance3D` per town chunk (see section 8).
- **The terrace parapet** already uses a row of cylinders [P]; rebuild it with the same ridge-tile mesh and
  the tile material, since it is the closest object on screen.

### 3.4 Roof materials

- Sets: `clay_roof_tiles_02` (tube tiles, main), `roof_09`, `grey_roof_tiles`, `RoofingTiles015A` (flat).
- The reference roofs are blue-grey, with glazed teal on halls and red-brown on poor houses. Do not use the
  orange albedo as it comes: in the shader take it most of the way to its own luminance, then multiply by
  a per-building tint: `albedo = mix(tex, vec3(dot(tex, vec3(0.3, 0.59, 0.11))), 0.7) * tint`.
  Tints (linear): slate `(0.20, 0.23, 0.27)`, glazed teal `(0.10, 0.26, 0.24)` with roughness 0.25 to 0.35,
  worn red-brown `(0.33, 0.17, 0.11)`. [E]
- Variation per building (tint shift, moss amount, dirt) through the per-instance colour or an
  `instance uniform`, plus a world-space noise so two neighbours never match.

---

## 4. Walls and timber-frame modules

Write `world/house_builder.gd`. A building is assembled from bays, not scaled from a unit box.

- **Plinth:** stone base 0.3 to 0.6 m (`japanese_stone_wall`), 0.2 m wider than the walls.
- **Frame:** posts every bay (2.4 to 3.3 m), 0.20 to 0.26 m thick, plus a head beam under the eave and a
  sill beam. Material `weathered_planks`; dark brown for houses, tinted red lacquer for halls and gates.
- **Infill per bay, chosen at random with rules:** plaster panel (`white_rough_plaster` or
  `painted_plaster_wall`), plank wall (`dark_wooden_planks`), lattice window, door. Infill sits 0.05 m
  behind the posts so the frame casts a thin shadow.
- **Windows at dusk:** a share of window panels (10 to 20 %) get a warm emissive paper material. Lit windows
  and lanterns are cheap and say "people live here" more than any geometry. [E]
- **Eave underside:** rafter ends as a striped texture in the mid ring, small boxes by `MultiMesh` in the
  near ring.
- **Compound walls:** 2.2 to 2.8 m plaster walls (`red_plaster_weathered` for the temple and rich
  compounds, white for others) with a small tiled coping made by the roof builder at 0.6 m width.
- **LOD:** near = full frame; mid = one box per wall face with posts baked into the texture choice (plaster
  box plus four corner posts); far = one box, merged.

Layout matters as much as the modules. Replace the uniform grid with: a main avenue from a gate to the
tower precinct, the canal with two bridges and a quay, a market square, courtyard compounds (three or four
buildings around a yard behind a wall), gardens, and flooded fields outside the wall (the reference shows
them mirroring the sun). This is our own town plan; nothing is copied from the reference map.

---

## 5. Vegetation

Poly Haven has no tree light enough to place (section "Not found" in `ASSETS.md`) [P]. Build them.

### 5.1 Tree construction

- **Trunk and limbs:** generated tapered tubes (6 to 8 sides near, 4 mid), 3 to 6 main limbs, bark from
  `pine_bark` or `bark_willow`. Use `island_tree_01` as the shape reference.
- **Leaf clump card:** a small mesh of 8 to 12 leaf quads fanned around a twig, textured from
  `island_tree_01_leaves` (`leaves_diff`, `leaves_alpha`, `leaves_nor_gl`). About 20 triangles.
- **Crown:** 120 to 200 clumps placed on branch ends and over an irregular shell, 3 000 to 4 000 triangles
  per near tree [E]. Replace each clump's normals with the direction from the crown centre, so the crown
  shades as one soft volume instead of glittering card by card [E, standard foliage practice].
- **Species, to get the reference's variety:** round broadleaf (most of the town); weeping willow by the
  water (long drooping strands, lighter green; the most recognisable tree in the reference); layered pine
  (flat pads on a leaning trunk); maple or ginkgo in orange and yellow as accents. Colour through
  per-instance tint.

### 5.2 Foliage material

- Transparency **Alpha Scissor**: discards below a threshold, the rest is opaque, no sorting problems, can
  cast shadows, and is the mode the docs recommend for foliage [V].
- **Alpha antialiasing** (alpha to coverage) smooths the scissored edges and needs MSAA 3D at 2x or more
  [V]. The project already has `msaa_3d=2` [P]; keep it.
- **Back lighting** on: it carries light from the lit side to the dark side and is recommended for leaves
  [V]. With the sun low behind the town this is what makes the crowns glow.
- Cull disabled, roughness 0.5 to 0.7.

### 5.3 Wind

One vertex-shader function shared by all vegetation:

```glsl
// COLOR.r = stiffness (0 at trunk, 1 at leaf tip), painted when the mesh is generated
// INSTANCE_CUSTOM.x = per-tree phase
float t = TIME * wind_speed + INSTANCE_CUSTOM.x * 6.28;
vec3 sway = wind_dir * (sin(t + world.x * 0.15) * 0.6 + sin(t * 2.3 + world.z * 0.4) * 0.4);
VERTEX += (inverse(MODEL_MATRIX) * vec4(sway * COLOR.r * wind_strength, 0.0)).xyz;
VERTEX += NORMAL * sin(t * 7.0 + VERTEX.y * 9.0) * COLOR.r * flutter;   // leaf flutter
```

`MultiMesh` passes per-instance data to shaders as `INSTANCE_CUSTOM` when `use_custom_data` is set [V].
Keep the evening calm: 2 to 4 cm sway on broadleaf crowns, 15 to 30 cm on willow strands. [E]

### 5.4 Tree LOD

| Ring | Representation | Triangles each [E] |
|---|---|---|
| Near | Mesh tree as above | 3 000 to 4 000 |
| Mid | Trunk tube plus 30 to 40 large clump cards. The large card needs a texture of a whole clump: bake it once from the near tree in a `SubViewport` with a transparent background and save the PNG. This needs a real window, so schedule it when the GPU is free | 400 to 600 |
| Far | Two crossed quads with a baked picture of the whole tree, or a 60-triangle lumpy blob with the leaf normal map | 4 to 60 |

Shrubs, grass tufts and reeds on the canal bank only in the near ring.

---

## 6. Water

Replace the emissive-spots shader on the canal (and add the flooded fields) with a real surface:

- Albedo very dark blue-green, metallic 0, **roughness 0.05 to 0.12**, so the directional light produces
  its own glitter path toward the sun.
- Two scrolling normal maps at different scale and direction. Generate them with `NoiseTexture2D`
  (`as_normal_map`, `seamless`); nothing to download.
- **Screen-space reflections** for the banks, bridges and boats. SSR is Forward+ only, renders at half
  size by default and reflects only opaque geometry [V]. Where SSR has no data the sky radiance fills in,
  which is what we want for water seen from above.
- Glow turns the brightest glints into the burning sparkle of the reference (section 7.6).
- Keep one art-directed term from the current shader: an extra emissive glint masked by
  `dot(reflect(-VIEW, NORMAL), sun_dir)`, so the sparkle sits on the sun's path instead of everywhere.
- Darken and wet the bank edge with a strip of lower roughness on the ground material. Depth-based
  colour is not worth it from 100 m away. [E]

---

## 7. Lighting

### 7.1 Sky: HDRI, graded, plus a real sun

- Use `belfast_sunset_puresky_4k.hdr`. Do not use it through a plain `PanoramaSkyMaterial`; write a small
  `shader_type sky` that samples the panorama and applies our grade and the existing far ranges in one
  place: hue pushed toward pink and violet, saturation up, energy scaled. The ambient light and reflections
  are filtered from the same sky, so the whole scene inherits the graded colour. [E]
- **Do not use `TIME` in that sky shader.** In Automatic process mode a sky shader that uses `TIME` or
  `POSITION` is processed in Real-time mode, which uses the fast filter and is limited to a 256 radiance
  map [V]. A static sky gets the Quality filter. The current sky drifts its clouds with `TIME` [P]; drop
  that.
- Import the HDRI with `process/hdr_clamp_exposure=true`: it reduces sparkles from extremely bright pixels
  in panoramas while keeping glow working [V].
- Keep a `DirectionalLight3D` as the sun. Rotate the sky (`Environment.sky_rotation`) until the HDRI's
  bright core sits behind the light's direction; check by eye. Keep the light at 9 to 12 degrees elevation
  as now [P], a little above the HDRI's sun, so shadows are long but streets are not fully dark. [E]
- Ambient source Sky (or Background), sky contribution 1.0, tune `ambient_light_energy`. The four-light
  rig (fill, bounce, kick) should be reduced to the sun plus at most one soft fill once global
  illumination is on; several directional lights from different sides are a main cause of the toy look. [E]

### 7.2 Global illumination: SDFGI first, with a fallback

Docs comparison [V]:

- **LightmapGI:** "Not viable for procedurally generated levels, as baking lightmaps is only possible from
  the editor." Our town is built in code, so no.
- **VoxelGI:** viable for procedural levels only if generated in advance; also baked in the editor. No.
- **SDFGI:** "Cascades are generated in real-time, making SDFGI viable for procedurally generated levels".
  The docs suggest starting with it on desktop. It is the most demanding option, Forward+ only.
- **SSIL:** screen-space, complements the others, good for small details; Forward+ only.

Plan:

1. Enable SDFGI: Use Occlusion on (reduces leaks, costs performance), Read Sky Light on (outdoor scene),
   Y Scale 75 % (the docs say 75 % or 50 % can improve quality and reduce leaks), Bounce Feedback 0.3 to
   0.5 (above 0.5 can cause feedback loops) [V]. Choose Min Cell Size and Cascades so Max Distance covers
   about 300 m and stays below the camera Far value [V]; starting point 0.4 m and 5 cascades [E, the
   relation between cell size and cascade distance is from memory, read the values the inspector shows].
2. Town buildings must be `MeshInstance3D` with GI mode Static to contribute [V]. The docs do not say
   whether `MultiMeshInstance3D` contributes to SDFGI; test it before relying on it.
3. Project settings for a static scene: Frames To Converge 30, Frames To Update Light 16 [V].
4. What SDFGI buys here: warm bounce from the red earth into walls and eave undersides, and darker narrow
   lanes and courtyards. The cells far from the camera are several metres wide, so expect soft, slightly
   leaky results at house scale. [E]
5. **Fallback** if it costs too much or leaks: SDFGI off, sky ambient, SSAO with a larger radius, SSIL on,
   and one weak warm fill light from below-sun direction as now.

### 7.3 SSAO and SSIL

- SSAO affects only ambient light unless Light Affect is raised [V]. Use two scales of grounding: SSAO
  radius 1.5 to 2.5 m for building contact, and a baked darkening for the far ring (vertex colour on the
  ground around each house), because screen-space AO fades to nothing at 200 m. [E]
- SSIL on at low intensity for colour bleed between walls, ground and the fighters on the terrace [V for
  what it does, E for the setting].

### 7.4 Shadows

- The dusk town currently casts no shadows (`cast_shadow` off on every MultiMesh, `shadows_disabled` on
  ground and water) [P]. Turn them on for near and mid rings; long shadows across streets are the cheapest
  realism in the whole plan.
- Directional shadow: 4 splits, max distance about 200 m, blend splits on, and the largest shadow map size
  the frame time allows. [E; setting names not re-checked today]
- Far ring casts none; it gets the baked ground darkening.

### 7.5 Fog and haze

- Volumetric fog is Forward+ only [V] and is switched off in the dusk setup [P]. Turn it on: it gives the
  glowing haze toward the sun. Anisotropy 0.6 to 0.75 (forward scatter), Length 300 to 400 m, Detail Spread
  raised so near slices stay fine, temporal reprojection on, Ambient Inject about 0.3, GI Inject small. [E
  for values; V for what each property does]
- "Volumetric fog has a finite range", so the docs recommend combining it with the non-volumetric fog and
  matching densities [V]. Keep depth fog with Sun Scatter (tints fog toward the sun when looking at it [V])
  and the height fog that settles the haze into the town below the terrace [P].
- Only the sun needs Volumetric Fog Energy above 0; setting it to 0 on other lights saves a little [V].
- Visible shafts through the haze need shadows enabled on the sun: "enabling shadows on a light makes
  those shadows visible in the fog" [V].
- Cost control: lower Volume Size and Volume Depth in project settings if needed [V].

### 7.6 Tonemapper, exposure, glow

- Tonemap choice [V for the descriptions]: AgX "desaturates bright values" and keeps hue best; ACES is
  high-contrast and also desaturates bright values; Filmic has better contrast than Reinhard. The
  reference keeps bright areas saturated (the gold sky, the burning water), which AgX and ACES work
  against. **Start with Filmic**, White 6 to 8 (the range the docs recommend for photorealistic lighting);
  compare with AgX plus its contrast control and extra saturation in the grade. [E for the choice]
- Exposure: fixed. Tune `tonemap_exposure` so sunlit plaster lands just under white on screen. Auto
  exposure is Forward+ only and adds cost [V]; a duel wants constant brightness. [E]
- Glow: HDR Threshold about 1.0 to 1.5 so only the sun, the water glints, lanterns and fire bloom; Bloom
  near 0 (above 0 it sends the whole screen through glow [V]); blend mode Screen or Softlight [V lists
  them]. The reference has heavy bloom around the sun; raise glow intensity, not bloom.
- Specular sparkle on distant tile roofs: set `roughness/src_normal` on the ORM textures (section 9) and
  raise roughness with distance in the shader. [V for the import feature, E for the rest]

---

## 8. Level of detail, culling and budget

### 8.1 Chunks, not one big MultiMesh

Today all walls are one MultiMesh, all roofs one, all trees one [P]. A MultiMesh is indexed as one object:
if its instances are spread out, "every single instance will always render" [V], and all instances in a
node share one mesh LOD; the docs say to put far-apart instances in separate `MultiMeshInstance3D` nodes so
frustum and occlusion culling can remove them [V].

- Divide the town into **chunks of 44 m** (2 x 2 blocks) in the near and mid rings and **88 m** in the far
  ring. Expect 120 to 160 chunks in total; print the real count from the generator. [E]
- **Buildings:** per chunk, merge all buildings into one `ArrayMesh` with one surface per material (roof,
  plaster, timber, stone, window). Unique buildings, no stretched textures, one culling unit.
- **Repeated items** (trees, ridge tiles, rafter ends, lanterns, props): one `MultiMeshInstance3D` per
  chunk and type, `use_colors` for tint and `use_custom_data` for wind phase. Both flags must be set before
  `instance_count` [V]. Set `custom_aabb` to avoid runtime recalculation [V].
- LOD is baked by ring (section 2), so no `visibility_range` logic is needed. If a moving camera is ever
  added (intro fly-in), visibility ranges work on `MeshInstance3D` and `MultiMeshInstance3D` alike, and
  the Disabled fade mode is the cheapest [V].
- Occlusion culling: skip it. Occluders must be in front of the camera and the docs describe the main gain
  for indoor scenes; `MultiMeshInstance3D` is not included in occluder baking [V]. A town seen from above
  hides almost nothing behind anything. [E]
- Automatic mesh LOD is generated for imported scenes (glTF and others) [V], so the downloaded props get
  it for free. The docs page does not cover meshes built in code; our generator makes its own LODs.

### 8.2 Triangle and draw-call budget [E, to be measured]

| Item | Count | Triangles each | Total |
|---|---|---|---|
| Terrace hero geometry | 1 | 150 000 | 150 000 |
| Near houses | 110 | 6 000 | 660 000 |
| Mid houses | 480 | 1 200 | 580 000 |
| Far houses | 1 050 | 150 | 160 000 |
| Near trees | 150 | 4 000 | 600 000 |
| Mid trees | 500 | 600 | 300 000 |
| Far trees | 1 500 | 8 | 12 000 |
| Tower, wall, bridges, props, boats | | | 300 000 |
| **Main pass** | | | **about 2.8 million** |
| Shadow passes (near and mid rings, 4 splits) | | | about 3 to 4 million more |

- Draw calls: about 150 chunks x 5 building surfaces + about 150 x 3 MultiMeshes = about 1 200. If that is
  too many, merge the far ring into 8 big chunks with one atlas material.
- Texture memory: a 2K texture with mipmaps is about 2.8 MB in S3TC (albedo, ORM) and 5.6 MB in RGTC or
  BPTC (normal) [E, from the formats' bits per pixel]. 18 sets x 3 maps is about 200 MB. Left at the
  default lossless import the same textures take about 16 MB each with no mipmaps, so section 9 is not
  optional.
- Frame time targets at the game's resolution: opaque pass 3 ms, shadows 2 ms, SDFGI 2 to 4 ms, SSAO and
  SSIL 2 ms, volumetric fog 1.5 ms, glow and grade 1 ms, leaving headroom under 16.6 ms. Measure with the
  editor's Visual Profiler or the frame-time view before and after each ticket.

---

## 9. Texture import settings

Key names below are copied from a `.import` file written by Godot 4.7 in the sister project
(`Avatar_game/assets/world/tex/*.import`) [P]. Meanings checked in the docs [V].

| Texture | `compress/mode` | `mipmaps/generate` | `compress/normal_map` | Other |
|---|---|---|---|---|
| `*_diff_2k.jpg`, `*_Color.jpg`, `leaves_diff` | `2` (VRAM Compressed) | `true` | `0` | `compress/high_quality=true` only for hero surfaces (BPTC, better gradients, twice the memory) |
| `*_nor_gl_2k.png`, `*_NormalGL.jpg` | `2` | `true` | `1` (Enable) | Forces RGTC, red and green only; built-in materials ignore blue [V] |
| `*_arm_2k.jpg` | `2` | `true` | `0` | `roughness/src_normal="res://.../<id>_nor_gl_2k.png"` and `roughness/mode` = the green channel. Set this pair once in the Import dock and copy the integer it writes; I did not verify the enum numbers |
| `*_disp_2k.jpg` | `2` | `true` | `0` | Only where parallax is used; otherwise leave unimported or delete |
| `*_rough`, `*_ao` | - | - | - | Duplicates of the ARM channels. Delete them, or add a `.gdignore`d folder, to halve import time |
| `leaves_alpha` | `2` | `true` | `0` | Or pack it into the alpha of `leaves_diff` with a small script, so one texture carries colour and mask |
| `*.hdr` | default | `true` | `0` | `process/hdr_clamp_exposure=true`. Default `compress/hdr_compression=1` compresses opaque HDR textures; BPTC supports HDR, S3TC does not [V] |

Facts behind the table:

- VRAM Compressed cuts size on disk and in memory "usually by a factor between 4 and 6"; it is the default
  for 3D once detected. Mipmaps stop distant textures turning grainy and cost about 33 % more memory [V].
- **Detection needs the editor.** The docs describe detection as: the texture is used in a 3D scene, then
  it is reimported automatically with a message in the Output panel [V]. In a headless import nothing is
  "used", so textures stay at the defaults (`compress/mode=0`, `mipmaps/generate=false`), and normal maps
  are not recognised. The sister project hit exactly this [P]. Our materials are created in code, so even
  in the editor detection may never fire. **Write the parameters explicitly.**
- Procedure: run `--headless --import` once so the `.import` files exist, run a small tool script that
  rewrites the `[params]` block by filename suffix, then run `--headless --import` again. Run under
  `timeout` and grep the log for errors.
- Godot wants OpenGL-style normal maps (Y+) [V]. Use the `_nor_gl` and `NormalGL` files; the DirectX
  variants were not downloaded or were removed.
- PNG is imported at 8 bits per channel [V], so the 16-bit normal PNGs lose nothing we could have used.
- Use anisotropic filtering on roofs and ground (`filter_linear_mipmap_anisotropic` in shader hints, or the
  material's texture filter): it "improves texture quality on surfaces that are almost in line with the
  camera" [V], which is every distant roof slope.
- The glTF models bring their own textures; their `.import` is written by the scene importer. `island_tree_01`
  is hidden from the importer by a `.gdignore` [P].

---

## 10. One shared surface shader

Do not make eighteen `StandardMaterial3D`s. Write one `world/town_surface.gdshader` and one
`ShaderMaterial` per texture set:

- Inputs: albedo, normal (`hint_normal`), ARM (R = AO, G = roughness, B = metallic; the same packing
  `ORMMaterial3D` expects [V]), optional height.
- UVs from the generator in metres; `uv_scale = 1.0 / tile_size_m`.
- `tint` and `desaturate` (section 3.4) as `instance uniform` or from `COLOR`.
- Macro variation: multiply albedo by a low-frequency world-space noise (period 15 to 60 m) so repeats do
  not show from above.
- Second sample at a different scale blended by noise on ground and plaster to break tiling.
- Up-facing dirt and moss: blend toward a mossy tone where the world normal points up and noise is high.
- Wet band near the canal: roughness down, albedo darker.
- Distance terms: fade normal strength and raise roughness beyond about 150 m.
- Triplanar only for rocks and the terrace body; remember it cannot be combined with height mapping [V].

---

## 11. Ground

- Replace the `EARTH` shader. Base `red_dirt_mud_01` (the warm ground of the reference), patches of
  `dirt_floor`, `gravel_floor` in yards, `cobblestone_pavement` on the avenue and square,
  `cobblestone_floor_08` on lanes and the quay.
- Blend by a **street mask** built with the layout: either vertex colours on a subdivided ground mesh
  (2 m grid within the near and mid rings) or a 1024 mask texture painted by the town generator.
- World XZ divided by tile size for UVs; anti-tiling as in section 10.
- Ground darkening around every building footprint (the baked AO of section 7.3) goes into the same mask.
- Edge dressing in the near ring: grass tufts, weeds at wall bases, stones (`rock_moss_set_01`).
- The terrace floor: real slabs with bevelled edges and slight height offsets as geometry (34 x 34 slabs
  is about 12 000 triangles), textured with a paving set, replacing the procedural blue tile shader.

---

## 12. Keeping the pink and violet grade over plausible materials

The current scene gets its colour by painting it into materials (violet stone, pink walls, orange earth)
and an ambient colour of `(0.40, 0.32, 0.95)` [P]. That is why it reads as a painted toy. The reference
is saturated too, but its saturation comes from light and grade. Rules:

1. **Materials stay neutral and plausible.** Plaster off-white, timber dark brown, tiles slate, earth
   red-brown. Linear albedo roughly between 0.04 and 0.8. No violet or pink albedo anywhere.
2. **Colour goes into the light.** Sun warm orange, about `(1.0, 0.55, 0.35)`, energy 3 to 5. Sky ambient
   from the graded HDRI: violet-blue overhead, pink near the sun. Shadows then come out violet by
   themselves, because the sun is absent there and the sky fill is violet. [E]
3. **Haze carries the pink.** Fog colour and sun scatter tint distance toward pink and gold; this also
   separates the fighters from the busy town.
4. **Grade last, on the tonemapped picture.** Environment adjustments are applied after tonemapping, and
   colour correction accepts a 1D gradient or a 3D LUT imported as `Texture3D` with its slice count set
   [V]. Two workable options:
   - keep the existing full-screen `GRADE` canvas shader [P] and retune it: saturation about 1.25, the
     violet lift in shadows, the pink bias in highlights, vignette; or
   - bake the same look into a 33-slice LUT and use Environment colour correction, which removes one
     full-screen pass.
5. **Retune in this order:** materials in neutral white light first, with the grade off, until they look
   like a photograph; then the coloured lights; then fog; then the grade. Never fix a material by pushing
   the grade.
6. **Check values, not only hue.** View a desaturated screenshot: sunlit plaster, shaded wall, roof,
   ground and tree must be clearly different greys. The current picture is nearly one value. [E]
7. Characters are stylised. Keep them readable by keeping the town's contrast lower than theirs (haze and
   distance do this) and never putting a saturated light source directly behind the duel line of sight
   except the sun itself.

---

## 13. What was verified, and where

Checked 2026-12-01 in the Godot stable docs (https://docs.godotengine.org/en/stable/):

- `tutorials/assets_pipeline/importing_images.html`: compress modes, High Quality, normal map Detect and
  Enable (RGTC, red and green only), Detect 3D behaviour, mipmaps, roughness filtering from a source
  normal, HDR clamp exposure, HDR compression, PNG limited to 8 bits per channel.
- `classes/class_resourceimportertexture.html`: parameter names and defaults.
- `tutorials/3d/environment_and_post_processing.html`: tonemapper descriptions, White 6 to 8, SSR, SSAO,
  SSIL, SDFGI and auto exposure renderer support, glow options, fog options, adjustments and colour
  correction after tonemapping.
- `tutorials/3d/global_illumination/introduction_to_global_illumination.html` and `using_sdfgi.html`:
  suitability for procedural levels, SDFGI properties, GI modes, project settings.
- `tutorials/3d/volumetric_fog.html`: renderer support, properties, combining with depth fog, per-light
  energy, shadows visible in fog, performance settings.
- `tutorials/3d/visibility_ranges.html`, `tutorials/3d/mesh_lod.html`, `classes/class_multimesh.html`,
  `tutorials/3d/occlusion_culling.html`: HLOD, automatic LOD on import, MultiMesh as one culling and LOD
  unit, per-instance data, occluder limits.
- `tutorials/3d/standard_material_3d.html`, `classes/class_basematerial3d.html`: alpha scissor, alpha
  antialiasing and MSAA, back lighting, ORM packing, OpenGL normal maps, height mapping against
  triplanar, deep parallax cost, anisotropic filter.
- `classes/class_sky.html`: process modes, `TIME` forcing Real-time, 256 limit.

**Not verified, treat as assumptions:** the integer values of `roughness/mode`; the exact SDFGI relation
between Min Cell Size, cascade count and Max Distance; directional-shadow setting names; whether
`MultiMeshInstance3D` contributes to SDFGI; the built-in name used to sample a panorama inside a sky
shader (look it up in the sky shader reference when writing it); every triangle count, frame time and
memory figure marked [E]. No Godot run was made tonight, so nothing here has been seen on screen.

---

## 14. Backlog, ordered by visual gain per effort

Sizes: S = under half a day, M = one to two days, L = three days or more.

| # | Ticket | Size | Gain | Depends on |
|---|---|---|---|---|
| 1 | **Import pipeline.** Tool script that writes `.import` params by filename suffix (section 9); delete duplicate `_rough` and `_ao` files; run headless import twice; confirm compressed formats in the log | S | Enables all else; avoids about 1.5 GB of uncompressed textures | - |
| 2 | **Shared surface shader and neutral materials** on the existing boxes, prisms, ground and terrace: real tile, plaster, earth and stone textures with tint, macro variation and world-scale UVs (sections 3.4, 10, 12 rules 1 and 5) | M | Very high: removes the flat-colour look in one step | 1 |
| 3 | **Lighting pass.** HDRI sky through a graded sky shader, sun aligned, town shadows on, rig reduced to sun plus one fill, SSAO retuned, volumetric fog on with depth fog matched, glow thresholds, Filmic against AgX comparison (section 7) | M | Very high | 1 |
| 4 | **Roof builder.** Sagging hip-and-gable and gable roofs with eave thickness, corner lift, ridges and slope-aligned UVs; three LODs by ring; replaces `PrismMesh` (section 3) | M to L | Highest single change to the silhouette | 2 |
| 5 | **Trees.** Clump-card broadleaf, willow and pine with back lighting, alpha scissor, wind; far cross-quads; replaces spheres (section 5) | M to L | Very high | 1 |
| 6 | **Water.** Reflective canal with scrolling normals, SSR, sun glitter and glow; flooded fields (section 6) | S to M | High for little work | 3 |
| 7 | **Chunking.** Town split into chunks with merged building meshes and per-chunk MultiMeshes; LOD by ring (section 8) | M | Performance; needed before 8 to 11 grow the scene | 4 |
| 8 | **Town plan.** Avenue, canal with bridges and quay, market square, courtyard compounds with walls, gardens, fields outside the wall (section 4) | M | High: ends the grid look | 4, 7 |
| 9 | **Ground.** Street mask, four blended ground materials, footprint darkening, wet canal edge (section 11) | M | High | 2, 8 |
| 10 | **Global illumination trial.** SDFGI settings, cost and leak check, or the fallback; SSIL (sections 7.2, 7.3) | S | Medium to high; may be dropped if too costly | 3, 7 |
| 11 | **Hero terrace.** Slab geometry, parapet with real ridge tiles, stone body with `japanese_stone_wall`, parallax where flat (sections 3.3, 11) | M | High: it fills the lower half of every frame | 2, 4 |
| 12 | **House modules.** Plinth, timber frame, infill panels, lit windows, eave rafters; near and mid LOD (section 4) | L | Medium from above, high near the horizon line | 4, 7 |
| 13 | **Tower and landmarks.** Rebuild the beacon tower with the roof builder (pyramid roofs per storey, balconies, spire); gate, bridge, town wall with coping | M | High: the focal point of the view | 4 |
| 14 | **Props and lanterns.** Place `chinese_chandelier`, `wooden_lantern_01`, pier pieces, rocks; emissive lanterns with a few real lights near the terrace; boats (to be built) | M | Medium | 7 |
| 15 | **Tree LOD bake.** SubViewport tool that renders clump and whole-tree cards to PNG (needs a free GPU and a window) | S | Medium; improves mid and far trees | 5 |
| 16 | **Grade as LUT.** Bake the `GRADE` shader into a 33-slice 3D LUT; compare; keep whichever is cheaper and matches (section 12) | S | Low to medium | 3 |
| 17 | **Backdrop.** Far hills with treeline, distant halls, haze layers replacing the two noise ranges in the sky shader | S to M | Medium | 3 |
| 18 | **Performance pass.** Measure each stage, tune shadow distance, fog volume size, SDFGI, far-ring merging; hold 60 fps with margin | S | Protects everything above | all |

First week in practice: tickets 1, 2, 3, then 4 and 6. After those five the picture should already have
left "blocks": real materials under coloured light, real roof shapes, and water that reflects the sun.
