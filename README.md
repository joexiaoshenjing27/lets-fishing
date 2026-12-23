# How to Fish / 渔力全开 (Web Edition)

基于原版 Steam 游戏 **How to Fish（渔力全开）** 的本地机制、数值与美术风格拆解复刻的网页版 3D 联机沙盒钓鱼游戏：
- **引擎**：Three.js + TypeScript + Vite（零跨域头依赖，原生适配 GitHub Pages）
- **3D 建模**：Blender 5.3.1 Python 脚本 (`blender_scripts/generate_assets.py`) 批量导出 29 个低多边形风格化 `.glb` 资产
- **多人联机**：Cloudflare Workers + Durable Objects（WebSockets 房间制，最多 8 人同岛联机，支持共享金钱、摩托艇同步、首领广播、友军伤害与聊天）

## 本地运行
```bash
# 1. 启动前端
cd client
npm install
npm run dev

# 2. (可选) 重新用 Blender 生成 3D 模型
"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender_scripts/generate_assets.py
```

## 部署 Cloudflare 联机后端
```bash
cd server
npm install
npx wrangler login
npx wrangler deploy
```
部署完成后会获得 `https://how-to-fish-multiplayer.<你的子域>.workers.dev`，在游戏主菜单填入 `wss://how-to-fish-multiplayer.<你的子域>.workers.dev` 并输入相同房间号即可和好友联机！
