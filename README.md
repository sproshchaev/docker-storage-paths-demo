# docker-storage-paths-demo

[![Check](https://github.com/sproshchaev/docker-storage-paths-demo/actions/workflows/check.yml/badge.svg)](https://github.com/sproshchaev/docker-storage-paths-demo/actions/workflows/check.yml)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**Сергей Прощаев**

[![Website](https://img.shields.io/badge/prosoft.pages.dev-blue?logo=googlechrome&logoColor=white)](https://prosoft.pages.dev)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-sproshchaev-0A66C2)](https://www.linkedin.com/in/sproshchaev/)
[![Habr](https://img.shields.io/badge/Habr-sproshchaev-65A3BE?logo=habr&logoColor=white)](https://habr.com/ru/users/sproshchaev/)

---

## 1. Что это

Опыт к [статье о размещении данных Docker](https://habr.com/ru/companies/otus/articles/1114342/). Две временные файловые системы ext4 играют роли системного и дополнительного диска. В обоих опытах параметр `data-root` Docker указывает на дополнительный диск. Между опытами меняется только диск для постоянных данных отдельно запущенного containerd. Загрузка образа и запись в именованный том выполняются по очереди.

[Состав](#2-состав) · [Требования](#3-требования) · [Запуск](#4-быстрый-старт) · [Результат](#5-использование) · [Ограничения](#6-ограничения) · [Лицензия](#7-лицензия) · [Источники](#8-полезные-ссылки)

## 2. Состав

- `run.sh` создает файловые системы и запускает два изолированных экземпляра Docker по очереди.
- `measure.sh` запускает оба демона внутри стенда, проверяет активность containerd image store и снимает показания.
- `check.py` вычисляет разности. `expected.txt` задает ожидаемое направление роста для четырех операций.
- `.github/workflows/check.yml` запускает опыт на чистой виртуальной машине.

## 3. Требования

Одноразовая виртуальная машина Linux x86-64 с локальным Docker Engine, правами root, loop-устройствами, util-linux, утилитами ext4 и Python 3.10 или новее. Стенду нужен доступ к Docker Hub. Предусмотрите 1 ГиБ свободного места в `/tmp` и место для внешнего образа DinD в хранилище Docker. Внешний контейнер работает с параметром `--privileged`.

## 4. Быстрый старт

Из корня клона на тестовой машине выполните:

```bash
sudo ./run.sh
```

Скрипт печатает версии, идентификаторы образов, пути и шесть строк `SAMPLE`. Каждая строка содержит вариант опыта, фазу и занятое место на двух файловых системах в КиБ. После прогона временные образы дисков размонтируются и удаляются. Скачанный образ `docker:29.1.2-dind` остается в кеше внешнего Docker.

## 5. Использование

| Вариант | Где лежит корень containerd | Что растет после pull | Что растет после записи в том |
| --- | --- | --- | --- |
| split | Системный диск | Системный диск | Дополнительный диск |
| together | Дополнительный диск | Дополнительный диск | Дополнительный диск |

Замер на Ubuntu 24.04, linux/amd64, Engine 29.1.2 и containerd 2.2.0. [Журнал прогона 945e09c](https://github.com/sproshchaev/docker-storage-paths-demo/actions/runs/46656262558/job/142673445793).

| Вариант | Операция | Прирост на системном диске, КиБ | Прирост на дополнительном диске, КиБ |
| --- | --- | ---: | ---: |
| split | Загрузка образа | 12 776 | 0 |
| split | Запись в том | 24 | 65 556 |
| together | Загрузка образа | 0 | 12 792 |
| together | Запись в том | 0 | 65 580 |

Оба образа закреплены по digest из этого прогона для платформы linux/amd64. В GitHub Actions артефакт `storage-measurements` содержит журнал с версиями, драйвером, устройством файла, исходными наблюдениями и разностями.

```text
docker@sha256:40916fb078cdd27640d069bba401324a15a06d3ecbd8895048122c8d321f43f8
alpine@sha256:4b7ce07002c69e8f3d704a9c5d6fd3053be500b7f1c69fc0d80990c2ad8dd412
```

Первый снимок снимается после старта демонов с пустыми хранилищами. Второй снимается после загрузки Alpine. Для третьего контейнер записывает файл размером 64 МиБ в именованный том с драйвером local без параметров монтирования. Перед снимком скрипт сверяет путь тома, длину файла и номер устройства файла с номером устройства дополнительной ext4. Разность считается относительно предыдущей фазы того же варианта. В журнале четыре строки `DELTA` содержат прирост в КиБ соответственно на системной и дополнительной ФС.

Для успешной проверки загрузка должна прибавить хотя бы 2 МиБ на одном диске, запись в том хотя бы 64 МиБ. На втором диске в каждом случае допускается изменение меньше 1 МиБ по модулю. Направления роста должны совпасть с четырьмя строками в `expected.txt`.

### Показания двух прогонов

Оба прогона выполнены на Ubuntu 24.04 с Docker Engine 29.1.2 и containerd 2.2.0 для linux/amd64. Digest образов приведены выше. В строках `SAMPLE` указаны занятые КиБ по `df -Pk`, в строках `DELTA` приведена разность соседних снимков. Первое число относится к системной ФС стенда, второе к дополнительной.

Исходный прогон. [Код 945e09c](https://github.com/sproshchaev/docker-storage-paths-demo/tree/945e09c3a0ae28a9967c065cef16fb32449bb2cf) · [Журнал job](https://github.com/sproshchaev/docker-storage-paths-demo/actions/runs/46656262558/job/142673445793).

```text
SAMPLE,split,baseline,116,208
SAMPLE,split,pull,12892,208
SAMPLE,split,volume,12916,65764
SAMPLE,together,baseline,12916,66020
SAMPLE,together,pull,12916,78812
SAMPLE,together,volume,12916,144392
DELTA,split,pull,12776,0 KiB
DELTA,split,volume,24,65556 KiB
DELTA,together,pull,0,12792 KiB
DELTA,together,volume,0,65580 KiB
```

Повторный прогон. [Код 02d5626](https://github.com/sproshchaev/docker-storage-paths-demo/tree/02d5626067a06306779f985f221cc435f98410f3) · [Журнал job](https://github.com/sproshchaev/docker-storage-paths-demo/actions/runs/46661524179/job/142692065801).

```text
SAMPLE,split,baseline,100,208
SAMPLE,split,pull,12900,208
SAMPLE,split,volume,12916,65764
SAMPLE,together,baseline,12916,66036
SAMPLE,together,pull,12916,78804
SAMPLE,together,volume,12916,144392
DELTA,split,pull,12800,0 KiB
DELTA,split,volume,16,65556 KiB
DELTA,together,pull,0,12768 KiB
DELTA,together,volume,0,65588 KiB
```

## 6. Ограничения

Измерение охватывает выделенные блоки ext4, включая метаданные. Размер образа в реестре, число записанных приложением байтов и прирост файловой системы имеют разные единицы учета. Каждый вариант начинает с пустого каталога для обоих демонов. Такой опыт проверяет размещение новых данных. Перенос существующих образов, классический драйвер overlay2, bind mounts и Docker Desktop требуют отдельных проверок.

## 7. Лицензия

[MIT](LICENSE).

## 8. Полезные ссылки

- [Размещение данных Docker Engine](https://docs.docker.com/engine/daemon/#daemon-data-directory)
- [Хранилище образов containerd](https://docs.docker.com/engine/storage/containerd/)
- [Статья на Хабре](https://habr.com/ru/companies/otus/articles/1114342/)
