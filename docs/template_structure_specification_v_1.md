# Template Structure Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ описывает **структуру Template-файла** — верхнеуровневого продуктового контракта, используемого для загрузки шаблонов в приложение.

Template-файл:
- используется **один раз** при импорте шаблона в приложение;
- **не участвует в runtime**;
- компилируется в нативные структуры (Template / Scene / MediaBlocks / SceneIR);
- является **единственным источником правды** для:
  - структуры шаблона,
  - слотов пользовательского контента,
  - вариантов анимаций,
  - поведения редактора.

---

## 0. Governance (Normative)

- Template Spec v1 является **релизной и стабильной**.
- Изменения в структуре Template-файла допускаются только:
  - через минорные расширения (новые опциональные поля),
  - без ломки существующих шаблонов.
- Template Spec описывает **продуктовый уровень**, а не рендер.
- Все рендер-детали вынесены в SceneIR и Lottie Import Spec.

Silent fallback запрещён для ошибок Template Package (структура template.json, resources, animation data).
Fallback-поведение для user content (empty slot / skip overlay / mute audio) задаётся Core Spec v1 и не относится к Template Package.

---

## 1. High-Level Model

Template состоит из:

- метаданных шаблона;
- описания канваса (общего для всех сцен);
- списка сцен `scenes[]` (1..N), где каждая сцена содержит:
  - длительность,
  - background,
  - mediaBlocks,
  - animationConfigurations,
  - selectedAnimationConfiguration,
  - resources (анимации сцены),
  - UI-метаданные сцены;
- UI-метаданных Template.

Схема:

Template
 ├─ canvas
 ├─ scenes[]
 │   ├─ sceneId
 │   ├─ durationFrames
 │   ├─ background
 │   ├─ mediaBlocks[]
 │   ├─ animationConfigurations[]
 │   ├─ selectedAnimationConfiguration
 │   ├─ resources
 │   └─ ui
 └─ ui

---

## 2. Root Template Object

```json
{
  "schemaVersion": "1.0",
  "templateId": "string",
  "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "scenes": [
    {
      "sceneId": "string",
      "durationFrames": 300,
      "background": { ... },
      "mediaBlocks": [ ... ],
      "animationConfigurations": [ ... ],
      "selectedAnimationConfiguration": "string",
      "resources": { ... },
      "ui": { ... }
    }
  ],
  "ui": { ... }
}
```

### 2.1 schemaVersion
- Версия структуры Template-файла.
- Importer MUST поддерживать `1.0`.

---

## 3. Canvas (Root)

```json
"canvas": {
  "width": 1080,
  "height": 1920,
  "fps": 30
}
```

- Canvas описывает общий канвас и fps для всех сцен Template.
- В v1 значения фиксированы: **1080×1920 @ 30fps** (см. Core Spec v1).

---

## 4. Background Block

```json
"background": {
  "id": "bg",
  "z": 0,
  "default": {
    "type": "color|photo|video",
    "color": [1,1,1,1]
  },
  "content": {
    "allowed": ["photo","video","color"],
    "fit": "cover|contain"
  },
  "audio": { "enabled": false },
  "ui": {
    "editMode": "freezeAtFrame",
    "editFrame": 0
  }
}
```

- Background — это **специальный media-блок**, всегда существующий.
- Может принимать пользовательский контент.

### Background Audio (Normative)

- В v1 `background.audio.enabled` MUST быть `false`.
- Runtime MUST игнорировать audio background (фон **никогда** не является источником звука в v1).
- Поле сохранено для future extension без изменения схемы.

---

## 5. MediaBlock (Content Slot)

MediaBlock — это **слот**, в который пользователь подставляет свой контент.

```json
{
  "id": "m1",
  "z": 10,
  "opacity": 1,
  "transform": {
    "pos": [0,0],
    "scale": [1,1],
    "rotDeg": 0,
    "anchor": [0.5,0.5]
  },
  "slotRect": { "x":90, "y":510, "w":900, "h":900 },
  "mask": { "type":"circle|rect|path", "invert":false },
  "cornerRadius": 0,
  "content": {
    "allowed": ["photo","video","color"],
    "fit": "cover|contain"
  },
  "audio": { "enabled": true },
  "ui": {
    "editMode": "freezeAtFrame",
    "editFrame": 30
  }
}
```

### Normative Rules
- `id` MUST be unique.
- `id` используется как `blockId` в `animationConfigurations` данной сцены.
- `slotRect` задаётся в **Canvas Space**.
- `mask` определяет форму слота (визуальный контракт).
- MediaBlock **не содержит информации об анимации**.

---

## 6. Animation Configurations (Variants)

Animation Configuration — это **вариант анимационного оформления сцены**.

```json
{
  "id": "variant-0",
  "label": "Default",
  "blocks": [
    { "blockId": "m1", "animationId": "media-2-3-0-p1" },
    { "blockId": "m2", "animationId": "media-2-3-0-p2" }
  ]
}
```

### Normative Rules
- Каждая конфигурация MUST содержать записи **для всех mediaBlocks данной сцены**.
- Связь осуществляется по `blockId`.
- Порядок массива `blocks` не имеет значения.
- Background не входит в `animationConfigurations` v1 и не анимируется через variants (future extension).

---

## 7. Selected Configuration

```json
"selectedAnimationConfiguration": "variant-0"
```

- Определяет конфигурацию, выбранную по умолчанию.

---

## 8. Resources

`resources` являются **локальными для конкретной сцены** и находятся внутри объекта `scenes[]`.

```json
{
  "sceneId": "s1",
  "resources": {
    "animations": {
      "media-2-3-0-p1": "media-2-3-0-p1.json",
      "media-2-3-0-p2": "media-2-3-0-p2.json"
    }
  }
}
```

### 8.1 Animation Locality Rule (Normative)

- Все animation resources, перечисленные в `resources.animations` конкретной сцены, являются **локальными для данной сцены и текущего Template**.
- Animation resource:
  - MUST использоваться **только внутри этого Template**;
  - MUST применяться **только к тем mediaBlocks**, для которых она указана в `animationConfigurations`;
  - MUST NOT использоваться в других Template.
- `animationId` трактуется как **локальный идентификатор**, область видимости которого ограничена текущим Template (и используется внутри сцены через `resources.animations`).
- Переиспользование одного и того же animation JSON между разными Template **запрещено**.

Данное правило является продуктовым ограничением и частью канонической модели Template.

---

## 9. UI Metadata

```json
"ui": {
  "editorHints": {}
}
```

- UI-данные **не влияют на рендер**.
- Используются исключительно редактором.

---

## 10. Validation Rules (Importer MUST)

Importer обязан отклонить Template, если:
- отсутствует обязательное поле;
- `blockId` в конфигурации не существует среди `mediaBlocks` данной сцены;
- `animationId` отсутствует в `resources.animations` данной сцены;
- отсутствует выбранная конфигурация;
- размеры или mask анимации несовместимы со slotRect (если проверка включена);
- используется неподдерживаемая версия schemaVersion.

---

## 11. Extensibility

- Новые поля добавляются как **опциональные**.
- Новые типы блоков могут быть добавлены без изменения существующих.
- Логика расширения Template Spec **не влияет** на SceneIR Spec.

---

## Final Definition

Template Structure Spec v1 определяет:
- **что** пользователь может редактировать,
- **где** он может подставлять контент,
- **какие варианты анимаций** доступны,
- **как** шаблон загружается в приложение.

Это стабильный продуктовый контракт, поверх которого строится редактор и библиотека шаблонов.

END OF SPECIFICATION
