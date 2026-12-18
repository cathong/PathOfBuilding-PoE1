# PoE 1 简体中文 Mac 包

这是 Apple Silicon 原生 PoB 的简体中文版本。点击窗口左下角 **English** 或 **简体中文** 切换，选择会写入设置。正式版沿用以下用户目录。

```text
~/Library/Application Support/PathOfBuildingPoE1Zh-3dbca4463/User
```

其中 `Builds` 是默认构筑目录，`Settings.xml` 保存设置。个人构筑和方案只存放在源码仓库之外的私人目录。目录名里的旧提交短号是固定标识，不随新版变化。原生启动器刷新的是同级的 `src` 缓存。

界面翻译和可选词库在绘制时生效，覆盖侧栏攻防数据、计算明细、配置选项、装备和技能提示。数值词缀沿用原参数和范围。构筑 XML、分享码、可编辑文本和引擎解析仍使用原文。词库之外的词条和版本更新日志可能继续显示英文。macOS 输入法提交的字符以 UTF-8 进入输入框，支持中文键入、粘贴和编辑。构筑列表、宝石、装备库、角色天赋和异界天赋可用现有词库进行中英文搜索。宝石支持「裂风：闪电」一类的中文标签筛选。自定义名称和备注按原文保存。

异界天赋默认以金圈和粗金线显示已分配节点。搜索、类型筛选和悬停路径各有自己的颜色。预览和正式候选都从维护分支的合并树携带 `src/Classes/AtlasTab.lua`。合并树指纹变化时，原生启动器从新包刷新 `src`，重装后也会从包内初始化这套显示。

## 查询并准备更新

当前中文版在 `local/poe1-pob` 分支维护。[3.30 功能说明](../docs/local-poe-3.30.md) 介绍了预设管理、灵体库、稻草人、异界天赋和起源之树。安装包保留本机 `LocalBuildLinks/open.lua` 的可选接入口，个人配置文件由用户目录提供。

为避免英文更新器覆盖汉化调用，中文版关闭了原版应用内更新。在干净的中文版源码根目录执行下列命令即可查询上游 `dev` 的提交。指定 `--ref refs/tags/vX.Y.Z` 可单独核对官方发布标签。两个提交可能显示同一版本号，应以完整提交号为准。

```sh
python3 -B macos-localization/update.py --check-only
```

可离线复核本次整合所用的 2.69.1 开发分支提交。预览和正式包都可以使用同一个 `--local-commit` 参数固定上游。

```sh
python3 -B macos-localization/update.py \
  --local-commit cf0ab206182edaa900295504079614d497258a1f --check-only
```

准备候选包需要 Apple Silicon、Python 3、Xcode Command Line Tools、现有已签名的中文版、干净的本项目源码，以及 [PathOfBuilding-Mac mac-v0.1.4](https://github.com/stevschmid/PathOfBuilding-Mac/releases/tag/mac-v0.1.4) 源码。只需克隆一次移植源码，放在日后仍可访问的位置。

```sh
git clone --depth 1 --branch mac-v0.1.4 \
  https://github.com/stevschmid/PathOfBuilding-Mac.git "$HOME/PathOfBuilding-Mac-0.1.4"
mkdir -p "$HOME/Downloads/PoB更新候选"
python3 -B macos-localization/update.py \
  --port "$HOME/PathOfBuilding-Mac-0.1.4" \
  --preview-suffix AtlasContrast \
  --output "$HOME/Downloads/PoB更新候选/Path of Building PoE1 中文 预览.app"
```

脚本在临时克隆中把上游合入中文版源码，使用完整的合并结果生成候选包，从源码中的压缩数据重建永恒珠宝缓存，重新生成中文字形图集及本机签名。它保留真实提交、源码树和原生运行库来源，输出未使用的新路径，不覆盖现用应用。已知的上游原生运行库文件或图形接口声明变更、Git 合并冲突、缺失汉化文件、异常的用户目录逻辑都会令脚本停止。遇到冲突先在独立维护分支处理，再重跑。运行库不兼容时先升级并验证 Mac 移植，不能将 Windows DLL 复制到 Mac 包。

默认复用当前 app 中的游戏词库。用 `--terms /path/to/terms` 传入经过核验的新词库，`--no-terms` 则只保留界面汉化。词库需包含 `gems.json`、`items.json`、`passives.json`、`uniques.json`，以及 `NOTICE.md` 和标明来源提交的 `SOURCE.txt`。本机原词库来自 [PobTools-zh 固定版本](https://github.com/Hsiung-Shao/PobTools-zh/tree/3146017002865b3453a37d9e09d14053cbcf88ab/pob-zh-engine/dist/Data/poe1/zh-rCN)，[授权说明](https://github.com/Hsiung-Shao/PobTools-zh/blob/3146017002865b3453a37d9e09d14053cbcf88ab/NOTICE.md) 随包保留。可额外提供同目录的 `ui.json`、`stats.json`、`tags.json`、`monsters.json`，并附上 `LICENSE-PobTools.txt`。可再提供 `tree_names.json`、`tree_effects.json`、`gem_descriptions.json` 和 `game_stats_extra.json`。其中天赋译名按节点 ID 和英文名称匹配，天赋属性及技能说明按英文原文匹配，额外词缀按原文和安全的数值模板匹配。词库更新时请在 `SOURCE.txt` 记录游戏版本和数据来源。打包会纳入这些数据，重新生成字形。新赛季引擎与词库可以分别更新，缺失译名的内容会回退英文。

## 验收和切换正式版

1. 启动预览包。示例后缀 `AtlasContrast` 生成独立的应用标识和 `PathOfBuildingPoE1Zh-3dbca4463-Preview-AtlasContrast/User`。选择一个此前未用的后缀，将旧构筑**复制**到预览的 `Builds`，将舆图 XML **复制**到预览的 `User/AtlasPlans.xml`。打开已有方案核对高亮、点数和多选。另存起源之树方案并验证重新打开后能读取。检查中文菜单和实际画面，中英文切换后重启，确认语言选择保留。分别打开毒瓶、裂风雷球和新星电球，检查天赋、技能、计算、永恒珠宝及分享码。在旧构筑副本上测试新树转换。
2. 确认候选确实包含目标赛季的数据。`2.67.2` 等应用显示版本不是游戏版本。对比中英文同一构筑的结果。跨引擎版本的数值变化另看上游改动。为自动化复核，可用仓库 Dockerfile 固定版本的 LuaJIT 和 `lua-utf8`，在候选 `Contents/Resources/src` 的临时副本运行 `smoke.lua`，可附旧 XML 副本的绝对路径。它会检查九个视图、字形、回退和两种语言的计算及导出一致性，不能替代原生 GUI 和永恒珠宝数据检查。
3. 验收后，用**同一个本地维护提交和同一个上游提交**重打正式候选。沿用构包命令，改用 `--production`，省略 `--preview-suffix`，用 `--local-commit <Candidate upstream 显示的完整提交>` 固定上游，并另选一个不存在的输出路径。也可指定同一个不变的正式标签并核对输出的源码树。正式候选继续使用当前正式目录。验证阶段运行前面带独立身份的预览包。
4. 退出正式 PoB，先备份旧 `.app`、正式 `User`、外部私有档案与本机链接配置，再用 Finder 替换 `.app`。重开，确认构筑数量、语言和新天赋。不要直接覆盖旧构筑。回退时退出并换回旧 `.app`，保留 `User`。如果新包曾保存配置或将构筑转成新版，按需从备份恢复对应文件。

`package.py` 保留固定 3dbca4463 底包的本地重建入口，可加 `--preview` 验证工作区里尚未提交的汉化。日常更新走 `update.py`，它从 Git 导出源码，构建前请先保存汉化改动到本地提交。
