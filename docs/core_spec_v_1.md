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