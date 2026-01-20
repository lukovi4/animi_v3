Ниже — полное, чёткое ТЗ для PR#27. Он закрывает “мёртвый флаг --mode full” и одновременно включает cleanup из PR#26 (path validation и константы).

⸻

PR#27 — Убрать/доделать --mode full + Cleanup Path/Loader

Цель PR
	1.	Устранить ситуацию, когда CLI/код заявляет режим --mode full, но он не поддерживается (мёртвая фича).
	2.	Привести bundle path-validation и loader-константы в согласованное, чистое состояние без ложных правил и без потенциальных багов.

⸻

Часть A — --mode full: решение и реализация

Требование A1: не должно быть “мёртвых” флагов в CLI

Сейчас пользователь может увидеть/использовать --mode full, но получит “not supported”. Это нельзя оставлять.

Вариант реализации (выбрать один, приоритет — Option 1):
Option 1 (предпочтительно): удалить --mode из CLI и кода полностью, оставить только один режим (рабочий).
Option 2: реально реализовать --mode full (только если это укладывается в PR без расползания и без новых абстракций; скорее всего не укладывается — поэтому Option 1).

➡️ Для PR#27 выбираем Option 1.

A2: Что конкретно сделать (Option 1)
	1.	В tve-tool:
	•	удалить парсинг --mode и любые упоминания full/selected (help/usage тоже).
	•	если есть команда, где --mode присутствует — оставить один “дефолтный” путь без флагов.
	2.	В Importer:
	•	удалить enum/тип/ветки кода, связанные с mode full/selected (если не используются).
	3.	Тесты/фикстуры:
	•	обновить CLI tests (если есть) и/или snapshot tests (если есть) так, чтобы --mode не фигурировал.
	•	если прямых CLI tests нет — достаточно unit/интеграционного теста на отсутствие mode в usage string (если usage вообще тестируется). Иначе просто обновить usage.

Acceptance Criteria A:
	•	tve-tool --help/usage не содержит --mode.
	•	Нигде в коде нет сообщений “full not supported”.
	•	Сборка и тесты зелёные.

⸻

Часть B — Cleanup: Path validation в TemplateBundleLoader

B1: Исправить validateRelativePath (не блокер в PR#26, но обязателен в PR#27)

Сейчас проверка path.contains("..") слишком грубая и может отклонять легальные имена.

Нужно:
	1.	Проверять traversal по компонентам пути, а не substring:
	•	Разбить путь на компоненты и запретить компонент ".." и "." (точка — тоже лучше запретить как компонент).
	•	Пример: URL(fileURLWithPath: path).pathComponents
	2.	Запретить backslash \ как альтернативный разделитель (security/portability).
	3.	Запретить пустые компоненты и ведущие слэши уже покрываются “absolute path” проверками, но оставить явные проверки:
	•	абсолютные пути: hasPrefix("/"), hasPrefix("~"), contains(":") — оставить, но contains(":") применить осторожно (см. ниже).
	4.	Уточнить правило про ::
	•	На Unix : не делает путь абсолютным, но на Windows это drive letter (C:).
	•	Мы в проекте целимся под Apple, но инструмент может гоняться и в CI.
	•	Поэтому: запретить : только если он в начале или во 2-й позиции как C: (regex ^[A-Za-z]:), а не “в любой позиции”.

Acceptance Criteria B:
	•	Добавлены unit-тесты на path validation:
	•	разрешено: a..b.json
	•	запрещено: ../anim.json, animations/../anim.json, /abs.json, ~/.json, C:\x или C:anim.json, animations\anim.json
	•	Логика не ломает существующие tests PR#26.

⸻

Часть C — Cleanup: константы animationsDir/imagesDir (убрать вводящую в заблуждение структуру)

C1: привести TemplateBundleLoader к честному контракту

Сейчас:
	•	В комментариях bundle structure есть animations/ и images/
	•	В коде резолв идёт прямо bundleURL + relativePath, а animationsDir/imagesDir фактически не используются.

Нужно выбрать один путь (предпочтителен Option 1):
Option 1 (предпочтительно): оставить контракт “resource paths — относительные от bundle root”, а animationsDir/imagesDir удалить как неиспользуемые.
Option 2: использовать animationsDir/imagesDir для автоподстановки при basename (anim-1.json → animations/anim-1.json), но это добавляет неявность и может конфликтовать со спекой — не надо в PR#27.

➡️ Для PR#27 выбираем Option 1.

Acceptance Criteria C:
	•	Удалены неиспользуемые animationsDir/imagesDir (или любые константы, которые не участвуют ни в резолве, ни в тестах).
	•	Док-комментарии обновлены: явно сказано “paths are relative to bundle root; recommended to include subfolders explicitly”.

⸻

Часть D — CLI/Docs polish (маленькое, но обязательно)

D1: Обновить usage/help и README/ONBOARDING (если там упоминается --mode)
	•	Удалить упоминание --mode full.
	•	Добавить пример использования:
	•	tve-tool compile-template-bundle <bundle> <out.json>

Acceptance Criteria D:
	•	Документация не врёт про флаги и режимы.

⸻

Ограничения (что нельзя делать в PR#27)
	•	Не добавлять новые уровни абстракций (DI, сервис-локаторы, “pipeline framework”).
	•	Не расширять Lottie subset.
	•	Не менять TemplateToSceneIRCompiler (кроме если нужно убрать мёртвые mode-ветки).
	•	Не трогать Renderer/Preview.

⸻

Ожидаемые изменения по файлам (ориентир)
	•	Sources/tve-tool/main.swift — убрать --mode, обновить usage.
	•	Sources/Importer/* — удалить mode-типы/ветки.
	•	Sources/Importer/TemplateBundleLoader.swift — исправить validateRelativePath, удалить неиспользуемые dir-constants, обновить комментарии.
	•	Tests/ImporterTests/TemplateBundleImporterTests.swift — добавить тесты на новые кейсы path validation.
	•	Docs (ONBOARDING.md, README.md или DEVELOPMENT.md) — убрать --mode упоминания.

⸻

Definition of Done PR#27
	•	swift test зелёный.
	•	В CLI нет --mode и нет сообщений “full not supported”.
	•	validateRelativePath безопасен и корректен (компоненты, backslash, drive-letter C:).
	•	Константы/комменты loader соответствуют реальному поведению.
	•	Обновлена документация.

⸻

Если программист пришлёт PR#27 — я буду принимать строго по DoD выше, и отдельно просмотрю, чтобы нигде не осталась “вторая правда” про режимы или пути.