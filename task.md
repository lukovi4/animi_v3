Пока не принимаю PR#23 в текущем виде — вижу риск критического бага с “двойным/многократным canvasScale” и неподходящий формат теста.

Главный блокер: canvasScale может применяться много раз

В computeLocalTransform() ты теперь делаешь:
	•	px = p * canvasScale
	•	sx = s * canvasScale

Но computeLocalTransform() вызывается для каждого узла по цепочке родителей (root → mb → img …).
Это означает: если у родителя s по умолчанию [1,1], то он тоже получит * canvasScale, и дальше ребёнок ещё раз получит * canvasScale.

Итог: масштаб может стать canvasScale^N, где N — глубина. Это легко “случайно работает” на одном кейсе, и ломается на другом.

Твой unit-test в Mat3.runTransformUnitTests() как раз не моделирует реальную цепочку, потому что parent у тебя без scale, а в реальном computeLocalTransform родитель бы получил scale * canvasScale.

✅ Правильная цель MUST-2 была: canvasScale должен применяться ровно один раз на всю сцену, а не “в каждой ноде”.

Как сделать правильно (рекомендую)

Вариант “глобальный scale” (самый безопасный):
	•	Установить parentTransform на корне как Mat3.scale(canvasScale, canvasScale)
	•	Тогда внутри computeLocalTransform():
	•	px = p (без canvasScale)
	•	sx = s (без canvasScale)
	•	ax = a (без canvasScale)
	•	Формула остаётся: parent * T(p) * R * S * T(-a)
И canvasScale применится один раз, через корневой parent.

Это же автоматически чинит и “unit mismatch”, и убирает риск многократного масштабирования.

Блокер 2: тест — не unit test

Mat3.runTransformUnitTests():
	•	живёт в DeviceSmokeApp/Mat3.swift,
	•	запускается только в DEBUG,
	•	делает print и assertionFailure,
	•	не интегрирован в swift test.

❌ Это не принимаю как MUST-3.

✅ Нужно:
	•	перенести в XCTest (например Tests/DeviceSmokeAppTests или отдельный MathTests таргет, либо если у вас нет тест-таргета для app — сделать минимальный)
	•	тест должен проверять именно ту математику, которая реально используется (computeLocalTransform/worldTransform с родителями).

Что можно оставить

Идея “anchor не умножать на canvasScale” — верная.
Также верно убрать “double scale” из drawNode (localRect в ресурсных пикселях).

Но реализация MUST-2 / MUST-3 сейчас недостаточно надёжна.

⸻

Что делать программисту дальше

✅ Пусть продолжает, но как PR#23-fixup перед ревью/мержем:

PR#23-fixup MUST
	1.	Перенести canvasScale в одну точку (рекомендую: root parentTransform = scale(canvasScale)) и убрать canvasScale из per-node px/sx.
	2.	Убедиться, что нигде больше canvasScale не применяется (ни в CGContext, ни в size/localRect).
	3.	Сделать XCTest-тест:
	•	цепочка mb(parent) + img(child) с anchor+scale
	•	ожидаемый tx/ty и (желательно) масштаб матрицы
	4.	После этого — короткий device-check (фото в центре слота).

После этих правок — приму PR#23.