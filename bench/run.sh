#!/bin/sh
# The same work with this package, the official Go driver and the official Rust
# crate: seven turns, one program after the other, the best and the middle of each.
# The server is a MongoDB of its own in Docker, on 127.0.0.1:27190. Needs Docker, Go,
# Rust and python3. BINX=another-binx ./run.sh builds with another compiler; TURNS=3
# is a shorter run, and ONLY=bson leaves the server out.
set -eu
cd "$(dirname "$0")"

binx=${BINX:-binx}
dir=$(mktemp -d)
target=${CARGO_TARGET_DIR:-$dir/target}
name=binx-mongodb-bench
trap 'docker rm -fv "$name" >/dev/null 2>&1 || true; rm -rf "$dir"' EXIT

$binx build speed.bx -o "$dir/speed" >/dev/null
$binx build --unchecked speed.bx -o "$dir/tuned" >/dev/null
(cd go && nice go build -o "$dir/go" .)
(cd rust && nice cargo build -j2 --release --quiet --target-dir "$target")

uri=
if [ "${ONLY:-}" != bson ]; then
  docker rm -fv "$name" >/dev/null 2>&1 || true
  docker run -d --name "$name" --memory 2g -p 127.0.0.1:27190:27017 "mongo:${MONGO_VERSION:-8.0}" \
    --wiredTigerCacheSizeGB 1 >/dev/null
  until docker exec "$name" mongosh --quiet --eval 'db.hello().ok' >/dev/null 2>&1; do sleep 1; done
  # (The three programs have different limits by themselves: 100, 100 and 10.)
  uri="mongodb://127.0.0.1:27190/?maxPoolSize=100"
fi

# Building made the machine busy: up to three minutes for it to calm down.
python3 - <<'P'
import os, time
end = time.time() + 180
while os.getloadavg()[0] > 3 and time.time() < end:
    time.sleep(3)
P

uptime
turn=0
while [ $turn -lt "${TURNS:-7}" ]; do
  for on in "" $uri; do
    if [ -n "$on" ]; then export MONGO_URI="$on"; else unset MONGO_URI; fi
    "$dir/speed" >> "$dir/all.txt"
    "$dir/tuned" | sed 's/|mongodb|/|mongodb (tuned)|/' >> "$dir/all.txt"
    "$target/release/mongobench" >> "$dir/all.txt"
    "$dir/go" >> "$dir/all.txt"
  done
  turn=$((turn + 1))
done
uptime

python3 - "$dir/all.txt" <<'P'
import statistics, sys
times, answers = {}, {}
for line in open(sys.argv[1]):
    what, who, ns, answer = line.strip().split("|")
    times.setdefault((what, who), []).append(int(ns))
    answers.setdefault(what, set()).add(answer)
names = ["mongodb", "mongodb (tuned)", "Rust", "Go"]
print("| ns for one, best / middle | " + " | ".join(names) + " |")
print("|---" * (len(names) + 1) + "|")
for what in dict.fromkeys(w for w, _ in times):
    cells = [f"{min(times[what, n]):,} / {statistics.median(times[what, n]):,.0f}" for n in names]
    print(f"| {what} | " + " | ".join(cells) + " |")
    if len(answers[what]) > 1:
        print(f"!! {what}: not the same answers: {answers[what]}")
P
