# Template Import & Compile Specification

## FINAL CANONICAL SPECIFICATION v1.0

Этот документ задаёт **чёткий, недвусмысленный процесс** загрузки шаблона в приложение и компиляции входных файлов в нативные форматы.

Документ **не дублирует**:
- Template Structure Spec v1 (структура template-файла),
- Lottie Import Spec v1 (поднабор и правила Lottie),
- SceneIR Spec v1 (исполняемый формат),
- Core Spec (инварианты, детерминизм, координаты).

Здесь фиксируется только: **pipeline, порядок шагов, точки валидации, входы/выходы, политика ошибок.**

---

## 0. Definitions (Normative)

- **Template Package** — набор входных файлов, достаточный для импорта одного шаблона:
  - один `template.json` (по Template Structure Spec v1),
  - набор Lottie-анимаций `*.json`, перечисленных в `scenes[].resources.animations` текущего template,
  - бинарные ресурсы (images/video), на которые ссылаются Lottie.

- **Compile** — детерминированная трансформация Template Package в нативные структуры и SceneIR.

- **Hard error** — импорт/компиляция немедленно прекращается, результат не сохраняется.

---

## 1. Invariants (Normative)

1. Import/Compile MUST быть детерминированным: одинаковые входы → одинаковый выход.
2. Никаких silent fallback.
3. Lottie JSON не используется в runtime.
4. SceneIR является единственным исполняемым форматом.

---

## 2. Inputs

### 2.1 Template File
- Один файл template по Template Structure Spec v1.

### 2.2 Animation Files
- Набор Lottie JSON, на которые ссылаются `template.scenes[].resources.animations`.
- Анимации **локальны** для текущего template и конкретной сцены (см. Template Structure Spec v1).

### 2.3 Binary Assets
- Изображения/видео, на которые ссылаются Lottie assets.

---

## 3. Outputs

По завершении compile система MUST produce:

1) **NativeTemplateModel**
- нативная модель Template (canvas + scenes[]),
- для каждой сцены: background + mediaBlocks + animationConfigurations + выбранная конфигурация,
- UI metadata (если хранится).

2) **CompiledAnimationSet**
- для каждой сцены и каждого `animationId` из `scene.resources`:
  - скомпилированный SceneIR (или precompiled render graph),
  - таблица ресурсов, необходимых для рендера.

3) **ResourcePack**
- набор подготовленных ресурсов для preview/export (декодированные/проверенные изображения и др.),
- ссылки/идентификаторы для доступа из runtime.

> Формат и хранение outputs — реализационная деталь, при условии соблюдения детерминизма и совместимости.

---

## 4. Pipeline Stages (Normative)

Импорт выполняется строго в следующем порядке.

### Stage A — Load & Parse
A1. Прочитать template.json.
A2. Провести структурную валидацию template (по Template Structure Spec v1), включая: multi-scene `scenes[]` (1..N), общий `canvas`, и v1 fixed profile (1080×1920 @ 30fps, см. Core Spec v1). При ошибке → hard error.
A3. Для **каждой** сцены построить список требуемых `animationId` из:
- `selectedAnimationConfiguration` этой сцены и/или
- всех `animationConfigurations` этой сцены (см. Stage B policy).

Список `animationId` затем маппится на реальные файлы через `scene.resources.animations`.

### Stage B — Configuration Selection Policy
B1. Импорт MUST поддерживать два режима:
- **Full Import**: для каждой сцены компилировать все конфигурации и все анимации, перечисленные в `scene.resources.animations`.
- **Selected-only Import**: компилировать только анимации, используемые выбранной конфигурацией.

B2. Выбор режима — реализационная деталь, но MUST быть стабильным и одинаковым для preview/export.

> Рекомендуемый дефолт: Full Import (проще и безопаснее для UX выбора вариантов).

### Stage C — Load Lottie Assets
C1. Для каждой сцены и каждого требуемого `animationId` этой сцены:
- загрузить соответствующий Lottie JSON.
- если файл отсутствует → hard error.

C2. Для каждого Lottie JSON:
- выполнить валидацию по Lottie Import Spec v1.
- если используются запрещённые фичи → hard error.

### Stage D — Resolve Binary Resources
D1. Для каждого Lottie JSON собрать список `assets` (images/precomps).
D2. Проверить существование требуемых бинарных файлов.
- отсутствует файл → hard error.

D3. Проверить входные изображения на соответствие политике:
- sRGB,
- **straight alpha only**.
- нарушение → hard error.

> Детали альфы/цвета задаются SceneIR Spec/Core Spec.

### Stage E — Compile Lottie → SceneIR
E1. Для каждого Lottie JSON выполнить компиляцию в SceneIR (по SceneIR Spec v1).
E2. На этапе компиляции MUST быть сформированы:
- nodes,
- renderOrder,
- resources.

E3. Canonicalization MUST быть применена (см. SceneIR Spec v1):
- сортировка nodes,
- сортировка keyframes,
- детерминированный renderOrder.

E4. Любая ошибка компиляции → hard error.

### Stage F — Slot Binding (Template ↔ Animation)
F1. Для каждой сцены, для каждого блока (background + mediaBlocks) и каждой конфигурации этой сцены:
- связать `blockId` → `animationId`.

F2. Importer MUST проверить базовую совместимость блока и анимации:
- `animationId` существует в `scene.resources`;
- все `blockId` сцены присутствуют во всех variants (см. Template Structure Spec v1);
- (опционально) проверка ожидаемых размеров/маски, если включена.

> Детальный контракт подстановки пользовательского контента описывается отдельным документом, если требуется.

### Stage G — Persist
G1. Если все стадии A–F успешны, outputs (раздел 3) сохраняются атомарно.
G2. При любой ошибке:
- MUST не оставлять частично сохранённого результата.

---

## 5. Error Taxonomy (Normative)

Importer MUST классифицировать ошибки минимум в категории:

- TEMPLATE_INVALID — нарушена структура template.
- TEMPLATE_PROFILE_UNSUPPORTED — нарушен fixed profile v1 (canvas/fps) или canvas не согласован между сценами.
- ANIMATION_MISSING — отсутствует Lottie-файл.
- LOTTIE_UNSUPPORTED — запрещённая/неподдержанная фича.
- RESOURCE_MISSING — отсутствует бинарный ресурс.
- RESOURCE_INVALID — неверный формат/цвет/alpha.
- COMPILE_FAILED — ошибка при компиляции в SceneIR.
- BINDING_INVALID — неверная привязка blockId↔animationId.

Категории нужны для диагностики, логов и QA.

---

## 6. Determinism Requirements (Normative)

Importer MUST обеспечить:
- одинаковое округление/преобразования чисел при конвертации Lottie → SceneIR;
- отсутствие зависимости результата от устройства;
- стабильные генераторы id (если используются);
- стабильный порядок обхода структур.

---

## 7. Non-goals (Explicit)

Данный документ НЕ описывает:
- UX редактора,
- рендер-пайплайн и шейдеры,
- формат хранения outputs,
- сетевую доставку/кэш,
- оптимизации производительности (кроме требований детерминизма).

---

## Final Definition

Template Import & Compile Spec v1 фиксирует **единственный корректный процесс** превращения Template Package (Template JSON + Lottie + ресурсы) в нативную модель и SceneIR, гарантируя детерминизм, совместимость и отсутствие silent fallback.

END OF SPECIFICATION
