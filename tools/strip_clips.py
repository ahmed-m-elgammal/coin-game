#!/usr/bin/env python3
"""Trim the animations the game never plays out of the source models, before import.

The scene importer has no per-clip switch: animation/import is on or off for a whole file.
So the only place to drop a clip is the source glTF itself. This rewrites the JSON chunk of
each model in KEEP, leaving the binary buffer alone: the dropped clips' accessors stay in the
file as orphans, so the asset on disk barely changes, while the imported scene the build ships
gets smaller by exactly the animation data those clips carried.

Every entry below is a clip the game plays. render/units.gd copies exactly Running_A and Idle_A
out of the two KayKit libraries; the monster scenes name theirs in clip_map; the bat, the wolf
and the peon name theirs in tools/author_art.gd. Nothing else in the project asks a unit to
play anything, so every other clip in these files is weight no code path can reach.

Run before --import. Running it twice is a no-op.
"""

import json
import struct
import sys

ROOT = "assets/models/"

# model -> the clips something in the game actually plays
KEEP = {
    ROOT + "heroes/anim_rig_medium_movement.glb": ["Running_A"],
    ROOT + "heroes/anim_rig_medium_general.glb": ["Idle_A"],
    ROOT + "quaternius/animals/wolf.glb": ["Idle", "Gallop"],
    ROOT + "quaternius/monsters/bat.glb": ["BatArmature|Bat_Flying"],
    ROOT + "quaternius/monsters/Monkroose.gltf": ["Idle", "Run"],
    ROOT + "quaternius/monsters/Yeti.gltf": ["Idle", "Run"],
    ROOT + "quaternius/monsters/Ninja.gltf": ["Idle", "Run"],
    ROOT + "quaternius/monsters/Orc.gltf": ["Idle", "Run"],
    ROOT + "quaternius/monsters/Hywirl.gltf": ["Flying_Idle", "Fast_Flying"],
    ROOT + "quaternius/monsters/Squidle.gltf": ["Flying_Idle", "Fast_Flying"],
    ROOT + "quaternius/monsters/Ghost_Skull.gltf": ["Flying_Idle", "Fast_Flying"],
    ROOT + "quaternius/monsters/Wizard.gltf": ["Idle", "Walk"],
    ROOT + "kenney/mini_characters/character-male-b.glb": ["idle", "walk"],
}


def read_glb(raw):
    magic, version, length = struct.unpack_from("<III", raw, 0)
    if magic != 0x46546C67:
        raise ValueError("not a glb")
    chunks = []
    off = 12
    while off < length:
        clen, ctype = struct.unpack_from("<II", raw, off)
        chunks.append([ctype, raw[off + 8:off + 8 + clen]])
        off += 8 + clen
    return version, chunks


def write_glb(path, version, chunks):
    body = b""
    for ctype, data in chunks:
        body += struct.pack("<II", len(data), ctype) + data
    open(path, "wb").write(struct.pack("<III", 0x46546C67, version, 12 + len(body)) + body)


def trim_json(js, keep, path):
    anims = js.get("animations", [])
    names = [a.get("name", "") for a in anims]
    missing = [k for k in keep if k not in names]
    if missing:
        raise SystemExit("%s: no clip named %s (has %s)" % (path, missing, names))
    kept = [a for a in anims if a.get("name", "") in keep]
    dropped = [n for n in names if n not in keep]
    js["animations"] = kept
    return js, dropped


def main(argv):
    apply = "--check" not in argv
    changed = 0
    for path, keep in sorted(KEEP.items()):
        raw = open(path, "rb").read()
        if path.endswith(".glb"):
            version, chunks = read_glb(raw)
            js = json.loads(chunks[0][1].decode("utf-8"))
            js, dropped = trim_json(js, keep, path)
            if not dropped:
                print("%-58s already trimmed" % path)
                continue
            print("%-58s drops %2d of %2d clips: %s" % (path, len(dropped),
                  len(dropped) + len(keep), ", ".join(dropped)))
            if apply:
                newjs = json.dumps(js, separators=(",", ":")).encode("utf-8")
                newjs += b" " * ((4 - len(newjs) % 4) % 4)
                chunks[0][1] = newjs
                write_glb(path, version, chunks)
                changed += 1
        else:
            js = json.loads(raw.decode("utf-8"))
            js, dropped = trim_json(js, keep, path)
            if not dropped:
                print("%-58s already trimmed" % path)
                continue
            print("%-58s drops %2d of %2d clips: %s" % (path, len(dropped),
                  len(dropped) + len(keep), ", ".join(dropped)))
            if apply:
                open(path, "w", encoding="utf-8").write(json.dumps(js, separators=(",", ":")))
                changed += 1
    print("strip_clips: %d file(s) %s" % (changed, "rewritten" if apply else "would change"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
