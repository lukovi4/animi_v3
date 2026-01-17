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
