# How to Fish / 渔力全开 (Godot 4.8 Web Remake)

对标 `sharks-paradise`（Gambling Friends）工程标准，基于 **Godot 4.8-stable (`web_nothreads` / WebGL2)** + **Blender 5.3.1 倒角低多边形卡通建模** + **Cloudflare Realtime TURN 443 + MQTT-WSS + WebRTC** 主机权威联机复刻的《How to Fish（渔力全开）》网页版。

## 在线游玩
- **GitHub Pages**：https://joexiaoshenjing27.github.io/lets-fishing/

## 核心特性
- **53 种完整生物**（48 种常规/稀有/传说 + 5 大首领：蜘蛛蟹、大食人鲳、河鲀、信天翁、变异弓头鲸）与 49+ 鱼类图鉴（`Tab`）
- **5 座主题主岛 + 5 座迷你岛**：灯塔岛、森林岛、热带荒漠岛、悬崖赌场岛、最终火山岛，配备 8.15 米可驾驶摩托艇与实时绿色雷达
- **9 种武器 + 6 种配件 + 击杀分（Killscore）倍率**：红点、狙击镜、激光、制退器、消音器、扩容弹匣；支持爆头、360°转体、无镜狙、瞬镜、打飞靶、凌空、一枪一个、尾弹、双杀/三杀等售价倍率叠加
- **免配置 Cloudflare 联机**：直接复用 `https://sp-turn-relay.joexiaoshenjing.workers.dev/api/turn`（Cloudflare Realtime TURN 443）+ MQTT-WSS 信令 + Godot `WebRTCMultiplayerPeer`，输入 6 位房间码即可 1–8 人联机，支持共享金钱、摩托艇同步、首领广播、友军伤害与房间聊天。

## 本地开发与构建
```powershell
# 1. Blender 5.3.1 重新生成全部 29 个 .glb 资产
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python art/blender/build_all.py

# 2. 重新生成 13 个 WAV 音效
python art/tools/make_sfx.py

# 3. Godot 4.8 导入、单元测试与 Web 导出
$godot = "C:\Users\xiaos\Tools\godot\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --import
& $godot --headless --path game --script res://tests/run_tests.gd
& $godot --headless --path game --export-release "Web" "build/web/index.html"
```
