#!/usr/bin/env python3
"""Content-hash the web export and write its service worker.

Run after `--export-release Web`, before the Pages upload:

    python3 tools/web_pack.py --dir build/web

Why this exists: GitHub Pages serves every file with `cache-control: max-age=600`
and cannot be told otherwise, so a returning player re-checks the whole build every
ten minutes and a redeploy costs them the 10 MB wasm again. Two things fix that and
neither is available in the export itself.

1. Names carry the content hash. The engine group (index.js, index.wasm and the two
   audio worklets, which Godot loads as `<executable>.*`) shares one hash, because the
   loader derives all four names from `executable`. The pck gets its own, through
   `mainPack`. So a deploy that changes the game but not the engine keeps the engine
   files at the names the browser already has.

2. A service worker precaches every file under a cache bucket named for that file's
   own hash. On install it skips any file whose bucket already exists, so a redeploy
   downloads the pck and nothing else, and a second visit downloads nothing at all.

The exported index.html is rewritten to point at the new names; nothing in the engine
template is patched.
"""

import argparse
import hashlib
import os
import re
import sys

ENGINE_FILES = [
    "index.js",
    "index.wasm",
    "index.audio.worklet.js",
    "index.audio.position.worklet.js",
]
IMAGE_FILES = [
    "index.png",
    "index.icon.png",
    "index.apple-touch-icon.png",
]


def sha(path: str, length: int = 10) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()[:length]


def rename(directory: str, name: str, hashed: str) -> None:
    src = os.path.join(directory, name)
    dst = os.path.join(directory, hashed)
    if os.path.exists(dst):
        os.remove(dst)
    os.rename(src, dst)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default="build/web", help="the exported web build")
    args = ap.parse_args()
    d = args.dir

    html_path = os.path.join(d, "index.html")
    if not os.path.isfile(html_path):
        print("web_pack: %s has no index.html; export first" % d, file=sys.stderr)
        return 2
    for name in ENGINE_FILES + ["index.pck"]:
        if not os.path.isfile(os.path.join(d, name)):
            print("web_pack: %s is missing %s" % (d, name), file=sys.stderr)
            return 2

    engine_hash = hashlib.sha256(
        "".join(sha(os.path.join(d, n)) for n in ENGINE_FILES).encode()
    ).hexdigest()[:10]
    pck_hash = sha(os.path.join(d, "index.pck"))
    image_hash = {n: sha(os.path.join(d, n)) for n in IMAGE_FILES}

    names = {}
    for n in ENGINE_FILES:
        base, ext = n[len("index"):].split(".", 1)
        names[n] = "index.%s.%s" % (engine_hash, ext)
    names["index.pck"] = "index.%s.pck" % pck_hash
    for n, h in image_hash.items():
        names[n] = "index.%s.%s" % (h, n[len("index."):])

    sizes = {n: os.path.getsize(os.path.join(d, n)) for n in names}
    for old, new in names.items():
        rename(d, old, new)

    html = open(html_path, encoding="utf-8").read()

    # Godot's loader derives every engine file name from `executable`, and takes the
    # pack from `mainPack`; fileSizes is keyed by the real file name.
    html = html.replace('"executable":"index"', '"executable":"index.%s"' % engine_hash, 1)
    if '"mainPack"' not in html:
        html = html.replace(
            '"executable":"index.%s",' % engine_hash,
            '"executable":"index.%s","mainPack":"%s",' % (engine_hash, names["index.pck"]),
            1,
        )
    html = re.sub(
        r'"fileSizes":\{[^}]*\}',
        '"fileSizes":{"%s":%d,"%s":%d}'
        % (
            names["index.pck"],
            sizes["index.pck"],
            names["index.wasm"],
            sizes["index.wasm"],
        ),
        html,
        count=1,
    )
    html = html.replace('src="index.js"', 'src="%s"' % names["index.js"], 1)
    html = html.replace('href="index.icon.png"', 'href="%s"' % names["index.icon.png"], 1)
    html = html.replace(
        'href="index.apple-touch-icon.png"', 'href="%s"' % names["index.apple-touch-icon.png"], 1
    )
    html = html.replace('src="index.png"', 'src="%s"' % names["index.png"], 1)

    if 'id="boot-splash"' not in html:
        html = html.replace("\t\t</style>", SPLASH_CSS + "\t\t</style>", 1)
        html = html.replace("\t<body>", "\t<body>\n" + SPLASH_HTML, 1)
        html = html.replace("\t</body>", SPLASH_JS + "\t</body>", 1)

    if "engine-splash-hidden" not in html:
        html = html.replace("\t\t</style>", HIDE_ENGINE_SPLASH_CSS + "\t\t</style>", 1)

    register = """\t\t<script>
\t\t// The build is content-hashed and precached; see tools/web_pack.py.
\t\tif ('serviceWorker' in navigator) {
\t\t\twindow.addEventListener('load', function () {
\t\t\t\tnavigator.serviceWorker.register('sw.js', {scope: './', updateViaCache: 'none'}).catch(function () {});
\t\t\t});
\t\t}
\t\t</script>
"""
    if "navigator.serviceWorker.register" not in html:
        html = html.replace("\t</body>", register + "\t</body>", 1)
    open(html_path, "w", encoding="utf-8").write(html)

    manifest = [(names[n], sha(os.path.join(d, names[n]))) for n in sorted(names)]
    build = hashlib.sha256("".join(n + h for n, h in manifest).encode()).hexdigest()[:10]
    sw = SW_TEMPLATE.replace("__BUILD__", build).replace(
        "__FILES__", ",\n".join('  ["%s", "%s"]' % (n, h) for n, h in manifest)
    )
    open(os.path.join(d, "sw.js"), "w", encoding="utf-8").write(sw)

    print("web_pack: build %s" % build)
    for n, h in manifest:
        print("  %-40s %10d  %s" % (n, sizes.get(n, os.path.getsize(os.path.join(d, n))), h))
    print("web_pack: %d files, %d bytes hashed" % (len(manifest), sum(
        os.path.getsize(os.path.join(d, n)) for n, _ in manifest)))
    return 0


# The exported page is black from first paint until the engine's own overlay appears, and that
# overlay waits on index.js (280 KB) and a splash PNG before it shows anything. Everything here
# is inline and paints with the first frame: no image, no font, no script needed for the bar to
# move. The background matches the engine overlay's #242424, so handing over is invisible.
SPLASH_CSS = """
		#boot-splash {
			position: fixed;
			top: 0; right: 0; bottom: 0; left: 0;
			z-index: 2;
			background: #242424;
			display: flex;
			flex-direction: column;
			align-items: center;
			justify-content: center;
			pointer-events: none;
			animation: boot-splash-expire 0.01s linear 20s forwards;
		}

		#boot-splash-name {
			color: #e8e6df;
			font-family: 'Noto Sans', 'Droid Sans', Arial, sans-serif;
			font-size: 26px;
			letter-spacing: 0.22em;
		}

		#boot-splash-track {
			margin-top: 16px;
			width: 168px;
			height: 3px;
			border-radius: 2px;
			overflow: hidden;
			background: #3a3a3a;
		}

		#boot-splash-bar {
			width: 40%;
			height: 100%;
			border-radius: 2px;
			background: #d8b25a;
			animation: boot-splash-slide 1.15s ease-in-out infinite;
		}

		@keyframes boot-splash-slide {
			from { transform: translateX(-110%); }
			to { transform: translateX(360%); }
		}

		@keyframes boot-splash-expire {
			to { opacity: 0; visibility: hidden; }
		}

		@media (prefers-reduced-motion: reduce) {
			#boot-splash-bar { animation: none; width: 100%; opacity: 0.5; }
		}
"""

# The engine's own splash image is the stock Godot logo, since project.godot sets no
# boot_splash image. The inline splash above covers that whole moment, so the overlay shows the
# progress bar on its own instead of swapping one logo for another. The image stays in the pack;
# nothing else refers to it.
HIDE_ENGINE_SPLASH_CSS = """
		/* engine-splash-hidden: the inline splash stands in for the engine's logo */
		#status-splash {
			display: none;
		}
"""

SPLASH_HTML = """\t\t<div id="boot-splash" aria-hidden="true">
\t\t\t<div id="boot-splash-name">Coinkeep</div>
\t\t\t<div id="boot-splash-track"><div id="boot-splash-bar"></div></div>
\t\t</div>
"""

# Drop the splash the moment the engine's own overlay is up, and never leave it in the way if
# the engine dies first. The swap is instant on purpose: both layers are #242424, so an instant
# removal is invisible, while a fade would show this splash through the engine's overlay. The CSS
# animation above hides it at 20s even if this script never runs.
SPLASH_JS = """\t\t<script>
\t\t(function () {
\t\t\tvar splash = document.getElementById('boot-splash');
\t\t\tif (!splash) { return; }
\t\t\tvar status = document.getElementById('status');
\t\t\tvar started = Date.now();
\t\t\tfunction drop() {
\t\t\t\tif (!splash) { return; }
\t\t\t\tif (splash.parentNode) { splash.parentNode.removeChild(splash); }
\t\t\t\tsplash = null;
\t\t\t}
\t\t\t(function tick() {
\t\t\t\tif (!splash) { return; }
\t\t\t\tif (!status || !status.parentNode || status.style.visibility === 'visible') { return drop(); }
\t\t\t\tif (Date.now() - started > 20000) { return drop(); }
\t\t\t	requestAnimationFrame(tick);
\t\t\t}());
\t\t}());
\t\t</script>
"""

SW_TEMPLATE = """// Generated by tools/web_pack.py. Do not edit; it is rewritten on every build.
//
// One cache per file, named for that file's content hash. A build only downloads the
// files whose hash it does not already have, and a fetch for a hashed name is always
// safe to answer from cache: if the bytes had changed, the name would have too.
const BUILD = "__BUILD__";
const FILES = [
__FILES__
];
const HTML_CACHE = "cg-html";
const bucket = (hash) => "cg-" + hash;

self.addEventListener("install", (event) => {
  event.waitUntil((async () => {
    await Promise.all(FILES.map(async ([name, hash]) => {
      if (await caches.has(bucket(hash))) {
        return; // unchanged since an earlier build: no request at all
      }
      const response = await fetch(name);
      if (!response.ok) {
        throw new Error("precache failed: " + name + " " + response.status);
      }
      await (await caches.open(bucket(hash))).put(name, response);
    }));
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    const keep = new Set(FILES.map(([, hash]) => bucket(hash)));
    keep.add(HTML_CACHE);
    for (const key of await caches.keys()) {
      if (key.startsWith("cg-") && !keep.has(key)) {
        await caches.delete(key);
      }
    }
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET") {
    return;
  }
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) {
    return;
  }
  if (request.mode === "navigate") {
    // Network first, so a new build is picked up on the next visit; the cached copy is
    // only for when the network is gone.
    event.respondWith((async () => {
      try {
        const response = await fetch(request);
        if (response.ok) {
          const cache = await caches.open(HTML_CACHE);
          cache.put(request, response.clone());
        }
        return response;
      } catch (error) {
        const hit = await caches.match(request, {ignoreSearch: true});
        if (hit) {
          return hit;
        }
        throw error;
      }
    })());
    return;
  }
  event.respondWith((async () => {
    const hit = await caches.match(request, {ignoreSearch: true});
    return hit || fetch(request);
  })());
});
"""


if __name__ == "__main__":
    sys.exit(main())
