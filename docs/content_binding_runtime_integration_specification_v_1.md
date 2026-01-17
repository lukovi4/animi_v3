# Content Binding & Runtime Integration Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ описывает, **как пользовательский контент из Project применяется к Template и SceneIR** на этапе preview и export.

Документ закрывает стык:
**Project → Template → SceneIR → Renderer → Preview / Export**.

Документ **не дублирует**:
- Core Spec (детерминизм, координаты, рендер),
- Template Structure Spec (описание MediaBlock и slots),
- SceneIR Spec (граф и анимации),
- User Content Handling Spec (добавление контента),
- Audio & Music Handling Spec (аудио).

---

## 0. Principles (Normative)

1. Content Binding выполняется **на этапе runtime** (preview и export).
2. Template и SceneIR **не содержат пользовательского контента**.
3. Project является **единственным источником** пользовательских данных (bindings, transforms, audio, overlays).
4. Preview и Export MUST использовать **идентичную модель binding**.
5. MediaBlock определяет **геометрию и форму слота** в рамках конкретной сцены, а animation variant — только его анимацию.

---

## 1. MediaBlock Binding Model

### 1.1 Single Content Input

- Каждый MediaBlock имеет **ровно один пользовательский input** (photo / video / color).
- Внутри MediaBlock MAY существовать дополнительные декоративные элементы (`decor`), определённые в Template/animation JSON.
- `decor`:
  - не является пользовательским контентом,
  - не изменяется пользователем,
  - не участвует в Content Binding.

---

## 2. Block Identity Across Animation Variants

### 2.1 Stable Slot Identity (Normative)

- `blockId` определяет **один и тот же логический слот** во всех animation variants **конкретной сцены** данного Template.
- Animation variants MAY изменять:
  - тайминг появления,
  - позицию,
  - масштаб,
  - прозрачность,
  - трансформации блока целиком.

- Animation variants MUST NOT:
  - изменять форму MediaBlock,
  - добавлять или убирать маски слота,
  - менять семантику `blockId`.

### 2.2 Validation Rule

- Каждая animation configuration **конкретной сцены** MUST содержать все `blockId`, определённые в этой сцене (см. Template Structure Spec v1).
- Отсутствие `blockId` сцены в её variant является **контентной ошибкой** и MUST приводить к hard error на этапе импорта шаблона.

---

## 3. ContentTransform Semantics

### 3.1 Slot-space Application (Normative)

`ContentTransform` применяется **внутри MediaBlock**, в его локальном slot-space.

Точная математика (units, base fit, порядок операций) зафиксирована в **ContentTransform Math Spec v1**.

Последовательность операций:

```
User Asset (image / video / color)
 → ContentTransform (zoom / rotate / offset)
 → MediaBlock mask / shape (clip)
 → Animation transform (variant)
 → Canvas Space
```

- ContentTransform применяется **до** анимации появления.
- Анимация работает с уже сформированным MediaBlock как с единым объектом.

### 3.2 Anchor

- Anchor для ContentTransform фиксирован и расположен **в центре MediaBlock**.
- Пользователь не может изменять anchor.

### 3.3 Static Transform

- ContentTransform является **статическим**.
- Анимация ContentTransform (keyframes) **запрещена** в v1.

---

## 4. Masking & Empty Areas

### 4.1 Mask Visibility

- Пользователь в редакторе всегда видит **финальную форму MediaBlock** (круг, прямоугольник, путь).
- Маска применяется **после ContentTransform**.

### 4.2 Empty Areas

- Пользователь MAY уменьшить контент меньше размеров MediaBlock.
- В этом случае:
  - пустые области являются **прозрачными**,
  - либо заливаются цветом, если тип MediaBlock = `color`.

---

## 5. Video Frame Binding

### 5.1 Frame Selection

- Для output frame `F` проекта используется глобальный **кадровый индекс** (таймлайн в кадрах, см. Core Spec v1).
- Выбор video frame учитывает:
  - fps проекта,
  - `trimInFrames` видео (если задан),
  - длительность видео.

### 5.2 End-of-Video Rule

- Если video короче сцены:
  - последний кадр видео **замораживается** (freeze last frame),
  - ContentTransform продолжает применяться к этому кадру.

---

## 6. Error & Fallback Policy

### 6.1 Missing User Asset (Normative Clarification)

В отличие от template ресурсов:

- отсутствие или повреждение **template ресурсов** → hard error (см. Core Spec),
- отсутствие или повреждение **user asset** трактуется как **empty content**.

Поведение:
- MediaBlock считается пустым,
- рендер продолжается,
- визуально отображается пустой слот (прозрачный или color).

### 6.2 Invalid ContentTransform

- Если ContentTransform содержит NaN / infinite значения:
  - трансформация MUST быть сброшена в identity,
  - SHOULD быть зафиксировано диагностическое событие (лог).

---

## 7. Performance & Caching

- Реализация MAY использовать кэширование результатов Content Binding.
- Наличие или отсутствие кэша **не должно влиять** на визуальный результат.
- Кэш является **реализационной деталью**, не частью спецификации.

---

## 8. Preview vs Export

- Content Binding MUST быть визуально идентичен в preview и export.
- Допускаются только микроскопические расхождения (subpixel), не заметные при нормальном просмотре.

---

## 9. Out of Scope

Данный документ намеренно не описывает:
- UI жесты,
- редакторские interaction-механики,
- внутренние оптимизации рендера.

---

## Final Definition

Content Binding & Runtime Integration Spec v1 фиксирует каноническую модель подстановки пользовательского контента: где и когда выполняется binding, как применяется ContentTransform, как слоты ведут себя при анимации, и как система реагирует на крайние случаи.

END OF SPECIFICATION
