# Ресурсы Mini Street City 0.6.0

Ресурсы из этой ведомости входят в исходники приложения и работают офлайн. GitHub Actions проверяет файлы моделей и текстур до сборки и сравнивает их с файлами внутри IPA.

| Ресурс в приложении | Источник и авторы | Лицензия и обработка |
| --- | --- | --- |
| `mustang-gt-convertible.usdz` | [Ford Mustang GT 2019, broawz.n.nove / Sketchfab](https://sketchfab.com/3d-models/ford-mustang-gt-2019-5b737fd21a5f432080ee32b12cf26a37), [салон Red four-door sedan, Innerscene](https://www.innerscene.com/tools/library/3d-parts/red-four-door-sedan-1d32e180) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) для кузова, CC0 для донорской геометрии салона. Кузов S550 адаптирован под открытый верх. Добавлены четыре сиденья, руль, приборная панель, опоры для трёх персонажей, подвижные двери и колёса, тёмно-зелёная краска металлик с PBR-материалом. 109 468 треугольников в 36 группах материалов. Перед оптимизацией совмещены общие вершины окрашенных панелей и пересчитаны нормали для ровных бликов. Салон адаптирован из донорской модели и не повторяет заводскую отделку Ford. |
| `ferrari.usdz` | [Ferrari 458 by vicent091036 / three.js](https://github.com/mrdoob/three.js/blob/dev/examples/models/gltf/ferrari.glb) | [CC BY 4.0 согласно реестру three.js](https://github.com/mrdoob/three.js/issues/23089#issuecomment-1001258942). Подготовлены ориентация, масштаб и базирование. Геометрия упрощена до 85 613 треугольников и 17 групп материалов. |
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


Исходный кузов Mustang взят из [архива Objaverse](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-136/5b737fd21a5f432080ee32b12cf26a37.glb), SHA-256 `174f7051032bb5fd91828a8764ae88f1f1a32f39160cf9e216e807c2dfc43058`. Донорский GLB Innerscene имеет SHA-256 `f7420509dc0baeed9c193208f726eecc9e7a1b84d3463f64ed912cc992d9f7e3`. Подготовка выполняется с Blender 4.5. [Скрипт конвертации Mustang](Tools/Realism/prepare-mustang.py)

Исходный GLB Ferrari имеет SHA-256 `cafe3f48da6797aa9bde75ca768bc5b57db366575fd233e90df186ae988a876e`. [Скрипт конвертации Ferrari](Tools/Realism/convert-ferrari.py)

## Stage 2 provisional age-12 preview assets
The 0.6.2 (16) CI-only preview replaces the three existing character USDZs in the isolated build checkout with candidates generated using the same pinned Ara/MakeHuman/CMU pipeline and source attribution above. Original authored yellow bucket hat and seam: Tools/Realism/ministreet-bucket-hat.ts, project-authored geometry. Generated clothing uses the pinned Ara procedural material tools; no facial photographs or external face assets were used. GLB generation run 46725526238, USDZ conversion run 46726404192, preview packaging run 46728401309. Original bundled assets in Git are unchanged; candidate likeness and visual seating remain unverified.

Stage 3 landscape addition: project-authored procedural ornamental leaf geometry and storefront variations in MiniStreetCity/CityArt.swift. Existing CC0 palm asset and PBR maps retain the attribution above; no new third-party assets.

Stage 4 intermediate special vehicle meshes and motion: project-authored procedural fictional tank and helicopter preview geometry in MiniStreetCity/CityExtras.swift; no external assets introduced, not final licensed-model replacements.

Stage 4 audio pass: original generated mono PCM waveforms in MiniStreetCity/GameAudio.swift, no external recordings or music. Runtime synthesis is offline; sound quality requires listening on device.

Stage 4 street vehicle pass: original procedural rim, spoke, steering pivot and side detail geometry in StreetCarArt.swift / CityExtras.swift. Existing source assets unchanged; not final licensed replacements.

Stage 5 cosmetic damage: original procedural scuff and crack marks, reversible runtime material/transform variations in VehicleDamageArt.swift. No original Mustang USDZ modifications or additional external resources.

Stage 6 intermediate kaiju: original cross-section body geometry, dorsal plates and articulated tail/limb/head shapes in BossPreview.swift, original procedural animation policy in BossVisualMotion.swift. No downloaded monster meshes or movie assets; not a final cinematic model.

Stage 6 destruction/audio: original procedural facade marks, decorative rubble and bounded debris/dust in BuildingDestructionArt.swift; synthesized original roar and collapse effects in GameAudio.swift. No third-party movie sounds or assets.

Stage 6 surface refinement and charge cue: project-authored denser cross-section mesh relief and runtime dorsal plate material switching. No new textures or third-party assets.

0.7.7 Mustang paint correction: runtime red metallic tint #BC172B applied exclusively to recognized single-material body groups, stored as pristine damage baseline; bundled green-source USDZ unchanged. Export script red color updated for future exports. Existing license/attribution unchanged.

0.7.8 clear-day presentation: retained licensed HDR lighting resource, separate blue background, adjusted directional light configuration and coastal palette, original batched decorative flower meshes inside existing palm beds. No new external assets.

## Stage 6 textured boss

`MiniStreetCity/boss-reptile.usdz` adapts [Tyrannosaurus Rex Lowpoly by pikabobalex](https://sketchfab.com/3d-models/tyrannosaurus-rex-lowpoly-516dbe9717554e74b0bfcbb77a431b17) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The adapted mesh adds original dorsal scutes, mobile PBR materials, reduced textures, a canonical skeleton and gameplay markers for the muzzle and feet. Adaptation attribution accompanies the app in `ThirdPartyNotices.txt`.

The [Objaverse source GLB](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-090/516dbe9717554e74b0bfcbb77a431b17.glb) has SHA-256 `e7687aeb38bc13f5bc8a5aeef71c1ff060904c0fdd19e3abe486940ced0f9d47`. The [preparation](Tools/Realism/prepare-boss-reptile.py) and [packaging](Tools/Realism/package-boss-reptile.py) scripts use Blender and OpenUSD. The bundled asset is 2,824,783 bytes, with 14,166 triangles, 41 skin joints, 11 skinned meshes, six authored materials and four embedded PNGs. The hide albedo is 512², its normal map is 1024², and the eye albedo and normal maps are 128² each. Neutral width, height and depth are 7.97 × 15.61 × 22.29 m. The USDZ carries a two-key neutral skin clip. The game drives joint poses from `BossVisualMotion` for walking, warning, breath, shove, tail sweep and defeat.

## Stage 4 light helicopter

`MiniStreetCity/light-helicopter.usdz` adapts [Light Helicopter v1 LOD1 by tevy.dev](https://tevy.dev/models/light-helicopter) under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The [pinned GLB](https://tevy.dev/models/light-helicopter/v1/lod1.glb) records CC0 in its embedded copyright and has SHA-256 `95020b551141f45da070d03e0932bc8d0602494a657c048a920f42e526dae2d8`. The author describes a generic light helicopter. The import retains the cockpit, skids, airframe and separate main and tail rotors. It uses USD Preview Surface opacity for the tinted canopy.

The USDZ is 2,344,514 bytes and includes 21,926 triangles in five meshes and three embedded 1024² PBR maps. The uniform scale matches the previous 5.8 m main rotor sweep. The ground origin is at the skids, with Y up and the nose along −Z. Main and tail pivots are at `(0, 1.642, 0)` and `(0.151, 1.140, 3.658)` m, with local Y and X rotation axes respectively. SHA-256 `02c710ebfc43b9783d0ddc1cbc817992b0efefad5dc63a29a9cd36f582d15bb4`.

To regenerate the resource, use [the GLB unpacker](Tools/Realism/unpack-light-helicopter.mjs) with `meshoptimizer@0.24.0`, then convert each extracted `.ktx2` to its corresponding `.png` using `ktx extract --transcode rgba8 input.ktx2 image.png` from KTX Software 4.4.2. Run [the Blender 4.5 preparation script](Tools/Realism/prepare-light-helicopter.py) on the decoded `helicopter.gltf`, then [the OpenUSD packaging script](Tools/Realism/package-light-helicopter.py) on the resulting `.usdc`. Decoders are needed at export time only.

## Stage 4 battle tank

`MiniStreetCity/battle-tank.usdz` adapts [Main Battle Tank v1 LOD1 by tevy.dev](https://tevy.dev/models/main-battle-tank) under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). It depicts a generic main battle tank. The [pinned GLB](https://tevy.dev/models/main-battle-tank/v1/lod1.glb) has SHA-256 `faf1f4cf68c72783a5e4ac22020adb3160fee3161727385bb4578a78c3e89bed`.

The adaptation keeps the turret, barrel, road wheels and painted PBR surfaces, uses a uniform 0.455 scale, and puts the nose along −Z with Y up. The hull is 1.72 m wide and 3.60 m long. The package contains 15,395 triangles including one reusable 32-triangle track module. It embeds 1024² albedo and normal maps and a 512² roughness map. Each runtime track uses 40 copies of the original paired plates and pins along a 6.94 m path sampled from the source track geometry. The USDZ is 2,285,270 bytes, SHA-256 `f538468e08187f7b84d92d31b848fbf848f73f723810d9d207b89856c7705b59`. The full rendered tank with all 80 modules uses 17,923 triangles. The companion `battle-tank-tracks.json` stores the path and visual pivot metadata.

Decode the GLB and its maps with the same tools as the helicopter. Use [the tank Blender 4.5 exporter](Tools/Realism/prepare-battle-tank.py) for the `.usdc` and track metadata, then [the OpenUSD packaging script](Tools/Realism/package-battle-tank.py) to validate and package the asset.
