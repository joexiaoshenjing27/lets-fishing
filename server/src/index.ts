import { DurableObject } from 'cloudflare:workers';

export interface Env {
  GAME_ROOM: DurableObjectNamespace<GameRoom>;
}

interface PlayerMeta {
  id: string;
  name: string;
  hatColor: string;
  outfitColor: string;
}

export class GameRoom extends DurableObject<Env> {
  private money = 50;
  private unlockedIslands: number[] = [1];
  private boatUnlocked = false;
  private boat = { x: 0, y: 0.3, z: 36, yaw: 0, driverId: null as string | null };

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.blockConcurrencyWhile(async () => {
      const saved = await this.ctx.storage.get<{
        money: number;
        unlockedIslands: number[];
        boatUnlocked: boolean;
      }>('room_state');
      if (saved) {
        this.money = saved.money;
        this.unlockedIslands = saved.unlockedIslands;
        this.boatUnlocked = saved.boatUnlocked;
      }
    });
  }

  private async persist() {
    await this.ctx.storage.put('room_state', {
      money: this.money,
      unlockedIslands: this.unlockedIslands,
      boatUnlocked: this.boatUnlocked,
    });
  }

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get('Upgrade') !== 'websocket') {
      return new Response(
        JSON.stringify({
          ok: true,
          players: this.ctx.getWebSockets().length,
          money: this.money,
          unlockedIslands: this.unlockedIslands,
          boatUnlocked: this.boatUnlocked,
        }),
        { headers: { 'content-type': 'application/json', 'access-control-allow-origin': '*' } }
      );
    }

    const sockets = this.ctx.getWebSockets();
    if (sockets.length >= 8) {
      return new Response('Room full (max 8 players)', { status: 403 });
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const playerId = crypto.randomUUID().slice(0, 8);
    const meta: PlayerMeta = {
      id: playerId,
      name: 'BeanFisher',
      hatColor: '#f2bf24',
      outfitColor: '#2e73d1',
    };

    this.ctx.acceptWebSocket(server, [playerId]);
    server.serializeAttachment(meta);

    const url = new URL(request.url);
    const roomName = url.pathname.split('/').pop() || 'PUBLIC';
    server.send(
      JSON.stringify({
        type: 'welcome',
        id: playerId,
        room: roomName,
        money: this.money,
        unlockedIslands: this.unlockedIslands,
        boatUnlocked: this.boatUnlocked,
      })
    );
    server.send(JSON.stringify({ type: 'boat_sync', ...this.boat }));

    return new Response(null, { status: 101, webSocket: client });
  }

  private broadcast(payload: string, exclude?: WebSocket) {
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === exclude) continue;
      try {
        ws.send(payload);
      } catch {
        // ignore closed sockets
      }
    }
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== 'string') return;
    let data: Record<string, unknown>;
    try {
      data = JSON.parse(message);
    } catch {
      return;
    }

    const meta = (ws.deserializeAttachment() as PlayerMeta) || {
      id: 'unknown',
      name: 'BeanFisher',
      hatColor: '#f2bf24',
      outfitColor: '#2e73d1',
    };

    switch (data.type) {
      case 'join': {
        meta.name = String(data.name || 'BeanFisher').slice(0, 16);
        meta.hatColor = String(data.hatColor || '#f2bf24');
        meta.outfitColor = String(data.outfitColor || '#2e73d1');
        ws.serializeAttachment(meta);
        this.broadcast(
          JSON.stringify({ type: 'chat', sender: 'SYSTEM', text: `${meta.name} joined the island!` })
        );
        break;
      }
      case 'state': {
        this.broadcast(
          JSON.stringify({
            type: 'player_state',
            player: {
              id: meta.id,
              name: meta.name,
              hatColor: meta.hatColor,
              outfitColor: meta.outfitColor,
              x: data.x,
              y: data.y,
              z: data.z,
              yaw: data.yaw,
              heldItem: data.heldItem,
              baitPos: data.baitPos ?? null,
              drivingBoat: !!data.drivingBoat,
            },
          }),
          ws
        );
        break;
      }
      case 'chat': {
        const text = String(data.text || '').slice(0, 120);
        if (text) {
          this.broadcast(JSON.stringify({ type: 'chat', sender: meta.name, text }));
        }
        break;
      }
      case 'boat_sync': {
        this.boat = {
          x: Number(data.x) || 0,
          y: Number(data.y) || 0.3,
          z: Number(data.z) || 36,
          yaw: Number(data.yaw) || 0,
          driverId: data.driverId ? String(data.driverId) : null,
        };
        this.broadcast(JSON.stringify({ type: 'boat_sync', ...this.boat }), ws);
        break;
      }
      case 'money_delta': {
        const delta = Number(data.delta) || 0;
        this.money = Math.max(0, Math.round(this.money + delta));
        await this.persist();
        this.broadcast(JSON.stringify({ type: 'money_sync', money: this.money }));
        break;
      }
      case 'island_unlock': {
        const id = Number(data.islandId);
        if (id >= 1 && id <= 5 && !this.unlockedIslands.includes(id)) {
          this.unlockedIslands.push(id);
          await this.persist();
          this.broadcast(JSON.stringify({ type: 'island_unlock', islandId: id }));
        }
        break;
      }
      case 'boat_unlock': {
        if (!this.boatUnlocked) {
          this.boatUnlocked = true;
          await this.persist();
          this.broadcast(JSON.stringify({ type: 'boat_unlock' }));
        }
        break;
      }
      case 'pvp_hit': {
        this.broadcast(
          JSON.stringify({
            type: 'pvp_hit',
            targetId: data.targetId,
            attackerName: meta.name,
            dmg: Number(data.dmg) || 10,
          }),
          ws
        );
        break;
      }
      case 'boss_spawn': {
        this.broadcast(
          JSON.stringify({
            type: 'boss_spawn',
            bossId: data.bossId,
            x: data.x,
            y: data.y,
            z: data.z,
            hp: data.hp,
          }),
          ws
        );
        break;
      }
    }
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    const meta = ws.deserializeAttachment() as PlayerMeta | undefined;
    if (meta) {
      if (this.boat.driverId === meta.id) {
        this.boat.driverId = null;
        this.broadcast(JSON.stringify({ type: 'boat_sync', ...this.boat }));
      }
      this.broadcast(JSON.stringify({ type: 'player_leave', id: meta.id }));
      this.broadcast(
        JSON.stringify({ type: 'chat', sender: 'SYSTEM', text: `${meta.name} left the island.` })
      );
    }
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        headers: {
          'access-control-allow-origin': '*',
          'access-control-allow-methods': 'GET,POST,OPTIONS',
          'access-control-allow-headers': '*',
        },
      });
    }

    if (url.pathname.startsWith('/room/')) {
      const roomCode = url.pathname.slice('/room/'.length).toUpperCase() || 'PUBLIC';
      const stub = env.GAME_ROOM.getByName(`room:${roomCode}`);
      return stub.fetch(request);
    }

    return new Response(
      JSON.stringify({
        service: 'How to Fish Web Multiplayer (Cloudflare Durable Objects)',
        usage: 'Connect WebSocket to /room/<ROOM_CODE>',
      }),
      { headers: { 'content-type': 'application/json', 'access-control-allow-origin': '*' } }
    );
  },
};
