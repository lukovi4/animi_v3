# Export & Encoding Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ фиксирует **релизный контракт экспорта**: какой файл получает пользователь, какие параметры экспорта стабильны, какие решения допускаются как реализационные детали.

Документ **не дублирует**:
- Core Spec (внутренний рендер в linear, Rec.709, покадровый детерминизм),
- Audio & Music Handling Spec (источники и микс),
- User Content Handling Spec (контент и трансформы),
- Project & Persistence Spec (хранение проекта).

---

## 0. Principles (Normative)

1. Export формирует **один финальный видеофайл** для галереи/шаринга.
2. Export всегда выполняется **для всего проекта целиком**.
3. Export использует **тот же frame-based рендер**, что и preview.
4. Результат export является детерминированным до уровня кодека: различия допускаются только из-за компрессии/кодирования.

---

## 1. Output File

### 1.1 Container
- Export MUST записывать файл в контейнер **MP4**.

### 1.2 Video Codec
- Export MUST использовать **H.264**.

### 1.3 Audio Track Presence
- Если в проекте присутствует любой звук (music/SFX/VO или audio из mediaBlock video), экспорт MUST содержать **один stereo audio track** (сведённый микс).
- Если в проекте звука нет, экспорт MUST быть **без аудиотрека**.

---

## 2. Resolution & Orientation

### 2.1 Resolution
- Разрешение экспортируемого видео MUST быть равно canvas size Template/Project.

### 2.2 Orientation
- Экспортируемое видео MUST быть записано в "upright" ориентации (без reliance на rotation metadata).

### 2.3 Future Extension (Non-v1)
- Альтернативные размеры и форматы могут появиться в будущем как часть импортируемых template/json и/или пользовательских настроек.

---

## 3. FPS & Frame Semantics

### 3.1 FPS
- FPS экспорта MUST быть равен fps Template/Project.

### 3.2 Frame Count & Timing
- Экспорт MUST содержать ровно `frameCount` кадров проекта.
- Frame time семантика соответствует Core Spec (outputFrameTime = (F + 0.5)/fps).

### 3.3 Future Extension (Non-v1)
- Пользовательские опции fps (24/25/30/60) могут быть добавлены в будущих версиях.

---

## 4. Color Pipeline (Normative)

### 4.1 Canonical Color Space
- Внутренний рендер выполняется в **linear RGBA (premultiplied)**.
- Перед кодированием MUST выполняться каноническая конвертация:
  - linear → sRGB → YUV
- Output color space MUST быть **Rec.709 (SDR)**.

> Детали математики и идентичность preview/export по цвету задаются Core Spec.

### 4.2 MP4 Color Metadata (Normative)

MP4 файл MUST выставлять метаданные цвета:
- primaries = Rec.709
- transfer  = Rec.709
- matrix    = Rec.709
- range     = video-range (SDR)

### 4.3 Non-goals
- HDR (Rec.2020 / PQ / HLG) **out of scope** для v1.

---

## 5. Quality Profile

- В v1 используется **один профиль качества**.
- Конкретные параметры профиля (битрейт, GOP, CABAC, level) являются реализационной деталью при условии:
  - стабильного качества,
  - совместимости воспроизведения на целевых устройствах.

---

## 6. Audio Encoding & Clipping Policy

### 6.1 Audio Encoding
- Экспортируемый аудио-поток MUST быть стерео и соответствовать результату микса из Audio & Music Handling Spec v1.
- Audio codec MUST быть **AAC-LC**.
- Sample rate MUST быть **48 kHz**.

### 6.2 Clipping
- Экспорт MUST NOT блокироваться из-за клиппинга.
- Клиппинг считается следствием пользовательских настроек gain/количества источников.

(Автоматический limiter/normalization — future extension.)

---

## 7. Preview vs Export Equivalence

- Тайминг и композиция кадров MUST быть идентичны в preview и export.
- Допускаются только "очень минимальные" расхождения, вызванные:
  - компрессией кодека,
  - ресемплингом/кодированием аудио.

---

## 8. Failure Policy

### 8.1 Export Failure
- При невозможности экспорта (ошибка кодирования, нехватка памяти и т.п.) экспорт MUST завершаться **hard fail** с сообщением пользователю.

### 8.2 Interrupted Export
- Если экспорт прерван (background/kill), выходной файл MUST считаться невалидным и MUST быть удалён.

---

## 9. Execution Model

- Экспорт блокирует UI.
- Экспорт MUST поддерживать отмену пользователем.

---

## 10. Out of Scope v1

В v1 НЕ поддерживается:
- batch export,
- export отдельных сцен,
- export image sequence,
- alpha video.

---

## Final Definition

Export & Encoding Spec v1 определяет канонический контракт: MP4/H.264, canvas-sized SDR Rec.709 результат, fps=template, один профиль качества, одна стерео дорожка при наличии звука, строгая политика фейлов и минимально допустимые расхождения preview/export.

END OF SPECIFICATION

