# Финальный вариант: MongoDB, репликация и Redis

Этот каталог содержит самостоятельное решение заданий 2–4. Здесь запущены:

- приложение `kazhem/pymongo_api:1.0.0`;
- роутер `mongos` и config server;
- шарды `shard-a` и `shard-b`, по три узла в каждом;
- Redis для кеширования ответов приложения.

## Запуск и инициализация

```shell
docker compose up -d
./scripts/init-cluster.sh
docker compose ps
```

Инициализация настраивает все replica set, шардирование `somedb.helloDoc` по полю
`name` и загружает 1000 тестовых документов.

## Контроль результата

Откройте <http://localhost:8080>. В JSON должны быть:

- топология `Sharded`;
- `shard-a` и `shard-b`, каждый с тремя узлами;
- не менее 1000 документов в `helloDoc`;
- `cache_enabled: true`.

Проверка количества документов и ролей реплик приведена в корневом README. Для проверки
кеша дважды измерьте время получения пользователей:

```shell
curl --silent --output /dev/null --write-out 'MongoDB: %{time_total} с\n' \
  http://localhost:8080/helloDoc/users
curl --silent --output /dev/null --write-out 'Redis: %{time_total} с\n' \
  http://localhost:8080/helloDoc/users
```

Первый запрос занимает около секунды из-за намеренной задержки в приложении. Повторный
ответ возвращается из Redis и должен занимать менее 100 мс. TTL кеша составляет 60 секунд.

Остановить сервисы можно командой `docker compose down`.
