# TVEEngine Backlog

**Last Updated:** 2026-01-16

---

## From PR#2 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | Mask/TrackMatte структуры не используются | Либо подключить к SceneIRNode + валидация/canonicalization, либо убрать до реальной необходимости | Low |
| 2 | shape.path — PathValue, не TrackPath | Проверить по спеке: если должен быть анимированным (TrackPath), поправить модель и применить canonicalizeTrackPath | Medium |

---

## From PR#5 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | SPM limitation comment | TVEToolCore модуль создан из-за ограничения SPM: нельзя тестировать executable с @main напрямую. Комментарий добавлен в Package.swift | Done ✅ |

---

## From PR#8 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | Консистентность документации | Следить, чтобы в примерах CLI output не было старого формата с `payload`, только `res/ref/path/fill` в корне ноды (как в PR#2) | Low |
| 2 | Roundtrip тест для scale | Добавить тест "compile → encode → decode" для проверки точности Float при сериализации JSON (0.1 может стать 0.100000001) | Medium |

---

## From PR#9 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | Anchor тесты с accuracy | В тестах `XCTAssertEqual(anchor?[0], 500)` лучше сравнивать с accuracy для Float (на будущее, если формат Track станет иначе). Сейчас это константа — ок | Low |

---

## From PR#10 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | Dead code в buildRenderOrder() | `layerByInd` создаётся, но не используется. Убрать — чистка | Low |
| 2 | Matte слой .null семантика | Matte слой может быть `.null` и участвовать в matte для adjacency-правила. На девайсе может быть "визуально ничего не маскирует". Не баг компилятора, но держать в голове для интеграционных тестов | Low |

---

## From PR#15 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | Clamp для `in` (inFrame < 0) | Сейчас clamp только для `out`. Если слой начинается раньше comp.ip (inFrame < 0), нужен отдельный PR. Реализовать когда всплывёт в реальных файлах | Low |
| 2 | Семантика `out` inclusive/exclusive | Убедиться, что `out == frameCount` корректно трактуется в рендере. Если где-то out inclusive vs exclusive — может быть 1 кадр разницы. Проверить когда будет визуальное тестирование | Low |

---

## From PR#16 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | DetailedResult ранние return с дефолтами | Убедиться, что `DetailedResult(...)` на ранних return (ошибки load/decode/validate/compile) создаётся с безопасными дефолтами: `nodeIndex = [:]`, `childrenByParent = [:]`, `rootNodes = []`, `sceneIRJson = nil`. На девайсе работает — скорее всего уже так, но важно не сломать | Low |
| 2 | Mat3.cgAffineTransform swap b/c | В `cgAffineTransform` выглядит как swap b/c: `CGAffineTransform(a: a, b: c, c: b, d: d, tx: tx, ty: ty)`. Если нигде не используется — ок. Если будет использоваться позже — перепроверить корректность | Low |

---

## From PR#17 Review

| # | Item | Notes | Priority |
|---|------|-------|----------|
| 1 | ImageResolver общий кэш между файлами | Сейчас `loadImagesOnce()` создаёт новый `ImageResolver` каждый раз (пусть и редко) и его внутренний cache не используется между файлами. Если захотим общую кеш-стратегию — можно сделать `@StateObject resolver` и кэшировать по URI между разными файлами | Low |

---

## Future Work (Not Started)

| # | Item | Description | Priority |
|---|------|-------------|----------|
| 1 | Lottie/Animation parsing | Парсинг Lottie JSON файлов, создание shape/precomp нод из анимаций | Done ✅ (PR#10) |
| 2 | Crop/masks для cover | Реальный crop для cover режима через masks/matte или clip | Medium |
| 3 | fit/cover/crop математика | Полная математика вписывания с offset по осям | Medium |
| 4 | w/h защита от 0 | В buildImageResource() добавить минимум 1 для w/h (защита от 0) | Low |
| 5 | Background block compilation | Компиляция background блока в SceneIR (сейчас только mediaBlocks) | Medium |

---

## Technical Debt

| # | Item | Description | Priority |
|---|------|-------------|----------|
| 1 | Mask/TrackMatte cleanup | Структуры определены в SceneIR.swift но не используются. Удалить или интегрировать | Low |
| 2 | Test coverage gaps | Нет интеграционных тестов CLI (только unit тесты CLIParser) | Low |

---

## Notes

- Все замечания из PR review с пометкой "не блокер" добавляются сюда
- Priority: High = следующий PR, Medium = скоро, Low = когда-нибудь
- Done ✅ = выполнено, можно убрать при следующей ревизии
