#!/bin/bash
# The MongoDB servers of the tests, all in one container (test.sh starts it):
#
#   27100         one server alone, with users, TLS allowed, PLAIN refused
#   27110-27112   a replica set, "rs0"
#   27113-27115   another, "rs1", whose members the tests stop
#   27122, 27123  two routers of a sharded cluster (its parts: 27120, 27121)
#
# Failpoints are on, so that a test can ask a server to fail.
set -eu
mkdir -p /srv/one /srv/a /srv/b /srv/c /srv/d /srv/e /srv/f /srv/config /srv/shard
small="--bind_ip_all --wiredTigerCacheSizeGB 0.25 --setParameter enableTestCommands=1 --setParameter diagnosticDataCollectionEnabled=false"

start() { # name, port, more
  name=$1 port=$2
  shift 2
  mongod $small --dbpath "/srv/$name" --port "$port" --logpath "/srv/$name.log" --oplogSize 64 "$@" --fork >/dev/null
}

# One alone: users are made first, then it starts again and asks for them.
mongod $small --dbpath /srv/one --port 27100 --logpath /srv/one.log --fork >/dev/null
mongosh --quiet --port 27100 admin --eval '
  db.createUser({user: "root", pwd: "r", roles: ["root"]});
  db.createUser({user: "old", pwd: "o", roles: ["readWriteAnyDatabase"], mechanisms: ["SCRAM-SHA-1"]});
  db.createUser({user: "new", pwd: "n", roles: ["readWriteAnyDatabase"], mechanisms: ["SCRAM-SHA-256"]});
  db.createUser({user: "\u2168", pwd: "\u2163", roles: ["readWriteAnyDatabase"], mechanisms: ["SCRAM-SHA-256"]});
  db.createUser({user: "IX", pwd: "IX", roles: ["readWriteAnyDatabase"], mechanisms: ["SCRAM-SHA-256"]});
  db.createUser({user: "a=b,c", pwd: "é/@:", roles: [{role: "read", db: "shop"}]});
  db.getSiblingDB("$external").runCommand({createUser: "CN=shop,OU=programs,O=BinX tests", roles: [{role: "readWriteAnyDatabase", db: "admin"}]});
' >/dev/null
mongod --dbpath /srv/one --shutdown >/dev/null
start one 27100 --auth --tlsMode preferTLS --tlsCertificateKeyFile /testdata/server.pem \
  --tlsCAFile /testdata/ca.pem --tlsAllowConnectionsWithoutCertificates \
  --setParameter authenticationMechanisms=SCRAM-SHA-1,SCRAM-SHA-256,MONGODB-X509

start a 27110 --replSet rs0
start b 27111 --replSet rs0
start c 27112 --replSet rs0
start d 27113 --replSet rs1
start e 27114 --replSet rs1
start f 27115 --replSet rs1
for set in rs0:27110:27111:27112 rs1:27113:27114:27115; do
  IFS=: read -r name one two three <<<"$set"
  mongosh --quiet --port "$one" --eval "
    rs.initiate({_id: '$name', settings: {electionTimeoutMillis: 2000, heartbeatIntervalMillis: 500}, members: [
      {_id: 0, host: '127.0.0.1:$one', priority: 2, tags: {dc: 'montreal'}},
      {_id: 1, host: '127.0.0.1:$two', tags: {dc: 'quebec'}},
      {_id: 2, host: '127.0.0.1:$three', tags: {dc: 'quebec'}}]});
  " >/dev/null
done

start config 27120 --configsvr --replSet config
start shard 27121 --shardsvr --replSet shard
mongosh --quiet --port 27120 --eval 'rs.initiate({_id: "config", configsvr: true, members: [{_id: 0, host: "127.0.0.1:27120"}]})' >/dev/null
mongosh --quiet --port 27121 --eval 'rs.initiate({_id: "shard", members: [{_id: 0, host: "127.0.0.1:27121"}]})' >/dev/null
for port in 27122 27123; do
  mongos --bind_ip_all --port $port --configdb config/127.0.0.1:27120 --setParameter enableTestCommands=1 --logpath "/srv/$port.log" --fork >/dev/null
done
mongosh --quiet --port 27122 --eval 'sh.addShard("shard/127.0.0.1:27121")' >/dev/null

# A primary for each set, and both routers awake.
for port in 27110 27113; do
  mongosh --quiet --port "$port" --eval 'while (!db.hello().isWritablePrimary) sleep(200)' >/dev/null
done
mongosh --quiet --port 27123 --eval 'db.hello()' >/dev/null
touch /srv/ready
echo "ready"

# A member that a test kills comes back.
while true; do
  for m in d:27113 e:27114 f:27115; do
    if ! pgrep -f "dbpath /srv/${m%%:*} " >/dev/null; then
      sleep 3
      start "${m%%:*}" "${m##*:}" --replSet rs1 || true
    fi
  done
  sleep 1
done
