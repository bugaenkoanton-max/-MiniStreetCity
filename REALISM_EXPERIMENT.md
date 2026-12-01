# RealityKit realism 0.6.0

Работа ведётся в ветке `realitykit-realism-0.6.0` поверх `6da9874`.

- `46d04cd` добавляет руление с учётом скорости и направления, коллизии по форме кузова, три роли в машине и высадку с проверкой свободного места.
- `5b7c53e` включает три анимированных человеческих модели, переориентированный седан, карты материалов города, HDR и упрощённую пальму. [Источники и лицензии](ASSETS.md)
- `fdba243` поднимает версию до 0.6.0 (сборка 9), включает проверку офлайн-ресурсов и сценарии захвата кадров.
- `ce76d8e` обновляет оформление улиц и подключает компиляцию HDR-окружения.

[macOS CI для `ce76d8e`](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009) прошёл 21 тест GameCore, сборку для симулятора и сборку arm64 для iPhone. Сценарии симулятора зафиксировали ходьбу с двумя спутниками, припаркованную машину и движение с тремя занятыми местами. На этой сборке загружался `street-sedan`, три рига и HDR. [Кадры симулятора](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009/artifacts/15429244167) · [Неподписанный IPA](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009/artifacts/15430506650)

## Mustang и персонажи

- `f7ed28e` добавляет красный открытый Mustang S550, адаптированный из лицензионной модели купе 2019 года, и модель Ferrari 458. Салон Mustang собран из донорской геометрии CC0. См. [ASSETS.md](ASSETS.md).
- `ff937a4` исправляет разрывы и неровные блики рядом с фарами и на капоте. Сетка Mustang содержит 109 468 треугольников и 36 групп материалов.
- `c0b605a` исправляет ориентацию ригов и оси вращения дверей и колёс. Игровой кадр сборки 10 показал, что импортированные точки сидений наследуют поворот Blender. Ориентация ригов теперь следует координатам машины, а позиция берётся из модели.
- `64a58fa` увеличивает угол открытия передних дверей до 73° и прекращает анимацию выхода, если спутник уже начал обходить машину. Кадры сборки 12 показали пересечения с дверью и задней панелью на промежуточных позах.

[Сборка 12 и пять игровых кадров](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46587056650) подтвердили, что при движении Даня, Толик и Рома сидят прямо и видны в открытом автомобиле. В симуляторе также проверены ходьба, стоянка и открытие водительской двери при посадке и высадке.

[Сборка 0.6.0 (13), `64a58fa`](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46587908325) прошла 21 тест GameCore, компиляцию для симулятора и сборку arm64 для iPhone. IPA успешно распаковывается, содержит все модели и текстуры и не содержит подписи или профиля. SHA-256 `3f6953bb003e775824720fb34df3656d3b896f0d5c0de6a3f3b0a7fe01c20817`. [Архив с IPA](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46587908325/artifacts/15458351231)

Просмотрены пять игровых кадров этой сборки. При движении видны три персонажа, верх открыт, колёса стоят на дороге. В кадре высадки Толик проходит позади машины без пересечения с задней панелью. В отдельных фазах посадки или выхода колено и кисть Дани всё ещё пересекают панель двери. Эти фазы требуют подгонки клипов к геометрии Mustang. [Кадры симулятора](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46587908325/artifacts/15458356938)

Проверка на физическом iPhone и установка через AltStore остаются открытыми. В существующем городе нет склонов для проверки дорожной физики на уклоне. Рома использует плавный переход между стоячей и сидячей позами. Проход Ромы на задний ряд со складыванием переднего сиденья отдельно не анимирован. Другие варианты транспорта доступны с прежними моделями.

## Зелёный Mustang

В `d39fd31` краска кузова изменена на тёмно-зелёный металлик. Сравнение слоёв OpenUSD проверило изменение одного параметра цвета. Сборка 0.6.0 (14) прошла 21 тест GameCore, компиляцию для симулятора и сборку arm64 для iPhone. IPA проверен по SHA-256 `df28c45670217c7c0ff1359f7339dfba916c3163ac3f5861eb87599a4760a98b`. [Архив IPA](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46702313901/artifacts/15516422393)

---

# RealityKit realism 0.4.0 (native 0.3.0 baseline)

Base: 53edbc7cd34fba92f6f9d499f628ca86ff0e608e on graphics/urban-realism-phase-1. Source declares version 0.3.0 build 6, matching the supplied IPA metadata; binary equivalence is not proven. Preserves all 0.3.0 gameplay source, city layout, vehicles, NPCs, companions, shop and T-Rex. Only CityArt, CityScene lighting, version metadata and build trigger change. Existing 0.3.0 and previous experiment remain intact.

Adds batched road wear and drains, roof parapets, distinct glass material, less saturated greenery and adjusted daylight. No external models or photographic textures yet. Manual native iOS workflow only, to avoid automatic use of billed macOS minutes. Build and device rendering not verified.
