# Group Coordination Stage A Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add polls, projects with a kanban board, common free time search and team matching to StudyPlan groups.

**Architecture:** Projects and cards are new synced tables (offline, LWW) with group-scoped read and project-member write. Polls, free time and team suggestion are online REST endpoints backed by pure functions; the app caches the last poll list for offline reading.

**Tech Stack:** Node.js 20 ESM, Express 5, Knex (SQLite/pg), node:test + supertest; Flutter, drift, Dio, flutter_bloc, ARB l10n (ru/en/kk).

**Spec:** `docs/superpowers/specs/2026-11-26-group-coordination-stage-a-design.md`

## Global Constraints

- No commits: the user commits themselves (working tree already holds their uncommitted changes). Each task ends with its tests green instead.
- Never run `seed`, `setup`, `db:reset` or anything against Supabase; tests use in-memory SQLite via `tests/setup.js`.
- Sync checks are explicit queries inside the transaction; nothing may throw inside it (PostgreSQL aborts the transaction).
- Existing sync tables keep their behaviour; old clients that never send `projects` / `project_cards` keep working.
- Every new pg table gets `ENABLE ROW LEVEL SECURITY` in its migration.
- Another group's data answers 404, never 403 (no existence leak).
- UI: only `core/widgets/ui/` components, `context.palette` / `context.text` / `context.l10n`, no raw `Colors.*`, no shadows/gradients/emoji.
- Every UI string in `app_ru.arb`, `app_en.arb`, `app_kk.arb`; Kazakh per `docs/i18n-glossary.md` (Сіз-form, infinitive buttons).
- Web build must keep compiling (no `dart:io` in new code).
- Backend tests: `node --test --test-concurrency=1 tests/<file>`; mobile: `flutter gen-l10n`, `flutter analyze`, `flutter test`.

## Review Focus

1. A user removed from a project edits a card offline → the edit is dropped, the local row is replaced by the server copy, pending counter returns to 0 (Task 3 server test, Task 7 client test).
2. Free time asked for fewer than 3 people or without the requester → 400 (Task 4).
3. Anonymous poll: no response body of any poll endpoint contains voter ids or names (Task 2).
4. A member who leaves the group: removed from `member_ids_json`, their cards unassigned, sole-member projects tombstoned; local projects purged (Tasks 3, 7).
5. Voting on a poll whose `closes_at` has passed → 409 even though `closed_at` is null (Task 2).

---

### Task 1: Migration

**Files:**
- Create: `backend/src/db/migrations/20261126000001_group_coordination.js`

**Produces:** tables
- `polls(id uuid pk, group_id, author_id, question 255, is_anonymous bool, is_multiple bool, closes_at bigint null, closed_at bigint null, created_at bigint, is_deleted bool)` index `(group_id, created_at)`
- `poll_options(id uuid pk, poll_id → polls cascade, text 160, position int)`
- `poll_votes(poll_id, option_id → poll_options cascade, user_id, created_at; unique(option_id, user_id); index(poll_id))`
- `projects(id uuid pk, user_id, group_id, title 160, description text null, due_date bigint null, member_ids_json text, is_deleted bool, updated_at bigint, server_updated_at bigint)` index `(group_id, server_updated_at)`
- `project_cards(id uuid pk, user_id, project_id, title 255, description text null, status 16 default 'todo', assignee_id uuid null, due_date bigint null, position int default 0, completed_at bigint null, is_deleted bool, updated_at, server_updated_at)` index `(project_id, server_updated_at)`
- `users.skills_json text null`

- [ ] Write the migration (`up` / `down`), RLS for the five tables on pg.
- [ ] Run `npm test` in `backend/`; expected: all existing tests still pass (they migrate up and roll back).

### Task 2: Polls API

**Files:**
- Create: `backend/src/services/polls.service.js`, `backend/src/controllers/polls.controller.js`, `backend/tests/polls.test.js`
- Modify: `backend/src/routes/index.js`

**Produces:**
- `listPolls(user) → poll[]`, `createPoll(user, {question, options: string[], is_anonymous, is_multiple, closes_at}) → poll`, `votePoll(user, id, optionIds) → poll`, `closePoll(user, id) → poll`, `deletePoll(user, id) → {ok:true}`
- Routes: `GET /polls` → `{polls}`, `POST /polls` → 201 `{poll}`, `POST /polls/:id/vote`, `POST /polls/:id/close`, `DELETE /polls/:id`
- Poll JSON: `{id, question, author_id, author_name, is_anonymous, is_multiple, closes_at, closed_at, created_at, is_closed, voters_count, members_count, my_option_ids, results_visible, options: [{id, text, position, votes?: number, voters?: [{id, name}]}]}`. `votes` only when `results_visible` (user voted or poll closed); `voters` only when visible and not anonymous.

- [ ] Write failing tests in `polls.test.js`:
  - create: 2..10 non-empty options (1 option → 400, 11 → 400), question required, user without group → 400.
  - list returns only own group's polls; other group's poll id on vote/close/delete → 404.
  - before voting `results_visible === false` and no option has `votes`; after voting counts appear.
  - anonymous poll: `JSON.stringify(body)` of list/vote responses for another member contains neither the voter's id nor name beyond `author_*`.
  - single-choice with 2 option ids → 400; re-vote replaces the previous vote; option of another poll → 400.
  - `closes_at` in the past → vote 409 and `is_closed === true`; close by non-author → 403; delete by non-author → 403.
- [ ] Run, see failures; implement service + controller + routes; run until green.

### Task 3: Projects and cards in sync

**Files:**
- Modify: `backend/src/db/schema.js`, `backend/src/services/sync.service.js`, `backend/src/services/group.service.js`
- Create: `backend/tests/projects-sync.test.js`

**Produces:**
- `PROJECT_CARD_STATUSES = ['todo','in_progress','review','done']`; `SYNC_TABLES.projects` columns `id, group_id, title, description, due_date, member_ids_json, is_deleted, updated_at`; `SYNC_TABLES.project_cards` columns `id, project_id, title, description, status, assignee_id, due_date, position, completed_at, is_deleted, updated_at`; `SYNC_ORDER` ends with `'projects', 'project_cards'`.
- Rejection reasons `forbidden` and `invalid_members`; for these two tables every rejection except validation errors also adds the id to `forced` so the server copy (if any) is returned.

Rules to implement in `applyChanges` / `checkReferences`:
- `projects` insert: `user.group_id` set and `group_id === user.group_id`; `member_ids_json` parses to a non-empty array of ids that are all users of that group, else `invalid_members`.
- `projects` update: caller's id is in the **stored** `member_ids_json`, else `forbidden`; new members validated the same way; `group_id` cannot change.
- `project_cards`: project exists, not deleted, in caller's group and caller is in its members, else `forbidden`; `assignee_id` null or a project member, else `invalid_members`.
- The generic `existing.user_id !== user.id` check is skipped for these two tables only.
- Pull: `projects` where `group_id = user.group_id`; `project_cards` whose project is in the user's group; `full_group_pull` covers both; no group → nothing.
- `leaveGroup`: in one transaction, for each live project of the old group containing the user — remove them from members (tombstone the project if the list becomes empty), null `assignee_id` on their cards; bump `updated_at` and `server_updated_at` to `Date.now()`.

- [ ] Write failing tests:
  - member A creates a project with members [A, B]; B pulls it; C (same group, not a member) pulls it too but C's card push is rejected `forbidden`.
  - B edits A's card (newer `updated_at`) → applied; older `updated_at` → `stale` and server copy returned.
  - project with a member id from another group → rejected `invalid_members`, nothing inserted.
  - removed member's card edit → `forbidden` and the server copy of that card is in `changes.project_cards`.
  - user of another group never receives the project or cards.
  - leave group: member removed from `member_ids_json`, their cards unassigned, sole-member project `is_deleted`.
  - payload without the new tables (old client) still returns 200.
- [ ] Implement; run `tests/projects-sync.test.js` and `tests/sync.test.js` until green.

### Task 4: Free time

**Files:**
- Create: `backend/src/services/free-time.js` (pure), `backend/src/services/coordination.service.js`, `backend/src/controllers/coordination.controller.js`, `backend/tests/free-time.test.js`
- Modify: `backend/src/routes/index.js`

**Produces:**
- `isEvenWeek(dateStr, semesterStart|null) → boolean` — same rule as `DateUtil.isEvenWeek` in `mobile/lib/core/utils/date_util.dart` (read it and mirror it exactly).
- `lessonOccursOn(lesson, dateStr, semesterStart) → boolean` — mirror of `schedule_rules.dart`.
- `busyIntervals({lessons, lmsClasses}, dateStr, semesterStart) → [[startMin, endMin]]` (LMS class without duration counts as 90 min; LMS times in `+05:00`).
- `findSlots({members: [{id, busyByDate: Map}], dates, durationMin, dayStart, dayEnd}) → [{date, start, end, free_count, total}]` — 30-minute grid; adjacent grid cells with the same free set size merge; all-free slots first, else best `free_count`; max 20, ordered by date then start.
- `sharedFreeMinutes(memberA, memberB, dates, dayStart, dayEnd) → number`.
- `freeTime(user, body)` service and `POST /groups/free-time` → `{slots, without_schedule: [{id, name}]}`.

Validation: `from`/`to` dates, `to >= from`, span ≤ 14 days; `duration_min` 30..240 (default 90); `day_start < day_end` (defaults `09:00`/`20:00`); `member_ids` default = whole group, must all be in the group, must include the caller, length ≥ 3 → otherwise 400.

- [ ] Write failing tests: pure-function cases (parity weeks, `specific_date`, `valid_from/to`, cancelled, merging, no all-free slot → best partial) and endpoint cases (2 members → 400, caller missing → 400, outsider id → 400, 15 days → 400, member without lessons listed in `without_schedule`, response never contains lesson titles or per-slot member ids).
- [ ] Implement; run until green.

### Task 5: Skills and team suggestion

**Files:**
- Create: `backend/src/services/team-builder.js` (pure), `backend/tests/teams.test.js`
- Modify: `backend/src/services/auth.service.js` (`updateMe` accepts `skills`), `backend/src/db/schema.js` (`normalizeUser` adds `skills: string[]`, drops `skills_json`), `backend/src/services/group.service.js` (`getMyGroup` members get `skills`), `backend/src/services/coordination.service.js`, `backend/src/controllers/coordination.controller.js`, `backend/src/routes/index.js`

**Produces:**
- `skills`: array ≤ 10 of trimmed non-empty strings ≤ 32 chars, de-duplicated case-insensitively; otherwise 400.
- `buildTeams({members: [{id, name, skills}], teamCount, seed, sharedMinutes(aId, bId) → number}) → members[][]` — seeded shuffle (mulberry32), then greedy per spec; sizes differ by at most 1.
- `POST /groups/teams/suggest` body `{team_size? 2..10, team_count?, member_ids?, seed?}` (exactly one of size/count; `team_count = ceil(n / team_size)`; at least 2 teams, else 400) → `{teams: [{members: [{id, name, skills}], skills: string[], shared_free_hours: number}], seed}`. `shared_free_hours` = minutes free for every team member over the next 7 days 09:00–20:00, divided by 60, rounded down.

- [ ] Write failing tests: same seed → identical teams, different seed may differ; sizes differ ≤ 1; two members with the same single skill land in different teams when `team_count` is 2; skills validation; `groups/me` returns `skills`; outsider `member_ids` → 400.
- [ ] Implement; run until green.

### Task 6: Demo data and admin stats

**Files:**
- Modify: `backend/src/services/demo.service.js`, `backend/src/services/admin.service.js`, `backend/admin/` (stats view), `backend/tests/demo.test.js`, `backend/tests/admin.test.js`

- [ ] Tests: a new demo account's group has 4 members (3 with `is_demo`, null `password_hash`, with skills and lessons); it has one poll with votes and one project with ≥ 4 cards; `demo/reset` tombstones projects/cards and polls; stats contain `polls` and `projects` counts.
- [ ] Implement (insert-only; demo classmates cannot log in because login requires a password hash — verify in `auth.service.js` and add an explicit guard if not); run until green, then the whole `npm test`.

### Task 7: Mobile data layer for projects

**Files:**
- Modify: `mobile/lib/core/database/app_database.dart` (tables `Projects`, `ProjectCards`, `schemaVersion` 3, `onUpgrade` creates both), regenerate `.g.dart`; `mobile/lib/core/sync/sync_repository.dart`; `mobile/lib/features/main_shell/` session cleanup file (find `session_cleanup.dart`); `mobile/lib/features/auth/data/session_service.dart` (`adoptGuestData` unaffected: guests have no projects)
- Create: `mobile/lib/core/database/project_dao.dart`
- Test: `mobile/test/core/sync_repository_test.dart`, `mobile/test/core/migration_test.dart`, `mobile/test/main_shell/session_cleanup_test.dart`

**Produces:**
- drift `Projects(id, userId, groupId, title, description?, dueDate?, memberIdsJson, isDeleted, updatedAt, syncStatus)`, `ProjectCards(id, userId, projectId, title, description?, status, assigneeId?, dueDate?, position, completedAt?, isDeleted, updatedAt, syncStatus)`.
- `ProjectDao`: `watchProjects(groupId)`, `watchCards(projectId)`, `watchAssignedCards(userId)`, `upsertProject(...)`, `upsertCard(...)`, `moveCard(id, status)` (sets/clears `completedAt`), `softDeleteProject(id)`, `softDeleteCard(id)`, `purgeAll()`. Every write sets `updatedAt = now`, `syncStatus = 'pending'`.
- Sync: push/pull both tables; rejection reasons `forbidden` / `invalid_members` on these tables are treated like `stale` (row not kept pending); a rejected row with no server copy in `changes` is deleted locally.

- [ ] Write failing tests (migration 2→3 keeps data; push payload contains pending cards; `forbidden` rejection with server copy → local row replaced and `getPendingChangesCount == 0`; without server copy → row deleted; leaving group purges projects).
- [ ] Implement; `dart run build_runner build --delete-conflicting-outputs`; run the three test files until green.

### Task 8: Mobile polls

**Files:**
- Create: `mobile/lib/features/polls/data/poll.dart`, `polls_repository.dart`, `presentation/screens/polls_screen.dart`, `presentation/widgets/poll_detail_sheet.dart`, `presentation/widgets/poll_form_sheet.dart`
- Test: `mobile/test/polls/polls_repository_test.dart`, `mobile/test/polls/polls_screen_test.dart`

**Produces:** `PollsRepository(apiClient)` with `loadCached()`, `refresh()`, `create(PollDraft)`, `vote(id, optionIds)`, `close(id)`, `delete(id)`; cache key `polls_cache`; `PollFormSheet.show(context, {List<String> initialOptions = const []})` (used by Task 10).

- [ ] Tests: JSON parsing (hidden results → `votes == null`), cache survives offline `refresh` failure, screen shows `EmptyState` with no polls, bars only when `resultsVisible`, voter names absent for anonymous, offline vote shows the offline message.
- [ ] Implement following `materials_repository.dart` / `MaterialsScreen` patterns; run tests.

### Task 9: Mobile projects and board

**Files:**
- Create: `mobile/lib/features/projects/domain/project_stats.dart`, `presentation/screens/projects_screen.dart`, `project_board_screen.dart`, `presentation/widgets/card_sheet.dart`, `project_form_sheet.dart`, `contribution_view.dart`
- Modify: `mobile/lib/features/tasks/presentation/screens/tasks_screen.dart` (assigned cards with a due date under the group filter, read-only rows opening the board)
- Test: `mobile/test/projects/project_stats_test.dart`, `mobile/test/projects/project_board_test.dart`

**Produces:** `contributionOf(cards, memberIds, now) → List<MemberContribution{memberId, assigned, done, overdue}>`; `projectProgress(cards) → ({int done, int total})`.

- [ ] Tests: stats (deleted cards ignored, overdue = not done and `dueDate < now`); board on 400 px shows `SegmentedToggle` + one column, on 1000 px four columns; moving a card to `done` sets `completedAt`; non-member sees the board without edit actions.
- [ ] Implement; drag-and-drop on wide screens via `Draggable` / `DragTarget`; run tests.

### Task 10: Mobile free time

**Files:**
- Create: `mobile/lib/features/group/data/coordination_repository.dart`, `mobile/lib/features/group/presentation/screens/free_time_screen.dart`
- Test: `mobile/test/group/free_time_screen_test.dart`

**Produces:** `CoordinationRepository(apiClient)`: `freeTime({memberIds, from, to, durationMin}) → FreeTimeResult{slots, withoutSchedule}`, `suggestTeams({teamSize, memberIds, seed}) → TeamSuggestion{teams, seed}`.

- [ ] Tests: group of 2 → explanation instead of the form; slots list renders; warning row for `withoutSchedule`; «Вынести на голосование» opens `PollFormSheet` with selected slots (max 5) as options; «Создать групповую задачу» inserts an `isGroup` task due at slot start.
- [ ] Implement; run tests.

### Task 11: Mobile skills and teams

**Files:**
- Modify: `mobile/lib/features/profile/presentation/screens/profile_screen.dart` (skills editor), `mobile/lib/features/group/data/group_repository.dart` (`GroupMember.skills`), auth user model (find where `PATCH /auth/me` is called)
- Create: `mobile/lib/features/group/presentation/screens/teams_screen.dart`
- Test: `mobile/test/group/teams_screen_test.dart`, extend `mobile/test/profile/profile_screen_test.dart`

- [ ] Tests: adding the 11th skill is blocked; teams render with skills and hours; «Перемешать» requests a new seed; «Создать проекты» inserts one project per team with that team's member ids.
- [ ] Implement; run tests.

### Task 12: Wiring, l10n, docs, full verification

**Files:**
- Modify: `mobile/lib/features/group/presentation/screens/group_screen.dart` (section with four `ListRow`s: polls, projects, free time, teams), three ARB files, `mobile/test/group/group_screen_test.dart`, `mobile/test/l10n/*`, `CLAUDE.md`

- [ ] Add the section and all strings; update `CLAUDE.md` (new tables, access rules, endpoints, features).
- [ ] Run `flutter gen-l10n`, `flutter analyze` (expected: no issues), `flutter test` (all pass), `npm test` in `backend/` (all pass).
- [ ] Run the app in Chrome against the local backend with a demo account and walk through the four features.
