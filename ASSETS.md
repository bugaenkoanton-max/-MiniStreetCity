# Ресурсы Mini Street City 0.6.0

Ресурсы из этой ведомости входят в исходники приложения и работают офлайн. GitHub Actions проверяет файлы моделей и текстур до сборки и сравнивает их с файлами внутри IPA.

| Ресурс в приложении | Источник и авторы | Лицензия и обработка |
| --- | --- | --- |
| `mustang-gt-convertible.usdz` | [Ford Mustang GT 2019, broawz.n.nove / Sketchfab](https://sketchfab.com/3d-models/ford-mustang-gt-2019-5b737fd21a5f432080ee32b12cf26a37), [салон Red four-door sedan, Innerscene](https://www.innerscene.com/tools/library/3d-parts/red-four-door-sedan-1d32e180) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) для кузова, CC0 для донорской геометрии салона. Кузов S550 адаптирован под открытый верх. Добавлены четыре сиденья, руль, приборная панель, опоры для трёх персонажей, подвижные двери и колёса, тёмно-зелёная краска металлик с PBR-материалом. 109 468 треугольников в 36 группах материалов. Перед оптимизацией совмещены общие вершины окрашенных панелей и пересчитаны нормали для ровных бликов. Салон адаптирован из донорской модели и не повторяет заводскую отделку Ford. |
| `ferrari.usdz` | [Ferrari 458 by vicent091036 / three.js](https://github.com/mrdoob/three.js/blob/dev/examples/models/gltf/ferrari.glb) | [CC BY 4.0 согласно реестру three.js](https://github.com/mrdoob/three.js/issues/23089#issuecomment-1001258942). Подготовлены ориентация, масштаб и базирование. Геометрия упрощена до 85 613 треугольников и 17 материалов. 17 декабря 2026 г. уже оптимизированные грани разделены по четырём исходным колёсным группам: геометрия, UV, нормали, порядок обхода и привязки материалов в нейтральной позе сохранены. Тормозные группы поворачиваются с рулением, но не вращаются с колесом. |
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

## Stage 4 — G-Class street SUV, 0.8.10 (71)

`MiniStreetCity/g-class.usdz` contains an original MiniStreetCity model and three original PNG textures, authored for this project in Blender. The geometry, grille detail, tread, enamel grain and registration artwork are generated by [the source script](Tools/Realism/make-g-class.py). No supplier CAD, downloaded car mesh, logo image, font file or reference photograph is bundled. The original artwork is dedicated under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Mercedes-Benz and its emblem identify the depicted vehicle. The dedication covers the project's authored work and grants no trademark rights.

The package stores a Y-up USD scene in metres. At the game's street-car scale it measures 1.964 m across the mirrors, 1.662 m high and 3.611 m long including the spare. Its nose points down −Z. All four tyres rest at Y=0. Their 0.370 m rolling radius and 2.080 m axle spacing match the driving animation. Wheel groups and the two bumper assemblies have independent origins. Static geometry is batched by finish and damage role.

The 4,739,493-byte USDZ contains 36,568 triangles, 48 mesh batches, 15 PBR finishes, two 256 × 256 colour textures (paint and tread), and a 256 × 64 plate. SHA-256 `e5cf09beea2b5b0dd2db189e5345d33b64dff243ffdfd923ffc83a1e429cd90b`. The [studio views](docs/media/G-Class-build71.jpg) were rendered in Blender from geometry, split normals, UVs and materials read from the delivered USDZ.

From the project root, rebuild with `blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-g-class.py -- MiniStreetCity/g-class.usdz` (Blender 4.3.2 with Pillow), and check with `python3 Tools/Realism/check-g-class.py MiniStreetCity/g-class.usdz`. Both operations work offline.

## Stage 4 — Lada sedan, 0.8.11 (72)

`MiniStreetCity/lada.usdz` is an original MiniStreetCity interpretation of the blue four-door Lada in the game, styled after the first-generation Vesta. The [Blender authoring script](Tools/Realism/make-lada.py) defines the panel surfaces, alloy wheels, cabin, glass, lamp assemblies and surface-following damage marks. The mesh, enamel grain, tread and registration artwork are project-authored and dedicated under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The dedication concerns the original artwork. Vehicle names and marks belong to their respective owners.

The offline asset has 37,512 triangles, 47 mesh batches, 15 PBR finishes and three embedded PNG textures. It is 5,629,915 bytes. SHA-256 `7bc3f660a09bdb41784dc2e223e19a106131b2b469074b8e6801b09c1d2575e4`. At game scale it measures 1.952 m across the mirrors, 1.388 m high and 3.584 m long. The four tyre pivots sit at X ±0.810 m, Y 0.330 m and Z ±1.045 m. The bumper pivots are independent. The rear number plate is attached to the boot lid.

Rebuild with `blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-lada.py -- MiniStreetCity/lada.usdz` (Blender 4.3.2, Pillow). Validate with `python3 Tools/Realism/check_street_car.py MiniStreetCity/lada.usdz`. [Front and rear studio views of the packaged model](docs/media/Lada-build72.jpg).

## Stage 4 — classic Zhiguli, 0.8.12 (73)

`MiniStreetCity/zhiguli.usdz` is original project artwork inspired by the single-round-headlamp VAZ-2101. The [authoring source](Tools/Realism/make-zhiguli.py) constructs the ochre enamel body, vent windows, vinyl seats, optics, bright bumpers and slotted steel wheels. Original geometry and project-generated textures are dedicated under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The vehicle name identifies the design inspiration. No third-party mesh, reference photo or logo image is included.

In game metres the vehicle is 3.562 m long, 1.853 m wide including its driver-side mirror, and 1.389 m high. Wheels have 0.310 m rolling radius, 2.090 m axle spacing and 1.530 m track. Each wheel has a separate pivot. The two bumpers, chips on the paint and cracks following the windscreen surface can move or change visibility independently. USDZ size is 5,735,924 bytes (39,948 triangles, 50 mesh batches, 15 material finishes, three embedded PNGs). SHA-256 `f3c80bc4d246798239455d147f60930154f2d818aac90766457fac2247e24886`.

Build offline with Blender 4.3.2 and Pillow using `blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-zhiguli.py -- MiniStreetCity/zhiguli.usdz`. Check with `python3 Tools/Realism/check_street_car.py MiniStreetCity/zhiguli.usdz`. [Front and rear studio views](docs/media/Zhiguli-build73.jpg) are rendered from the packed geometry, UVs, normals and materials. To regenerate, run `blender -b --python-exit-code 1 -P Tools/Realism/render-street-car.py -- MiniStreetCity/zhiguli.usdz docs/media/Zhiguli-build73.jpg`.

## Stage 4 — Monster jeep, 0.8.13 (74)

`MiniStreetCity/monster-jeep.usdz` is original MiniStreetCity artwork, including the mesh, tyre tread, paint texture and fictional plate. It depicts an unbranded lifted off-road pickup and is dedicated under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The [authoring source](Tools/Realism/make-monster-jeep.py) builds the geometry offline using the project's shared Blender exporter.

The Y-up scene faces −Z. It retains the original 0.760 m rolling radius, 2.240 m track, 2.300 m axle spacing and 0.78 m nominal tyre width. The axles, springs and driveline are visible below the body. Four independent wheel nodes use the existing front steering and signed-travel roll. Both bumper pivots, paint, glass, lamps, scuffs and windshield cracks use the existing condition system. The roof rack reaches 2.511 m. The original 1.85 m circular gameplay collider is preserved, including the existing visual overhang of the large tyres. The springs are visual geometry.

The USDZ is 2,617,213 bytes, with 20,150 triangles, 41 mesh batches, 15 PBR finishes and three embedded PNGs. SHA-256 `5b3eaede4fa8862112321840cbf3766fde2a939dc7eb5e1db1a2af8d2cf1e2a7`. Rebuild from the project root with `blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-monster-jeep.py -- MiniStreetCity/monster-jeep.usdz`. Verify with `python3 Tools/Realism/check_street_car.py MiniStreetCity/monster-jeep.usdz`. [Front and rear studio views from the packaged geometry](docs/media/Monster-Jeep-build74.jpg).

## Build 77 character outfits

The source meshes and animation licences above also apply to the three revised characters. The project authored the torso fit, brim lining, stitching, original small embroidery and cotton maps. The user supplied a private visual reference. The repository and the game contain no part of that photograph.

To reproduce the finishing pass, use Python with OpenUSD 26.11, NumPy and Pillow. Run `python Tools/Realism/fit-character-outfits.py <original-character-directory> <output-directory>` on the three USDZs from build 76 (revision `5fcf13d`). Use the resulting three offline USDZs with their existing fit file. The pass reuses the source head weights, material slots, skeleton, face targets and clips. Each character has a separately named 512 × 512 colour map and tangent-space normal map for the hat.

## Build 78 character portraits and clothing

The project authored the facial and garment fitting, eyewear geometry, backpack and sling webbing, hardware, and shirt prints. The original Ara/MakeHuman mesh, material and animation credits above still apply. The reference photograph is excluded from source and shipped assets.

Run `python Tools/Realism/sculpt-character-portraits.py <build-77-character-directory> <output-directory>`. This offline tool uses OpenUSD 26.11, NumPy, SciPy, Pillow, and DejaVu Sans Condensed Bold for the rasterized shirt lettering. The font is available under the [DejaVu fonts licence](https://dejavu-fonts.github.io/License.html). No font files ship in the app.

`character-expression-offsets.npz` contains sparse vertex indices and offsets in integer micrometres derived from the pinned MakeHuman CC0 expression units through Ara. The combined source targets are jawOpen, mouthUpperUp and bilateral eyeSquint, mixed separately for the three exported rigs. Source vertices were matched in the mesh bind frame within 0.05 mm. The final expression strengths and original jaw, cheek, chin and nose sculpt are in the fitting tool.

### Roma’s jersey in 0.8.18 (79)

The short-sleeve upper garment and its fabric maps are from MakeHuman’s `male_casualsuit06`, distributed in `ara3d-data@1.2.0` under CC0. The data package credits Data Collection AB, Joel Palmius and Jonas Hauquier. The upper-arm and neckline patches use the same CC0 MakeHuman base body as the character. [Pinned Ara exporter](https://github.com/olatunde85/3d-gen/tree/7c9659bab056642ccb79c5bdf5be09067ecb4803) · [CC0 dedication](https://creativecommons.org/publicdomain/zero/1.0/)

`Tools/Realism/roma-shirt-source.npz` holds the selected shirt mesh, upper-body skin patches, UVs, normals and weights in Roma’s bind frame, with seam indices into the build-78 body. The project authored the garment fit, shoulder strap routing and lower-front print. To reproduce it, pass the original build-78 `roma.usdz`, an output path in a different directory, and the pinned data package’s `assets/textures` directory to `Tools/Realism/fit-roma-jersey.py` with OpenUSD, NumPy, SciPy and Pillow. Only the two baked 1024² garment maps ship in the game for this shirt.

### Roma’s head and smile in 0.8.19 (80)

The lower face, oral surfaces and tooth atlas derive from the same MakeHuman CC0 base, fitted using Ara 3D Gen at the pinned revision listed above. The project authored the cheek and jaw contour, lip-corner correction, enamel colour grade and the relaxed and smiling poses. Only the 3D character appears in the review image. The source photo stays private.

The underlying head fit used the MakeHuman round-head, outer/inner-cheek volume, chin angularity, width and height, and lip-width controls. The smile combines the existing corner pull, lip part and small jaw opening. A separate lower-lip correction covers the lower arch and raises both corners around the upper incisors. The fitted rest and smile endpoints are stored as micrometre offsets relative to the build-79 mesh in `Tools/Realism/roma-portrait-source.npz`. To reproduce the packed result, run `Tools/Realism/fit-roma-face.py` with the build-79 `roma.usdz` and a separate output path using OpenUSD, NumPy and Pillow. The script verifies the input mesh hash before applying the vertex correspondence.

## Build 81 — Roma’s bucket hat, sports glasses and fringe

MiniStreetCity authored the revised cloth and eyewear fit. The fringe restores part of MakeHuman’s CC0 `short03` hair from `ara3d-data@1.2.0`, using its UVs, the existing hair atlas and the same head joint as the bundled hair. The pinned data collection credits Data Collection AB, Joel Palmius and Jonas Hauquier. The source patch contains mesh and UV data. The studio comparison contains only game models. [Pinned Ara source](https://github.com/olatunde85/3d-gen/tree/7c9659bab056642ccb79c5bdf5be09067ecb4803) · [CC0](https://creativecommons.org/publicdomain/zero/1.0/)

To reproduce, export `MiniStreetCity/roma.usdz` from revision `d9a824b` and run `python Tools/Realism/fit-roma-headwear.py /path/to/build80/roma.usdz /path/to/output/roma.usdz` with NumPy and OpenUSD. The script checks the input SHA-256 and reads `roma-fringe.npz` from the same directory as the script.

## Build 82 — Roma’s dental fit and smile

The upper crowns and gum are fitted directly on the existing CC0 MakeHuman dental mesh. MiniStreetCity authored the placement and the local lip and cheek adjustments. The build-80 enamel texture is reused. The comparison contains game models.

From the project root use NumPy and OpenUSD with `python Tools/Realism/fit-roma-smile.py /path/to/build81/roma.usdz /path/to/output/roma.usdz`. The input is the bundled asset from `da7b33a`. The script uses the existing head joint assignments to locate the upper dental arch and keeps each crown rigid.


## Build 85 — Collapsing buildings and boss effects

MiniStreetCity authored the rubble mesh, exposed reinforcement and the five effect textures for this release. The original mesh and effect artwork are available under [CC0](https://creativecommons.org/publicdomain/zero/1.0/). The concrete colour and normal maps are from Charlotte Baglioni and Dario Barresi. The brick maps are from Dimitrios Savva and Rob Tuytel. All four maps are the existing project copies of Poly Haven CC0 textures. [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) · [Brick Wall 001](https://polyhaven.com/a/brick_wall_001)

`Tools/Realism/make-collapse-rubble.py` generates the Y-up, metre-scale `collapse-rubble.usdz` with NumPy and OpenUSD. Six mesh groups and three materials account for 6,269 triangles at close range. At distance only the foundation and large facing slabs remain, totaling 1,181 triangles. The thin iron bars use a rough metal material. The packaged mesh fits within a 16 m square lot. Chipped concrete can also be cloned separately for impacts.

`Tools/Realism/make-boss-effect-textures.py` generates the RGBA flame (384 × 128), dust (160 × 160), fracture and soot (384 × 384 each), and warning ring (64 × 64) with NumPy, SciPy and Pillow. The six bundled files total 1,282,545 bytes. Both generators use fixed random seeds and read or write assets under `MiniStreetCity/`.


## Build 86 — Downtown street planting

The game uses the existing Innerscene palm at close range and includes a reduced version of that same mesh for distance. The two sizes of quiver tree and two underplanting variants use Poly Haven geometry and photographic textures, adapted under CC0. [Poly Haven asset licence](https://polyhaven.com/license) · [Innerscene Palm, light](https://www.innerscene.com/tools/library/3d-parts/palm-light-20c2a70c)

| Source | Credits | Triangles, near / far |
| --- | --- | ---: |
| [Quiver Tree 01](https://polyhaven.com/a/quiver_tree_01) | James Ray Cock and Dario Barresi, photography. Rico Cilliers, modelling. | 7,200 / 1,049 |
| [Quiver Tree 02](https://polyhaven.com/a/quiver_tree_02) | Dario Barresi, photography. Rico Cilliers, modelling. | 4,400 / 679 |
| [Shrub 02](https://polyhaven.com/a/shrub_02) | Rico Cilliers. Source plants A and C. | 1,400 or 1,500 / culled |
| Innerscene palm | Innerscene. Original near mesh from the existing game asset. | 4,199 / 1,300 |

The four photographic materials use source colour up to 768 px on the longest side, OpenGL normal maps and roughness from the source ARM green channel up to 256 px. The shrubs use the source alpha mask. All maps are embedded. The full mobile USDZ adds 2,596,711 bytes. The tree levels share materials and use the same ground pivot. Each shrub is normalized to a unit horizontal diameter before the game sets its planting size.

To reproduce, download the 1k glTF and its included files for each of the three Poly Haven assets into a separate directory named after the asset ID under a common source folder. For Shrub 02 also download the separate 1k PNG Alpha map as `shrub_02/textures/shrub-alpha.png`. Run `python Tools/Realism/prepare-city-vegetation.py SOURCE_DIR MiniStreetCity/city-vegetation.usdz --blender /path/to/blender` with Blender 4.5, OpenUSD, NumPy and Pillow. Source geometry buffer SHA-256 values are `20efdf4aa14825ffd01abb21535afd485a00022c96ad04c1269bb01c137bbe08` (Quiver 01), `fd3598b4aea34bc6864452d2dbb37a04e4bfa7ad1ab6062a3b97c485fae258f3` (Quiver 02) and `5c1b79da1cfdbac90599542ccd1f75ba433a3a4d356b1ea03655adb39b0e2c96` (Shrub 02).


## Build 87 — Coastal architecture

MiniStreetCity authored the three complete building designs, their geometry and mobile detail levels in `coastal-buildings.usdz`. The market has recessed arcades, fabric hoods, a hipped tile roof and a ridge cap. The hotel has a curved entrance canopy, a stepped parapet and glazed roof lanterns. The workshop has steel sash windows, a loading shutter and a northlight-style sawtooth roof. These are original designs released under CC0. They are distributed in three-, four- and six-storey forms. Geometry is Y-up in metres on a 16 × 16 m reference footprint. All 36 meshes share one packaged set of materials.

The market roof uses the colour, OpenGL normal and roughness maps from *Clay Roof Tiles* by Amal Kumar, distributed by Poly Haven under CC0. The 1k JPEG originals were resized to 768, 512 and 256 pixels respectively. Brick and concrete reuse the game’s existing colour and normal maps, byte for byte. The original geometry and the texture adaptations can be redistributed. [Clay Roof Tiles](https://polyhaven.com/a/clay_roof_tiles) · [Brick Wall 001](https://polyhaven.com/a/brick_wall_001) · [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) · [Poly Haven licence](https://polyhaven.com/license)

To rebuild, place the Poly Haven 1k JPEGs for Diffuse, nor_gl and Rough in a directory as `clay-Diffuse.jpg`, `clay-nor_gl.jpg` and `clay-Rough.jpg`. Their source MD5s are `d862ac9932b09b0918b5971ddb77099c`, `d861a708c94c824befc8aac668052776` and `a5881067d2ba78e439f4782b1f6045bd`. From the project root run `python Tools/Realism/make-coastal-buildings.py MAP_DIRECTORY MiniStreetCity/coastal-buildings.usdz`, then `python Tools/Realism/check-coastal-buildings.py`. These tools use OpenUSD, NumPy and Pillow. The packaged asset is 2,166,349 bytes.

### Ferrari — локальная артикуляция колёс (17 декабря 2026)

Исходный оптимизированный USDZ: blob `90d7ae839fb3aef4996c96fab2d97c917e80c3bb` (SHA-256 `c9e35eacf779ae3f4a15f243f69966d41cdd651f944d6556928dcd17c400de9a`). Верифицирован исходный GLB по закреплённому SHA-256 и четыре исходных колёсных узла. Сопоставлены 17 987 граней с однозначной принадлежностью: 14 611 вращаются, 3 376 входят в тормозные группы. Остальные грани сохранены. OpenUSD: **85 613 → 85 613** треугольников, нулевое расхождение по мультимножеству мировых координат, нормалей, UV, обхода и материала в нейтральной позе (точность 10⁻⁶ м / 10⁻⁷). Проверены четыре оси вращения, изоляция тормозов при вращении и восстановление позы. CRC и выравнивание USDZ проверены. Размер 6 846 113 → 6 443 295 байт; материалов 17, групп мешей 40. RealityKit/iPhone ещё не проверены; не считать локальную проверку результатом рендера.

Воспроизведение отдельно от игры (официальный Blender 4.3.2, Python с NumPy и `usd-core==26.3`; используется исходный GLB по хешу выше):

```sh
git show ac349b3:MiniStreetCity/ferrari.usdz > /tmp/ferrari-static.usdz
blender -b -t 2 --python Tools/Realism/export-ferrari-wheel-reference.py -- ferrari.glb /tmp/ferrari-wheel-reference.json
python Tools/Realism/articulate-ferrari.py /tmp/ferrari-static.usdz /tmp/ferrari-wheel-reference.json /tmp/ferrari-candidate.usdz
python Tools/Realism/verify-ferrari-articulation.py /tmp/ferrari-static.usdz /tmp/ferrari-candidate.usdz
```

Кандидат от 17 декабря воспроизводится побайтно, SHA-256 `20f323fcb8d1962af982406f39932fb6e207c7f3adfb2d337e8d39024557a32b`. Не заменять ресурс очередным экспортом статической модели без этих проверок.

Дополнительно разделён оригинальный материал `Taillight_Glass`: 5 955 граней задних фонарей (z=1.825…2.161 м) и 572 грани приборной панели (z=−0.351…−0.043 м), ни одна грань не пересекает промежуток. Привязки краски и передних/задних фонарей Ferrari проверены локально, приборная панель не повреждается от удара. Повторная нейтральная проверка всех 85 613 граней и тест вращения прошли.

### Разделение стёкол G-Class, Lada, Жигулей и Monster Jeep

Исходные геометрия и материал glazing сохранены. Связные по координатам компоненты отделены без изменений треугольников, нормалей, текстур и размеров: G-Class 12/12/36/36, Lada 180/180/144/144, Жигули 160/160/320/320, Jeep 2/2/4/4 граней (перед/зад/лево/право). Четыре именованных дочерних Xform `glass_front`, `glass_rear`, `glass_left`, `glass_right`. После исходного генератора выполнить `python Tools/Realism/split-glass-panels.py SOURCE.usdz DESTINATION.usdz` и `python Tools/Realism/check_street_car.py DESTINATION.usdz` (имя модели должно совпадать). CRC, 64-байтное выравнивание и прежние габариты проверены; локализация тумана зависит от runtime binder, проверка RealityKit впереди.

Оригинальный `Glass_Gray` Ferrari также разделён по доказуемым связанным компонентам: 676 граней переднего стекла/рассеивателей, 1 374 задних, 8 внутренних приборных. Новые `Ferrari_Glass_Front` / `Ferrari_Glass_Rear` сохраняют исходные материалы. Внутренние приборные не помечаются как стекло автомобиля. Полная проверка 85 613 граней и независимости вращения повторно прошла; фактический рендер ещё не проверен.
