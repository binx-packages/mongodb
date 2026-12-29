#!/bin/sh
# Runs the package's tests with coverage: ./test.sh [binx test arguments]
#
# With Docker they run against real MongoDB servers too: one alone, two replica
# sets and a sharded cluster, all in one container (tests/data/servers.sh), on
# 127.0.0.1:27100-27123. MongoDB 8.0 by default; another version with
# MONGO_VERSION=7.0 ./test.sh, and every supported one with ./test.sh --all.
#
# Without Docker, or with MONGODB_SERVERS=no, those tests pass over: a pretend
# server written in BinX reaches every line by itself.
set -eu
cd "$(dirname "$0")"

if [ "${1:-}" = "--all" ]; then
  shift
  for v in 6.0 7.0 8.0; do
    echo "== MongoDB $v"
    MONGO_VERSION=$v ./test.sh "$@"
  done
  exit 0
fi

name=binx-mongodb-test
if [ -z "${MONGODB_SERVERS:-}" ]; then
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    MONGODB_SERVERS=yes
    docker rm -fv "$name" >/dev/null 2>&1 || true
    docker run -d --name "$name" --memory 3g -p 127.0.0.1:27100:27100 \
      -p 127.0.0.1:27110-27115:27110-27115 -p 127.0.0.1:27122-27123:27122-27123 \
      -v "$PWD/tests/data:/testdata:ro" "mongo:${MONGO_VERSION:-8.0}" bash /testdata/servers.sh >/dev/null
    trap 'docker rm -fv "$name" >/dev/null 2>&1' EXIT
    i=0
    until docker exec "$name" test -f /srv/ready 2>/dev/null; do
      i=$((i + 1)); [ "$i" -gt 240 ] && { docker logs "$name"; exit 1; }
      sleep 0.5
    done
  else
    echo "Docker isn't there: only the pretend server is used"
    MONGODB_SERVERS=no
  fi
fi
export MONGODB_SERVERS

binx test tests --coverage --min 100 --timeout 120 "$@"
