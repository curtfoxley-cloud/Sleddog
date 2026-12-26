#!/bin/sh
# Turns the Web export into build/playtest, a small folder that any static host
# can serve. Run from the project root after exporting the Web preset.
set -eu
out=build/playtest
mkdir -p "$out"
cp build/web/index.js "$out/engine.js"
cp build/web/index.audio.worklet.js "$out/northwind.audio.worklet.js"
cp build/web/index.audio.position.worklet.js "$out/northwind.audio.position.worklet.js"
cp build/web/index.pck "$out/northwind.pck.bin"
gzip -9 -n -c build/web/index.wasm > "$out/northwind.wasm.gz.bin"
sed -e "s/__WASM_SIZE__/$(wc -c < build/web/index.wasm | tr -d ' ')/" \
    -e "s/__PCK_SIZE__/$(wc -c < build/web/index.pck | tr -d ' ')/" \
    tools/playtest/index.html > "$out/index.html"
