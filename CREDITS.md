# Credits

Everything third-party in this repository is CC0 1.0 (public domain); credit is given as a courtesy.
The project's own code and content are under the MIT licence (`LICENSE`).

## Engine
- Godot Engine 4.7, MIT License. https://godotengine.org

## Characters
- **Cel-shaded swordsmen (`assets/characters/anime/`):** base body and face are the VRoid "Base_Male" sample
  model by the VRoid Project (pixiv), CC0 (stated in the file's VRM metadata), via
  https://opengameart.org/content/vroid-studio-cc0-models . Outfit, hair, colours and extra bones are built by
  our own Blender scripts.
- **Hub walk and run (`assets/characters/anim/hub_anims.res`):** clips "Walk" and "Jog_Fwd" from the Universal
  Animation Library (Standard) by Quaternius, CC0 1.0, https://quaternius.itch.io/universal-animation-library ;
  retargeted and made in-place. The idle is our own.

## World (`assets/world/`, details and file list in `assets/world/ASSETS.md`)
- **Poly Haven, CC0 1.0** (https://polyhaven.com/license), each at https://polyhaven.com/a/<id>
  - `clay_roof_tiles_02`, `painted_plaster_wall`, `red_plaster_weathered`, `dark_wooden_planks` by Amal Kumar
  - `roof_09`, `white_rough_plaster`, `cobblestone_floor_08`, `red_dirt_mud_01` by Rob Tuytel
  - `weathered_planks`, `bark_willow` by Dario Barresi and Dimitrios Savva
  - `cobblestone_pavement` by Charlotte Baglioni
  - `japanese_stone_wall` by Rico Cilliers, Charlotte Baglioni and Dario Barresi
  - `stone_brick_wall_001` by Dimitrios Savva and Rico Cilliers
  - sky: `belfast_sunset_puresky` by Dimitrios Savva, Greg Zaal and Jarod Guest

## Sound
- All 77 files in `assets/audio/` are synthesised by our own script `tools/audio/synth.py`; no recordings or
  third-party samples. List: `docs/audio_assets.md`.

## Not in this repository
- The town's sculpted props (`assets/world/gen/`: houses, gates, towers, trees, a lantern, a boat) were made on the owner's machine with Tencent
  Hunyuan3D 2.1 from our own concept images. Its community licence does not cover the EU, the UK or South
  Korea, so those files are not published. The game runs without them: the home court shows without its maple,
  lanterns and boat, and the town behind the duel without its buildings and trees. `docs/art/generation_pipeline.md`
  describes how to make your own.
- Texture sets, skies and models that were downloaded but never used, and the earlier realistic figures, were
  removed on 2026-12-09. `assets/world/ASSETS.md` lists where each world asset came from.
