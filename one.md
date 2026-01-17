# Template Video Engine

## FINAL CANONICAL SPECIFICATION v1.0

Документ описывает:

* архитектуру движка,
* контракт с Lottie JSON,
* модель SceneIR,
* тайминг сцен, переходов и оверлеев,
* правила поведения preview и export,
* обработку пользовательского видео и GIF,
* правила детерминизма (поведенческого),
* рендер, экспорт и тестирование,
* систему координат.

---

## 0. Specification Governance (Normative)

Данный документ является **единственным источником правды** для Template Video Engine.

### 0.1 Rule of Observability

Любое решение, которое может повлиять на:
- бинарный результат любого кадра,
- тайминг (frame index, длительность, overlap),
- совместимость шаблонов между версиями,

**MUST быть зафиксировано в спецификации до реализации.**

Если решение влияет только на:
- производительность,
- потребление памяти,
- внутреннюю структуру модулей,

и не меняет наблюдаемый результат — оно может быть реализационной деталью.

Нарушение этого правила приводит к потере статуса "single source of truth".

---

### 0.3 Implementation Freedom

Реализация свободна в:
- оптимизациях (кэширование, батчинг),
- выборе внутренних алгоритмов,
- архитектуре модулей,

**при условии строгого соблюдения спецификации.**

---


## 1. Архитектурные инварианты

1. Lottie JSON **никогда не используется в runtime**.
2. SceneIR — **единственный исполняемый формат**.
3. Preview и Export используют **один и тот же рендер-пайплайн**.
4. Рендер **строго покадровый и детерминированный**.
5. SceneIR версионируется и обратно совместим.
6. Importer обязан reject неподдержанные Lottie-фичи.
7. Результат рендера не зависит от устройства или GPU, за исключением случаев, явно оговорённых в спецификации (см. раздел Text Rendering).

## 1.1 v1 Fixed Project Profile (Normative)

В v1 движок поддерживает **только один** профиль проекта/шаблонов:

- Canvas: **1080×1920**
- FPS: **30**

Любые шаблоны/сцены с другими значениями `width/height/fps` **MUST быть отклонены** на этапе импорта/валидации (контентная ошибка).

## 2. Детерминизм (Normative)

### 2.1 Floating Point Policy

- Все вычисления выполняются в **float32**.
- Использование float16 запрещено.
- Fast-math оптимизации отключены.
- Metal shaders используют фиксированную precision.

### 2.2 Color & Alpha Policy

- Внутреннее композирование — **linear color space**.
- Все текстуры — **premultiplied alpha**.
- Входные ресурсы:
  - sRGB → linear decode.
- Выход:
  - linear → sRGB encode.
- Output color space: **Rec.709**.

### 2.3 Resampling

- Scale / downscale: **bilinear**.
- Один и тот же shader для preview и export.

### 2.4 Text Shaping

- Текст является единственным исключением из правила строгого визуального детерминизма и подчиняется модели визуальной стабильности (см. раздел 14).
- Shaping engine в v1 фиксирован и реализуется системным текстовым стеком iOS (CoreText / Core Animation).
- Используются только bundled и версионированные шрифты.
- Реализация MUST соблюдать обязательные ограничения и политику тестирования текста, описанные в разделе 14.

---

## 3. Роль Lottie JSON

Lottie JSON используется **только** как входной декларативный формат шаблона.

Pipeline: After Effects → Lottie JSON → Importer → SceneIR → Metal Renderer → Preview / Export

После компиляции Lottie не участвует в runtime.

---

## 4. Ограничения Lottie (v1)

### 4.1 Поддерживаемые слои

- Image (`ty:2`)
- Shape fill-only (`ty:4`)
- Precomp (`ty:0`)
- Null / Group (`ty:3`)

### 4.2 Shape primitives

- Path (вкл. morphing)
- Rectangle
- Fill (color + opacity)

Запрещено:

- Text layers
- Effects
- Expressions
- Stroke / Gradient
- Trim paths / Repeater
- Time remapping
- 3D layers

Любое использование запрещённого = hard error.

---

## 5. Template & Scene Model

### 5.1 Template

```
Template
- templateId
- canvas { width, height, fps }           // v1 fixed profile, see Core Spec constraints
- scenes[]                                // 1..N
- metadata
```

### 5.2 Scene

```
Scene
- canvas { width, height, fps, duration }
- sceneIR
- mediaBlocks
```

**Инвариант:** каждая сцена обязана иметь MediaBlock `Background` внизу renderOrder.

---

## 6. MediaBlock

```
MediaBlock
- id
- type: photo | video | both | color
- fit
- editableRegion
- renderBindings
```

### Семантика пустого MediaBlock

Пустой MediaBlock трактуется как **прозрачная текстура валидного размера**.

Он:

- участвует в масках, маттах и blend цепочках,
- не влияет на тайминги,
- не добавляет визуального контента.

---

## 7. SceneIR Format

### 7.1 Container

```
SceneIR
- version
- canvas { width, height, fps, frameCount }
- nodes
- renderOrder
- resources
```

### 7.2 Versioning Rules

- Runtime обязан читать SceneIR версии N и N-1.
- Importer всегда пишет latest version.
- Unknown fields игнорируются.
- Unknown node types → runtime error.

---

## 8. Node Graph Semantics

SceneIR — дерево трансформов + линейный renderOrder.

### GroupNode (Normative Clarification)

GroupNode (`ty:3`) является transform container и **render boundary**.

* GroupNode сам не рендерится.
* Все дочерние renderable-ноды GroupNode **MUST** рендериться последовательно.
* Перемешивание (interleaving) дочерних нод GroupNode с нодами вне группы **ЗАПРЕЩЕНО**.

> RenderOrder не может нарушать иерархию GroupNode. Все дочерние ноды GroupNode обязаны рендериться подряд.

---

## 9. Animation Tracks

### 9.1 Типы треков

- Float
- Vec2
- Vec3
- Color (linear)
- Path
- Bool / Enum

### 9.2 Keyframes

```
Keyframe
- frame
- value
- Bezier easing
```

### 9.3 Interpolation Rules

- Linear interpolation по умолчанию.
- Bezier easing: clamp [0,1].
- Hold keyframe удерживает значение.
- До первого / после последнего keyframe — крайние значения.

### 9.4 Path Morphing

- Совпадение количества точек.
- Стабильный порядок точек.
- Closed/open флаг сохраняется.

---

## 10. Masks & Mattes

### Processing Order (Normative)

На каждом renderOrder шаге применяется строго следующий порядок:

1. Transform
2. Opacity
3. MaskStack
4. Matte
5. Blend

### Semantic Rules

* Mask определяет геометрию слоя (где слой существует).
* Matte управляет прозрачностью **уже замаскированного** результата.

> Маски применяются первыми и определяют форму слоя; затем применяется matte, управляющий прозрачностью уже замаскированного результата.

---

### 10.1 Mask Ops

- add: alpha = clamp(a + b)
- subtract: alpha = a × (1 − b)
- intersect: alpha = min(a, b)

Ops применяются строго по порядку объявления.

Fill rule: even-odd. AA: coverage-based.

### 10.2 Track Matte

- alpha: out = base × matte
- inverted: out = base × (1 − matte)

---

## 11. Scene Transitions

Scene Transition — нативный механизм соединения двух сцен.

* Scene Transition **НЕ является частью Lottie-анимации**.
* Transition всегда накладывается **на входящую сцену (Scene B)** поверх исходящей сцены (Scene A).

### Frame Semantics (Normative)

Пусть:
- TA — frameCount сцены A,
- TB — frameCount сцены B,
- TT — frameCount перехода.

Ограничение:
- TT ≤ min(TA, TB)
- Нарушение данного ограничения приводит к hard error.

Глобальный таймлайн сцен:
- startFrameA — начало сцены A
- endFrameA = startFrameA + TA
- startFrameB = endFrameA − TT
- endFrameB = startFrameB + TB

Переход активен на интервале:
[startFrameB, startFrameB + TT)

В интервале перехода рендер сцены A и сцены B комбинируется согласно логике перехода.

Если Scene Transition отсутствует (TT = 0):
- Scene A перестаёт рендериться на кадре endFrameA − 1.
- Scene B начинает рендериться на кадре endFrameA.

---

## 12. Global Timeline

```
Project
- template
- sceneTimeline
- overlayTimeline
```

- Все таймлайны измеряются в **кадрах** (frame index).
- Длительность проекта = `endFrame` последней сцены.
- Overlays не могут выходить за пределы проекта.

---

## 13. Overlays

Overlays независимы от сцен и переходов и рендерятся **поверх всего**.

```
OverlayItem
- id
- type: text | image | video | gif
- startFrame
- endFrame
- tracks
- zIndex
```

### Timing (Normative)

- `startFrame` и `endFrame` являются **кадровыми индексами** и хранятся в `project.json` в кадрах.
- Overlay активен на кадре `F`, если выполняется:

  `startFrame ≤ F < endFrame`

- UI может отображать время в секундах, но при сохранении проекта значения MUST быть зафиксированы в кадрах.

---

## 14. Text Rendering (Normative)

14.1 Scope and Determinism Model

Текст в Template Video Engine подчиняется модели визуальной стабильности, а не абсолютному пиксельному детерминизму.

Для текстовых элементов:
	•	НЕ требуется побитовая или пиксель-перфект идентичность между устройствами или версиями iOS,
	•	ТРЕБУЕТСЯ визуально эквивалентный результат при нормальном просмотре.

Текстовое рендеринг является единственным исключением из правила строгого визуального детерминизма, применяемого ко всем остальным визуальным элементам движка.

⸻

14.2 Definition of Visual Stability

Под визуальной стабильностью понимается:
	•	отсутствие заметных расхождений в размере текста,
	•	отсутствие изменений в количестве строк при фиксированном layout,
	•	отсутствие сдвигов, заметных невооружённым глазом,
	•	идентичное поведение анимаций (opacity, position, scale, transform).

Допускаются микроскопические различия (≤ 1 px), вызванные:
	•	антиалиасингом,
	•	округлением,
	•	внутренними особенностями системного текстового стека.

Такие различия НЕ считаются нарушением спецификации.

⸻

14.3 Supported Implementation (v1)

В версии v1 текст MAY быть реализован с использованием системного текстового стека iOS, включая:
	•	Core Text,
	•	CATextLayer,
	•	Core Animation.

Выбор конкретного API является реализационной деталью при условии соблюдения всех нормативных требований данного раздела.

⸻

14.4 Mandatory Constraints

Для обеспечения визуальной стабильности реализация текста MUST:
	•	использовать только bundled и версионированные шрифты,
	•	применять фиксированный fallback-стек, полностью управляемый приложением,
	•	использовать фиксированный font size в координатах Canvas Space,
	•	запрещать Dynamic Type и любое системное масштабирование текста,
	•	фиксировать:
	•	lineBreakMode,
	•	text alignment,
	•	numberOfLines,
	•	явно управлять переносами строк либо полностью ограничивать их использование,
	•	использовать фиксированный contentsScale, идентичный для preview и export.

Использование системных настроек пользователя, влияющих на метрики текста, запрещено.

⸻

14.5 Coordinate System and Layout
	•	Геометрия текстового контейнера и его позиционирование выполняются строго в Canvas Space.
	•	Все transform-анимации текста подчиняются общей модели трансформаций SceneIR.
	•	Anchor текста задаётся в Local Space соответствующего текстового узла.

⸻

14.6 Preview vs Export Semantics
	•	Preview и Export MUST использовать одну и ту же реализацию текстового рендеринга.
	•	Различия, выходящие за пределы определения визуальной стабильности (см. 14.2), считаются ошибкой.

⸻

14.7 Testing Policy for Text

Текстовые элементы:
	•	исключаются из pixel-perfect golden tests,
	•	либо проверяются с использованием ослабленных визуальных метрик.

Наличие микроскопических расхождений, допустимых согласно 14.2, НЕ считается регрессией.

⸻

## 15. Video & GIF Sampling

### Output Frame Time (Normative)

Для любого output frame с индексом `F`:

```
outputFrameTime = (F + 0.5) / fpsProject
```

Каждый выходной кадр соответствует **середине своего временного интервала**.

---

### Sampling Determinism (Normative Clarification)

При подготовке CanonicalVideoAsset:

* Для каждого output frame **MUST** быть зафиксирован:

  * выбранный sampling mode (`optical flow`, `blended`, `nearest`),
  * параметры интерполяции (опорные кадры, веса и т.п.).

Эта таблица решений является частью CanonicalVideoAsset.

* Preview и Export **MUST** использовать одну и ту же таблицу sampling-решений.
* Решения **НЕ МОГУТ** зависеть от resolution, proxy/full представления или устройства.

---

### 15.1 Architectural Abstraction

Работа с пользовательским видео и GIF изолирована в отдельный модуль **VideoFrameProvider**.

VideoFrameProvider является единственной точкой взаимодействия движка с видео-ресурсами и используется **одинаково** для preview и export.

```
VideoFrameProvider
- requestFrame(globalFrameIndex) -> VideoFrame

VideoFrame
- pixelBuffer / texture
- actualPTS
```

Renderer и Timeline **не знают**, каким образом выбран кадр видео.

---

### 15.2 Sampling Policy (Normative)

Sampling policy определяет, каким образом CanonicalVideoAsset формирует таблицу sampling-решений.

SamplingMode:
- nearest
- blended
- opticalFlowAdaptive

Выбор sampling mode для каждого output frame **фиксируется при подготовке CanonicalVideoAsset** и сохраняется в таблице sampling-решений.

Данная таблица является канонической и используется **одинаково** для preview и export.


---

### 15.3 Implementation Constraints

- Декодирование выполняется **линейно**, без random seek на каждый кадр.
- Используется таблица PTS семплов.
- Чтение идёт монотонно вперёд.
- Внутренний cache (ring buffer) допускается.

---

### 15.4 Performance & Resolution

- Видео декодируется не выше canvas resolution.
- 4K источники downscale-ятся до размера сцены.

---

### 15.5 Future Extensions (Non-v1)

Следующие режимы могут быть добавлены **без изменения таймлайна, рендера и SceneIR**:

- blended: линейное смешивание соседних кадров
- opticalFlow: motion-compensated interpolation

Расширения ограничиваются реализацией VideoFrameProvider.

---



## 16. Render Order (Per Frame)

1. Render scenes + transition → base texture (linear RGBA, premultiplied)
2. Render all active overlays by zIndex → linear RGBA
3. Canonical color conversion: linear → sRGB → YUV (Rec.709)
   - Conversion выполняется **в одном и том же shader/path** для preview и export.

Preview и Export идентичны **до кодека**.

---

## 17. Export

- AVAssetWriter
- CVPixelBuffer (fixed YUV format, Rec.709)
- Color conversion path идентичен preview
- Codec не является частью детерминизма

---

## 18. Testing & CI

- Golden tests на ключевых шаблонах (кадры или короткие прогоны).
- Проверка поведенческих инвариантов: тайминг, start/end кадров, overlap, порядок слоёв.
- Для визуальных сравнений допускаются перцептуальные пороги; pixel-perfect совпадение не требуется.
- Использование фиксированного baseline device/GPU допускается, но не является нормативным требованием.

---

## 19. Extensibility

Новые фичи добавляются через:

- новые Node types
- новые Importer adapters
- новые Render passes

SceneIR serialization canonicalized:

- стабильный порядок полей
- стабильный порядок NodeId

Без поломки существующих шаблонов.

---

## 20. Final Definition

Template Video Engine — это **нативный детерминированный 2D video engine**.

- Lottie — язык описания шаблонов
- SceneIR — исполняемый формат
- Metal — единственный renderer
- Overlays — глобальный слой проекта

---

## X. Coordinate System Specification (Normative)

### Storage vs World Space (Normative Clarification)

* Геометрия узлов (paths, rects, image quads) хранится в **Local Space**.
* Anchor задаётся в **Local Space**.
* Canvas Space является **world space** сцены.
* Перед растеризацией вся геометрия **MUST** быть преобразована в Canvas Space через `M_world`.

---

Данный раздел является обязательным и определяет **единственную допустимую модель координат, трансформаций и пространств** в Template Video Engine.

Любое отклонение считается спецификационным нарушением.

---

### X.1 Coordinate Spaces

Движок использует строгое разделение координатных пространств. Их смешивание запрещено.

#### X.1.1 Local Space

Local Space — пространство узла.

- Координаты геометрии Shape / Image / Mask **до применения трансформов**.
- Anchor (A) всегда задаётся в Local Space.
- Все path-данные, rect, image quad координаты хранятся в Local Space.

---

#### X.1.2 Parent Space

Parent Space — результат применения локальной матрицы узла к Local Space.

- Используется только как промежуточное пространство.
- Явно не сериализуется.

---

#### X.1.3 Canvas Space (Scene Space)

Canvas Space — единое мировое пространство сцены.

- Canvas Space является world space сцены; SceneIR использует Canvas Space как итоговое пространство композиции.
- В Canvas Space выполняются:
  - renderOrder,
  - композиция,
  - маски и матты,
  - вычисление editableRegion,
  - overlay позиционирование.
- Все геометрические примитивы **MUST** быть приведены в Canvas Space перед растеризацией.

---

#### X.1.4 Viewport / Device Space

Viewport Space используется только для UI-отображения preview.

- Применяется scale + offset (letterbox / pillarbox).
- Не участвует в рендере.
- Не влияет на SceneIR, анимации или вычисления.

---

### X.2 Canvas Space Definition

Canvas Space имеет следующие фиксированные свойства:

- Origin: (0, 0) — левый верх канваса
- Оси:
  - X — вправо
  - Y — вниз
- Единицы измерения: пиксели канваса
- Размер канваса: width × height из Scene / SceneIR

Это определение является **единственным допустимым**.

---

### X.3 Pixel Center Convention

Для устранения субпиксельной неоднозначности используется фиксированная модель пикселей:

- Центр пикселя (x, y) находится в координатах (x + 0.5, y + 0.5) Canvas Space
- Целочисленные координаты соответствуют **границам пикселей**, а не центрам

Данная конвенция обязательна для:

- растеризации,
- coverage-based AA,
- масок и маттов,
- вычисления editableRegion.

---

### X.4 Node Transform Model

Каждый узел SceneIR имеет следующие параметры трансформации:

- Position P
- Rotation R
- Scale S
- Anchor A

#### X.4.1 Local Transform Matrix

Локальная матрица узла вычисляется **строго** в следующем порядке:

```
M_local = T(P) * R(θ) * S(sx, sy) * T(-A)
```

Где:

- A — anchor в Local Space
- θ — угол поворота
- T, R, S — стандартные 2D affine transforms

Изменение порядка **запрещено**.

---

#### X.4.2 Rotation Convention

- Угол поворота задаётся в радианах.
- Положительное направление вращения — **по часовой стрелке**.
- Система координат:
  - X вправо
  - Y вниз

Матрица поворота (column vectors):

```
R(θ) = [  cosθ   sinθ   0
         -sinθ   cosθ   0
           0       0    1 ]
```

---

#### X.4.3 Matrix Convention

- Векторы являются **column vectors**.
- Преобразование применяется как:

```
v' = M * v
```

- Если M = A * B, то **B применяется первым, затем A**.
- Композиция матриц выполняется строго в порядке, указанном в спецификации.

---

### X.5 World (Canvas) Transform

Мировая матрица узла вычисляется следующим образом:

```
M_world(node) = M_world(parent) * M_local(node)
```

Для корневого узла:

```
M_world(root) = Identity
```

Любая геометрия (path, image quad, mask) **MUST** быть преобразована в Canvas Space через M_world перед рендером, маскированием, matte и hit-testing.

---

### X.6 Masks & Mattes Coordinate Rules

#### X.6.1 Mask Space Binding

- Mask shape хранится в Local Space узла-носителя.
- Mask наследует **тот же M_world**, что и соответствующий base node.
- Маска всегда трансформируется вместе со слоем.

---

#### X.6.2 Fill Rule

- Fill rule: even-odd.
- Fill rule применяется в Local Space пути.
- После этого путь трансформируется в Canvas Space.
- Rasterization выполняется в Canvas Space.

---

#### X.6.3 Negative Scale & Reflections

- Negative scale допускается.
- Orientation / winding **не используется** для определения fill.
- Поведение при отрицательном масштабе детерминировано и идентично в preview и export.

---

### X.7 EditableRegion Semantics

- editableRegion задаётся в Canvas Space.
- Может быть:
  - AABB,
  - либо path (опционально).
- Может быть анимируемым.

#### X.7.1 Computation Rule

На кадре F:

1. Геометрия контейнера MediaBlock вычисляется в Local Space.
2. Применяется M_world → Canvas Space.
3. Результат используется как editableRegion.

UI выполняет **только** Canvas → Viewport трансформацию.

---

### X.8 Determinism Constraints

- Все матрицы и координатные вычисления выполняются в float32.
- Одинаковые формулы и порядок операций **MUST** использоваться в preview и export.
- Любые расхождения между preview и export считаются ошибкой, за исключением текстового рендеринга, который следует модели визуальной стабильности (см. раздел 14).

### X.9 Forbidden Practices

Следующее запрещено:

- Использование разных coordinate systems в preview и export.
- Применение масок в пространстве, отличном от Canvas Space.
- Хранение anchor в пространстве, отличном от Local Space.
- Автоматическое или неявное изменение порядка матриц.

---

## 21. Render Failure Policy (Normative)

### 21.1 Template & Engine Resources

При следующих условиях, относящихся к **template / engine ресурсам**:

- отсутствующий или повреждённый resource шаблона
  (SceneIR, встроенные изображения, встроенные видео, decor, animation data),
- некорректные или повреждённые track данные SceneIR,
- структурная некорректность SceneIR,

рендер **MUST прерываться с hard error**.

Silent fallback **запрещён**.

---

### 21.2 User-Provided Content & Overlays (Normative Clarification)

Следующие ресурсы относятся к **пользовательскому контенту**:

- user-provided media в MediaBlock (photo / video / color),
- user-provided audio tracks,
- user-provided overlays (text / image / video / gif / shape / lottie).

Для пользовательского контента применяется **другая политика**:

- отсутствие или повреждение user asset **НЕ является hard error**,
- такой ресурс трактуется как **empty content** или **skipped overlay**,
- рендер проекта **MUST продолжаться**.

Поведение:

- MediaBlock с отсутствующим user asset считается пустым
  (прозрачный или color, согласно Template/User Content правилам),
- Overlay с отсутствующим ресурсом:
  - в preview отображается placeholder,
  - в export пропускается.

---

### 21.3 Determinism Guarantee

Даже при fallback-поведении для user content:

- preview и export MUST быть детерминированно эквивалентны,
- отсутствие user asset **не может** приводить к недетерминированному результату,
- fallback-поведение MUST быть одинаковым в preview и export.

END OF SPECIFICATION

# Audio & Music Handling Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ фиксирует **релизную модель звука и музыки** для Template Video Engine и редактора шаблонов.

Документ **не дублирует**:
- Core Spec (рендер/детерминизм видео),
- SceneIR Spec (визуальная часть),
- Template Structure Spec (структура слотов),
- User Content Handling Spec (добавление контента).

Здесь описано только:
- какие аудио-источники существуют,
- как они живут на таймлайне,
- как миксуются,
- как обрабатываются trim/длительности,
- как формируется audio в preview/export,
- политика ошибок и поддерживаемости.

---

## 0. Principles (Normative)

1. Audio обрабатывается **на общем таймлайне Template/Project** (последовательность сцен).
2. Preview и Export MUST давать **аудио-эквивалентный** результат; допускаются только **минимальные** расхождения, вызванные системным стеком кодирования.
3. Модель v1 поддерживает **несколько независимых источников** и их микширование.
4. В v1 отсутствуют:
   - нормализация громкости,
   - автоматическое ограничение клиппинга,
   - ducking,
   - keyframe-анимация громкости,
   - fade-in/out.

---

## 1. Audio Sources

Система MUST поддерживать следующие источники:

### 1.1 MediaBlock Video Audio
- Аудио-дорожка видео, добавленного пользователем в mediaBlock.
- Background video в v1 **не используется** как источник звука.

### 1.2 Music Tracks
- Пользователь может добавлять отдельные аудиофайлы как **music tracks**.
- Music track может начинаться в произвольный момент общего таймлайна.
- Поддерживается **multiple music tracks**.

### 1.3 SFX Tracks
- Пользователь может добавлять отдельные аудиофайлы как **SFX tracks**.
- SFX является независимым источником с собственным стартом/концом.

### 1.4 Voice-over Tracks
- Пользователь может добавлять отдельные аудиофайлы как **voice-over tracks**.
- Voice-over является независимым источником с собственным стартом/концом.

---

## 2. Timeline Model (Normative)

### 2.1 Global Template Timeline
- Существует общий таймлайн Template/Project, состоящий из сцен подряд.
- Все аудио-источники (music/SFX/voice-over и audio из mediaBlock видео) привязаны к **глобальным кадрам** (frame index) общего таймлайна.

### 2.2 Track Segment
Каждый аудио-источник представлен сегментом (frame-based):
- `startFrame`,
- `endFrame`,
- `gain` (громкость),
- `muted` (вкл/выкл),
- `trimInFrames/trimOutFrames` (если применимо, см. раздел 4).

Все аудио тайминги в `project.json` MUST храниться в кадрах.

---

## 3. Mixing Rules (Normative)

### 3.1 Summation
- Все активные аудио-источники на одном времени MUST микшироваться суммированием (mix).

### 3.2 Per-source Controls
- Для каждого источника MUST поддерживаться:
  - `muted`: on/off,
  - `gain`: slider 0–100.

### 3.3 Clipping
- В v1 система **не гарантирует** отсутствие клиппинга при суммировании источников.
- Автоматический limiter/normalization отсутствуют.

---

## 4. Video Audio Rules

### 4.1 Sync Trim (Normative)
- Trim видео MUST применяться **синхронно** к аудио-дорожке.

### 4.2 Duration vs Scene
- Видео не может быть длиннее сцены: оно обрезается до длительности сцены.
- Если видео короче сцены:
  - визуально после окончания показывается последний кадр (см. User Content Handling Spec),
  - аудио заканчивается вместе с окончанием видео (тишина до конца сцены).

### 4.3 Video Without Audio
- Видео без аудиодорожки считается валидным.

---

## 5. Music / SFX / Voice-over Rules

### 5.1 Arbitrary Placement
- Music/SFX/VO сегменты MAY начинаться не с начала шаблона.

### 5.2 Shorter Than Template
- Если трек короче оставшейся части таймлайна — далее тишина.
- Looping отсутствует.

### 5.3 Multiple Music Tracks
- Multiple music tracks поддерживаются в v1.
- Пользователь управляет каждым треком **независимо** (gain/muted).

---

## 6. Codec & Decode Policy (Normative)

### 6.1 System Decode Gate
- Допустимость аудио определяется возможностью системного стека iOS декодировать дорожку.

### 6.2 If Audio Cannot Be Decoded
Если аудиодорожка источника (видео или аудиофайл) не может быть декодирована iOS:
- источник MUST быть добавлен **без звука** (audio track отсутствует),
- система MUST зафиксировать это как диагностическое событие (лог/флаг для QA),
- preview/export продолжаются без аудио этой дорожки.

> Это является намеренной продуктовой политикой v1 и заменяет hard error.

---

## 7. Preview vs Export Semantics

- Preview и Export MUST использовать одну и ту же модель микса, gain/mute и тайминг.
- Экспорт формирует **одну стерео-дорожку** как результат микса.

Допускаются только минимальные расхождения, вызванные:
- особенностями системного аудио-ресемплинга,
- особенностями кодирования.

---

## 8. Output Format (Normative)

- Экспортируемое видео MUST содержать:
  - видеопоток,
  - **один** стерео аудиопоток (сведённый микс).

- Параметры аудио-экспорта фиксированы для v1 (см. Export & Encoding Spec v1):
  - Audio codec: **AAC-LC**,
  - Sample rate: **48 kHz**,
  - 1 stereo track (mixdown всех источников).

---

## 9. Future Extensions (Non-v1)

Следующие возможности не входят в v1, но могут быть добавлены без изменения базовой модели источников:
- fade in/out,
- keyframe громкости,
- ducking,
- normalization / limiter,
- извлечение аудио из видео в отдельный asset.

---

## Final Definition

Audio & Music Handling Spec v1 определяет каноническую релизную модель звука: набор поддерживаемых источников, их жизнь на общем таймлайне Template, правила микса и управления, поведение при trim и длительностях, и требования к preview/export.

END OF SPECIFICATION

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

# Lottie Import Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ определяет **нормативный контракт импорта Lottie JSON → SceneIR v1**.

Цели документа:
- обеспечить **предсказуемый, детерминированный импорт**,
- чётко зафиксировать **поддерживаемый поднабор Lottie**,
- служить **живым реестром возможностей** (что поддержано / что запрещено / что добавлено позже),
- позволять расширение **без ломки существующих шаблонов**.

Документ предназначен для:
- разработчиков импортера,
- дизайнеров шаблонов,
- QA и CI (валидация шаблонов).

---

## 0. Governance (Normative)

- Lottie JSON используется **только как входной формат**.
- После импорта Lottie **не участвует в runtime**.
- Любая неподдержанная или запрещённая Lottie-фича → **hard error**.
- Silent fallback запрещён.
- Импорт MUST быть полностью детерминированным.

---

## 1. Versioning & Status Model

Каждая Lottie-фича в данном документе имеет статус:
- **SUPPORTED** — полностью поддержана и стабильна;
- **FORBIDDEN** — запрещена, использование = hard error;
- **RESERVED** — зарезервирована для будущих версий, в v1 запрещена.

При обновлении спецификации:
- новые фичи добавляются как SUPPORTED в новой минорной версии документа;
- FORBIDDEN не становятся SUPPORTED без явного изменения статуса.

---

## 2. Supported Lottie Versions

- Lottie JSON версии: **5.x**
- Другие версии MAY импортироваться, если не используют неподдержанные фичи.

---

## 3. Composition (Root)

| Feature | Status | Notes |
|------|------|------|
| `w`, `h`, `fr`, `ip`, `op` | SUPPORTED | Маппинг в SceneIR.canvas |
| `assets` | SUPPORTED | Только image и precomp |
| `layers` | SUPPORTED | См. Layer Spec |
| `markers` | FORBIDDEN | Игнорирование запрещено |

---

## 4. Layer Types

### 4.1 Image Layer (`ty:2`)

| Property | Status | Mapping |
|--------|--------|--------|
| `refId` | SUPPORTED | SceneIR image.res |
| `ks` | SUPPORTED | Transform tracks |
| `ip`, `op`, `st` | SUPPORTED | SceneIR in/out/start |
| `parent` | SUPPORTED | SceneIR parent |
| `tt` | SUPPORTED | Track Matte |
| `bm` | FORBIDDEN | Любой bm != 0 → error |

---

### 4.2 Shape Layer (`ty:4`)

| Feature | Status | Notes |
|--------|--------|------|
| `gr` (group) | SUPPORTED | Flattened в SceneIR shape |
| `sh` (path) | SUPPORTED | PathValue |
| `rc` (rect) | SUPPORTED | MUST be converted to path |
| `fl` (fill) | SUPPORTED | Color + opacity |
| `st`, `gf`, `gs` | FORBIDDEN | Stroke / Gradient |
| `tm`, `rp` | FORBIDDEN | Trim / Repeater |

---

### 4.3 Null Layer (`ty:3`)

| Feature | Status | Notes |
|--------|--------|------|
| Transform only | SUPPORTED | SceneIR null node |
| Render content | FORBIDDEN | Null never renders |

---

### 4.4 Precomp Layer (`ty:0`)

| Feature | Status | Notes |
|--------|--------|------|
| Nested comp | SUPPORTED | SceneIR precomp |
| Time remap | FORBIDDEN | v1 limitation |

---

## 5. Transform Properties (`ks`)

| Property | Status | Notes |
|---------|--------|------|
| `p` Position | SUPPORTED | Vec2 track |
| `s` Scale | SUPPORTED | Percent/100 → float scale (значения > 1.0 разрешены, clamp запрещён) |
| `r` Rotation | SUPPORTED | Degrees → radians |
| `a` Anchor | SUPPORTED | Local Space |
| `o` Opacity | SUPPORTED | 0..100 → 0..1 |
| `sk`, `sa` | FORBIDDEN | Skew |

---

## 6. Masks

### 6.1 Mask Properties

| Feature | Status | Notes |
|--------|--------|------|
| `masksProperties` | SUPPORTED | MaskStack |
| Mask modes `a`, `s`, `i` | SUPPORTED | add / subtract / intersect |
| Inverted mask | SUPPORTED | `inv` flag |
| Animated mask path | SUPPORTED | Path track |

### 6.2 Mask Rules
- Masks apply in declaration order.
- Mask path is evaluated in layer Local Space.

Clarification (Template Slot Masking):
- Masks/track mattes разрешены для декоративных слоёв и внутренних композиций.
- Дополнительные маски поверх пользовательского контента MediaBlock запрещены политикой Template/Content Binding v1; это проверяется на уровне импорта шаблона (см. Template Import & Compile Spec v1).

---

## 7. Track Matte

| Feature | Status | Notes |
|--------|--------|------|
| Alpha matte (`tt:1`) | SUPPORTED | SceneIR matte alpha |
| Inverted matte | SUPPORTED | inverted mode |
| Luma matte | FORBIDDEN | Not supported |

Rules:
- Matte layer MUST immediately precede base layer.
- Matte layer MUST be active on the same frames.

---

## 8. Animation & Keyframes

| Feature | Status | Notes |
|--------|--------|------|
| Bezier easing | SUPPORTED | Clamp [0..1] |
| Hold keyframe | SUPPORTED | `h:true` |
| Expressions | FORBIDDEN | Hard error |

---

## 9. Assets

### 9.1 Image Assets

| Feature | Status | Notes |
|--------|--------|------|
| PNG/JPG | SUPPORTED | straight alpha only |
| premultiplied | FORBIDDEN | Hard error |
| Color space | SUPPORTED | sRGB only |

### 9.2 Precomp Assets

- Precomp assets MUST be imported recursively.
- Result MUST be valid SceneIR.

---

## 10. Timing Model

| Feature | Status | Notes |
|--------|--------|------|
| `ip` / `op` | SUPPORTED | SceneIR in/out |
| `st` | SUPPORTED | SceneIR start |
| Time stretch | FORBIDDEN | Hard error |

---

## 11. Validation Rules (Hard Errors)

Importer MUST reject template if:
- Используется FORBIDDEN feature;
- Asset missing or corrupted;
- Mask / matte binding invalid;
- Path morph incompatible;
- Alpha format invalid;
- Unsupported Lottie expression detected.

---

## 12. Extension Strategy

Новые возможности добавляются через:
- обновление статуса feature (FORBIDDEN → SUPPORTED),
- либо через отдельную **Importer Extension Spec** (например `lottie.stroke.v1`).

Core Import Spec v1 остаётся неизменным.

---

## Final Definition

Lottie Import Spec v1 — это:
- строгий контракт между дизайном и движком,
- защита от недетерминизма,
- основа для масштабирования шаблонов без ломки продакшена.

END OF SPECIFICATION

# Overlay Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ определяет **релизную модель Overlay** в Template Video Engine: типы оверлеев, их тайминг, трансформации, рендеринг и политику ошибок.

Overlay являются **обязательной частью v1**.

Документ **не дублирует**:
- Core Spec (базовый рендер, координаты, детерминизм),
- SceneIR Spec (сцены и анимации),
- Template Structure Spec (MediaBlock и слоты),
- User Content Handling Spec (работа с пользовательскими ассетами),
- Audio & Music Handling Spec (звук).

---

## 0. Principles (Normative)

1. Overlays рендерятся **поверх всех сцен и переходов**.
2. Overlays живут на **глобальном таймлайне проекта**.
3. Overlays являются частью Project (Template-заготовки и пользовательские overlays унифицированы).
4. Preview и Export MUST использовать **идентичную модель overlay-рендера**.
5. В v1 overlays **не поддерживают анимацию параметров** (position/scale/rotation/opacity). При этом overlay типа `lottie` MAY содержать внутреннюю анимацию как готовый пресет.

---

## 1. Supported Overlay Types (v1)

Система MUST поддерживать следующие типы overlay:

- `text`
- `image` (PNG / raster image)
- `video`
- `gif` (loop)
- `shape` (rectangle / circle)
- `lottie` (готовые анимационные пресеты)

---

## 2. Overlay Identity & Ordering

### 2.1 Identity

- Каждый overlay MUST иметь уникальный `overlayId` в рамках проекта.

### 2.2 Ordering (zIndex)

- Overlays всегда рендерятся **поверх сцен**.
- Порядок между overlays определяется:
  1. `zIndex` (по возрастанию),
  2. стабильным порядком (stable order) при равном `zIndex`.

---

## 3. Timeline & Timing

### 3.1 Global Timeline

- Все overlays привязаны к **глобальному таймлайну проекта**.

### 3.2 Timing Representation

- Тайминг overlay хранится и обрабатывается в **кадрах**:
  - `startFrame`
  - `endFrame`

Overlay активен, если:
```
startFrame ≤ F < endFrame
```

---

## 4. Coordinate System & Transform

### 4.1 Canvas Space

- Позиционирование overlay выполняется в **Canvas Space**.
- Все координаты и размеры заданы относительно канваса шаблона.

### 4.2 Transform Parameters

Каждый overlay MUST поддерживать:
- position (x, y)
- scale (sx, sy)
- rotation
- opacity

### 4.3 Anchor

- Anchor фиксирован и расположен **в центре overlay**.

### 4.4 Clipping

- Overlay MAY выходить за границы canvas.
- Всё, что находится вне canvas, обрезается.

---

## 5. Text Overlay (Normative)

### 5.1 Text Rendering

- Text overlay MUST использовать системный текстовый стек iOS:
  - CoreText / CATextLayer.

### 5.2 Visual Stability

- Text overlay подчиняется той же модели **visual stability**, что и текст в Core Spec.
- Pixel-perfect совпадение не требуется.

### 5.3 Supported Text Features (v1)

Text overlay MUST поддерживать:
- multiline text
- text alignment (left / center / right)
- font family (только bundled шрифты приложения)
- font size
- letter spacing
- line height
- fill color
- text opacity
- underline / italic / bold
- stroke
- shadow
- background box (плашка) с отдельными:
  - color
  - opacity
- position и rotation в Canvas Space

---

## 6. Image / Video / GIF Overlays

### 6.1 Alpha Policy

- Входные изображения MUST использовать **straight alpha**.
- Внутренний рендер выполняется в **premultiplied alpha**.

### 6.2 Image Overlay

- Поддерживается PNG и другие растровые форматы.
- Прозрачность учитывается.

### 6.3 Video Overlay

- Video overlay обрабатывается как обычное видео:
  - поддерживается trim,
  - если видео короче overlay-интервала — последний кадр замораживается.

### 6.4 GIF Overlay

- GIF overlay всегда **loop**.
- Дополнительные параметры управления отсутствуют.

### 6.5 Fit & Crop

- Для image/video/gif overlay MUST применяться правила fit/crop (cover/contain).

---

## 7. Shape Overlay

- Shape overlay поддерживает:
  - rectangle
  - circle
- Shape overlay может использоваться как самостоятельный элемент.

---

## 8. Lottie Overlay

- Lottie overlays используются как **готовые анимационные пресеты**.
- Пользователь не может изменять их структуру.
- Lottie overlay участвует в общем overlay pipeline.

---

## 9. Animation Policy

- В v1 overlays **не поддерживают анимацию параметров** (position/scale/opacity/rotation).
- Overlay типа `lottie` MAY содержать внутреннюю анимацию как готовый пресет.
- Анимация параметров overlays (keyframes, fades, motion и т.п.) является **future extension**.

---

## 10. Error & Fallback Policy

### 10.1 Broken Overlay Resource

- Если overlay ресурс отсутствует или повреждён:
  - в preview отображается placeholder,
  - в export overlay пропускается.

- Экспорт проекта **НЕ должен** завершаться ошибкой из-за overlay.

### 10.2 User vs Template Resources

- Overlays являются **некритичным** слоем рендера (поверх сцен) и используют отдельную fallback-политику (см. 10.1).
- При отсутствии/повреждении overlay ресурсов применяется: preview → placeholder, export → skip, без падения экспорта — независимо от того, поставляется ли overlay как часть template package или добавлен пользователем.
- Hard-error политика Core Spec относится к template/engine ресурсам сцен (SceneIR, встроенные изображения/видео сцен, decor и т.п.) и не применяется к overlays.

---

## 11. Performance Considerations

- Система не накладывает жёстких ограничений на количество overlays.
- Оптимизация и batching являются реализационной деталью.

---

## 12. Out of Scope v1

В v1 намеренно не поддерживается:
- анимация overlay параметров,
- audio в overlays,
- interaction overlays,
- overlay-specific effects beyond перечисленных.

---

## Final Definition

Overlay Specification v1 определяет каноническую релизную модель overlays: типы, тайминг, порядок, трансформации, текстовый рендеринг, медиа-политику и поведение при ошибках.

END OF SPECIFICATION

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

# SceneIR Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ является **нормативной, релизной спецификацией SceneIR** и опирается на Core Spec Template Video Engine.

SceneIR — **единственный исполняемый формат** движка. Он используется одинаково для preview и export.

Документ сформирован:
- на основе Core Spec,
- на основе реальных шаблонов (Lottie → AE → Figma/Photoshop assets),
- с учётом требования: *без промежуточных версий, без оверинжениринга, но с архитектурной расширяемостью*.

---

## 0. Governance (Normative)

- SceneIR v1 является **релизной версией**.
- SceneIR расширяется **через capability extensions**, а не через ломающие версии контейнера.
- Любое решение, влияющее на:
  - бинарный результат кадра,
  - тайминг,
  - порядок рендера,
  - совместимость шаблонов

  **MUST быть отражено либо в данном документе, либо в отдельной extension-спецификации.**

Silent fallback запрещён для ошибок SceneIR и template/engine ресурсов.  
Fallback-поведение для user content (empty slot / skip overlay / mute audio) задаётся Core Spec v1 и не относится к SceneIR ресурсам.

---

## 1. Serialization & Determinism

### 1.1 Encoding
- Формат сериализации: JSON UTF‑8.
- Все числовые значения интерпретируются как **float32**.
- Runtime MUST выполнять вычисления строго в float32.

### 1.2 Unknown Fields
- Unknown fields MUST be ignored.
- Unknown node types → hard error.

### 1.3 Units
- Все координаты — в **Canvas Space (px)**.
- Rotation — радианы, положительное направление **по часовой стрелке**.
- Opacity: 0…1.
- Color: linear RGBA (0…1).

### 1.4 Canonicalization (Importer MUST)
- nodes сортируются по `id`.
- keyframes сортируются по `frame`.
- renderOrder формируется детерминированно.

---

## 2. SceneIR Container

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": { "width": 1080, "height": 1920, "fps": 30, "frameCount": 300 },
  "nodes": [],
  "renderOrder": [],
  "resources": {}
}
```

### 2.1 requires (Capability Gate)
- `requires` — список capability ID.
- Runtime MUST reject SceneIR, если хотя бы одна capability не поддержана.
- Любое расширение, влияющее на пиксели или тайминг, MUST быть объявлено в `requires`.

---

## 3. Node Model

### 3.1 Common Fields

```json
{
  "id": "string",
  "ty": "group|null|image|shape|precomp",
  "parent": "nodeId|null",
  "name": "string|null",
  "tr": { ... },
  "in": 0,
  "out": 300,
  "start": 0,
  "ext": {}
}
```

Нормативно:
- `id` уникален.
- `parent` формирует дерево трансформаций.
- Активность ноды: `in <= F < out`.
- `start` — временной сдвиг (аналог Lottie `st`).

---

## 4. Transform (Normative)

```json
"tr": {
  "p": { "t":"vec2", "v":[0,0] },
  "r": { "t":"float", "v":0 },
  "s": { "t":"vec2", "v":[1,1] },
  "a": { "t":"vec2", "v":[0,0] },
  "o": { "t":"float", "v":1 }
}
```

- Anchor (`a`) задаётся в Local Space.
- Матрицы применяются строго по Core Spec X.4.1.
- Итоговая opacity слоя = `tr.o × localOpacity`.

---

## 5. Node Types

### 5.1 group
- Render boundary.
- Сам не рендерится.
- Все renderable descendants MUST идти подряд в renderOrder.

### 5.2 null
- Transform container.
- Не render boundary.

### 5.3 image

```json
{
  "ty":"image",
  "res":"img_001",
  "ext": {}
}
```

- Геометрия: прямоугольник размера ресурса в Local Space.
- Sampling: bilinear (фиксировано в v1).

### 5.4 shape (fill-only)

```json
{
  "ty":"shape",
  "path": { "t":"path", "v": { ... } },
  "fill": {
    "color": { "t":"color", "v":[1,1,1,1] },
    "opacity": { "t":"float", "v":1 }
  }
}
```

- Stroke, gradient запрещены.
- Fill rule: even‑odd.

### 5.5 precomp

```json
{
  "ty":"precomp",
  "ref":"pc_001",
  "time": { "t":"float", "v":0 }
}
```

- `time` MUST be constant 0.0 в v1.
- Precomp рендерится как вложенная SceneIR.

---

## 6. Tracks & Keyframes

### 6.1 Track Form

```json
{ "t":"float|vec2|color|path", "v": <constant> }
```

Анимированный:

```json
{
  "t":"float",
  "k":[
    {"f":0,"v":0},
    {"f":10,"v":1,"e":{"in":[0,0],"out":[1,1]}}
  ]
}
```

### 6.2 Rules
- Linear interpolation по умолчанию.
- Hold keyframe: `"h":true`.
- До/после диапазона — крайние значения.

### 6.3 PathValue

```json
{
  "c": true,
  "p": [[x,y]],
  "i": [[ix,iy]],
  "o": [[ox,oy]]
}
```

- Количество точек стабильно для morphing.

---

## 7. Masks & Mattes

### 7.1 MaskStack

```json
"masks": [
  { "op":"add|subtract|intersect", "path":{...}, "inv":false }
]
```

- Применяются строго по порядку.
- Маска наследует `M_world` узла.

### 7.2 Track Matte

```json
"matte": { "mode":"alpha|inverted", "ref":"nodeId" }
```

Нормативно:
- Matte node MUST находиться **непосредственно перед** base node в renderOrder.
- Matte применяется после MaskStack.

---

## 8. RenderOrder (Normative)

- `renderOrder` — линейный список renderable nodeId.
- Неактивные ноды пропускаются при рендере.
- Group boundary MUST соблюдаться.

---

## 9. Resources

```json
"resources": {
  "images": {
    "img_001": {
      "w":1024,
      "h":1024,
      "uri":"bundle://...",
      "cs":"srgb",
      "alpha":"straight"
    }
  },
  "precomps": {
    "pc_001": { "sceneIR": { ... } }
  }
}
```

### 9.1 Alpha Policy (Normative)
- Все входные изображения MUST использовать **straight alpha**.
- Premultiplied alpha на входе **ЗАПРЕЩЁН** → hard error.
- Runtime MAY конвертировать в premultiplied linear для внутреннего композитинга.

---

## 10. Extensions & Capabilities

### 10.1 ext
- `ext` — словарь расширений.
- Unknown ext MUST be ignored.

### 10.2 Capability Rules
- Любой ext, влияющий на визуальный результат или тайминг, MUST иметь capability.
- Capability MUST быть объявлена в `requires`.
- Runtime MUST reject неподдержанные capability.

### 10.3 Naming
- Capability ID: `core.<feature>.v<major>`

---

## 11. Validation

### 11.1 Import-time (hard error)
- Запрещённые Lottie фичи.
- Неверный matte binding.
- Path morph mismatch.
- Premultiplied alpha input.

### 11.2 Runtime (hard error)
- Missing SceneIR resource (только ресурсы, объявленные в `sceneIR.resources`).
- Unknown node type.
- Unsupported capability.

Примечание: отсутствие/повреждение пользовательских ассетов (media/audio/overlays) не является "Missing resource" для SceneIR и обрабатывается согласно Core Spec v1.

---

## 12. Compatibility

- Runtime MUST support SceneIR v1.
- Importer ALWAYS writes version=1.

---

## Final Definition

SceneIR v1 — это:
- минимальный,
- детерминированный,
- расширяемый

исполняемый формат Template Video Engine, пригодный для **долгоживущего релизного продукта без ломки шаблонов**.

END OF SPECIFICATION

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

# User Content Handling Specification

## FINAL CANONICAL SPECIFICATION v1.0

Данный документ описывает **поведение системы при работе с пользовательским контентом** (фото, видео, цвет, live photo) внутри шаблонов.

Спецификация является **продуктовым контрактом** и применяется:
- при добавлении контента пользователем,
- при предпросмотре (preview),
- при финальном экспорте.

Документ **не дублирует**:
- Template Structure Spec v1 (слоты, mediaBlocks, mask, slotRect),
- Template Import & Compile Spec v1 (pipeline импорта шаблонов),
- SceneIR Spec v1 (рендер),
- Core Spec (детерминизм, координаты, тайминг).

---

## 0. Scope & Principles (Normative)

1. Пользовательский контент **никогда не изменяет структуру шаблона**.
2. Контент подставляется **исключительно в mediaBlocks**, определённые Template.
3. Поведение preview и export **идентично**.
4. Пользовательский контент **не нарушает детерминизм рендера**.

---

## 1. Supported Content Types

Система MUST поддерживать следующие типы пользовательского контента:

- **image** (photo)
- **video**
- **color** (solid color)
- **live photo**

Clarification (v1):
- `live photo` в v1 трактуется как `image` (используется фото-кадр; звук/live-компоненты не используются).

Другие типы контента в v1 не поддерживаются.

---

## 2. Content Acquisition & Storage

### 2.1 Copy-on-Add Rule (Normative)

При добавлении пользователем фото, видео или live photo:

- выбранный файл MUST быть **скопирован в sandbox приложения**;
- дальнейшая работа системы MUST использовать **только копию**;
- оригинальный источник (Photo Library и др.) **больше не используется**.
- при копировании изображений orientation MUST быть **нормализован** (pixel data "upright", без reliance на EXIF orientation);
- если пользователь выбрал `live photo`, система MUST сохранить в sandbox **image-представление** (см. Clarification v1).

Это правило обеспечивает стабильность, детерминизм и независимость от внешних источников.

---

## 3. Content Lifecycle

### 3.1 Add

- Пользователь выбирает контент.
- Контент копируется в sandbox.
- Создаётся `UserContentItem`.
- Контент привязывается к выбранному mediaBlock.

### 3.2 Replace

- При замене контента в mediaBlock:
  - предыдущий binding MUST быть удалён;
  - если контент больше нигде не используется — он MAY быть удалён из sandbox.

### 3.3 Remove

- При удалении контента из mediaBlock binding удаляется немедленно.

### 3.4 Multiple Usage

- Один и тот же пользовательский контент MAY быть использован в нескольких mediaBlocks.
- Каждый mediaBlock хранит **собственные настройки трансформации**.

---

## 4. Initial Placement Policy (Normative)

При первом добавлении фото, видео или live photo в mediaBlock:

- исходные пропорции контента MUST сохраняться;
- контент MUST масштабироваться по принципу **cover**:
  - блок заполняется по большей стороне;
  - обрезка допускается;
- контент MUST быть центрирован в пределах slotRect.

Это поведение является **дефолтным и обязательным**.

---

## 5. User Content Transform

### 5.1 Transform Model

Для каждого mediaBlock система MUST хранить отдельный `ContentTransform`, применяемый к пользовательскому контенту:

- translation (offset внутри блока),
- scale,
- rotation.

### 5.2 Separation of Concerns (Normative)

- ContentTransform:
  - относится **исключительно к пользовательскому контенту**;
  - НЕ является частью Template;
  - НЕ является частью анимации;
  - НЕ сериализуется в SceneIR.

ContentTransform применяется поверх визуального слота mediaBlock.

---

## 6. Editing Flow (Normative)

Нормативный пользовательский флоу:

1. Пользователь открывает шаблон.
2. Нажимает на input (mediaBlock).
3. Выбирает фото / видео / live photo / цвет.
4. Контент копируется в sandbox.
5. Пользователь:
   - зумит,
   - двигает,
   - вращает контент внутри блока.
6. Пользователь нажимает **Done**.
7. Настройки ContentTransform сохраняются.
8. Пользователь может включить preview и увидеть результат.

---

## 7. Video-Specific Rules

### 7.1 Duration Policy (Normative)

- Видео **не может быть длиннее сцены**.
- Если длительность видео превышает длительность сцены:
  - видео MUST быть обрезано (trim).
- Если видео короче сцены:
  - после завершения видео MUST отображаться последний кадр.

### 7.2 Trim

- Trim является частью пользовательского редактирования.
- Trim применяется как часть ContentTransform.

### 7.3 Audio (Normative)

- Аудио из видео в mediaBlock поддерживается и описано в **Audio & Music Handling Spec v1**.
- Пользователь может управлять audio видео через mute и volume.
- Audio из видео всегда синхронен видеоряду:
  - если видео обрезано (trim) — audio обрезается точно так же;
  - если видео короче сцены — после окончания видео звук заканчивается (тишина).
- Если iOS не может декодировать аудиодорожку видео, система MUST использовать видео **без звука** (см. Audio Spec v1).

---

## 8. Preview vs Export Semantics

- Preview MUST использовать **тот же пайплайн**, что и export.
- Никаких различий в применении ContentTransform между preview и export не допускается.

---

## 9. Persistence & Project State

### 9.1 Unsaved State

- Если пользователь закрывает шаблон без сохранения:
  - все пользовательские контенты MAY быть удалены из sandbox.

### 9.2 Saved State

- Если пользователь сохраняет шаблон (проект):
  - все пользовательские контенты MUST сохраняться;
  - при повторном открытии проекта результат MUST быть идентичен сохранённому.

---

## 10. Error Handling

- Добавление неподдерживаемого типа контента → hard error.
- Ошибка копирования/записи в sandbox → hard error (операция добавления неудачна).
- Битый/недекодируемый user asset (image/video) → **empty slot** + диагностический лог (не hard error).
- Любая ошибка при обработке контента MUST быть выявлена **до preview или export**.

---

## Final Definition

User Content Handling Spec v1 определяет **каноническое поведение системы** при добавлении, обработке и использовании пользовательского контента внутри шаблонов.

Документ фиксирует релизную, стабильную модель без временных решений и служит основой для дальнейшего развития функциональности редактирования.

END OF SPECIFICATION

# Overlay Blocks — Detailed Work Spec v1

> Цель: довести раздел Overlay до уровня «можно реализовать без трактовок» и гарантировать совпадение Preview/Export.

## 1) Принятые решения (зафиксировано)

### 1.1 Координаты, единицы, клип
- Все overlays позиционируются **в координатах финального canvas** (например 1080×1920). В превью canvas может быть визуально меньше — UI обязан корректно пересчитывать коэффициент масштаба.
- Оси Canvas Space: `+X` вправо, `+Y` вниз.
- `rotationDeg`: **градусы**, **положительное = CW** (по часовой стрелке).
- `opacity`:
  - В UI: 0..100.
  - В `project.json`: **0..1**.
- Отзеркаливание запрещено (отрицательные scale запрещены).
- Весь рендер overlays клипается по прямоугольнику canvas (в превью и в экспорте): всё вне canvas пользователь не видит.

### 1.2 Порядок слоёв
- `zIndex` уникальный int `0..N-1`.
- Если всё же пришли два overlay с одинаковым `zIndex`, то выше тот, кто **позже в списке** (stable order как safety-net).

### 1.3 Политика ошибок
- Никаких крашей/ошибок при проблемах ассетов overlays.
- Placeholder в превью — определим в процессе разработки.
- Export: broken/missing overlay пропускается (skip).

---

## 2) Модель overlays: два больших семейства

### A) Media overlays: image / video / gif
**Ключевая модель:** overlay = «свободный MediaBlock».

#### A.1 Два уровня трансформаций
1) **Container (рамка)** — свободно стоит в canvas:
- `container.position (x,y)` (центр рамки)
- `container.rotationDeg` (крутит рамку)
- `container.size (w,h)` (пользователь меняет, сохраняя пропорции при включённом lock)
- `container.aspectLockEnabled` + `container.aspectRatio` (см. ниже)

2) **Content внутри рамки** — логика MediaBlock:
- `fit` (def: cover)
- `internal.zoom` (uniform)
- `internal.rotationDeg` (крутит только медиа, рамка не крутится)
- `internal.offset (ox,oy)` (можно утащить до пустоты — no clamp)
- затем **clip по прямоугольнику рамки**

**Канонический порядок внутри рамки (normative):**
`fit → internal zoom → internal rotation → internal offset → clip (container rect)`.

#### A.2 Жесты (продуктовое правило)
- Drag внутри рамки: двигает **медиа внутри** (internal offset).
- Pinch внутри рамки: меняет **internal zoom**.
- Rotate жест/контрол: может менять **internal rotation**.
- Тянуть за угол рамки: меняет **container size**.
- Отдельный UI-контрол «rotate рамку»: меняет **container rotation**.

#### A.3 Aspect lock
- Если lock включают — aspect ratio фиксируется **от текущего container ratio** в момент включения.
- Смена медиа в существующем overlay невозможна: нужно удалить overlay и добавить новый.

#### A.4 Видео/GIF тайминг
- `startFrame ≤ F < endFrame` активирует overlay.
- `trim` у video задан в **кадрах проекта** (например 30fps).
- Если видео короче интервала (с учётом trim) — **freeze кадр после trim**.
- GIF стартует с 1-го кадра ровно на `startFrame`.

#### A.5 Audio (заложить на будущее)
- В v1 звук у video overlays выключен.
- В `project.json` сразу закладываем:
  - `isAudioEnabled` (default false)
  - `audioGain` (default 1.0)

---

### B) Text overlays

#### B.1 Базовая логика
- При вводе текста рамка автоматически подстраивается под текст (с padding). `fontSize` при вводе не меняется.
- Переносы:
  - `
` — жёсткий перенос (новый абзац/строка по клавиатуре).
  - Внутри строки — перенос по словам (word-wrap) по `maxWidth`.
- Alignment: `center` означает центрировать **весь текст целиком** внутри рамки.
- Anchor текста = центр рамки.

#### B.2 Resize текста
- При “ресайзе рамки” (UI-операция) меняем **fontSize** пропорционально изменению ширины рамки.
- `lineHeight` хранится как multiplier (например 1.2) и масштабируется вместе с fontSize.

#### B.3 Styling
- Padding рамки фиксированный (не настраивается пользователем); дефолтное значение = архитектурная константа (например 10px в canvas px).
- Stroke рисуется наружу, дефолт 1px, пользователь может настраивать.
- Background box: есть padding, cornerRadius настраиваемый, цвет/opacity настраиваемые.
- Все единицы stroke/shadow/padding/cornerRadius/blur/offset — в px финального canvas.
- Fallback шрифта: iOS system font (SF Pro).

---

### C) Lottie overlay
- Preset с фиксированным design size.
- Если overlay длится дольше внутренней анимации — **loop**.

### D) Shape overlay
- Shape имеет `size (w,h)` в canvas px, `fillColor`, `opacity`.
- `cornerRadius` (для rectangle): default 0, max 100.

---

## 3) Закрытые вопросы (финальные решения v1)

### 3.1 Float vs int для координат/размеров
**Решение (v1):** хранить `position/size/offset/rotation/scale` как **float** в единицах финального canvas (px). 
- Это даёт плавные жесты и не вызывает «дёргания» при перемещении/ресайзе.
- Для детерминизма рендерер MUST приводить значения к **float32** и вычислять математику трансформаций в float32.

### 3.2 GIF и 30fps проекта: зачем нужна “таблица” и что именно фиксируем
**Почему это нужно:** проект рендерится по кадрам (например 30fps). GIF часто имеет **переменные задержки кадров** (10ms/200ms/…); если не зафиксировать правило выбора GIF-кадра для каждого project frame, то:
- на разных устройствах/декодерах выбор кадра на одном и том же `F` может различаться,
- preview и export могут разойтись в моментах смены GIF-кадров.

**Решение (v1):** задаём **каноническое правило сопоставления** (можно вычислять “на лету”; не обязательно хранить материализованную таблицу):
- GIF стартует с первого кадра в `startFrame`.
- Для каждого project frame `F` вычисляем время кадра проекта:
  - `t = (F - startFrame + 0.5) / fpsProject`
- По `t` выбираем GIF-кадр с учётом оригинальных frame delays GIF и loop (по сумме задержек).
- Результат выбора MUST быть одинаковым для preview и export.

> Термин “таблица” здесь означает канонический mapping `F → gifFrameIndex`. Реализация может кэшировать этот mapping, но это не требование.

### 3.3 Text overlay: модель “рамка обтекает текст” (вариант A)
**Решение (v1):** текстовая рамка **не хранит** собственную ширину/высоту как независимый параметр. Рамка всегда вычисляется как:
- `bounds = textLayoutBBox + padding`.

**Resize текста через UI-рамку:** когда пользователь «тянет рамку», фактически меняется `fontSize` (и связанные параметры) пропорционально изменению ширины жеста; затем рамка пересчитывается по новому layout.

**Переносы строк:**
- `
` — жёсткий перенос.
- Автоматический перенос по словам (word-wrap) применяется только в тех случаях, когда UI/логика вводит ограничение ширины (например экранные пределы/максимум ширины), но в v1 как каноническая модель рамка следует за текстом; первичный контроль переноса — пользовательский `
`.

END OF SPECIFICATION

# ContentTransform Math Spec v1 (MediaBlock)

**Status:** Draft v1 (normative)  
**Applies to:** MediaBlock user input (`photo`, `video`, `color`)  
**Does not apply to:** Overlays (text/lottie/gif/png/etc), variant animation transforms

---

## Table of contents
1. Scope
2. Terminology & coordinate spaces
3. Parameters & defaults
4. Base fit (cover / contain)
5. Canonical order (how we compose the transform)
6. Exact math (forward + inverse mapping)
7. Masking & empty areas
8. Validation rules
9. Determinism requirements
10. Test vectors (golden cases)
11. Data contract

---

## 1) Scope

### 1.1 In scope (v1)
This spec defines the **exact math** for `ContentTransform` inside a **MediaBlock** for:
- `photo` (image)
- `video`
- `color`

Parameters defined here:
- `fit` (`cover` / `contain`)
- `zoom` (scale multiplier)
- `rotationDeg` (degrees)
- `offset` (pan/translation)

### 1.2 Out of scope (v1)
- Overlays: they are a separate system with separate rules.
- Any time-based animation of `ContentTransform` (keyframes): **not supported** in v1.
- Variant animation transform of the MediaBlock: happens **after** ContentTransform.

---

## 2) Terminology & coordinate spaces

### 2.1 Slot-space (MediaBlock local space)
All ContentTransform math happens in **slot-space** (local coordinates of the MediaBlock).

- MediaBlock size: `Sw × Sh`
- Slot-space rectangle: `x ∈ [0..Sw]`, `y ∈ [0..Sh]`
- Axes: `+X` right, `+Y` down

### 2.2 Content-space (local content coordinates)
For `image` / `video`, the content has a pixel size `Cw × Ch` (after applying orientation metadata).

We define content-space centered at `(0,0)`:
- `x ∈ [-Cw/2 .. +Cw/2]`
- `y ∈ [-Ch/2 .. +Ch/2]`

Corner points in content-space:
- TL = `(-Cw/2, -Ch/2)`
- TR = `( +Cw/2, -Ch/2)`
- BR = `( +Cw/2, +Ch/2)`
- BL = `(-Cw/2, +Ch/2)`

### 2.3 Pivot (anchor)
Pivot is **always** the center of the MediaBlock:
- `P = (Sw/2, Sh/2)`

Pivot is not user-configurable.

---

## 3) Parameters & defaults

### 3.1 Fit
`fit ∈ { cover, contain }`

Default:
- `fit = cover`

### 3.2 Zoom
- `zoom` is a **unitless multiplier**
- `zoom = 1.0` means “no extra zoom beyond base fit”

### 3.3 Rotation
- `rotationDeg` is **degrees**
- **Positive rotation is clockwise (CW)** in screen coordinates (X→, Y↓)

### 3.4 Offset (Pan)
- `offset = (offsetX, offsetY)` is in **slot-space units** (MediaBlock pixels)
- `offsetX > 0` moves content right
- `offsetY > 0` moves content down

**No clamp:** offset is not limited. The user may drag the content until empty/transparent regions appear.

---

## 4) Base fit (cover / contain)

Given:
- MediaBlock size: `Sw × Sh`
- Content size: `Cw × Ch`

Base fit scale:

- `cover`:  
  `sFit = max(Sw / Cw, Sh / Ch)`
- `contain`:  
  `sFit = min(Sw / Cw, Sh / Ch)`

Total scale:
- `s = sFit * zoom`

---

## 5) Canonical order (normative)

Regardless of the order of user gestures (pinch/rotate/drag), the renderer MUST apply operations in this fixed order:

1) Compute base fit `sFit` from `fit`  
2) Apply `zoom` → `s = sFit * zoom`  
3) Apply `rotationDeg` around pivot `P`  
4) Apply `offset` in slot-space  
5) Clip by the MediaBlock mask/shape

This ensures preview and export compute the same result.

---

## 6) Exact math

### 6.1 CW rotation matrix (X→, Y↓)
Let `θ = rotationDeg * π / 180`  
Let `c = cos(θ)`, `si = sin(θ)`

Clockwise-positive rotation matrix: