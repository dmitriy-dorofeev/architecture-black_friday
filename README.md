# «Мобильный мир»: MongoDB под нагрузкой

Решение разворачивает `pymongo-api` вместе с шардированной MongoDB, репликацией и Redis.
Во всех стендах приложение запускается из образа `kazhem/pymongo_api:1.0.0`.

## Состав решения

- `mongo-sharding` — два шарда без репликации;
- `mongo-sharding-repl` — два шарда, каждый представлен replica set из трёх узлов;
- `sharding-repl-cache` — финальная конфигурация: шардирование, репликация и Redis;
- `docs` — последовательные схемы архитектуры в формате draw.io.

Для проверки используется каталог `sharding-repl-cache`. Он содержит всё необходимое
и не зависит от остальных вариантов.

## Запуск финального стенда

Выполните команды из корня репозитория:

```shell
cd sharding-repl-cache
docker compose up -d
./scripts/init-cluster.sh
```

Скрипт дожидается готовности серверов, инициализирует config server и оба replica set,
добавляет шарды в кластер, включает шардирование `somedb.helloDoc` по хешированному
полю `name` и заполняет коллекцию 1000 документами. Повторный запуск скрипта не создаёт
второй кластер и не дублирует наполнение.

Проверьте состояние всех сервисов:

```shell
docker compose ps
```

Должны работать `api`, `redis`, `mongos`, `config-server` и шесть узлов шардов:
`shard-a-1`, `shard-a-2`, `shard-a-3`, `shard-b-1`, `shard-b-2`, `shard-b-3`.

Откройте приложение: <http://localhost:8080>. Swagger доступен по адресу
<http://localhost:8080/docs>.

В JSON на главной странице должны быть видны следующие настройки:

```json
{
  "mongo_topology_type": "Sharded",
  "mongo_db": "somedb",
  "collections": {
    "helloDoc": {
      "documents_count": 1000
    }
  },
  "shards": {
    "shard-a": "shard-a/shard-a-1:27018,shard-a-2:27018,shard-a-3:27018",
    "shard-b": "shard-b/shard-b-1:27018,shard-b-2:27018,shard-b-3:27018"
  },
  "cache_enabled": true,
  "status": "OK"
}
```

Порядок полей и дополнительные технические поля в реальном ответе могут отличаться.

## Проверка MongoDB

Общее количество документов через API:

```shell
curl --silent http://localhost:8080/helloDoc/count
```

Количество документов, физически размещённых на каждом шарде:

```shell
for node in shard-a-1 shard-b-1; do
  echo "$node"
  docker compose exec -T "$node" mongosh --quiet --port 27018 --eval \
    'db.getSiblingDB("somedb").helloDoc.countDocuments({})'
done
```

Оба значения должны быть больше нуля, а их сумма — равна 1000. Равномерность
распределения определяется хешированным ключом, поэтому количество на шардах может
немного отличаться.

Состояние узлов в replica set:

```shell
for node in shard-a-1 shard-b-1; do
  echo "$node"
  docker compose exec -T "$node" mongosh --quiet --port 27018 --eval \
    'rs.status().members.map(member => ({ node: member.name, state: member.stateStr }))'
done
```

В каждой группе должно быть три узла: один `PRIMARY` и два `SECONDARY`.

## Проверка Redis

Эндпоинт `GET /helloDoc/users` кеширует ответ на 60 секунд. Первый вызов получает
данные из MongoDB, второй — из Redis:

```shell
curl --silent --output /dev/null --write-out 'Первый запрос: %{time_total} с\n' \
  http://localhost:8080/helloDoc/users
curl --silent --output /dev/null --write-out 'Повторный запрос: %{time_total} с\n' \
  http://localhost:8080/helloDoc/users
```

Повторный запрос должен занимать менее 100 мс. Поле `cache_enabled` в ответе `/`
должно быть равно `true`.

## Архитектурные схемы

1. [Шардирование](docs/01-sharding.drawio)
2. [Репликация шардов](docs/02-replication.drawio)
3. [Кеширование через Redis](docs/03-caching.drawio)
4. [Service discovery и балансировка](docs/04-service-discovery.drawio)
5. [Итоговая архитектура с CDN](docs/05-final-architecture.drawio)

Итоговый файл для сдачи заданий 1, 5 и 6 —
[docs/05-final-architecture.drawio](docs/05-final-architecture.drawio).
API Gateway, Consul и CDN относятся к проектной архитектуре; локальный Compose-стенд
запускает приложение, Redis и кластер MongoDB.

## Остановка

```shell
docker compose down
```

Named volumes сохраняются после остановки, поэтому данные будут доступны при следующем
запуске. Для возврата к первоначальному состоянию можно отдельно выполнить
`docker compose down -v`, понимая, что команда удалит данные этого стенда.
