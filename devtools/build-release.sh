#!/bin/sh
set -eu

release_dir=.release
mkdir -p "$release_dir"
stage=$(mktemp -d "$release_dir/build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/bundle"

bun run build
bun build --compile --target=bun-linux-x64-baseline backend/main.ts \
  --asset ./dist --asset ./backend/db/migrations --asset ./VERSION \
  --outfile "$stage/bundle/app"
cp run.sh rukie-app.json rukie-app.md rukie-deploy.md rukie-api.md "$stage/bundle/"

tar -czf "$stage/notes.tar.gz" -C "$stage/bundle" .
mv "$stage/notes.tar.gz" "$release_dir/notes.tar.gz"
printf '%s\n' "$PWD/$release_dir/notes.tar.gz"
