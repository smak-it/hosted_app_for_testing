#!/bin/sh
set -eu

stage=$(mktemp -d)
pid=
cleanup() {
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -rf "$stage"
}
trap cleanup EXIT

tar -xzf .release/notes.tar.gz -C "$stage"
(
  cd "$stage"
  DATABASE_URL="$TEST_DATABASE_URL" BLOB_STORAGE_URL=http://fixture/blobs \
    BLOB_STORAGE_TOKEN=local-check exec ./run.sh
) > "$stage/start.log" 2>&1 &
pid=$!

if ! bun -e '
  const origin = "http://127.0.0.1:8080";
  const expectedVersion = (await Bun.file("VERSION").text()).trim();
  const deadline = Date.now() + 10_000;
  while (Date.now() < deadline) {
    const response = await fetch(origin + "/health/ready").catch(() => null);
    if (response?.ok) break;
    await Bun.sleep(100);
  }
  const html = await fetch(origin + "/");
  const asset = (await html.text()).match(/src="(\/assets\/[^" ]+\.js)"/);
  if (!html.ok || !asset || !(await fetch(origin + asset[1])).ok) {
    throw new Error("Compiled app did not serve its embedded frontend");
  }
  const info = await fetch(origin + "/api/info");
  if (!info.ok || (await info.json()).version !== expectedVersion) {
    throw new Error("Compiled app did not serve its embedded VERSION");
  }
  console.log("Executable archive served its frontend and release version from an empty directory");
'; then
  cat "$stage/start.log" >&2
  exit 1
fi
