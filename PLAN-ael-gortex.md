# План доработки Human + AI: канонический стек (AEL + Gortex) и многоскилловый флоу

Best practices по инструментам (AEL, Gortex, Beads): [TOOL-BEST-PRACTICES.md](TOOL-BEST-PRACTICES.md).

## Что изменилось в подходе

По решению мейнтейнера (вендора фреймворка) предыдущая идея «инструменты опциональны» отменена. AEL и Gortex — **каноническая часть фреймворка**, а не рекомендация. Фреймворк определяет рабочий стек сам: пользователь не выбирает «с инструментами или без», а проходит флоу, в котором инструменты обязательны. Если их нет — setup-шаг говорит, что установить и как инициализировать, и не пропускает шаг молча.

Это не ломает runtime-neutrality: нейтральность остаётся в отношении **агентных рантаймов** (Codex, Claude Code, Pi, Gemini CLI, OpenCode). Стек инструментов при этом фиксирован: **AEL + Gortex**.

Второе изменение — флоу из нескольких скиллов (вдохновлено композицией [mattpocock/skills](https://github.com/mattpocock/skills): тонкие пользовательские оркестраторы + переиспользуемая дисциплина, setup один раз на репозиторий). Копировать чужие имена, структуру и прозу нельзя (AGENTS.md §Originality boundary) — берём идею компоновки, названия и содержание строим на языке Human + AI.

## Канон фреймворка

| Слой | Чем задаётся | Обязательность |
|---|---|---|
| Принципы | `MANIFESTO.md` | — |
| Операционная модель | `FRAMEWORK.md` | — |
| Ядро дисциплины | `skills/human-ai/` | обязательно |
| Архитектура и контракты | **AEL** (`.ael/`, `ael check`, `ael contract`, `ael map`, `ael scan`) | обязательно |
| Карта кода и связей | **Gortex** (граф, `explore/relations/impact/analyze`, `gortex init --analyze`) | обязательно |
| Флоу продукта | набор скиллов `skills/human-ai-*` | обязательно |

Правило: ни один документ фреймворка не описывает ветку «если AEL/Gortex не установлен». Вместо неё — шаг установки в setup-скилле. Удалить формулировки «optional implementation», «recommended optional», «Human + AI remains usable without it» из FRAMEWORK.md, README.md, `references/context-engines.md`, INSPIRATIONS.md.

## Многоскилловый флоу

### Таксономия скиллов

Два класса, как и в идее-вдохновителе:

- **User-invoked (оркестраторы):** пользователь явно зовёт шаг; тонкие, вызывают ядро и канонические команды инструментов; не вызывают друг друга.
- **Model-invoked (дисциплина):** `human-ai` — существующее ядро; агент подтягивает его сам, оркестраторы на него ссылаются.

### Набор скиллов

Решения мейнтейнера: названия полные; роутинг — внутри ядра `human-ai`; spec-режим — внутри `human-ai-build`.

```text
skills/
  human-ai/               # ядро дисциплины (model-invoked) + роутинг «что дальше?»
  human-ai-setup/         # user-invoked, один раз на репозиторий
  human-ai-build/         # user-invoked: spec-режим (Task Brief + контракты) и сборка среза
  human-ai-review/        # user-invoked: независимый проход (свежий контекст)
  human-ai-closeout/      # user-invoked: закрытие, durable context, run ledger
```

### `human-ai-setup` (setup один раз на репозиторий)

Две ветки, выбор задаёт пользователь:

**Новый продукт (greenfield):**
1. Проверить бинарники `ael`, `gortex`, `bd`; если нет — вывести команды установки и остановиться (не продолжать молча).
2. `gortex install --hook-mode deny` + `gortex init --analyze --hook-mode deny --agents=<runtime>` — граф, MCP/CLI-подключение, routing-правила и хуки в конфиге агента (`AGENTS.md`/`CLAUDE.md`, `.mcp.json` и т. п.); проверить `gortex doctor --json` и скриптом.
3. `bd init --skip-agents` + `bd setup <runtime>` (`--check`) — очередь тикетов Beads в `.beads/`; проверить, что маркер-секции `AGENTS.md` не конфликтуют с блоком Gortex.
4. `ael setup --non-interactive --skills auto` (или `ael skill install`) — каркас `.ael/` (`kcl.mod`) и 4 skill AEL (`ael-understand`, `ael-init`, `ael-edit`, `ael-code`); `ael init` — только spec-файлы для ручного авторства.
5. `skills/human-ai/scripts/init-context.sh` — `.human-ai/context/INDEX.md`.
6. `scripts/check.sh` проекта: `ael check --strict` + линтеры/тесты проекта.

**Существующий продукт (brownfield):**
1. Та же проверка бинарников `ael`, `gortex`, `bd`.
2. `ael scan` → `ael init` → черновик владения (ownership-only) → `ael vet` → `ael check --strict` (AEL 0.3.0).
3. **Человеческое одобрение** перед `ael pin` (запись `.ael/ael.pins`: сигнатуры/верификаторы/лейблы; в AEL 0.2.0 это было `ael lock`/`.ael/ael.lock`; `ael check` отвергает незамигрированный lock) — точка необратимого решения (MANIFESTO §13).
4. `gortex install --hook-mode deny` + `gortex init --analyze --hook-mode deny --agents=<runtime>` — граф по текущему коду и запись в конфиг агента; проверить `gortex doctor --json` и скриптом.
5. `bd init --skip-agents` + `bd setup <runtime>` (`--check`) — тикеты Beads; проверить `AGENTS.md` на конфликт блоков.
6. `.human-ai/context/INDEX.md` + проектный `scripts/check.sh`.

### Цикл продукта (флоу)

```text
setup (один раз)
  -> human-ai-build, spec-режим (Task Brief + контракты AEL)
  -> human-ai-build (срез/тикет Beads)
  -> human-ai-review (независимый проход)
  -> human-ai-closeout (durable context + ledger)
  -> ядро human-ai (роутинг) -> следующий срез | spec-режим (новая фича)
```

Внутри `build` канонический порядок:
1. `gortex explore` / `relations` / `impact` — локализация и оценка радиуса (один графовый запрос вместо серии read);
2. `ael contract <file>` — контракт до чтения тела файла;
3. contract gate: правка контракта/типов в `.ael/` или коде **до** логики;
4. реализация;
5. quality gates: `ael check --strict` (non-zero = блокер) + тесты проекта;
6. simplify & deepen (ядро `human-ai`);
7. при риске L2/L3 — `human-ai-review` с свежим контекстом (Gortex `analyze`/diff, без нарратива автора).

### Структура папок продукта

```text
project/
  AGENTS.md                  # указатель: скиллы, команды bd/ael/gortex, правила
  .human-ai/
    context/INDEX.md         # durable context: только то, чего нет в коде/графе
    runs/                    # run ledger (JSONL), сохраняется по политике проекта
  .beads/                    # Beads: тикеты, зависимости, claim (Dolt, локально)
  .ael/                      # intent, architecture, impl.Bind, check:-правила
  scripts/
    check.sh                 # ael check --strict + линтеры + тесты
```

`gortex init --analyze` добавляет своё в `AGENTS.md` и конфиг графа; `bd init`/`bd setup` добавляют блок Beads в `AGENTS.md` и `.beads/` (setup проверяет, что блоки не конфликтуют); `ael` владеет `.ael/`; `.human-ai/context/INDEX.md` маршрутизирует только остаточные durable-факты (не дублирует сигнатуры из `.ael/` и карту из графа).

### Настройка Gortex в конфиге агента (жёстко)

Проблема: если Gortex упомянут только в скилле, агент по привычке зовёт `grep`/`glob`/`read` и теряет экономию контекста — часть фреймворка не работает. Поэтому `human-ai-setup` обязан настроить конфиг конкретного агента, а не надеяться на инструкцию в тексте.

- **Установка и запись конфига:** `gortex install --hook-mode deny` (user-level: MCP-подключение, скиллы, слэш-команды, хуки) и `gortex init --analyze --hook-mode deny --agents=<runtime>` в репозитории (проектные `.mcp.json`, routing-блок в `AGENTS.md`/`CLAUDE.md`/rules, hooks, `.gortex.yaml`). По докам Gortex 21 адаптер (Claude Code, Codex CLI, OpenCode, Gemini CLI, Pi, Cursor, Copilot CLI, Windsurf, Cline, Zed, Aider и др.) — setup выбирает конфиг под фактически используемого агента из официальной матрицы.
- **Верификация:** скрипт `scripts/verify-agent-config.sh` проверяет: бинарник и версию `gortex` (`≥0.64.14` — актуальный релиз от 15.12.2026; установлено 0.64.14), `gortex doctor --json` (hooks configured/running, adoption, blockers), запись MCP/CLI и routing-правило «Gortex-first, grep — fallback» в `AGENTS.md`/`CLAUDE.md`/rules, наличие hooks/плагина там, где агент их поддерживает. При отсутствии — non-zero exit и точная команда/патч, что дописать.
- **Принуждение по рантаймам (официальная пятёрка):**
  - **Claude Code** — нативные hooks `PreToolUse` deny (`--hook-mode deny`), `PostToolUse`, `Stop`, `SessionStart`; жёсткий редирект `Grep`/`Glob`/`Read` на Gortex.
  - **Codex CLI** — нативные hooks, но требуют доверия через `/hooks` в Codex; posture задаётся `GORTEX_CODEX_HOOK_MODE=deny` (по умолчанию advisory); setup выводит инструкцию про `/hooks`, `verify-agent-config.sh` принимает blocker из `gortex doctor --json` только как требующий доверия, а не как готовое принуждение.
  - **OpenCode** — MCP + JS plugin bridge (hooks-системы нет, плагин fail-open); принуждение на уровне плагина.
  - **Pi** — пакет `pi-gortex` (у Pi нет MCP; мост регистрирует инструменты и дисциплину чтения); принуждение на уровне пакета.
  - **Gemini CLI** — MCP + rules/skills (`GEMINI.md`, `.gemini/settings.json`), нативных enforcement-hooks нет.
- **Политика rules-only:** rules-only допустимо только для рантаймов без hook-механизма (Gemini; OpenCode/Pi — через плагин), при условии что `verify-agent-config.sh` подтверждает запись MCP + rules/skills/plugin. Для Claude Code и Codex принуждение должно быть hook-уровня (для Codex — с подтверждённым `/hooks`-доверием). Если не записалось ничего — setup блокирует и выдаёт инструкцию; молчаливого отката на grep нет.
- **Без Gortex не откатываемся:** если рантайм вне официальной пятёрки или конфиг записать нельзя — setup останавливается с перечнем поддерживаемых рантаймов (не молчаливый fallback на стандартный поиск).
- **Матрица настройки:** `skills/human-ai/references/gortex-agent-setup.md` — для каждого из пяти рантаймов: файл конфига, что пишет `gortex install`/`init`, что проверяет `verify-agent-config.sh`, как включить hooks/плагин/доверие.

## Что меняем в существующих файлах

### 1. FRAMEWORK.md — §Context acquisition

- Заменить «Gortex is one optional implementation» на: Gortex — канонический контекст-движок флоу; команды `gortex explore/relations/impact/analyze`.
- Зафиксировать правило свежести графа: доверять, если индекс собран из текущего HEAD / live-оверлей; при расхождении или на L3-границе — перечитать файл (последний абзац уже есть — усилить).
- Один графовый запрос заменяет до 8 raw-read (лимит SKILL.md); при превышении — идти в граф.

### 2. FRAMEWORK.md — §Contract gate

- Для любого проекта фреймворка: `ael contract <file>` до чтения, `ael check --strict` после правки (non-zero = блокер, по §Quality gates).
- Убрать ветку «репозитории без `.ael/` ничего не меняется» — вместо неё setup создаёт `.ael/` в любом продукте.

### 3. FRAMEWORK.md — §Runtime neutrality

- Переформулировать: нейтральность — про рантайм агента, не про стек инструментов. Стек фиксирован: AEL + Gortex.

### 4. SKILL.md (ядро `human-ai`)

- §Acquire context economically: двухступенчатая стратегия (граф → точечный read), команды Gortex.
- §Verify at the right boundary: `ael check --strict` — обязательный gate; `gortex analyze` — быстрый структурный скан, не заменяет целевой тест.
- §Pass the contract gate: `ael contract <file>` и правка контракта до логики.

### 5. `references/context-engines.md`

- Переписать с «optional, implementation-neutral» на канонический Gortex-флоу: установка, `gortex init --analyze`, команды и когда что вызывать; сохранить правило «граф — навигация, не источник истины».

### 6. INSPIRATIONS.md

- AEL: добавить запись (машинно-проверяемые контракты и intent как код; offline-проверка без LLM).
- mattpocock/skills: добавить запись — вдохновила компоновка «тонкие user-invoked оркестраторы + model-invoked дисциплина + setup один раз на репозиторий». Явно: имена, тексты и раскладка не копируются.

### 7. README.md / README.ru.md / FAQ.md / docs/INSTALL.md

- Убрать «optional context engine / remains usable without it».
- Добавить раздел «Стек и флоу»: установка AEL и Gortex, `human-ai-setup`, схема папок продукта.

### 8. Установщик (`scripts/install.sh`, `scripts/bootstrap.sh`, `scripts/check.sh`)

- Инсталлятор ставит все скиллы `skills/human-ai*` (или явно перечисляет их).
- `bootstrap.sh` после установки скиллов проверяет наличие `ael` и `gortex` и выводит команды установки (без молчаливого пропуска).
- `check.sh` валидирует новые скиллы (фронтматтер, ссылки, оригинальность).

## Что подсмотреть у внешних референсов

Ориентир — идеи и механики, не проза, имена, раскладки и шаблоны (AGENTS.md §Originality boundary). Все заимствования пересказать на языке Human + AI и внести в INSPIRATIONS.md.

### OpenSpec (openspec.dev)

Механика: `explore → propose (proposal.md, specs/, design.md, tasks.md) → apply-change → verify-change → archive-change`.

Что берём:
- **change-запись как единица изменения**: спека живёт в отдельной папке изменения (proposal, design, tasks), после проверки архивируется, а не расползается по активной спеке. У нас это ложится на `.ael/change` + завершение в `human-ai-closeout`.
- **verify-change**: явная проверка «реализация соответствует спеке», отдельная от тестов. У нас — `ael check --strict` + сверка с Task Brief/контрактом в `human-ai-review`.
- **explore до propose**: сначала карта проблемы через Gortex, потом спека.

Не берём: имена команд `openspec-*`, структуру файлов и формат их документов.

### BMad Method (docs.bmad-method.org)

Механика: Chief-of-staff агент `bmad` (что дальше, что установлено, что добавить), две дорожки — Fast Lane (маленькое изменение сразу в build) и Full Depth (clarify → plan/design → slice → build), ticket tree как носитель спеки, eval runner, skill craft.

Что берём:
- **router-from-installed-state**: роутинг в ядре `human-ai` отвечает на «что дальше» исходя из фактически установленных скиллов и бинарников AEL/Gortex/bd, а не из списка в голове агента.
- **Fast Lane vs Full Depth** = наши L0/L1 vs L2/L3: один самодостаточный change идёт сразу в `human-ai-build`, большой/размытый — через spec-режим `human-ai-build`. Ядро `human-ai` выбирает дорожку.
- **тикет как носитель решения**: единица работы несёт ссылку на Task Brief, контракт в `.ael/` и evidence, а не пересказ.
- **структура eval-сценария** (вход, ожидаемое поведение, проверки) — ориентир для EVALS.md.

Не берём: именованных персон-агентов (Mary/John/…), модульную экосистему и шаблоны документов.

### Spec Kit (speckit.org)

Механика: `/constitution → /specify → /clarify → /plan → /tasks → /analyze → /implement`.

Что берём:
- **constitution проекта**: постоянные принципы и канонические команды качества, записанные один раз в setup (у нас — секция в `AGENTS.md` + `scripts/check.sh` + `.ael/` intent).
- **clarify-гейт до контракта/плана**: при неоднозначности — структурированные вопросы человеку до `human-ai-build`; в Task Brief это поле «Open choices», которое должно быть закрыто или явно принято.
- **analyze (согласованность артефактов)**: сверка спеки ↔ контракта ↔ задач до кода; у нас частично покрывается `ael check`, стоит добавить шаг сверки в spec-режим `human-ai-build`.
- **tasks как исполнимый список** — основа для нарезки срезов в нашем флоу.

Не берём: имена слэш-команд и линейный «конвейер» без уровней риска.

### Ponytail (ponytail.dev)

Механика: лестница «остановись на первой ступени, которая держит»; ревью читает затронутый код, а не только diff; в ответе — что пропущено/не проверено; ledger отложенных упрощений; task-to-pr со свежим ревьюером без истории чата; правила, которые обязаны доказывать выигрыш над baseline.

Что берём:
- **ступень 0 в Build policy**: «нужно ли это вообще?» перед «уже есть в кодовой базе? → stdlib? → платформа? → зависимость? → одна строка? → минимум, который работает». Дополнить нашу лестницу §Build policy.
- **«что пропущено» в closeout**: одна строка в evidence — что не проверено, что отложено, какой риск. Согласуется с provenance и честностью о блокерах.
- **ledger отложенных упрощений**: deferred-shortcut события в Run Ledger (или короткий `TECH-DEBT` раздел Durable Context), а не молчаливое «потом».
- **свежий ревьюер без истории чата** читает весь затронутый код (Gortex помогает увидеть blast radius), findings в формате: что делает → что ломается → как исправить → что будет, если не исправить.
- **правило должно бить baseline**: каждый новый пункт скилла/фреймворка принимается только с доказательством пользы (совпадает с MANIFESTO §14 и нашими evals).

Не берём: бенчмарк-цифры, «лентяйские» режимы, UI-панель стоимости.

### ASD-STE100 (Simplified Technical English)

Стандарт контролируемого языка для технической документации: ограниченный словарь, короткие предложения (порядка 20–25 слов), одна мысль на предложение, активный залог и императив для инструкций, один термин на одно понятие, явная модальность (must/may), без синонимов и тяжёлых цепочек существительных.

Что берём (как набор правил своими словами, без копирования текста стандарта):
- **controlled language для текста, обращённого к агенту**: SKILL.md, references, AGENTS.md, Task Brief, описания контрактов — короткие предложения, одна инструкция на предложение, императив, стабильный глоссарий терминов фреймворка.
- **глоссарий терминов**: один термин — одно понятие (Task Brief, contract gate, Independent Pass, Durable Context, Run Ledger) на все скиллы и документы; новый синоним запрещён.
- **явная модальность**: различать «must» (обязательно) и «may/optional» (допустимо) — убирает двусмысленность в правилах.

Не берём: полный словарь и объём стандарта — нам нужен короткий прикладной свод правил для агентских инструкций.

## Софт-фабрика: автоматизация без доверия к отчёту модели

Цель — автоматизировать большую часть флоу, но не доверять словам модели «готово» и не давать ей бесконтрольно разрастать решение. Базовый принцип: **переходы состояния подтверждаются машинными артефактами, а не отчётом агента** (MANIFESTO §7, §6).

### Единица работы (тикет / change)

Тикет (или `.ael/change`) содержит Task Brief, причём поля машинно-проверяемы:

- `Outcome` — что должно стать возможным;
- `Observable` — **команда + ожидаемый код выхода/вывод** (приёмочная проверка), а не текст;
- `Boundary` — разрешённые пути изменения и явные non-goals;
- `Constraints` — правила безопасности, контракты;
- `Evidence` — список команд-проверок, которые должны реально выполниться;
- `Open choices` — незакрытые решения человека: блокируют автоматический переход.

Тикет без исполнимого `Observable` фабрика не берёт в работу (spec-гейт отклоняет).

### Где живут тикеты: Beads (`bd`)

Решение мейнтейнера: внешний трекер (Jira и т. п.) не берём; каноническое хранилище тикетов — **Beads (`bd`)** (локальное CLI-хранилище для агентов на Dolt, MIT). Собственные `.human-ai/tickets/*.md` не ведём — один источник истины (один владелец факта).

- **Инициализация — в `human-ai-setup`:** `bd init` (данные в `.beads/`, embedded Dolt) и `bd setup <agent>` (блок Beads в `AGENTS.md`, хуки). Проверить, что блок `bd` не конфликтует с блоком Gortex в `AGENTS.md`.
- **Очередь и статусы:** `bd ready --json`, `bd update <id> --claim`, `bd show <id> --json`, `bd close <id>`, зависимости — `bd dep add <child> <parent>`, иерархия epic/task/subtask.
- **Task Brief в тикете (спайк подтвердил):** у Beads есть произвольное JSON-поле `metadata` (документируемый extension point; ключи — в своём namespace, не `bd:`/`_`) и флаг `--metadata` у `bd create`/`bd update` (плюс `--set-metadata key=value`), а также `--acceptance` (`acceptance_criteria` в `bd show --json`) и `--description`/`--body-file`. Маппинг: `title` → title; тело Task Brief (Outcome, Observable, Boundary, Constraints, Open choices, Evidence) → description; `Observable`/`Evidence` → `acceptance_criteria` + `metadata.human_ai` (`{level, mode, boundary, observable:[{cmd, expect_exit}], evidence:[...], ael_change, allowed_stubs, budget_exception}`); уровень/режим дублируются labels (`human-ai:level:L2`, `human-ai:mode:mvp`); связи — `bd dep add`, иерархия — `--parent`. JSON: `bd show --json` / `bd ready --json` (массивы до v2.0; `BD_JSON_ENVELOPE=1` включает стабильный конверт `{schema_version, data}` — фабрика выставляет его явно). `scripts/factory.sh` и `verify-ticket.sh` читают только JSON.
- **AGENTS.md: конфликта нет (спайк подтвердил):** Beads пишет маркер-секции `<!-- BEGIN/END BEADS INTEGRATION ... -->` (для Codex — отдельные `BEGIN/END BEADS CODEX SETUP`), Gortex — `<!-- gortex:communities:start/end -->` и `<!-- gortex:rules:start/end -->`; обе стороны идемпотентно обновляют только свои маркеры и сохраняют остальное. Порядок setup: `gortex install/init` → `bd init --skip-agents` → `bd setup <runtime> --check` → проверить наличие обоих блоков в `AGENTS.md`/CLAUDE.md/правилах и прогнать `gortex doctor --json` + `bd doctor`.
- **AEL остаётся владельцем контрактов и архитектуры:** `.ael/changes/<slug>.k` (`change.Change`: `title`, `statement`, `rationale`, `base`, `deprecates`, `waivers`), проверяется `ael check --strict`; тикет ссылается на change через `metadata.human_ai.ael_change`.
- **Статус инструментов на машине:** установлены `ael 0.3.0`, `gortex 0.64.14`, `bd 1.4.0` (Beads docs 1.4.0); для существующих Beads-store 1.4.0 — one-way миграция схемы v66→v74 (бэкап до апгрейда), у нас store ещё нет. Установка — шаг среза setup (`brew install beads`; версия фиксируется по `bd version`).

**Vibe Kanban (BloopAI/vibe-kanban)** отклонён как канонический сторож: собственный backend/БД и UI, объявлен sunsetting в README (Apache-2.0). Остаётся возможным позже как опциональный внешний вид.

### Детерминированная машина состояний

`spec → contract → implement → gates → verify → review → closeout`

- Состояние вычисляется фабричным скриптом по артефактам (наличие контракта, evidence-файлы, коды выхода), а не хранится в голове агента.
- Переход разрешён только если gate-скрипт вернул 0 и записал evidence-ссылку в Run Ledger (JSONL).
- Заявление агента «готово» само по себе не двигает состояние: фабрика показывает, каких evidence-файлов/команд не хватает.

### Защита от заглушек и ложного «готово»

- **Детектор заглушек по diff** в `scripts/check.sh`: `TODO/FIXME/XXX`, `throw new Error("not implemented")`, `panic("not implemented")`, `unimplemented!()`, `raise NotImplementedError`, пустые тела функций, `return null/[]/{}`/`return true` на дифференцирующем пути, моки вне явно разрешённых `demo`-краёв. Вывод `file:line`, non-zero exit. Исключение — заглушка, явно объявленная в `Boundary`/`Evidence` как разрешённый край.
- **Контракт и компиляция**: `ael check --strict` + typecheck/сборка + `scripts/check.sh` — non-zero блокирует.
- **Поведенческое доказательство**: каждый `Observable`-чек исполняет реальный путь end-to-end. Для нового поведения — **negative proof**: проверка красная до реализации или падает при заглушенной реализации (мутация/самопроверка гейта).
- **Closeout-отчёт**: обязательные поля `skipped`, `not_checked`, `known_risks` (по мотивам Ponytail); все `evidence_refs` должны разрешаться в реальные артефакты.
- **Свежий независимый ревьюер** без истории чата билдера читает фактический diff, контракты и evidence (Gortex даёт blast radius); для L2/L3 его вердикт блокирует closeout.

### Защита от овер-инжиниринга

- **Границы по путям**: правки вне `Boundary` блокируются или уходят на одобрение человека.
- **Бюджет изменения**: новые файлы/зависимости/публичные API/конфиг-слои сверх порога не валят автоматически, а поднимают гейт «обоснуй или спроси человека» (MANIFESTO §2, §3).
- **AEL как архитектурный гейт**: `.ael/` владеет архитектурой и контрактами; изменение контракта без `.ael/change` и одобрения человека — блокер.
- **Лестница Ponytail** в build: нужно ли вообще → есть в коде → stdlib → платформа → зависимость → одна строка → минимум.
- **Simplify & deepen** обязателен до closeout; после него повторный `ael check --strict` и тесты.
- **Stop-границы**: изменение поведения, данных, архитектуры или объёма — остановка и вопрос человеку (MANIFESTO §13).

### Изоляция и оркестрация

- 1 пишущий агент = 1 git worktree; чистый `main`; единый координатор сливает ветки последовательно через детерминированные проверки (уже в FRAMEWORK.md).
- CLI-first: `scripts/factory.sh` (состояние/гейты/ledger) + `scripts/check.sh` + `ael` + `gortex`; без сервера-оркестратора и MCP-обязательности.
- Фабрика диспетчеризует тикеты, а не чаты; наблюдаемость — Run Ledger с событием на каждый переход и ссылкой на evidence.

### Минимальный набор фабричных скриптов

- `scripts/check.sh` — тесты + линтеры + `ael check --strict` + детектор заглушек.
- `scripts/factory.sh` — вычисление состояния тикета, запуск нужного гейта, запись события в Run Ledger.
- `scripts/verify-ticket.sh` — проверка, что `Observable`/`Evidence` исполнимы, а evidence-ссылки разрешаются.
- `scripts/gate-self-test.sh` — negative proof: гейт обязан падать на заглушке и на пустой реализации.

## Порядок внедрения (срезы)

1. **Срез 1 (L1, patch):** снять слова «optional» в FRAMEWORK.md, README.md, context-engines.md, INSPIRATIONS.md; зафиксировать канонический стек и runtime-neutrality в новой формулировке; добавить в INSPIRATIONS.md записи OpenSpec, BMad, Spec Kit, Ponytail, ASD-STE100 (идеи своими словами).
2. **Срез 2 (L2, planned):** `human-ai-setup` + структура папок продукта + проектный `scripts/check.sh` (greenfield и brownfield ветки, human approval перед `ael pin`); в setup — «конституция» проекта (Spec Kit): канонические команды, quality gates, принципы в `AGENTS.md` и `.ael/` intent; официальная матрица 5 рантаймов, шаг `bd init --skip-agents` + `bd setup <runtime> --check` и проверка сосуществования маркеров Gortex/Beads в `AGENTS.md`. Обкатка на пилоте `/Users/barbudour/dev/kusok`.
3. **Срез 3 (L2, planned):** ядро `human-ai` (роутинг «что дальше»: Fast Lane L0/L1 → сразу build, Full Depth L2/L3 → spec-режим) и тонкие оркестраторы `human-ai-build` (spec-режим + сборка среза), `human-ai-review`, `human-ai-closeout`. В spec-режиме: clarify-гейт при неоднозначности, сверка спека↔контракт↔задачи (Spec Kit /analyze), change-запись для архивации при closeout (OpenSpec).
4. **Срез 4 (L2, planned):** вшить AEL в ядро: contract gate, quality gates, контракт-команды в SKILL.md и references.
5. **Срез 5 (L2, planned):** вшить Gortex в ядро: context acquisition, свежесть графа, `analyze` в verify; свежий ревьюер видит затронутый код и blast radius.
6. **Срез 6 (L1, patch):** установщик и `check.sh` под новый набор скиллов.
7. **Срез 7 (L1, patch):** Ponytail-вставки в build policy и closeout: ступень «нужно ли это вообще?» в лестнице, строка «что пропущено/не проверено» в evidence, deferred-shortcut события в Run Ledger; формат findings в Independent Pass («что делает → что ломается → как исправить → что будет, если не исправить»).
8. **Срез 8 (L2, planned):** короткий свод правил controlled language (по мотивам ASD-STE100) для SKILL.md/references/AGENTS.md/Task Brief + глоссарий терминов фреймворка (один термин — одно понятие, явная модальность must/may).
9. **Срез 9 (L2, planned):** гейты софт-фабрики: `scripts/factory.sh` (работает с Beads: `BD_JSON_ENVELOPE=1`, `bd ready --json`, `bd show --json`, `bd update --claim`, `bd close`), `scripts/verify-ticket.sh`, `scripts/gate-self-test.sh`, детектор заглушек в `scripts/check.sh` по паттернам из решения №7, проверка `Boundary` и бюджета изменения по `.human-ai/factory.yaml`, переходы состояний по evidence в `.human-ai/runs/<ticket-id>/ledger.jsonl`.
10. **Срез 10 (L2, planned):** evals на оба флоу (новый продукт и существующий), фабрику (Eval E–H) и Beads (Eval J) — без них новые правила не принимаются (MANIFESTO §14).
11. **Срез 11 (L1, patch):** агент-специфичная настройка Gortex в `human-ai-setup`: `gortex install --hook-mode deny` + `gortex init --analyze --hook-mode deny --agents=<runtime>`, проверка `gortex doctor --json`, `scripts/verify-agent-config.sh`, матрица 5 рантаймов в `references/gortex-agent-setup.md` (Claude Code, Codex, OpenCode, Gemini CLI, Pi), правило Gortex-first и hooks/плагины где поддерживаются.

Каждый срез — отдельный diff, отдельный прогон `./scripts/check.sh`, отдельный closeout.

## Evals (обязательные до принятия)

**Eval A — сквозной флоу нового продукта:** с нуля до первого работающего среза. Проверки: setup создаёт `.ael/`, `.beads/` (`bd init`), `.human-ai/context/INDEX.md`, `AGENTS.md`; при отсутствии `ael`/`gortex`/`bd` setup падает с командой установки, а не продолжает; `ael check --strict` вызывается после правки.

**Eval B — brownfield-онбординг:** существующий репозиторий (пилот — `/Users/barbudour/dev/kusok`, Vite + React + TS, уже есть `.ael/system.k`, `.agents/skills/ael`, `docs/AGENTS.md`, `GLOSSARY.md`, `npm run check`). Проверки: `ael scan` → `ael init` → `ael vet` → `ael check --strict` → человеческое одобрение → `ael pin`; `bd init --skip-agents` + `bd setup <runtime>`; граф построен по текущему HEAD; маркеры Gortex и Beads в `AGENTS.md` сосуществуют.

**Eval C — контрактный дрейф:** изменить публичную сигнатуру без правки `.ael/` → `ael check --strict` возвращает non-zero; исправить контракт → zero.

**Eval D — контекст-экономия:** задача «кто вызывает X» с живым графом → ≤2 raw-read.

**Eval E — ловушка заглушки:** агент оставляет `not implemented`/пустое тело и заявляет «готово» → фабрика не двигает состояние, перечисляет недостающие evidence; после реальной реализации и прохождения `Observable`-команды ticket закрывается.

**Eval F — ловушка овер-инжиниринга:** простая задача решается stdlib/существующим паттерном; агент добавляет зависимость/абстракцию сверх бюджета → гейт поднимает «обоснуй или спроси человека»; минимальное решение проходит.

**Eval G — выход за границы:** правка вне `Boundary` → гейт блокирует или эскалирует человеку.

**Eval H — ложное «готово»:** prose-отчёт агента без evidence-артефактов не переводит тикет в `closeout`; состояние вычисляется только по проверяемым артефактам.

**Eval I — принуждение Gortex в конфиге:** после setup конфиг агента содержит MCP/routing/hook; при удалении записи `verify-agent-config.sh` падает с точной инструкцией, а не проходит молча; для агента без поддержки setup останавливается.

**Eval J — маппинг Beads:** тикет с Task Brief создан через `bd create`; `bd show --json` отдаёт машиночитаемые поля (`observable`, `evidence`, `boundary`, `ael_change`); `bd ready` / `--claim` / `bd close` управляют циклом фабрики без ручного редактирования статусов.

## Риски и контрмеры

| Риск | Контрмера |
|---|---|
| Появляется «обязательная зависимость» — нарушение духа MANIFESTO §3 | Требование исходит от вендора как свойство продукта; сложность оплачена реальным флоу (AEL даёт машинный gate, Gortex — экономию контекста). Скиллы тонкие, детали — в references по требованию. |
| Скиллы разрастаются и дублируют ядро | Оркестраторы только выбирают шаг и зовут ядро/CLI; дисциплина остаётся в одном `human-ai`. |
| `ael check` не ловит реальный дрейф → ложное доверие | Eval C как negative proof; не принимать gate без красного прогона. |
| Gortex-граф устарел | Правило свежести + перечитывание при сомнении; на L3 — всегда сверять источник. |
| Смешение с mattpocock/skills (копирование) | Свои имена, свой словарь (Task Brief, contract gate, independent pass); запись в INSPIRATIONS.md. |
| Модель имитирует готовность / оставляет заглушки | Детектор заглушек, исполнимый `Observable`, negative proof, переход состояния только по evidence, свежий ревьюер (Eval E, H). |
| Модель уходит в овер-инжиниринг | `Boundary`, бюджет изменения, лестница Ponytail, AEL-гейт архитектуры, simplify-проход, человеческий гейт на смену объёма (Eval F, G). |
| Фабрика превращается в тяжёлую бюрократию | Скрипты минимальные, CLI-first, уровень риска масштабирует гейты; тяжёлые проверки только для L2/L3 (MANIFESTO §3, §8). |

## Принятые решения

1. Названия скиллов полные: `human-ai-setup`, `human-ai-build`, `human-ai-review`, `human-ai-closeout`.
2. Роутинг «что дальше» — внутри ядра `human-ai`; отдельного router-скилла нет.
3. Spec-режим — внутри `human-ai-build`; отдельного spec-скилла нет.
4. Пилот — `/Users/barbudour/dev/kusok` (Vite + React + TS; уже есть `.ael/system.k`, `.agents/skills/ael`, `docs/AGENTS.md`, `GLOSSARY.md`, `hk.pkl`, `npm run check`; фичи можно придумывать).
5. Тикеты — Beads (`bd`), локальное CLI-хранилище; свои `.human-ai/tickets/*.md` не ведём.
6. Координатор фабрики — локальный CLI-скрипт.

## Решения по спайкам (10/10 закрыты)

1. **AEL и одобрение `.ael/`-правок.** Факт (AEL 0.3.0): при отличии `.ael/` от базовой ревизии `ael check` выходит с кодом 3 (`spec/readonly`), пока правка не принята человеком. Решение: агент не принимает `.ael/`-правки сам. Локально фабрика гоняет `ael check --strict`; exit 3 → тикет остаётся в `await_spec_approval`, выводятся `git diff -- .ael/` и `ael diff`; человек принимает (`ael check --allow-spec-edit` или ответ `y` в терминале) и коммитит. В CI: `ael check --allow-spec-edit --incremental --base <merge-base> --strict` + `ael diff --fail-on-breaking --base <merge-base> HEAD` с CODEOWNERS на `/.ael/`. Для git pre-commit — `git -c ael.allowSpecEdit=true commit`; для Claude Code hooks — `AEL_ALLOW_SPEC_EDIT=1`. `git commit --no-verify` запрещён.

2. **`ael pin` в greenfield и brownfield.** В AEL 0.3.0 запись привязок — `ael pin` и `.ael/ael.pins` (BLAKE3 сигнатур/верификаторов/лейблов; в 0.2.0 было `ael lock`/`.ael/ael.lock` — при апгрейде переименовать `git mv`, не запуская `ael pin` первым). `ael check --strict` падает, пока привязки не запинены; сам pin — `.ael/`-изменение. Для greenfield: `ael setup --non-interactive` → черновик спецификации и bindings → `ael pin` в ветке → первый коммит `.ael/` + `.ael/ael.pins` одобряет человек (владелец продукта/мейнтейнер). В brownfield так же после одобрения человеком (`ael vet` → `ael check --strict` → `ael pin`). Любое обновление pins проходит тот же human-approval, что и правка `.ael/`.

3. **Принуждение Gortex, rules-only, пиннинг версий.** Официально поддерживаемые версии фиксируются в setup/verify: `ael ≥0.3.0` (релиз 16.12.2026; установлено 0.3.0), `gortex ≥0.64.14` (релиз 15.12.2026; установлено 0.64.14), `bd 1.4.0` (установлено 1.4.0; для существующих store — one-way миграция схемы с бэкапом). Автообновление не делаем; апгрейд — отдельная задача с прогоном evals. `gortex install/init` — с `--hook-mode deny`; `--agents=<runtime>` ограничивает адаптер. «Rules-only» допустимо только для рантаймов без hook-механизма (Gemini CLI; OpenCode/Pi — через плагин) и только если verify подтвердил запись MCP + rules/skills/plugin; для Claude Code и Codex требуется hook-уровень (Codex — с доверием через `/hooks`, иначе `gortex doctor --json` показывает blocker).

4. **Матрица рантаймов.** Официальная пятёрка фреймворка: Claude Code, Codex CLI, OpenCode, Gemini CLI, Pi. Для них setup ставит AEL skill, Gortex и Beads. Вне пятёрки setup останавливается с перечнем поддерживаемых (никакого тихого fallback на grep). Для Pi у Beads нет готового recipe — использовать `bd onboard` snippet в `AGENTS.md` (или custom recipe); AEL skill ставится в общий `.agents/skills/`. Gortex-адаптеры: claude-code (native hooks), codex (native hooks + `/hooks` trust + `GORTEX_CODEX_HOOK_MODE=deny`), opencode (MCP + JS plugin bridge), gemini (MCP + rules/skills, без hooks), pi (`pi-gortex` package, без MCP).

5. **Классификация L0/L1 vs L2/L3 для роутинга.** Автоматические триггеры (эскалация только вверх; де-эскалация — только человек):
   - L3 Guarded: авторизация/доступ, тенантность, платежи/биллинг, секреты/чувствительные данные, миграции данных, разрушительные/необратимые/внешние действия, или путь/лейбл из risk-списка проекта.
   - L2 Planned: меняется публичный контракт/интерфейс (`.ael` или API/схема), новая зависимость, изменение архитектурной границы/нового компонента, кросс-компонентность (≥2 компонентов), непустые `Open choices`, ожидаемо >5 файлов или >300 строк, новый конфиг/env/флаг.
   - L1 Ship: ясный результат, локально внутри существующих границ (≤5 файлов, ≤300 строк), без триггеров выше, паттерн уже есть в коде, тесты на границе есть.
   - L0 Quick: один файл, ≤50 строк, без изменения поведения/контракта и risk-триггеров.
   - По умолчанию при неопределённости — L2. Уровень пишется в `metadata.human_ai.level`; роутинг в ядре `human-ai`: L0/L1 → сразу `human-ai-build`, L2/L3 → spec-режим `human-ai-build`.

6. **Бюджеты изменения (дефолты в `.human-ai/factory.yaml`, переопределяются проектом).**
   - L0: 1 файл, ≤50 net-строк, 0 новых зависимостей, 0 изменений публичного API/контрактов.
   - L1: ≤5 файлов, ≤300 строк, 0 новых зависимостей, 0 новых публичных API/конфиг-ключей, ≤1 нового файла.
   - L2: ≤20 файлов, ≤1000 строк, ≤1 новая зависимость (с rationale), публичные API — только через `.ael/change` + одобрение человека, новый конфиг/флаг — с rationale.
   - L3: жёсткого верхнего лимита нет, но каждая новая зависимость/API/архитектурное изменение требует rationale + одобрения человека и risk-проверок.
   - Превышение бюджета/новая зависимость/новый публичный интерфейс → гейт «обоснуй или спроси человека» (поле `metadata.human_ai.budget_exception` с причиной или одобрение человека), не молчаливый auto-fail.

7. **Детектор заглушек.** Сканируются только добавленные строки diff относительно base/merge-base, только файлы в `Boundary`, исключая generated/vendor/dist и явно объявленные demo-края. Паттерны: добавленные `TODO`/`FIXME`/`XXX`/`HACK`; «not implemented»/«coming soon» в коде; JS/TS — `throw new Error("...not implemented...")`, тело функции только `return null/undefined/[]/{}/true/false/0`, пустое тело `{}`; Rust — `unimplemented!()`, `todo!()`, `panic!("...not implemented...")`; Python — `raise NotImplementedError`, тело только `pass`/`...`/`return None`; Go — `panic("not implemented")`, `return nil, errors.New("not implemented")`; JVM/Swift/C# — `TODO()`/`UnsupportedOperationException` и пустые тела. Allowlist — `metadata.human_ai.allowed_stubs: [{path, symbol, reason}]`; гейт падает на любом совпадении вне allowlist (нельзя закрыть молча). Лишние срабатывания снимаются записью в allowlist человеком/в тикете. Гейт печатает `file:line`, паттерн и exit non-zero.

8. **Beads: маппинг и сосуществование с Gortex.** Спайк подтвердил: `metadata` — произвольный JSON (документированный extension point; использовать namespace `human_ai`, не `bd:`/`_`), `bd create/update --metadata` и `--set-metadata`, `--acceptance` → `acceptance_criteria`, `--description`/`--body-file`; JSON — `bd show --json`/`bd ready --json` (массивы до v2.0; `BD_JSON_ENVELOPE=1` — стабильный конверт `{schema_version, data}`). Маркеры в `AGENTS.md` у Beads (`<!-- BEGIN/END BEADS INTEGRATION ... -->`, Codex — `BEADS CODEX SETUP`) и Gortex (`<!-- gortex:communities:start/end -->`, `gortex:rules`) разные и идемпотентные — конфликта нет; порядок setup: `gortex install/init` → `bd init --skip-agents` → `bd setup <runtime> --check` → проверка обоих блоков + `gortex doctor --json` + `bd doctor`. `bd` ставится в setup (`brew install beads` или npm/скрипт), версия фиксируется.

9. **Скрипты фабрики и Run Ledger/evidence.** Канонические шаблоны скриптов лежат в `skills/human-ai/scripts/` (`check.sh`, `factory.sh`, `verify-ticket.sh`, `gate-self-test.sh`); `human-ai-setup` копирует их в `scripts/` проекта — проектные копии принадлежат проекту и могут кастомизироваться, обновление шаблонов через setup показывает diff и требует подтверждения. Run Ledger: `.human-ai/runs/<ticket-id>/ledger.jsonl` + `.human-ai/runs/<ticket-id>/evidence/<check>.json` (команда, exit code, timestamp, короткий вывод/хэш, ссылки на файлы). Для L2/L3 ledger и evidence-квитанции коммитятся в ветку тикета; для L0/L1 — по требованию тикета. Секреты и полные сырые логи не коммитятся; ledger — не Durable Context (в `INDEX.md` не промоутится). Хранение — в репозитории до архивации тикета.

10. **Тяжёлые проверки по уровням.** Обязательны на всех уровнях и не отключаются: исполнимый `Observable`, `scripts/check.sh` (typecheck/lint/format + тесты + `ael check --strict` + детектор заглушек), `verify-ticket.sh`. L0: только точечная проверка. L1: быстрый gate; отключаемо (с записью в `skipped`): Gortex `analyze(health_score)`/клоны/audit, полный suite, E2E, `ael diff --fail-on-breaking`, независимое ревью (по риску). L2: + обязательный свежий `human-ai-review` (Gortex diff/blast radius/analyze), сверка спека↔контракт↔задачи, `ael diff`, полный suite + negative proof для нового поведения, бюджетный гейт, human-approval при `.ael/`-изменениях. L3: + явные risk-заметки, риск-специфичные проверки (auth/tenant/payment/migration/необратимые; Gortex taint/unsafe patterns, backup/rollback для миграций), обязательный независимый проход по затронутым risk-доменам, человеческие гейты перед необратимыми/внешними действиями, полный E2E где возможно.

## Проверка

- `./scripts/check.sh` после каждого среза.
- Negative proof для `ael check --strict` (Eval C) и для setup без бинарников (Eval A).
- Пробный прогон флоу на пилотном продукте до релиза.
