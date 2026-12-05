#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

wait_for_ping() {
  local service="$1"
  local port="$2"

  for _ in {1..60}; do
    if docker compose exec -T "$service" mongosh --quiet --port "$port" --eval 'quit(db.adminCommand({ ping: 1 }).ok ? 0 : 1)' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done

  echo "MongoDB service $service did not become ready" >&2
  docker compose ps
  return 1
}

wait_for_primary() {
  local service="$1"
  local port="$2"

  for _ in {1..60}; do
    if docker compose exec -T "$service" mongosh --quiet --port "$port" --eval 'quit(db.hello().isWritablePrimary ? 0 : 1)' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done

  echo "Replica set on $service did not elect a primary" >&2
  return 1
}

for service in shard-a-1 shard-a-2 shard-a-3 shard-b-1 shard-b-2 shard-b-3; do
  wait_for_ping "$service" 27018
done
wait_for_ping config-server 27017

docker compose exec -T config-server mongosh --quiet --port 27017 <<'JS'
try {
  rs.status();
  print("Replica set config-rs is already initialized");
} catch (error) {
  if (error.codeName !== "NotYetInitialized") throw error;
  rs.initiate({
    _id: "config-rs",
    configsvr: true,
    members: [{ _id: 0, host: "config-server:27017" }]
  });
}
JS
wait_for_primary config-server 27017

docker compose exec -T shard-a-1 mongosh --quiet --port 27018 <<'JS'
try {
  rs.status();
  print("Replica set shard-a is already initialized");
} catch (error) {
  if (error.codeName !== "NotYetInitialized") throw error;
  rs.initiate({
    _id: "shard-a",
    members: [
      { _id: 0, host: "shard-a-1:27018" },
      { _id: 1, host: "shard-a-2:27018" },
      { _id: 2, host: "shard-a-3:27018" }
    ]
  });
}
JS

docker compose exec -T shard-b-1 mongosh --quiet --port 27018 <<'JS'
try {
  rs.status();
  print("Replica set shard-b is already initialized");
} catch (error) {
  if (error.codeName !== "NotYetInitialized") throw error;
  rs.initiate({
    _id: "shard-b",
    members: [
      { _id: 0, host: "shard-b-1:27018" },
      { _id: 1, host: "shard-b-2:27018" },
      { _id: 2, host: "shard-b-3:27018" }
    ]
  });
}
JS

wait_for_primary shard-a-1 27018
wait_for_primary shard-b-1 27018
wait_for_ping mongos 27017

docker compose exec -T mongos mongosh --quiet --port 27017 <<'JS'
const configDb = db.getSiblingDB("config");
const shards = configDb.shards.distinct("_id");

if (!shards.includes("shard-a")) {
  sh.addShard("shard-a/shard-a-1:27018,shard-a-2:27018,shard-a-3:27018");
}
if (!shards.includes("shard-b")) {
  sh.addShard("shard-b/shard-b-1:27018,shard-b-2:27018,shard-b-3:27018");
}

sh.enableSharding("somedb");
if (!configDb.collections.findOne({ _id: "somedb.helloDoc" })) {
  sh.shardCollection("somedb.helloDoc", { name: "hashed" });
}

const appDb = db.getSiblingDB("somedb");
const batch = [];
const existingDocuments = appDb.helloDoc.countDocuments({});
for (let index = existingDocuments; index < 1000; index += 1) {
  batch.push({ age: 18 + (index % 50), name: `customer-${index}` });
}
if (batch.length > 0) {
  const insertedBatch = appDb.helloDoc.insertMany(batch);
}
print(`Documents in somedb.helloDoc: ${appDb.helloDoc.countDocuments({})}`);
JS
