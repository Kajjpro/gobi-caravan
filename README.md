# Говийн Цуваа (Gobi Caravan)

Roblox хамтын хоррор тоглоом. 1–4 найз тэмээн цуваагаар шөнийн говийг 3 шөнө туулж, эртний хэнгэрэгийг Цагаан хийдэд хүргэнэ. Дулаан хэрэгтэй, гэхдээ дулаан, гэрэл, чимээ бүхэн мангасуудыг татна.

Бүтэн дизайн: [Тоглоомын дизайн баримт бичиг](https://claude.ai/artifact/U9vQsemhxF5VbAhAW7h7mn)

## Хурдан эхлэх (Rojo хэрэггүй)

1. `GobiCaravan.rbxlx` файлыг Roblox Studio-д нээнэ.
2. **Play** (F5) дарна. Газрын зураг кодоор үүсдэг тул 2–3 секунд хүлээнэ.
3. Зүүн талын **ЭХЛҮҮЛЭХ** товчийг дарна.

Олон тоглогчоор турших: **Test → Clients and Servers → 2 эсвэл 3 Players → Start**.

## Rojo-оор хөгжүүлэх

```bash
rojo serve          # Studio-ийн Rojo plugin-ээр холбогдоно
rojo build -o GobiCaravan.rbxlx
```

Rojo байхгүй бол place файлыг дахин үүсгэх: `python3 tools/build_place.py`

## Дуут чатаар чимээ хэмжих (заавал биш)

Микрофоноор чанга ярих нь хорхойд сонсогддог. Үүнийг асаахын тулд:

1. Тоглоомоо publish хийнэ.
2. **Game Settings → Communication → Microphone** асаана.
3. Explorer дээр **VoiceChatService** сонгоод `EnableDefaultVoice = true`, `UseAudioApi = Enabled` болгоно.

Энэ нь зөвхөн voice chat эрхтэй тоглогчдод, publish хийсэн тоглоомд ажиллана. Бусдад тоглоом ердийнхөөрөө явна.

## Удирдлага

| Товч | Үйлдэл |
| --- | --- |
| WASD | Алхах |
| Shift | Гүйх (дулаацна, гэхдээ чанга) |
| C / Ctrl | Мөлхөх (бараг чимээгүй) |
| L | Дэнлүү |
| E (дарж барих) | Үүрэх, гал асаах, заг түүх, гэр барих, шагай шидэх, тэмдэглэл унших |
| Хулганы зүүн | Хэнгэрэг цохих |
| G | Газар тэмдэглэх (Хөтч) |
| K | Тэмээ сөгдүүлэх (Тэмээчин) |
| B | Ажиглах (Харуул) |

Утсан дээр эдгээр товч дэлгэц дээр автоматаар гарна.

## Тохируулах

Бүх тоо `src/shared/Config.luau` дотор байна: шөнийн урт, дулаан буурах хурд, хорхойн хурд, чөтгөрийн тоо гэх мэт. Хэт хэцүү эсвэл хэт амархан байвал эндээс л засна.

**Дуу:** `Config.Sounds` хоосон байгаа. Creator Store-оос дуу сонгоод `"rbxassetid://123456"` гэж бичвэл тоглоно.

## Файлын бүтэц

```
src/
  shared/   Config, Remotes, Prophecy (шагай), Lore (тэмдэглэл), Util
  server/   init (эхлүүлэгч), MapBuilder, GameManager, PlayerService,
            NoiseService, WindService, FireService, CamelService,
            WormAI, ChotgorAI, AlmasAI, ShagaiService, DrumService
  client/   init, UI, HUD, Panels, Effects, Input, Voice
tools/      build_place.py
```

Сервер бүх шийдвэр гаргана. Клиент зөвхөн харуулж, товчлуурын оролт илгээнэ. Тоглоомын төлөв `ReplicatedStorage.GameState` дээрх attribute-уудад байна.

## Мэдэгдэж буй хязгаар

- Мангас, тэмээ, гэрийг энгийн Part-аар хийсэн. Илүү аймшигтай болгохын тулд Creator Store эсвэл Blender-ийн загвар хэрэгтэй.
- Энэ кодыг Studio-д ажиллуулж шалгаагүй. Syntax болон модуль хоорондын холбоог шалгасан. Анх Play дарахад Output цонхонд алдаа гарвал хуулж аваад засуулна.
