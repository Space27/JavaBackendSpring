# Link Tracker

[![Bot Build](https://github.com/Space27/JavaBackendSpring/actions/workflows/bot.yml/badge.svg)](https://github.com/Space27/JavaBackendSpring/actions/workflows/bot.yml)
[![Scrapper Build](https://github.com/Space27/JavaBackendSpring/actions/workflows/scrapper.yml/badge.svg)](https://github.com/Space27/JavaBackendSpring/actions/workflows/scrapper.yml)
[![Smoke Test](https://github.com/Space27/JavaBackendSpring/actions/workflows/smoke.yml/badge.svg)](https://github.com/Space27/JavaBackendSpring/actions/workflows/smoke.yml)
![Java](https://img.shields.io/badge/Java-21-ED8B00?logo=openjdk&logoColor=white)
![Spring Boot](https://img.shields.io/badge/Spring_Boot-3-6DB33F?logo=springboot&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-18-4169E1?logo=postgresql&logoColor=white)
![Kafka](https://img.shields.io/badge/Apache_Kafka-231F20?logo=apachekafka&logoColor=white)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

Сервис-ориентированное приложение на **Java 21** и **Spring Boot 3** для отслеживания обновлений по ссылкам (**GitHub**
и **StackOverflow**) с уведомлениями в Telegram.

---

## Архитектура

```mermaid
flowchart LR
    User["Telegram Пользователь"] <--> TG["Telegram Bot API"]
    TG <--> Bot["Bot Service (:8090)"]
    Bot -- " REST (HTTP Interface) " --> Scrapper["Scrapper Service (:8080)"]
    Scrapper -- " JDBC / jOOQ / JPA " --> PG[("PostgreSQL 18")]
    Scrapper -- " Scheduled Polling " --> Ext["GitHub & StackOverflow API"]
    Scrapper -. " HTTP POST /updates " .-> Bot
    Scrapper -- " Kafka (link-update) " --> Kafka["Apache Kafka"]
    Kafka -- " Consumer + DLQ (-dlq) " --> Bot
    Prom["Prometheus (:9090)"] -- " scrape /metrics " --> Bot
    Prom -- " scrape /metrics " --> Scrapper
    Grafana["Grafana (:3000)"] --> Prom
```

### Модули репозитория

| Модуль                             | Назначение                                                                                               |
|------------------------------------|----------------------------------------------------------------------------------------------------------|
| **[bot](bot)**                     | Telegram-бот, обработка команд пользователя, приём обновлений по HTTP или из Kafka (с DLQ)               |
| **[scrapper](scrapper)**           | REST API управления чатами и ссылками, планировщик опроса GitHub/StackOverflow API, отправка уведомлений |
| **[scrapper-jooq](scrapper-jooq)** | Генерация jOOQ-моделей на основе Liquibase-миграций                                                      |
| **[migrations](migrations)**       | SQL-миграции схемы PostgreSQL под управлением Liquibase                                                  |

---

## Ключевые инженерные решения

- **Переключаемый слой доступа к БД (`DATABASE_ACCESS_TYPE`):** реализованы три взаимозаменяемые стратегии – `jdbc`
  (`JdbcClient`), `jooq` и `jpa` (`Spring Data JPA`), активируемые через `@ConditionalOnProperty`.
- **Гибридный транспорт уведомлений (`USE_QUEUE`):** переключение между синхронным HTTP (`WebClient` + декларативный
  `@HttpExchange`) и асинхронным **Apache Kafka** с ручным подтверждением (`manual ack`), валидацией payload и **Dead
  Letter Queue (`link-update-dlq`)**.
- **Отказоустойчивость и защита API:** настраиваемые политики ретраев (`fixed`, `linear`, `exponential` для кодов `429`/
  `5xx`) и **Rate Limiting** на **Bucket4j** (`RateLimitInterceptor`).
- **Наблюдаемость:** Spring Boot Actuator (`/health`, `/info`, `/metrics`), сбор метрик в **Prometheus**,
  преднастроенный дашборд **Grafana** (автопровижининг datasource и панелей по сообщениям бота, HTTP-латентности и
  памяти JVM) и распределённый трейсинг (`Micrometer Tracing` + `Brave`).
- **Оптимизированные Docker-образы:** multi-stage сборки
  ([bot.Dockerfile](bot.Dockerfile), [scrapper.Dockerfile](scrapper.Dockerfile)) со Spring Boot layered JAR, минимальным
  `jlink` JRE, `nonroot`-пользователем и публикацией
  в [GitHub Packages](https://github.com/Space27?tab=packages&repo_name=JavaBackendSpring).
- **Тестирование и качество кода:** JUnit 5, Mockito, WireMock, интеграционные тесты с PostgreSQL в **Testcontainers**,
  JaCoCo и Checkstyle в CI.

---

## Стек

| Категория                  | Технологии                                                                                               |
|----------------------------|----------------------------------------------------------------------------------------------------------|
| **Язык и фреймворк**       | Java 21, Spring Boot 3, Spring WebFlux (`WebClient` / `HttpInterface`), Spring Validation                |
| **БД и миграции**          | PostgreSQL 18, Liquibase, `JdbcClient`, jOOQ, Spring Data JPA                                            |
| **Брокер сообщений**       | Apache Kafka (KRaft), Spring Kafka (`@RetryableTopic` + DLQ)                                             |
| **Устойчивость и API**     | Bucket4j (Rate Limiting), Retry (`fixed`/`linear`/`exponential`), SpringDoc OpenAPI (Swagger UI)         |
| **Наблюдаемость**          | Spring Boot Actuator, Micrometer (Prometheus + Brave Tracing), Grafana                                   |
| **Инфраструктура и тесты** | Docker (`jlink`), Docker Compose, GitHub Actions, JUnit 5, Mockito, WireMock, Testcontainers, Checkstyle |

---

## REST API

Полная спецификация доступна в Swagger UI после запуска сервисов.

| Сервис                 | Метод и путь           | Описание                                                        |
|------------------------|------------------------|-----------------------------------------------------------------|
| **Bot** (`:8090`)      | `POST /updates`        | Приём уведомления об обновлении ссылки и рассылка пользователям |
| **Scrapper** (`:8080`) | `POST /tg-chat/{id}`   | Регистрация Telegram-чата                                       |
| **Scrapper** (`:8080`) | `DELETE /tg-chat/{id}` | Удаление Telegram-чата                                          |
| **Scrapper** (`:8080`) | `GET /links`           | Получение отслеживаемых ссылок чата (заголовок `Tg-Chat-Id`)    |
| **Scrapper** (`:8080`) | `POST /links`          | Добавление ссылки в отслеживание (заголовок `Tg-Chat-Id`)       |
| **Scrapper** (`:8080`) | `DELETE /links`        | Удаление ссылки из отслеживания (заголовок `Tg-Chat-Id`)        |

---

## Команды Telegram-бота

Список команд доступен в меню диалога с ботом:

| Команда             | Действие                                                       |
|---------------------|----------------------------------------------------------------|
| `/start`            | Регистрация пользователя                                       |
| `/end`              | Удаление профиля и всех подписок                               |
| `/track <ссылка>`   | Начать отслеживать GitHub-репозиторий или вопрос StackOverflow |
| `/untrack <ссылка>` | Прекратить отслеживание ссылки                                 |
| `/list`             | Показать список отслеживаемых ссылок                           |
| `/help`             | Вывести справку по командам                                    |

---

## Запуск проекта

### Быстрый запуск без клонирования (Docker Compose)

Все сервисы (`bot`, `scrapper` и init-контейнер `migrations`) опубликованы
в [GitHub Packages](https://github.com/Space27?tab=packages&repo_name=JavaBackendSpring), а конфиг Prometheus встроен
прямо в [compose.yml](compose.yml).

```bash
# 1. Скачать compose.yml
curl -O https://raw.githubusercontent.com/Space27/JavaBackendSpring/master/compose.yml

# 2. Запустить стек (HTTP-режим)
TELEGRAM_API_KEY=<ваш_токен> docker compose up -d

# Или запустить вместе с Kafka
TELEGRAM_API_KEY=<ваш_токен> USE_QUEUE=true docker compose --profile kafka up -d

# Остановка
docker compose --profile kafka down
```

### Запуск из репозитория (с локальной сборкой)

1. Клонировать репозиторий и создать `.env` из шаблона:
   ```bash
   cp .env.example .env
   ```
2. Указать в `.env` свой `TELEGRAM_API_KEY` (там же можно переключить `DATABASE_ACCESS_TYPE`, `USE_QUEUE` и
   `DELAY_TYPE`).
3. Собрать JAR и поднять контейнеры:
   ```bash
   ./mvnw package -DskipTests
   docker compose up -d --build
   ```
   Если включён режим Kafka (`USE_QUEUE=true`), добавить профиль `--profile kafka`:
   ```bash
   docker compose --profile kafka up -d --build
   ```

### Локальный запуск (IDE / Maven)

1. Собрать проект:
   ```bash
   ./mvnw package -DskipTests
   ```
2. Поднять PostgreSQL и накатить миграции (опционально – `kafka1` и `grafana`):
   ```bash
   docker compose up -d liquibase-migrations
   ```
3. Задать переменную окружения `TELEGRAM_API_KEY` (настройки по умолчанию описаны
   в [bot/application.yml](bot/src/main/resources/application.yml)
   и [scrapper/application.yml](scrapper/src/main/resources/application.yml)).
4. Запустить [ScrapperApplication.java](scrapper/src/main/java/edu/java/scrapper/ScrapperApplication.java),
   затем [BotApplication.java](bot/src/main/java/edu/java/bot/BotApplication.java).

---

## Окружение и мониторинг

| Сервис                  | URL                              | Примечание                                                                                                    |
|-------------------------|----------------------------------|---------------------------------------------------------------------------------------------------------------|
| **Bot Swagger UI**      | http://localhost:8090/swagger-ui | OpenAPI-документация Bot                                                                                      |
| **Scrapper Swagger UI** | http://localhost:8080/swagger-ui | OpenAPI-документация Scrapper                                                                                 |
| **Bot Actuator**        | http://localhost:8091/health     | Доступны `/health`, `/info`, `/metrics`                                                                       |
| **Scrapper Actuator**   | http://localhost:8081/health     | Доступны `/health`, `/info`, `/metrics`                                                                       |
| **Prometheus**          | http://localhost:9090            | Сбор метрик с обоих сервисов                                                                                  |
| **Grafana**             | http://localhost:3000            | Логин/пароль: `admin` / `admin`; datasource Prometheus и дашборд **Link Tracker** преднастроены автоматически |

---

## Контекст

Проект разработан в рамках
курса [Т-Образования "Backend-разработка на Java"](https://education.tbank.ru/academy/backend).
