# Вариант 1: шардирование MongoDB

Стенд содержит приложение, `mongos`, config server и два одноузловых шарда.
Приложение подключается только к роутеру `mongos`.

## Запуск

```shell
docker compose up -d
./scripts/init-cluster.sh
docker compose ps
```

Скрипт создаёт replica set для config server, инициализирует `shard-a` и `shard-b`,
регистрирует их в кластере и наполняет `somedb.helloDoc` тысячей документов.
Шардирование выполняется по хешированному полю `name`.

## Проверка

Откройте <http://localhost:8080>. В ответе должны присутствовать:

- `mongo_topology_type: "Sharded"`;
- `shards` с ключами `shard-a` и `shard-b`;
- `collections.helloDoc.documents_count`, равный как минимум 1000;
- `cache_enabled: false`, поскольку Redis в этом варианте отсутствует.

Распределение документов по шардам:

```shell
for node in shard-a-1 shard-b-1; do
  echo "$node"
  docker compose exec -T "$node" mongosh --quiet --port 27018 --eval \
    'db.getSiblingDB("somedb").helloDoc.countDocuments({})'
done
```

Остановить стенд можно командой `docker compose down`.
