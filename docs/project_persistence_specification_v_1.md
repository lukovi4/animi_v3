# Project & Persistence Specification

## FINAL CANONICAL SPECIFICATION v1.0

Этот документ определяет **релизную модель Project**, правила сохранения/восстановления и хранение пользовательских ассетов в sandbox.

Документ **не дублирует**:
- Template Structure Spec v1 (структура template),
- User Content Handling Spec v1 (поведение добавления/трансформаций контента),
- Audio & Music Handling Spec v1 (аудио-модель),
- Core/SceneIR/Lottie Import (рендер и импорт анимаций).

---

## 0. Principles (Normative)

1. **Project** — это выбранный пользователем Template + пользовательские данные (контент, трансформы, аудио, оверлеи, изменения сцен).
2. Project хранится **локально на устройстве** в sandbox приложения.
3. iCloud Sync **out of scope** для v1.
4. Сохранение Project MUST быть **атомарным**.
5. После сохранения пользователь должен открыть Project и увидеть **идентичное состояние**.
6. В v1 все сцены Project MUST иметь одинаковый canvas/fps: **1080×1920 @ 30fps**.

---

## 1. Definitions

- **Template** — исходный шаблон из набора приложения.
- **Project** — сохранённая кастомизация Template пользователем.
- **Asset** — файл фото/видео/аудио, скопированный в sandbox.
- **Binding** — привязка Asset к конкретному `blockId` mediaBlock + настройки (ContentTransform, trim).

---

## 2. Project Identity & Versioning

### 2.1 Identifiers
- Каждый Project MUST иметь `projectId` (UUID).

### 2.2 Schema Version
- Project MUST иметь `projectSchemaVersion`.
- Изменения формата Project допускаются только через увеличение `projectSchemaVersion`.

### 2.3 Template Reference
- Project MUST хранить:
  - `templateId`.
- В v1 Template-контент считается неизменяемым (нет обновлений со временем), поэтому:
  - `templateContentVersion` MAY отсутствовать или фиксироваться как `1`.
- Project MAY содержать сцены из каталога (см. `projectScenes[]`), поэтому каждая сцена хранит ссылку на источник (`sourceTemplateId` + `sourceSceneId`).

---

## 3. Storage Layout (Normative)

Project хранится как директория:

```
Projects/
  <projectId>/
    project.json
    assets/
      <assetId>.<ext>
      ...
```

- `project.json` MUST быть единственным сериализованным источником состояния проекта.
- Файлы в `assets/` — это физические копии пользовательских ресурсов.

---

## 4. Asset Acquisition & Storage

### 4.1 Copy Rule
- При добавлении пользователем фото/видео/аудио файл MUST быть скопирован в `assets/`.
- Дальнейшая работа MUST использовать только копию.

### 4.2 Orientation Normalization (Images)

Чтобы избежать неоднозначностей EXIF ориентации:
- При импорте image система MAY нормализовать ориентацию в пиксельные данные ("upright"), т.е. записать копию так, чтобы она отображалась корректно без учёта EXIF orientation.
- Нормализация ориентации **не выполняет crop** и **не изменяет пользовательское кадрирование**.
- Любые zoom/rotate/offset пользователя сохраняются в Project как `ContentTransform` и применяются при открытии проекта.

> Нормализация ориентации — это техническая стабилизация исходника, а не редактирование.

### 4.3 Dedupe Policy
- Если доступен стабильный `sourceId` (например, идентификатор объекта в Photo Library), система MAY переиспользовать уже скопированный asset вместо создания новой копии.
- Если `sourceId` недоступен, система создаёт новую копию (fallback).

### 4.4 Live Photo Policy
- Live Photo в v1 трактуется как **image** (используется фото-компонента).

---

## 5. Project Data Model (Normative)

`project.json` MUST включать минимум:

### 5.1 Header
- `projectId`
- `projectSchemaVersion`
- `createdAt`, `updatedAt` (MAY)
- `templateId`

### 5.2 Scene Graph / Timeline (Normative)

Project MUST хранить явный список сцен проекта `projectScenes[]` (1..N) в порядке их проигрывания на таймлайне.

Каждый элемент `projectScenes[]` MUST быть либо:
- добавленным из каталога сцен приложения (пустой экземпляр без пользовательского контента), либо
- дубликатом существующей сцены проекта (deep-copy со всем контентом/настройками).

Минимальная структура элемента:
- `projectSceneId` (UUID)
- `sourceTemplateId`
- `sourceSceneId`
- `durationFrames`
- `selectedAnimationConfigurationId`
- `mediaBlockBindings[]` (bindings этой сцены, см. 5.3)

Операции (Normative):
- **Add Scene from Catalog**: создать новый `projectScenes[]` элемент со ссылкой на (`sourceTemplateId`, `sourceSceneId`) и пустыми `mediaBlockBindings`.
- **Duplicate Current Scene**: создать новый `projectScenes[]` элемент как deep-copy текущей сцены (включая bindings, transforms, выбранный variant).

### 5.3 MediaBlock Bindings (Normative)

Bindings хранятся **внутри каждой сцены проекта** (в `projectScenes[].mediaBlockBindings[]`) и индексируются по `blockId`.

Каждый binding MUST включать:
- `blockId`
- `assetId` (или null, если слот пуст)
- `contentType`
- `contentTransform` (zoom/rotate/offset)
- `videoTrim` (если применимо)

**Rule (Normative):** при смене варианта анимации внутри сцены bindings MUST сохраняться по `blockId`.

Если `projectScene` ссылается на scene, в которой отсутствует `blockId` из binding, такой binding MUST быть проигнорирован (пустой слот) и SHOULD логироваться как диагностическое событие.

### 5.4 Animation Configuration (Normative)

Project MUST хранить выбранную конфигурацию анимации **для каждой сцены**:
- `projectScenes[].selectedAnimationConfigurationId`.

### 5.5 Overlays (Normative)

Project MUST хранить overlays как список items (см. Overlay Spec v1).

Тайминг overlays MUST храниться **в кадрах**:
- `startFrame`, `endFrame`

Остальные параметры:
- тип (text/image/video/gif/shape/lottie),
- `zIndex`,
- transform (pos/scale/rot/opacity),
- текст и стили (для text overlays).

### 5.6 Audio Tracks (Normative)

Project MUST хранить глобальные аудио-сегменты (music/SFX/voice-over) согласно Audio & Music Handling Spec v1.

Тайминг MUST храниться **в кадрах**:
- `startFrame`, `endFrame`
- `trimInFrames`, `trimOutFrames` (если применимо)

Параметры:
- `assetId`
- `gain`, `muted`

---

## 6. Save Semantics

### 6.1 Save vs Render
- **Render** экспортирует видео в галерею.
- Результат render **не обязан** храниться внутри проекта.
- Project хранит состояние (настройки + assets), чтобы его можно было открыть и продолжить редактирование.

### 6.2 Save Modes
Система MUST поддерживать:
- **Overwrite Save**: сохранить в тот же `projectId` (перезапись проекта).
- **Save As New**: создать новый `projectId`, скопировать состояние, сохранить как новый проект.

Overwrite является рекомендуемым способом для "пересохранить".

---

## 7. Atomic Persistence (Normative)

При сохранении Project MUST применяться атомарная схема:

1. Записать новый `project.json` во временный файл `project.json.tmp`.
2. fsync/flush (реализационная деталь).
3. Атомарно заменить `project.json` на `project.json.tmp`.

Цель: при сбое/краше файл `project.json` остаётся либо старым, либо полностью новым, но не повреждённым.

---

## 8. Unsaved Draft & Crash Recovery

### 8.1 Draft Policy
- Система MUST хранить **только один** unsaved draft.

### 8.2 Storage
- Draft сохраняется в temp storage (в пределах sandbox).

### 8.3 Cleanup
- Draft MUST быть очищен:
  - при успешном сохранении проекта,
  - либо при явном закрытии без сохранения (по продуктовой логике),
  - либо по внутренним правилам (например, при нехватке места) — реализационная деталь.

### 8.4 Auto-recovery
- После крэша приложение MUST попытаться восстановить последний draft.

---

## 9. Deletion

При удалении проекта:
- директория проекта MUST быть удалена вместе с `assets/`.

При overwrite-save:
- старое состояние заменяется атомарно, без создания нового projectId.

---

## 10. Backward Compatibility

- После обновления приложения старые проекты MUST открываться.
- Миграции выполняются по `projectSchemaVersion`.

---

## Final Definition

Project & Persistence Spec v1 задаёт каноническую модель хранения проектов и ассетов: локальная структура данных, правила сохранения/перезаписи, привязки контента по blockId, аудио на глобальном таймлайне, overlays и восстановление после крэша.

END OF SPECIFICATION