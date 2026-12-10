"""Write the right `.import` parameters for every texture under assets/world.

A headless Godot import never "detects" 3D use, so textures stay lossless, without mipmaps, and normal
maps are not flagged. This rewrites the [params] block by file name and deletes the stale imported file
so the next `--headless --import` rebuilds it.

    python tools/world/fix_imports.py            (run from the project folder)
    godot --headless --path . --import           (then re-import; run under timeout)

Run the Godot import once BEFORE this script too if the `.import` files do not exist yet.
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
WORLD = os.path.join(ROOT, "assets", "world")

NORMAL = re.compile(r"(_nor_gl|_normalgl|_nor_)", re.I)
ARM = re.compile(r"_arm_", re.I)


def wanted(name: str) -> dict:
    low = name.lower()
    p = {"compress/mode": "2", "mipmaps/generate": "true", "compress/normal_map": "0"}
    if low.endswith(".hdr"):
        # skies: keep the importer's HDR handling, add mipmaps and tame the hottest pixels
        return {"mipmaps/generate": "true", "process/hdr_clamp_exposure": "true"}
    if NORMAL.search(low):
        p["compress/normal_map"] = "1"
    return p


def roughness_source(path: str, name: str) -> dict:
    """ARM maps: filter roughness (green) from the set's normal map so far tiles do not sparkle."""
    if not ARM.search(name):
        return {}
    folder = os.path.dirname(path)
    for other in os.listdir(folder):
        if NORMAL.search(other) and not other.endswith(".import"):
            rel = os.path.relpath(os.path.join(folder, other), ROOT).replace("\\", "/")
            return {"roughness/mode": "3", "roughness/src_normal": '"res://%s"' % rel}
    return {}


def patch(import_path: str) -> bool:
    src = import_path[: -len(".import")]
    name = os.path.basename(src)
    with open(import_path, "r", encoding="utf-8") as f:
        text = f.read()
    if 'importer="texture"' not in text:
        return False
    params = wanted(name)
    params.update(roughness_source(src, name))
    new = text
    for key, value in params.items():
        new, n = re.subn(r"(?m)^%s=.*$" % re.escape(key), lambda _m: "%s=%s" % (key, value), new)
        if n == 0:
            new = new.rstrip("\n") + "\n%s=%s\n" % (key, value)
    if new == text:
        return False
    with open(import_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(new)
    # drop the stale imported files so Godot rebuilds them
    for m in re.finditer(r'res://(\.godot/imported/[^"\]]+)', text):
        for ext in ("", ):
            dead = os.path.join(ROOT, m.group(1) + ext)
            if os.path.exists(dead):
                os.remove(dead)
        md5 = os.path.join(ROOT, re.sub(r"\.[a-z0-9.]+$", ".md5", m.group(1)))
        if os.path.exists(md5):
            os.remove(md5)
    return True


def main() -> int:
    changed = 0
    seen = 0
    for folder, _dirs, files in os.walk(WORLD):
        if os.path.exists(os.path.join(folder, ".gdignore")):
            continue
        for f in files:
            if f.endswith(".import"):
                seen += 1
                if patch(os.path.join(folder, f)):
                    changed += 1
    print("fix_imports: %d import files seen, %d rewritten" % (seen, changed))
    return 0


if __name__ == "__main__":
    sys.exit(main())
