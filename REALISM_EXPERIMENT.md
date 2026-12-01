# RealityKit realism 0.6.0

Работа ведётся в ветке `realitykit-realism-0.6.0` поверх `6da9874`.

- `46d04cd` добавляет руление с учётом скорости и направления, коллизии по форме кузова, три роли в машине и высадку с проверкой свободного места.
- `5b7c53e` включает три анимированных человеческих модели, переориентированный седан, карты материалов города, HDR и упрощённую пальму. [Источники и лицензии](ASSETS.md)
- `fdba243` поднимает версию до 0.6.0 (сборка 9), включает проверку офлайн-ресурсов и сценарии захвата кадров.
- `ce76d8e` обновляет оформление улиц и подключает компиляцию HDR-окружения.

[macOS CI для `ce76d8e`](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009) прошёл 21 тест GameCore, сборку для симулятора и сборку arm64 для iPhone. Сценарии симулятора зафиксировали ходьбу с двумя спутниками, припаркованную машину и движение с тремя занятыми местами. На этой сборке загружался `street-sedan`, три рига и HDR. [Кадры симулятора](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009/artifacts/15429244167) · [Неподписанный IPA](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46527107009/artifacts/15430506650)

Валидация открытого Mustang, видимости пассажиров в модели кабриолета и измерение производительности на физическом iPhone остаются открытыми. В этой сборке переходы между ходьбой и сидением используют смешивание поз и плавное изменение положения. Сборка требует подписи AltStore при установке.

---

# RealityKit realism 0.4.0 (native 0.3.0 baseline)

Base: 53edbc7cd34fba92f6f9d499f628ca86ff0e608e on graphics/urban-realism-phase-1. Source declares version 0.3.0 build 6, matching the supplied IPA metadata; binary equivalence is not proven. Preserves all 0.3.0 gameplay source, city layout, vehicles, NPCs, companions, shop and T-Rex. Only CityArt, CityScene lighting, version metadata and build trigger change. Existing 0.3.0 and previous experiment remain intact.

Adds batched road wear and drains, roof parapets, distinct glass material, less saturated greenery and adjusted daylight. No external models or photographic textures yet. Manual native iOS workflow only, to avoid automatic use of billed macOS minutes. Build and device rendering not verified.
