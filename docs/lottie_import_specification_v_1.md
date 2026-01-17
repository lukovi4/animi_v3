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
