# Ресурсы Mini Street City 0.6.0

Ресурсы из этой ведомости входят в исходники приложения и работают офлайн. GitHub Actions проверяет файлы моделей и текстур до сборки и сравнивает их с файлами внутри IPA.

| Ресурс в приложении | Источник и авторы | Лицензия и обработка |
| --- | --- | --- |
| `street-sedan.usdz` | [Red four-door sedan (USDZ), Innerscene](https://www.innerscene.com/tools/library/3d-parts/red-four-door-sedan-usdz-76decb20) | CC0. Исходная геометрия кузова и салона, 132 082 треугольника. Поворот в Y-up и −Z вперёд, основание на Y=0, объединение 304 исходных мешей в 27 групп материалов с отдельными колёсами. Точки посадки получены из мешей подушек. Почти однотонные исходные карты заменены средними цветами в PBR-материалах. |
| `asphalt.jpg`, `asphalt-normal.jpg` | [Asphalt 02, Rob Tuytel / Poly Haven](https://polyhaven.com/a/asphalt_02) | CC0. Цветовая карта 1024², нормали OpenGL 512². |
| `concrete.jpg`, `concrete-normal.jpg` | [Concrete Wall 008, Charlotte Baglioni и Dario Barresi / Poly Haven](https://polyhaven.com/a/concrete_wall_008) | CC0. Цветовая карта 1024², нормали OpenGL 512². |
| `brick.jpg`, `brick-normal.jpg` | [Brick Wall 001, Dimitrios Savva и Rob Tuytel / Poly Haven](https://polyhaven.com/a/brick_wall_001) | CC0. Цветовая карта 1024², нормали OpenGL 512². |
| `danya.usdz`, `tolik.usdz`, `roma.usdz` | [Ara 3D Gen, Joshua Olatunde и участники проекта, 7c9659b](https://github.com/olatunde85/3d-gen/tree/7c9659b), [MakeHuman Community](https://static.makehumancommunity.org/about/license.html), [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu/) | MIT для инструмента Ara, CC0 для геометрии и материалов MakeHuman. Ходьба и бег используют захват движения CMU, встроенный в анимированные игровые модели. Положение за рулём, позы пассажиров, моргание и мимика собраны для этих персонажей. Каждый ресурс содержит скелет из 69 суставов, единый таймлайн и текстуры до 1024². |
| `street-tree.usdz` | [Palm, light, Innerscene](https://www.innerscene.com/tools/library/3d-parts/palm-light-20c2a70c) | CC0. Упрощены листья и кольца ствола, объединены меши с совместимыми материалами. |
| `DowntownDaylight.skybox/DowntownDaylight.hdr` | [Kloofendal 38d Partly Cloudy (Pure Sky), Greg Zaal и Jarod Guest / Poly Haven](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky) | CC0. Исходный HDR 1024×512. |

Карты Poly Haven скачаны с официального CDN по URL из API Poly Haven. Цветовые карты сохранены в JPEG с качеством 84. Карты нормалей уменьшены с 1024² до 512² и сохранены в JPEG с качеством 87 и цветовой дискретизацией 4:4:4. [Лицензия Poly Haven](https://polyhaven.com/license)

Исходный архив седана имеет SHA-256 `773aabe54962c4421c4e93f2e133928460dab9badca4dea08b5e8ddb8f49e5e3`. Для повторного экспорта используется `Tools/prepare-street-sedan.py` с OpenUSD, NumPy и Pillow. Этот инструментарий нужен только при изменении модели.

Модели людей созданы с параметрами лиц и пропорций для каждого персонажа. Одежда опирается на цвета и образы предыдущей версии. Исходные лицевые фотографии не использовались. Повторный экспорт персонажей и пальмы описан в скриптах `Tools/Realism/`. Условия лицензии Ara приведены в `MiniStreetCity/ThirdPartyNotices.txt`. Данные движения CMU собраны при поддержке NSF EIA-0196217.
