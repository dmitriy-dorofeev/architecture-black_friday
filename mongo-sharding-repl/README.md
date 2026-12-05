# Вариант 2: шардирование и репликация MongoDB

В этом стенде каждый из двух шардов представлен replica set из трёх узлов. Такая
конфигурация сохраняет доступность шарда при выходе из строя одного сервера: оставшиеся
два узла образуют большинство и могут выбрать новый PRIMARY.

## Запуск

```shell
docker compose up -d
./scripts/init-cluster.sh
docker compose ps
```

Скрипт настраивает config server, replica set `shard-a` и `shard-b`, добавляет оба
replica set в кластер, включает шардирование по хешу поля `name` и создаёт 1000 документов.

## Проверка

Главная страница <http://localhost:8080> должна показывать топологию `Sharded`,
1000 документов в `helloDoc` и оба шарда. В значении каждого шарда перечислены его три узла.

Проверка ролей реплик:

```shell
for node in shard-a-1 shard-b-1; do
  echo "$node"
  docker compose exec -T "$node" mongosh --quiet --port 27018 --eval \
    'rs.status().members.map(member => ({ node: member.name, state: member.stateStr }))'
done
```

Для каждого шарда ожидаются один `PRIMARY` и два `SECONDARY`.

Количество локальных документов:

```shell
for node in shard-a-1 shard-b-1; do
  echo "$node"
  docker compose exec -T "$node" mongosh --quiet --port 27018 --eval \
    'db.getSiblingDB("somedb").helloDoc.countDocuments({})'
done
```

Сумма должна быть равна 1000. Остановка выполняется командой `docker compose down`.
