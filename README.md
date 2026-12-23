# lets-fishing

本项目只存放用于把本地正版游戏《How to Fish》转换为 Godot 4.8 网页版的**工具代码**（不存放任何游戏源码、模型、贴图、音频或场景资源）。

## 目录结构

- `tools/rip2json/`：Python 脚本，解析 AssetRipper 导出的 Unity YAML 资源与场景并转换为 JSON / 二进制网格（统一 Z 轴镜像左手系 → 右手系转换）。
- `tools/godot_import/`：Godot 4.8 GDScript 导入工具，根据 `rip/json/` 生成 Godot 网格、材质、动画、场景、uGUI 与光照贴图配置。
- `tools/deploy/`：网页端导出与密码门部署辅助脚本（仅推送构建产物至 `gh-pages` 分支）。
- `rip/`（已忽略）：本地 AssetRipper 解包输出。
- `game/`（已忽略）：本地 Godot 4.8 工程（独立本地 git，不设 remote）。

## 声明

游戏玩法与美术资源全部来自用户本地安装的正版副本，仅用于个人非商业研究与自玩，请勿将 `rip/` 或 `game/` 提交到公开仓库。
