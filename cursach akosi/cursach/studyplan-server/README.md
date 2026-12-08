# StudyPlan Server

Node.js + Express + Knex + PostgreSQL. Сервер для offline-first приложения StudyPlan:
вход через SmartNation, расписание колледжа, оценки и задания, мероприятия АИТУ, группы (ДЗ, чат, материалы)
и двусторонняя синхронизация личных данных.

## Запуск
```bash
docker compose up -d          # PostgreSQL (или свой, главное — DATABASE_URL в .env)
cp .env.example .env          # поменять JWT_SECRET и SN_ENC_KEY
npm install
npm run migrate
npm run dev
```
Проверка: http://localhost:3001/api/health

При старте сервер сам импортирует расписание (если таблица пуста) и загружает мероприятия;
дальше мероприятия обновляются каждые 30 минут.

| Команда | Что делает |
|---|---|
| `npm run import:timetable` | перечитать Excel-расписание из `data/timetables` (см. `manifest.json`) |
| `npm run events:refresh [страниц]` | загрузить мероприятия из Telegram-каналов `EVENT_SOURCES` |
| `npm test` | тесты (нужна БД из `DATABASE_URL`; SmartNation подменяется локальным макетом) |

## Источники данных
- **SmartNation** (`college.smartnation.kz`, регион `tko`): вход по ИИН/логину, журналы (оценки, посещаемость),
  назначенные задания, группа и курс. Пароль хранится зашифрованным (AES-256-GCM, ключ `SN_ENC_KEY`) —
  нужен, чтобы обновлять данные без повторного входа. Из журналов берутся только оценки самого студента.
- **Расписание** — Excel-файлы колледжа в `data/timetables`. В `manifest.json` для каждого листа указан период
  действия (по «Графику учебного процесса»): у 3 курса теория 01.09–12.10, производственное обучение 13.10–09.11.
  Пустое время пары берётся из звонков смены. Новый семестр: положить файлы, дописать manifest, `npm run import:timetable`.
- **Мероприятия** — публичная веб-версия Telegram-каналов (`https://t.me/s/DSVR_News`), аккаунт не нужен.
  Из поста извлекаются дата/время (📅 ⏰, форматы «01.11», «5 ноября», «1 қараша», «Nov 4», «1:30 PM»),
  место (📍) и ссылка на регистрацию. Посты без даты (новости) пропускаются.

## API
| Метод | Путь | Описание |
|---|---|---|
| POST | /api/auth/smartnation | `login, password, guest_id?` → token; автоматическое вступление в группу колледжа |
| GET / PATCH | /api/auth/me | профиль |
| GET | /api/smartnation/snapshot | оценки, статистика, задания (кэш) |
| POST | /api/smartnation/refresh | пересобрать данные из SmartNation (не чаще раза в минуту) |
| GET | /api/timetable | расписание группы студента (все периоды) |
| GET | /api/timetable/groups | группы, для которых есть расписание |
| GET | /api/events?scope=upcoming\|past | мероприятия: «скоро» / «прошедшие» |
| POST | /api/groups | создать группу вручную |
| POST | /api/groups/join | вступить по `invite_code` |
| POST | /api/groups/leave | покинуть группу |
| GET | /api/groups/me | моя группа и число участников |
| GET | /api/groups/me/members | участники (`is_me`) |
| GET / POST | /api/groups/me/homework | общие ДЗ; создать может **любой участник**, в чат уходит уведомление |
| PATCH / DELETE | /api/groups/me/homework/:id | изменить / удалить (только автор) |
| GET / POST | /api/groups/me/messages | чат группы (`?after=<id>` — новые сообщения) |
| GET / POST | /api/groups/me/materials | материалы (multipart, поле `file`, до 25 МБ) |
| GET | /api/groups/me/materials/:id/download | скачать |
| DELETE | /api/groups/me/materials/:id | удалить (только автор) |
| POST | /api/sync | двусторонняя синхронизация |

Ролей нет: все участники группы равны. Старые групповые дедлайны старосты при миграции
переносятся в общие ДЗ группы.

## Формат POST /api/sync
Запрос:
```json
{
  "last_sync_at": "2026-10-11T10:00:00.000Z",
  "changes": {
    "subjects":  { "created": [], "updated": [], "deleted": [{ "id": "...", "updated_at": "..." }] },
    "lessons":   { "created": [], "updated": [], "deleted": [] },
    "deadlines": { "created": [], "updated": [], "deleted": [] }
  }
}
```
Ответ: `server_time` (сохранить как новый last_sync_at), `accepted` (id → sync_status=synced),
`conflicts` (клиент проиграл по updated_at — взять серверную версию из `changes`), `changes` (что изменилось на сервере).

У дедлайна есть `category` (`study | course | personal | project | event | homework`) и ссылки на источник
`source_event_id` / `source_homework_id` (добавлено из мероприятия / ДЗ группы).

Правила: LWW по `updated_at`; `user_id` берётся из JWT; дедлайны всегда личные; удаление — мягкое (`is_deleted`).
