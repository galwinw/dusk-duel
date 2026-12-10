# World asset kit (fetched 2026-12-01)

> **Pruned 2026-12-09.** Only what the game loads is kept: the `diff`, `nor_gl` and `arm` maps of the 13 texture
> sets listed under "In use", and the `belfast_sunset_puresky` sky. The other sets, skies, models and the
> `rough` / `ao` / `disp` maps described below were removed (all CC0; re-download from the links).

Starter kit of realistic free materials, skies and props for the dusk town. Everything here is CC0 1.0.
Totals: 18 texture sets, 3 HDRI skies, 5 models and 1 leaf atlas; 153 files, about 589 MB on disk.

## Licence check

- **Poly Haven**: https://polyhaven.com/license states that the assets are "all licensed as CC0, which is
  effectively Public Domain even in jurisdictions that do not support the Public Domain". Read on
  2026-12-01. No attribution is required; we credit anyway.
- **ambientCG**: https://docs.ambientcg.com/license/ states the "Creative Commons CC0 1.0 Universal License".
  Read on 2026-12-01.
- Asset lists and file manifests came from the public API (`https://api.polyhaven.com/assets?t=...`,
  `/files/<id>`, `/info/<id>`; ambientCG `https://ambientcg.com/api/v2/full_json`). Poly Haven files are
  served from its own download host `dl.polyhaven.org`; the ambientCG zip is served through
  `ambientcg.com/get`. No account or login was used.
- Every Poly Haven file was checked against the md5 in its API manifest: all 146 match.

## File naming

Poly Haven texture sets, 2K (2048 x 2048), in `polyhaven/<id>/`:

| File | Content | Import as |
|---|---|---|
| `<id>_diff_2k.jpg` | albedo (sRGB) | VRAM compressed, mipmaps |
| `<id>_nor_gl_2k.png` | normal map, OpenGL (Y+), 16-bit PNG | VRAM compressed, mipmaps, **normal map = Enable** |
| `<id>_arm_2k.jpg` | packed: R = AO, G = roughness, B = metallic | VRAM compressed, mipmaps (use with `ORMMaterial3D`) |
| `<id>_rough_2k.jpg` | roughness alone | same data as arm.G; keep or delete |
| `<id>_ao_2k.jpg` | AO alone | same data as arm.R; keep or delete |
| `<id>_disp_2k.jpg` | height / displacement (8-bit) | VRAM compressed, mipmaps (parallax only) |

"Tile size" below is the real-world width one texture repeat covers, from the API `dimensions` field.
Use it for UV scale so tiles and planks come out at true size.

## Texture sets

| id | What it is | Source | Licence | Res | Tile size | Size on disk |
|---|---|---|---|---|---|---|
| `clay_roof_tiles_02` | Barrel (pan and cover) clay roof tiles, orange, weathered. Closest to East-Asian tube tiles; tint grey or teal in the shader | https://polyhaven.com/a/clay_roof_tiles_02 | CC0 | 2K | 2.5 m | 31 MB |
| `roof_09` | Old interlocking ceramic tiles, brown-grey with lichen | https://polyhaven.com/a/roof_09 | CC0 | 2K | 4.0 m | 23 MB |
| `grey_roof_tiles` | Dark grey pantiles with moss | https://polyhaven.com/a/grey_roof_tiles | CC0 | 2K | 3.0 m | 9 MB |
| `RoofingTiles015A` (ambientCG) | Flat grey clay tiles, clean; files `..._Color / NormalGL / Roughness / AmbientOcclusion / Displacement / Opacity.jpg` | https://ambientcg.com/a/RoofingTiles015A | CC0 | 2K | 2.9 m | 7 MB |
| `white_rough_plaster` | Whitewash flaking off a rough wall | https://polyhaven.com/a/white_rough_plaster | CC0 | 2K | 1.0 m | 13 MB |
| `painted_plaster_wall` | Pale painted plaster, stained and worn | https://polyhaven.com/a/painted_plaster_wall | CC0 | 2K | 2.0 m | 32 MB |
| `red_plaster_weathered` | Weathered red plaster (compound and palace walls) | https://polyhaven.com/a/red_plaster_weathered | CC0 | 2K | 2.0 m | 35 MB |
| `dark_wooden_planks` | Dark, cracked old planks (floors, doors, shutters) | https://polyhaven.com/a/dark_wooden_planks | CC0 | 2K | 2.0 m | 33 MB |
| `weathered_planks` | Dark brown weathered boards (timber frame, posts, beams) | https://polyhaven.com/a/weathered_planks | CC0 | 2K | 2.0 m | 30 MB |
| `cobblestone_pavement` | Regular grey-brown stone setts (streets, courtyards) | https://polyhaven.com/a/cobblestone_pavement | CC0 | 2K | 2.5 m | 29 MB |
| `cobblestone_floor_08` | Rounded worn cobbles (lanes, quay edge) | https://polyhaven.com/a/cobblestone_floor_08 | CC0 | 2K | 2.0 m | 14 MB |
| `japanese_stone_wall` | Fitted grey stone blocks (terrace body, canal walls, plinths) | https://polyhaven.com/a/japanese_stone_wall | CC0 | 2K | 1.9 m | 38 MB |
| `stone_brick_wall_001` | Large coursed stone blocks (town wall, tower base) | https://polyhaven.com/a/stone_brick_wall_001 | CC0 | 2K | 2.5 m | 26 MB |
| `pine_bark` | Plated pine bark, reddish | https://polyhaven.com/a/pine_bark | CC0 | 2K | 2.0 m | 34 MB |
| `bark_willow` | Deeply furrowed dark willow bark | https://polyhaven.com/a/bark_willow | CC0 | 2K | 1.0 m | 36 MB |
| `red_dirt_mud_01` | Red-brown earth with grit (matches the warm ground in the reference) | https://polyhaven.com/a/red_dirt_mud_01 | CC0 | 2K | 1.5 m | 16 MB |
| `dirt_floor` | Packed tan earth | https://polyhaven.com/a/dirt_floor | CC0 | 2K | 2.07 m | 35 MB |
| `gravel_floor` | Fine gravel | https://polyhaven.com/a/gravel_floor | CC0 | 2K | 2.25 m | 41 MB |

## Skies (HDRI, Radiance `.hdr`)

| id | What it is | Source | Licence | Res | Size on disk |
|---|---|---|---|---|---|
| `belfast_sunset_puresky` | Low sun on the horizon, orange core, violet cloud bank, clean horizon (sky only). **First choice** | https://polyhaven.com/a/belfast_sunset_puresky | CC0 | 4K (4096 x 2048) | 17 MB |
| `qwantani_dusk_2_puresky` | Sun just down, soft pink and violet, even light (sky only). Alternative for a softer look | https://polyhaven.com/a/qwantani_dusk_2_puresky | CC0 | 2K | 4.5 MB |
| `the_sky_is_on_fire` | The hottest pink and orange clouds found. Has a real road and buildings on its horizon, so use it for lighting or behind our own haze and far ranges, not as a bare backdrop | https://polyhaven.com/a/the_sky_is_on_fire | CC0 | 2K | 5.9 MB |

None of the free skies is as saturated as the reference (that look is a grade, see
`docs/art/environment_realism_plan.md`). The sky supplies believable gradients, cloud shapes and light;
the pink and violet push comes from tinting and grading.

## Models (glTF, 1K textures)

| id | What it is | Source | Licence | Triangles | Size on disk |
|---|---|---|---|---|---|
| `island_tree_01` | Scanned broadleaf tree, 12 m wide. 1.6 million triangles: **a source asset, not for placing in the level** (bake impostors, copy the trunk and branch shapes). Its folder holds a `.gdignore` so Godot does not import it; delete that file when you want it | https://polyhaven.com/a/island_tree_01 | CC0 | 1 599 403 | 64 MB |
| `island_tree_01_leaves` | Leaf atlas of the same asset at 2K: `leaves_diff`, `leaves_alpha` (mask), `leaves_nor_gl`, `leaves_arm`. Eight single leaves, for building leaf clumps | same asset | CC0 | - | 3.7 MB |
| `rock_moss_set_01` | Six mossy rocks | https://polyhaven.com/a/rock_moss_set_01 | CC0 | 63 127 (all six) | 1.9 MB |
| `chinese_chandelier` | Octagonal wooden palace lantern with painted panels and red tassels | https://polyhaven.com/a/chinese_chandelier | CC0 | 7 828 | 2.1 MB |
| `wooden_lantern_01` | Small wooden box lantern with glass | https://polyhaven.com/a/wooden_lantern_01 | CC0 | 8 321 | 3.7 MB |
| `modular_wooden_pier` | Seven pier pieces: posts, planked sections (canal jetties) | https://polyhaven.com/a/modular_wooden_pier | CC0 | 84 780 (all seven) | 7.7 MB |

Poly Haven dimensions are in millimetres in the API; the glTF files are in metres.

## What else exists on Poly Haven (not downloaded)

Checked 2026-12-01 through the API: 522 models in total. glTF size is for the 1K texture version.

| id | What | 1K glTF size | Note |
|---|---|---|---|
| `island_tree_02`, `island_tree_03` | Scanned broadleaf trees | 46 MB, 85 MB | 1 to 2 million triangles each |
| `tree_small_02` | Upright small tree | 101 MB | too dense to place |
| `jacaranda_tree` | Spreading tree | 215 MB | too dense to place |
| `pine_tree_01`, `fir_tree_01` | Conifers | 958 MB, 487 MB | far over budget |
| `fir_sapling_medium`, `pine_sapling_medium` | Small conifers | 78 MB, 268 MB | too dense |
| `shrub_01`, `periwinkle_plant`, `shrub_sorrel_01` | Shrubs | 6.9 MB, 2.9 MB, 1.2 MB | usable for courtyards |
| `grass_medium_01`, `grass_medium_02`, `grass_bermuda_01` | Grass tufts | about 3 MB | usable near the camera only |
| `boulder_01`, `rock_07`, `rock_09`, `rock_moss_set_02`, `stone_01` | Rocks | 2 to 6 MB | good for gardens and the canal bank |
| `Lantern_01`, `street_lamp_01`, `brass_diya_lantern` | Lamps | 1.4 MB, 2.2 MB | oil lantern is western in style |
| `ceramic_pot`, `planter_pot_clay`, `antique_ceramic_vase_01`, `ceramic_vase_03` | Pots and jars | 0.5 to 1.8 MB | good courtyard clutter |
| `wooden_barrels_01`, `wine_barrel_01`, `wooden_bucket_01/02`, `wooden_crate_01/02`, `wicker_basket_01/02` | Wooden props | 0.9 to 7.5 MB | market and quay clutter |
| `chinese_screen_panels`, `chinese_stool`, `chinese_tea_table`, `chinese_armchair`, `chinese_cabinet`, `chinese_commode`, `chinese_console_table`, `chinese_sofa` | Chinese furniture | about 2 MB each | interiors and terraces |
| `ship_pinnace`, `dutch_ship_medium` | Ships | 21 MB and more | European, wrong style for the canal |
| `stone_fire_pit`, `tree_stump_01` | Misc | 2.5 MB, 3.9 MB | |

## Not found

- **Placeable trees.** Every Poly Haven tree is a scan or a dense build of 1 to 20 million triangles. There
  is no willow, pine with a clear silhouette, bamboo or maple at game density. Trees have to be built
  (plan section 4).
- **Foliage branch cards.** The leaf atlases hold single leaves, not branch clusters.
- **East-Asian architecture.** No roof pieces, brackets, gates, bridges, pagodas or boats. All of it is ours
  to build, which also keeps the town our own design.
- **Grey tube tiles (the blue-grey roofs in the reference).** No exact match on either site; closest is
  `clay_roof_tiles_02` tinted grey.
- **A sky as pink as the reference.** See the note under Skies.

## Before using in Godot

Godot will import all of this the next time the editor (or a headless `--import`) opens the project. A
headless import does not detect normal maps or 3D use, so set the `.import` parameters by hand as listed
in section 9 of `docs/art/environment_realism_plan.md`.

## In use (2026-12-02, look revision 8)

Import settings are written by `tools/world/fix_imports.py` (then `--headless --import`); all 133 texture
imports are VRAM-compressed with mipmaps. Nothing new was downloaded for revision 8.

Loaded by `world/town_mats.gd` and `world/dusk_town.gd`: `clay_roof_tiles_02`, `roof_09`, `painted_plaster_wall`,
`white_rough_plaster`, `red_plaster_weathered`, `weathered_planks`, `dark_wooden_planks`, `japanese_stone_wall`,
`stone_brick_wall_001`, `cobblestone_pavement`, `cobblestone_floor_08`, `bark_willow`, `red_dirt_mud_01`;
`belfast_sunset_puresky` only behind the `--hdrisky` flag. Not used yet: `grey_roof_tiles`, `RoofingTiles015A`,
`pine_bark`, `dirt_floor`, `gravel_floor`, the leaf atlas (leaves are cut out procedurally), the two other skies
and all five models.

## Generated props (`gen/`, added 2026-12-02)

`gen/<name>_hi.glb` and `gen/<name>_lo.glb` are our own sculpted meshes made by the image-to-3D job
(`docs/art/generation_pipeline.md`; licence terms of the generator are listed there and must go into CREDITS.md
before a release). Vertex colour = soft projected tint, alpha = baked occlusion, no UVs. They are placed by
`world/town_props.gd` and surfaced with the CC0 texture sets above (`world/prop_surface.gdshader`,
`world/prop_foliage.gdshader`). In use: house_0, house_1, house2_0, gate_0, gate_1, tower_0, tower_1, maple_0,
maple_1, willow_1, lantern_0, boat_1. Not used (broken shape): pine_0, pine_1, bridge_1. No new downloads were made
for look revision 9.
