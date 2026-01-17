# ContentTransform Math Spec v1 (MediaBlock)

**Status:** v1 / Normative

Документ фиксирует точную математику `ContentTransform` для user content внутри **MediaBlock** (slot) и предназначен для реализации рендера так, чтобы Preview и Export совпадали.

---

## Содержание
1. Scope
2. Термины и системы координат
3. Параметры и единицы
4. Base Fit (cover/contain)
5. Канонический порядок применения
6. Точная математика (forward/inverse)
7. Маска MediaBlock и пустые области
8. Валидация и невалидные значения
9. Требования детерминизма
10. Test vectors (golden cases)
11. Data contract

---

## 1) Scope

### 1.1 В scope (v1)
- Применение `ContentTransform` к user asset внутри `MediaBlock` для типов input:
  - `photo` (image)
  - `video`
  - `color`
- Поддерживаемые параметры:
  - `fit` (cover/contain)
  - `zoom` (scale multiplier)
  - `rotationDeg` (degrees)
  - `offset` (translation)

### 1.2 Out of scope (v1)
- Overlays (это отдельная подсистема).
- Любая анимация `ContentTransform` по времени (keyframes) — в v1 transform статичен.
- Variant animation transform MediaBlock (трансформ сцены/варианта) — применяется **после** `ContentTransform`.

---

## 2) Термины и системы координат

### 2.1 Slot-space (MediaBlock local space)
`ContentTransform` вычисляется в локальной системе MediaBlock (slot-space).
- Размер MediaBlock: `Sw × Sh`
- Координаты: `x ∈ [0..Sw]`, `y ∈ [0..Sh]`
- Оси: `+X` вправо, `+Y` вниз

### 2.2 Content-space (локальные координаты контента)
Для `image/video` контент имеет размер `Cw × Ch` в пикселях (с учётом ориентации).
В content-space центр в `(0,0)`:
- `x ∈ [-Cw/2 .. +Cw/2]`
- `y ∈ [-Ch/2 .. +Ch/2]`

Углы в content-space:
- TL = `(-Cw/2, -Ch/2)`
- TR = `(+Cw/2, -Ch/2)`
- BR = `(+Cw/2, +Ch/2)`
- BL = `(-Cw/2, +Ch/2)`

Для `color` content-space не используется (см. 7.3).

### 2.3 Pivot / Anchor
Pivot фиксирован и расположен в центре MediaBlock:
- `P = (Sw/2, Sh/2)`

---

## 3) Параметры и единицы

### 3.1 Rotation
- `rotationDeg` — градусы
- Положительное значение = поворот **по часовой стрелке (CW)** при осях `X→`, `Y↓`.

### 3.2 Zoom
- `zoom` — безразмерный множитель
- `zoom = 1.0` означает «без дополнительного зума поверх базового fit»

### 3.3 Offset
- `offset = (offsetX, offsetY)` хранится в **пикселях slot-space**
- `offsetX > 0` сдвигает контент вправо, `offsetY > 0` вниз
- **No clamp:** offset не ограничивается; допустимо «утащить до пустоты».

---

## 4) Base Fit (cover / contain)

Дано:
- MediaBlock: `Sw × Sh`
- Content: `Cw × Ch`

Базовый масштаб:
- `cover`: `sFit = max(Sw/Cw, Sh/Ch)`
- `contain`: `sFit = min(Sw/Cw, Sh/Ch)`

Итоговый масштаб:
- `s = sFit * zoom`

---

## 5) Канонический порядок применения

Независимо от порядка жестов пользователя, движок всегда применяет операции в одном порядке:

1) вычислить `sFit` из `fit`
2) применить `zoom`: `s = sFit * zoom`
3) применить `rotationDeg` вокруг `P`
4) применить `offset` в slot-space
5) применить клип (mask) MediaBlock

---

## 6) Точная математика

### 6.1 CW rotation matrix (X→, Y↓)
Пусть `θ = rotationDeg * π/180`, `c = cos(θ)`, `si = sin(θ)`.

Матрица поворота CW:

```
R = [  c  -si
       si   c ]
```

### 6.2 Scale

```
S = [ s  0
      0  s ]
```

### 6.3 Forward mapping (content-space → slot-space)
Определим:
- `A = R * S`
- `b = P + offset`

Для любой точки `x = (xC, yC)` в content-space:

```
xSlot = A * x + b
```

### 6.4 Inverse mapping (slot-space → content-space)
Для сэмплинга используем обратное отображение:

```
x = A^{-1} * (xSlot - b)
```

Требование: `s > 0`.

---

## 7) Маска MediaBlock и пустые области

### 7.1 Маска
После применения `ContentTransform` результат клипается маской MediaBlock (любой формы).

### 7.2 Пустоты
Если после transform часть MediaBlock «смотрит» туда, где у контента нет пикселей, там:
- для `image/video`: `RGBA = (0,0,0,0)` (прозрачно)

### 7.3 Input type = color
Если input = `color`, MediaBlock заливается цветом.
- `fit/zoom/rotation/offset` не меняют результат (эквивалент identity для геометрии).

---

## 8) Валидация

Если любой параметр (`zoom`, `rotationDeg`, `offsetX`, `offsetY`) содержит NaN или ±Inf:
- MUST сбросить transform в identity:
  - `zoom = 1`
  - `rotationDeg = 0`
  - `offset = (0,0)`

Если `zoom <= 0`:
- MUST считать невалидным и сбросить в identity.

---

## 9) Требования детерминизма

- Все вычисления MUST выполняться в **float32 (IEEE-754)**.
- Формулы и порядок (раздел 5–6) MUST быть одинаковыми в Preview и Export.
- Для out-of-bounds sampling MUST использовать прозрачность (см. 7.2).

---

## 10) Test vectors (golden cases)

Каждый тест фиксирует входные параметры и ожидаемую геометрию углов контента в slot-space.

### TV1 — cover, identity
- `Sw=300, Sh=500`
- `Cw=1920, Ch=1080`
- `fit=cover, zoom=1, rotationDeg=0, offset=(0,0)`

Ожидаем:
- `sFit = max(300/1920=0.15625, 500/1080≈0.462962963) = 0.462962963`
- `P=(150,250)`
- `W=Cw*sFit=888.888889`, `H=Ch*sFit=500`
- Границы (rotation=0):
  - `left = 150 - W/2 = -294.444444`
  - `right = 150 + W/2 = 594.444444`
  - `top = 250 - H/2 = 0`
  - `bottom = 250 + H/2 = 500`

### TV2 — contain, identity
- те же `Sw/Sh/Cw/Ch`
- `fit=contain, zoom=1, rotationDeg=0, offset=(0,0)`

Ожидаем:
- `sFit = min(0.15625, 0.462962963) = 0.15625`
- `W=300`, `H=168.75`
- `top = 250 - 84.375 = 165.625`
- `bottom = 250 + 84.375 = 334.375`
- `left=0`, `right=300`

### TV3 — cover + zoom 1.2
- `fit=cover, zoom=1.2, rotationDeg=0, offset=(0,0)`

Ожидаем:
- `s = 0.462962963 * 1.2 = 0.555555556`
- `W=1066.666667`, `H=600`
- `left = 150 - 533.333333 = -383.333333`
- `right = 150 + 533.333333 = 683.333333`
- `top = 250 - 300 = -50`
- `bottom = 250 + 300 = 550`

### TV4 — cover + large offset (no clamp)
- как TV1, но `offset=(+1000, 0)`

Ожидаем:
- `left = -294.444444 + 1000 = 705.555556`
- `right = 594.444444 + 1000 = 1594.444444`
- Весь MediaBlock может стать полностью прозрачным.

### TV5 — cover + rotation 90° CW
- как TV1, но `rotationDeg=+90`, `offset=(0,0)`

Ожидаем:
- Проверка знака CW по формулам 6.1 (углы должны повернуться соответствующим образом).

---

## 11) Data contract

Чтобы воспроизвести результат, проект MUST хранить:
- `fit` (`cover` / `contain`)
- `zoom` (float)
- `rotationDeg` (float)
- `offsetX`, `offsetY` (float; px slot-space)

Defaults:
- `fit=cover`
- `zoom=1`
- `rotationDeg=0`
- `offset=(0,0)`

