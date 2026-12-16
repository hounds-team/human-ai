# Best practices: AEL, Gortex, Beads

Практический свод по трём инструментам канонического стека Human + AI. Собран из официальных доков и локальных CLI (AEL 0.3.0, Gortex 0.64.14, Beads 1.4.0; установлены `ael 0.3.0`, `gortex 0.64.14`, `bd 1.4.0`) под наш флоу и `PLAN-ael-gortex.md`.

Цель — не «поставить галочку», а выжимать сильные стороны каждого инструмента: AEL как машинно-проверяемую архитектуру, Gortex как графовый контекст и ревью, Beads как графовую очередь работы.

---

## AEL — архитектура, контракты и intent как код

### Главные принципы (что даёт максимум)

- **Четыре фасета, а не один файл:** Intent (`Requirement`, `Constraint`, `Invariant`, `Measure`), Architecture (`Component`, `Interface`, `State`), Behavior (`Operation`, `Flow`, `Config`), Reasoning (`Decision`, `Tradeoff`, `Assumption`). Каждая сущность отвечает на свой вопрос читателя.
- **Глубину задаёт риск, а не размер:** R0 тонкий утилита → владение и точка входа; R1 чистая библиотека → зависимости и эффекты; R2 stateful → владение состоянием и операции; R3 конкурентность/durability/security → переходы, инварианты, assumptions, запрещённые эффекты, recovery; R4 долгий контракт → Interface + compatibility + поведение при сбое. Не пишите R4-глубину для R0-кода.
- **Contract test и deletion test:** `ael contract <file>` должен дать новичку ответы: владелец, запрещённые зависимости, гарантии и условия, поведение при ошибке, тест, охраняющий claim. Если сущность не меняет результат проверки, не отвечает на вопрос читателя и не якорит символ — удалите её.
- **AEL проверяет декларации, а не правду прозы:** он проверяет типы, ссылки, правила `ael doc rules`, импорты и привязки. `statement`/`post`/`pre` — проза, которую человек подтверждает по коду; тесты AEL не запускает. `verified_by` привязывайте к **самому маленькому** тесту, который упадёт при поломке claim (не к целой директории тестов); если теста нет — фиксируйте явный `impl.Gap` в `unverified`.
- **Связывайте claims с кодом и тестами:** `impl.Bind owns` (файлы компонента), `impl.Bind code` (символ), `impl.Bind verified_by` (минимальный тест), `impl.Bind unverified` (`impl.Gap` — названный непокрытый регресс). `Use.via` + `Use.parts` для реальной зависимости, `Forbid.per` + `reason` для запрета, `effects = { forbids = [...] }` для запрещённых эффектов на горячем пути, `preserves` — для каждого охраняемого инварианта.
- **Failure behavior — первичен:** `errors` для каждого различного ответа вызывающему (что наблюдает вызывающий, если процесс упал здесь); `Flow` с `Step.on_error`; `State.phases`/`transitions` для state machine; `ConfigGate` на самой узкой гарантии, которую меняет конфиг; `Assumption` с `if_broken` для внешних предпосылок.
- **Reasoning не выбрасывают:** `Decision` с `governs` и `rejected_alternatives` (что и почему отвергли) — это то, что защищает архитектуру от повторного обсуждения.
- **Локальные правила — в расширениях:** `.ael/ext/*.k` с `check:`-блоками, а не размазывание по `system.k`. Несколько авторов: один владелец `[ael] ignore`, `.ael/system.k` и финального ревью, остальные — по подсистемным директориям без кросс-импортов.

### Рабочий цикл

1. `ael map` — карта системы; `ael inspect <id>` / `ael history <id>` — что говорит сущность и почему.
2. `ael contract <file>` **до** чтения/правки рискованного файла — владелец, запреты, гарантии, verifiers.
3. Правка кода/тестов/спеки. При изменении сущности — правка `.ael/` в ветке (агент её не «принимает» сам).
4. Запустить затронутые тесты-verifiers и `ael check --strict` (warnings тоже блокируют).
5. При изменении привязок/сигнатур/verifiers — `ael pin` (`.ael/ael.pins`; в 0.2.0 было `ael lock`/`.ael/ael.lock`); каждая строка delta читается как ревьюерская.
6. Принятие `.ael/`-правки — только человек: `ael check --allow-spec-edit` или ответ `y`; exit 3 = `spec/readonly`. `git commit --no-verify` запрещён.
7. CI: `ael check --allow-spec-edit --incremental --base <merge-base> --strict` + `ael diff --fail-on-breaking --base <merge-base> HEAD` + `CODEOWNERS` на `/.ael/`.
8. Офлайн-справка: `ael doc <topic>`, `ael doc rules`, `ael dev json-schema` — не гадать по интернет-докам (они могут быть новее установленной версии).
9. Скиллы AEL 0.3.0: `ael-understand`, `ael-init`, `ael-edit`, `ael-code` (`ael skill list` / `ael skill install`); `ael vet` сверяет спеку с импортами, git co-change и качеством моделирования.

### Анти-паттерны

- Писать `.ael/` на уровне R4 для утилит и оборачивать каждый файл — шум, который не меняет проверки.
- Привязывать `verified_by` к директории тестов вместо минимального теста; писать `purpose` вида «тестирует X» вместо описания пойманного регресса.
- Указывать в `statement`/`post` то, что не проверено кодом и тестом; скрывать отсутствие теста вместо `impl.Gap`.
- Пытаться автоматически принимать `.ael/`-правки (`--allow-spec-edit`) на стороне агента — это разрушает человеческий гейт.
- Забыть `ael pin` после нового `impl.Bind` — `--strict` упадёт на незапиненной привязке.
- Дублировать в `.ael/` инвентарь файлов/строк, который и так виден в коде; переименовывать сущность без `aliases`.

### В нашем флоу

- `human-ai-setup`: `ael setup --non-interactive --skills auto` (или `ael skill install` — 4 скилла `ael-understand`/`ael-init`/`ael-edit`/`ael-code`), фиксация версии `ael`, brownfield `ael scan` + `ael vet`.
- `human-ai-build` (spec-режим): spec entities + `impl.Bind` + `ael pin` в ветке; контракт до кода.
- `human-ai-build`: `ael contract <file>` перед правкой; `ael check --strict` после.
- `human-ai-review`: `ael diff`, проверка `verified_by` и `impl.Gap`, человеческое одобрение `.ael/`.
- Фабрика: exit 3 → состояние `await_spec_approval`, не auto-fail и не self-accept.

---

## Gortex — графовый контекст, ревью и память

### Главные принципы (что даёт максимум)

- **Один графовый запрос вместо серии чтений.** Начинайте с графа (`explore` / `smart_context` / `search_symbols`), затем читайте точный символ/файл. Цель — не читать файлы целиком, а получать сигнатуры, связи и blast radius.
- **Чек-лист старта сессии:** `index_health` (дешёвая проверка живости) → `graph_stats` только если нужны метрики → `distill_session` (память прошлой сессии) → `get_active_project` (scope) → `smart_context` для задачи → `surface_memories` → перед правкой `get_editing_context`; перед изменением сигнатуры `verify_change`; рефакторинг — `get_edit_plan` + `batch_edit`; проверка — реальные build/test; `check_guards`/`get_test_targets` для существенных изменений; `detect_changes` + `diff_context` перед коммитом.
- **Экономия токенов — встроенная:** `compress_bodies: true` (~30–40% меньше), формат `gcx` (~27% меньше), `etag`/`if_none_match` для повторных чтений, не повторять тот же запрос, учитывать `exact:false`/`require_fresh`/`require_exact` (при `count: 0` во время warming граф ещё не готов, а не «пусто»).
- **Hooks — главный рычаг принуждения:** `gortex install` один раз на машину, `gortex init --analyze --hook-mode deny` на репозиторий; `PreToolUse` редиректит/блокирует `Read`/`Grep`/`Glob` по индексированному коду; `SessionStart` восстанавливает ориентацию после compaction; `Stop` присылает диагностику по изменённым символам; `gortex init --hooks-only` чинит хуки; `gortex doctor --json` проверяет configure/running/adoption.
- **Анализ и ревью:** `analyze` умеет `dead_code`, `hotspots`, `cycles`, `health_score`, `coverage`, `sast`, `unsafe_patterns`, `ownership`, `routes`, `cross_repo` и др.; `search_ast` — 15 встроенных детекторов + 177 SAST + 9 hygiene (пустые catch, hardcoded-secret, weak-crypto, sql-string-concat, panic-in-library и т. п.); `gortex review` / `prs` / `review_pack` — PR-ревью с привязкой к графу; `change_contract` + `preview_edit`/`simulate_chain` — последствия правки без записи на диск; overlays — несохранённые буферы редактора.
- **Память и обратная связь:** `remember`/`recall`, `store_memory`, `distill_session`, `surface_memories`, `feedback` (успешные задачи улучшают `smart_context`).
- **Worktrees и views:** CWD сам выбирает overlay worktree; не вызывайте `track` для обычного worktree; для нового worktree — `view` с путём/worktree id после discovery; неактивные refs read-only; `require_fresh: true` когда важна свежесть.
- **Daemon:** один долгоживущий процесс на все окна; `gortex status`/`gortex daemon status`; `gortex savings` — сколько сэкономлено; `gortex track`/`untrack`; `gortex daemon install-service` для автозапуска.

### Анти-паттерны

- Читать 5 файлов целиком и искать логику вручную вместо `smart_context`/`search_symbols`/`get_editing_context`.
- Ставить Gortex «для галочки» без hooks — агент по привычке уходит на `grep`/`read`.
- Повторять один и тот же запрос без etag/кеша; игнорировать `exact:false` и считать fallback-ответ истиной.
- Вызывать `track` на обычном linked worktree; путать branch/ref view с рабочим деревом.
- В bash-only харнессах спавнить `grep`/`cat` вместо `gortex call read/search` (CLI-зеркало MCP).
- Не проверять `gortex doctor --json` после установки/обновления (хуки могут быть не зарегистрированы; у Codex — не доверены через `/hooks`).

### В нашем флоу

- `human-ai-setup`: `gortex install --start --track`, `gortex init --analyze --hook-mode deny --agents=<runtime>`, `verify-agent-config.sh` поверх `gortex doctor --json`.
- `human-ai-build`: `smart_context`/`gortex explore` → `get_editing_context` → `ael contract` → правка → `verify_change`/`detect_changes`.
- `human-ai-review`: `gortex review --audience agent` / `diff_context` / `analyze` по blast radius.
- `human-ai-closeout`: `detect_changes`, проверка что diag/guards не остались красными.
- Фабрика: свежий ревьюер получает графовую картину, а не пересказ автора.

---

## Beads — графовая очередь и durable-память работы

### Главные принципы (что даёт максимум)

- **Очередь — это граф, а не список.** `bd ready --json` отдаёт frontier (открытые без блокеров); агент не сканирует весь трекер. Зависимости: `blocks` (блокирует ready), `parent-child` (epic/subtask, заблокированный родитель блокирует детей), `discovered-from`, `related`; `bd dep add`, `bd dep tree`, `bd blocked`.
- **Атомарный claim и владение:** `bd update <id> --claim` или `bd ready --claim --json`; `--ttl` и `bd heartbeat` для lease, `bd reclaim` подбирает за мёртвым воркером; один owner на тикет; handoff — комментарий + смена assignee.
- **Всегда `--json`:** `bd ready --json`, `bd show <id> --json`, `bd list ... --json`, `bd create ... --json` — стабильный контракт (в v2.0 конверт `BD_JSON_ENVELOPE=1`; фабрика выставляет явно).
- **Контекст в тикете:** всегда заполняйте `description`; `--acceptance` (`acceptance_criteria`), `--design`, `--notes`, `--body-file`; `metadata` — произвольный JSON (namespace-ключи, не `bd:`/`_`) для машинных полей: observable/evidence/boundary/ael_change; labels для состояния (`needs-review`, `blocked`); `--parent` для иерархии; `--deps discovered-from:<id>` для найденного по ходу.
- **Короткий цикл агента:** `bd prime` в начале сессии (SessionStart hook `bd prime --hook-json` даёт ~1–2k токенов контекста против 10–50k MCP-схем), `bd ready --json` → `--claim` → работа → `bd close <id> --reason "..."` → `bd dolt push` в конце сессии.
- **Память и синк:** `bd remember "..."`, `bd memories`/`bd recall` — durable факты; Dolt — источник истины, `bd dolt push/pull` (piggyback на git remote `refs/dolt/data`); `.beads/issues.jsonl` — только экспорт, не БД и не бэкап; embedded Dolt по умолчанию, server mode — для многих конкурентных писателей.
- **Продвинутое, когда реально нужно:** `bd merge-slot` для сериализации конфликтного мержа, formulas/molecules/wisps для повторяемых многошаговых процессов, gates для ожидания CI/PR/человека, `bd compact`/`prune` для истории, `bd doctor`/`bd setup <agent> --check` для здоровья интеграции.
- **Установка без сюрпризов:** `bd init --skip-agents` + явный `bd setup <runtime>` (маркеры Beads и Gortex в `AGENTS.md` разные и идемпотентные); `bd setup <runtime> --check`; не тащить MCP-сервер там, где есть shell (CLI+hooks дешевле).

### Анти-паттерны

- Вести задачи в markdown TODO/файлах вместо Beads (Beads прямо называет это анти-паттерном).
- Создавать тикет без `description`/`acceptance` — будущий агент не поймёт контекст.
- Работать без `--claim`/owner; забыть `bd dolt push` в конце сессии; считать `.beads/issues.jsonl` источником истины.
- Плоский список без зависимостей: `ready` теряет смысл, если всё «просто открыто».
- Игнорировать `bd doctor` / `--check` после установки и обновлений; слать агенту MCP-схемы там, где достаточно CLI.
- Забыть `bd reclaim`/heartbeat в multi-agent: зависший claim блокирует работу.

### В нашем флоу

- `human-ai-setup`: `bd init --skip-agents`, `bd setup <runtime> --check`, `bd doctor`.
- Тикет = Task Brief: `title`, `description`, `acceptance_criteria`, `metadata.human_ai` (`level`, `mode`, `boundary`, `observable`, `evidence`, `ael_change`, `allowed_stubs`, `budget_exception`), labels уровня/режима.
- Фабрика: `bd ready --json` → `--claim` → `bd show --json` → гейты → `bd close --reason` + evidence в Run Ledger.
- `human-ai-closeout`: `bd comments`/`bd close`, `bd remember` только то, что реально durable; `bd dolt push`.

---

## Сводный чек-лист по фазам

| Фаза Human + AI | AEL | Gortex | Beads |
|---|---|---|---|
| setup | `ael setup --non-interactive` / `ael skill install`, зафиксировать версию | `gortex install` + `gortex init --analyze --hook-mode deny`, `gortex doctor --json` | `bd init --skip-agents`, `bd setup <runtime> --check`, `bd doctor` |
| spec / brief | сущности + `impl.Bind`, `ael check --strict`, `ael pin` в ветке | `smart_context`/`explore` для карты проблемы | создать тикет с description/acceptance/metadata.labels |
| build | `ael contract <file>` до, `ael check --strict` после | `get_editing_context` → `verify_change`; `detect_changes` | `bd ready --json` → `--claim` |
| verify | `ael check --strict`, `ael diff` | реальные build/test + `check_guards`/`get_test_targets` | evidence-команды из `acceptance`/`metadata` |
| review | проверить `verified_by`/`impl.Gap`, `ael diff` | `gortex review`/`diff_context`/`analyze` по blast radius | комментарии/лейблы, свежий ревьюер |
| closeout | human-approval для `.ael/` (exit 3) | `detect_changes`, `feedback` при пользе | `bd close --reason`, `bd dolt push`, `bd remember` при необходимости |

## Источники

- AEL: https://ael.sh/ , https://ael.sh/docs/guides/overview.md , https://ael.sh/docs/guides/authoring.md , https://ael.sh/docs/guides/workflow.md , https://ael.sh/llms.txt ; локально `ael --help`, `ael doc workflow`, `ael check --help`, `ael pin --help`, `ael vet --help`, `ael skill list`.
- Gortex: https://gortex.dev/ , https://github.com/zzet/gortex/blob/main/docs/agents.md , https://github.com/zzet/gortex/blob/main/docs/onboarding.md ; локально `gortex guide`, `gortex install --help`, `gortex init --help`.
- Beads: https://github.com/gastownhall/beads , https://beads.gascity.com/core-concepts/index.md , https://beads.gascity.com/core-concepts/issues.md , https://beads.gascity.com/core-concepts/metadata.md , https://beads.gascity.com/integrations/claude-code.md , https://beads.gascity.com/getting-started/ide-setup.md , https://beads.gascity.com/multi-agent/coordination.md , https://beads.gascity.com/reference/json-schema.md .
