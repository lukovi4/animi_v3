Не принимаю PR#16 “как есть” — есть 2 блокера по корректности, из-за которых инспектор/превью будут вводить в заблуждение. Всё остальное — ок и по духу верно.

Блокер 1 — неверная логика “Pipeline stages” в UI

Сейчас у тебя:

stageRow("lottie_validate", passed: result.testResult.stage != .lottieValidate || result.testResult.stage == .success)

Это даёт ложные галочки, например если decode упал, lottie_validate всё равно покажется ✅ (потому что stage != .lottieValidate).

Как правильно (требование):
	•	Стадия считается пройденной, только если пайплайн дошёл хотя бы до следующей стадии, или success.
	•	Если упали на decode — остальные стадии должны быть ❌/не выполнены.

Фикс (вариант А, простой):
В DetailedResult добавить lastStage: Stage (или использовать testResult.stage как “stage where stopped”) и сделать хелпер:
	•	decodePassed = (lottie != nil)
	•	lottieValidatePassed = decodePassed && (stage != .lottieValidate) && (stage != .decode)
	•	compilePassed = (sceneIR != nil)
	•	sceneIRValidatePassed = (stage == .success)

(или сделать явный порядок стадий и сравнение по ordinal).

Блокер 2 — Preview рисует не в renderOrder

Сейчас превью рисует через обход дерева (rootNodes → children), а порядок рендера в SceneIR задаётся строго sceneIR.renderOrder.

В итоге:
	•	на сложных кейсах stacking будет не как в SceneIR,
	•	а значит превью “врёт”.

Как правильно (требование):
	•	Рисуем по sceneIR.renderOrder (сзади → вперёд).
	•	Для каждого node считаем world transform через цепочку родителей.

Фикс:
	•	В PreviewCanvas:
	•	цикл for id in sceneIR.renderOrder { nodeIndex[id] }
	•	worldTransform(node) = worldTransform(parent) * localTransform(node)
	•	кешировать worldTransform по id, чтобы не пересчитывать.

⸻

Всё остальное — принимаемо

✅ DetailedResult, sceneIRJson pretty+sorted, nodeIndex/childrenByParent/rootNodes, Mat3, вкладки Inspector/Preview/JSON, тесты на валидность JSON — ок.

Что делаем дальше
	1.	PR#16 fix-коммит (в этом же PR):
	•	поправить stage-индикацию
	•	перевести Preview на renderOrder
	2.	После этого — я принимаю PR#16.
	3.	Следующий PR после принятия: PR#17 “Load real images from bundle:// URI” (но уже на базе корректного превью).

Если хочешь — могу прямо в таком же формате, как раньше, оформить короткое “PR#16-fix ТЗ” для программиста.