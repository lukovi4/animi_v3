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

