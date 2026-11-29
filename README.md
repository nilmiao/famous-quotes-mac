# 名人名言 FamousPeople

一个原生 macOS 应用：每天一句中英对照的名人名言，配一张去色的人物肖像。可以在主窗口里像翻卡片一样滑动，也可以从菜单栏随手看一句，或者把一张卡片钉在桌面上，按设定的频率自动轮换。

![浅色主窗口](docs/screenshots/main-light.jpg)

![深色主窗口](docs/screenshots/main-dark.jpg)

## 功能

- 93 条中英对照名言：古今中外的思想家、科学家、作家、政治家、企业家，以及中国古代诗人和先贤。中文或英文作大字可一键切换。
- 卡片式浏览：拖动、触控板双指横滑、方向键或空格翻页，`R` 随机，`⌘C` 复制。
- 收藏与查找：按 `F` 收藏，「只看收藏」模式下翻页和随机只在收藏里走；语录库（`⌘F`）可按人名或内容搜索。
- 菜单栏弹窗：竖版卡片，带翻页、收藏和完整设置。
- 桌面卡片：一张钉在桌面上的卡片，压在所有窗口下面、每个桌面空间都显示。可拖动，双击打开那一句，右键翻页、收藏、换大中小尺寸。
- 深浅两套外观：「暖纸墨字」的浅色版和「暗房照片」的深色版，默认跟随系统。
- 设置：菜单栏图标、程序坞图标、登录时启动、外观、桌面卡片尺寸、轮换频率、只轮换收藏。

![菜单栏弹窗](docs/screenshots/menubar.jpg)

![桌面卡片的三种尺寸](docs/screenshots/desktop-cards.jpg)

## 安装

需要 macOS 14 或更新版本，以及 Xcode 命令行工具（不需要完整的 Xcode）：

```bash
xcode-select --install
```

克隆仓库后，在仓库目录里运行：

```bash
scripts/build_app.sh --install
```

它会编译、跑数据校验和逻辑自检、打包成 `名人名言.app`，安装到「应用程序」并启动。以后更新也是重跑这一条，收藏和设置保存在系统偏好里，不会丢。只想试用、不装进「应用程序」的话，用 `--run`。

应用是本机临时签名的，只适合自己编译自己用。开发环境是 macOS 27 与 Swift 6.4，更早的系统和工具链没有逐一测试。

## 添加或修改名言

所有语录都在 [Resources/quotes.json](Resources/quotes.json)，照现有条目的格式加一条即可：

```json
{
  "id": "mozart",
  "nameZh": "沃尔夫冈·阿马德乌斯·莫扎特", "nameEn": "Wolfgang Amadeus Mozart",
  "years": "1756 – 1791", "roleZh": "作曲家", "roleEn": "Composer",
  "zh": "中文名言",
  "en": "English quote",
  "sourceZh": "出处", "sourceEn": "Source",
  "wiki": "Wolfgang Amadeus Mozart"
}
```

- `id` 用英文小写且不重复。收藏是按 `id` 记的，已有条目的 `id` 不要改。
- `wiki` 是英文维基百科的词条名，下载肖像时用。
- 同一个人的又一句话，不写 `wiki`，改写 `"portrait": "<已有条目的 id>"` 共用肖像。
- 肖像取景不理想时，可以用 `"image"` 指定维基共享资源上的另一个文件名，或用 `"trim": [上, 右, 下, 左]` 按比例裁边。

然后下载肖像、校验、重新安装：

```bash
python3 scripts/fetch_portraits.py
```

```bash
python3 scripts/check_data.py
```

```bash
scripts/build_app.sh --install
```

取图脚本只收公有领域、CC0 和署名类授权（CC BY、CC BY-SA）的图片，禁止改编、禁止商用或「合理使用」的会被跳过并列出。维基对脚本限流较严，慢是正常的，失败的过一会儿重跑即可。

## 项目结构

```
Sources/QuoteKit/       主程序和小组件共用：语录模型、配色、肖像加载、小组件卡片、轮换算法
Sources/FamousPeople/   主程序：主窗口、菜单栏、语录库、设置、桌面卡片、截图与自检
Sources/QuoteWidget/    系统小组件扩展（见下方已知限制）
Resources/              语录数据、肖像、肖像授权清单、应用图标
scripts/                打包、取图、数据校验、图标生成、截图逐像素比对
```

验证手段都是命令行，不需要打开界面：

- `FamousPeople --selftest`：收藏、翻页、轮换、设置读写等逻辑自检，打包时自动运行。
- `FamousPeople --snapshot <目录> [--light] [人物 id ...]`：离屏渲染主窗口、菜单栏、小组件和设置的截图。
- `swift scripts/pixdiff.swift <基线目录> <待测目录>`：两套截图逐像素比对，用来检查界面改动有没有误伤。

## 已知限制

- 系统小组件：扩展已经写好，也能被系统登记，但 macOS 的小组件库只显示有开发者证书签名的扩展。用命令行工具临时签名时它不会出现，所以平时用的是桌面卡片。用 Xcode 和 Apple ID 签名后应该可以用，但这一步没有实测过。
- 名言出处：出处是整理时按记忆标注的，没有逐条对照原始文献；中英互译是 AI 辅助完成的。发现误传或翻译不准，欢迎提 Issue 或 PR，最好附上出处链接。
- 肖像：部分古代人物用的是后世画像或塑像照片，不是本人写真。

## 授权

- 代码：见 [LICENSE](LICENSE)。
- 肖像：来自维基共享资源，每张保留各自的原始授权，作者、授权和来源页逐条记录在 [Resources/CREDITS.json](Resources/CREDITS.json)。其中大部分是公有领域，另有一部分是 CC BY 或 CC BY-SA，应用会在这些卡片上显示作者和授权。仓库里的肖像经过裁切和去色，属于改编版本，仍按各自的原始授权使用，CC BY-SA 的改编版本同样适用 CC BY-SA。
- 名言：均为署名引用的短句，英文和中文对照文本随代码一起发布。
