import './style.css';
import { BAITS, BaitId, CREATURES, ISLANDS, WEAPONS, t } from './data/gameData';
import { GameEngine } from './engine/GameEngine';
import { InteractablePoint } from './engine/WorldBuilder';

const canvas = document.getElementById('game-canvas') as HTMLCanvasElement;
const radarCanvas = document.getElementById('radar-canvas') as HTMLCanvasElement;
const mainMenu = document.getElementById('main-menu')!;
const hud = document.getElementById('hud')!;
const crosshair = document.getElementById('crosshair')!;
const modalOverlay = document.getElementById('modal-overlay')!;
const modalTitle = document.getElementById('modal-title')!;
const modalBody = document.getElementById('modal-body')!;
const modalClose = document.getElementById('modal-close')!;
const chatInput = document.getElementById('chat-input') as HTMLInputElement;
const chatLog = document.getElementById('chat-log')!;

let engine: GameEngine;

function showToast(msg: string) {
  const feed = document.getElementById('toast-feed')!;
  const div = document.createElement('div');
  div.className = 'toast';
  div.textContent = msg;
  feed.appendChild(div);
  setTimeout(() => div.remove(), 3600);
}

function showKillscore(name: string, bonuses: string[], mult: number) {
  const feed = document.getElementById('killscore-feed')!;
  const div = document.createElement('div');
  div.className = 'ks-badge';
  div.innerHTML = `<div>💀 ${name} · ${mult.toFixed(2)}x</div>` + (bonuses.length ? `<div class="ks-sub">${bonuses.join(' · ')}</div>` : '');
  feed.appendChild(div);
  setTimeout(() => div.remove(), 4200);
}

function addChat(sender: string, text: string) {
  const div = document.createElement('div');
  div.className = 'chat-msg';
  div.textContent = `[${sender}] ${text}`;
  chatLog.appendChild(div);
  chatLog.scrollTop = chatLog.scrollHeight;
}

function renderHud() {
  if (!engine) return;
  document.getElementById('money-val')!.textContent = String(engine.money);
  (document.getElementById('hp-fill') as HTMLElement).style.width = `${(engine.hp / engine.maxHp) * 100}%`;
  (document.getElementById('hunger-fill') as HTMLElement).style.width = `${engine.hunger}%`;

  const bait = BAITS[engine.activeBait];
  document.getElementById('cur-bait-name')!.textContent = bait ? t(engine.lang, bait.zh, bait.en) : '-';

  const held = engine.getHeldItem();
  const ammoWrap = document.getElementById('ammo-indicator')!;
  if (held?.kind === 'weapon' && (WEAPONS[held.id]?.magSize ?? 0) > 0) {
    ammoWrap.classList.remove('hidden');
    document.getElementById('cur-ammo')!.textContent = `${held.ammo ?? 0}/${held.maxAmmo ?? 0}`;
  } else {
    ammoWrap.classList.add('hidden');
  }

  const hotbar = document.getElementById('hotbar')!;
  hotbar.innerHTML = '';
  for (let i = 0; i < engine.maxSlots; i++) {
    const it = engine.inventory[i];
    const slot = document.createElement('div');
    slot.className = 'slot' + (i === engine.activeSlot ? ' active' : '') + (it?.isDrip ? ' drip' : '');
    const title = it ? (it.isDrip ? '✨' : '') + (it.isGrilled ? '🔥' : '') + t(engine.lang, it.nameZh, it.nameEn) : '';
    const meta = it?.kind === 'creature' ? `${it.weight}kg` : it?.kind === 'weapon' && it.maxAmmo ? `${it.ammo}/${it.maxAmmo}` : '';
    slot.innerHTML = `<div class="slot-key">${i + 1}</div><div class="slot-name">${title}</div><div class="slot-meta">${meta}</div>`;
    hotbar.appendChild(slot);
  }
}

function openModal(title: string, renderFn: (body: HTMLElement) => void) {
  engine.modalOpen = true;
  document.exitPointerLock?.();
  modalTitle.textContent = title;
  modalBody.innerHTML = '';
  renderFn(modalBody);
  modalOverlay.classList.remove('hidden');
}

function closeModal() {
  modalOverlay.classList.add('hidden');
  engine.modalOpen = false;
  canvas.requestPointerLock?.();
}

modalClose.onclick = closeModal;

function openShopModal(islandId: number) {
  openModal(t(engine.lang, `商店 · ${islandId}号岛`, `Shop · Island ${islandId}`), (body) => {
    const buy = (cost: number, onOk: () => void) => {
      if (engine.money < cost) {
        showToast(t(engine.lang, '金钱不足！快去钓鱼卖钱吧', 'Not enough money!'));
        return;
      }
      engine.addMoney(-cost);
      engine.audio.playCash();
      onOk();
      openShopModal(islandId); // refresh
    };

    // Section 1: Fishing Rod & Upgrades
    const sec1 = document.createElement('div');
    sec1.innerHTML = `<h3>🎣 ${t(engine.lang, '钓竿与升级', 'Rods & Upgrades')}</h3>`;
    const g1 = document.createElement('div');
    g1.className = 'grid-cards';

    const addCard = (grid: HTMLElement, name: string, desc: string, cost: number, disabled: boolean, onClick: () => void) => {
      const c = document.createElement('div');
      c.className = 'item-card';
      c.innerHTML = `<h4>${name}</h4><p>${desc}</p><div class="price">$${cost}</div>`;
      const btn = document.createElement('button');
      btn.className = disabled ? 'btn-secondary' : 'btn-primary';
      btn.disabled = disabled;
      btn.textContent = disabled ? t(engine.lang, '已购买/满级', 'Owned / Max') : t(engine.lang, '购买', 'Buy');
      btn.onclick = onClick;
      c.appendChild(btn);
      grid.appendChild(c);
    };

    const hasFullRod = engine.inventory.some((x) => x?.id === 'fishing_rod');
    addCard(
      g1,
      t(engine.lang, '标准钓竿', 'Fishing Rod'),
      t(engine.lang, '更长的抛竿距离，可钓深海大鱼', 'Longer cast range for deep-sea fish'),
      75,
      hasFullRod,
      () => buy(75, () => {
        const idx = engine.inventory.findIndex((x) => x?.id === 'crab_rod');
        const rod = { uid: 'full_rod', kind: 'rod' as const, id: 'fishing_rod', nameZh: '钓竿', nameEn: 'Fishing Rod' };
        if (idx >= 0) engine.inventory[idx] = rod;
        else engine.addInventoryItem(rod);
        renderHud();
      })
    );

    const slotCost = 100 + (engine.maxSlots - 5) * 120;
    addCard(
      g1,
      t(engine.lang, '额外物品栏位', 'Extra Inventory Slot'),
      t(engine.lang, `当前 ${engine.maxSlots} 格 (最高 8 格)`, `Current ${engine.maxSlots} slots (max 8)`),
      slotCost,
      engine.maxSlots >= 8,
      () => buy(slotCost, () => {
        engine.maxSlots++;
        engine.inventory.push(null);
        renderHud();
      })
    );

    const motorCost = engine.motorLevel === 0 ? 180 : 420;
    addCard(
      g1,
      engine.motorLevel === 0 ? t(engine.lang, '大马达', 'Big Motor') : t(engine.lang, '双马达', 'Dual Motors'),
      t(engine.lang, '大幅提升摩托艇航速', 'Boosts boat speed across islands'),
      motorCost,
      engine.motorLevel >= 2,
      () => buy(motorCost, () => {
        engine.motorLevel++;
        showToast(t(engine.lang, '🚤 船马达升级成功！', '🚤 Boat motor upgraded!'));
      })
    );

    const wishCost = 150 + engine.wishboneLevel * 180;
    addCard(
      g1,
      t(engine.lang, `许愿骨 Lv.${engine.wishboneLevel + 1}`, `Wishbone Lv.${engine.wishboneLevel + 1}`),
      t(engine.lang, '提高钓出 ✨极品(Drip) 生物的几率', 'Increases ✨Drip creature catch chance'),
      wishCost,
      engine.wishboneLevel >= 5,
      () => buy(wishCost, () => {
        engine.wishboneLevel++;
      })
    );

    const bulletCost = 140 + engine.bulletUpgradeLevel * 160;
    addCard(
      g1,
      t(engine.lang, `升级子弹 Lv.${engine.bulletUpgradeLevel + 1}`, `Upgrade Bullets Lv.${engine.bulletUpgradeLevel + 1}`),
      t(engine.lang, '所有枪械伤害 +25%', '+25% damage for all firearms'),
      bulletCost,
      engine.bulletUpgradeLevel >= 5,
      () => buy(bulletCost, () => {
        engine.bulletUpgradeLevel++;
      })
    );

    sec1.appendChild(g1);
    body.appendChild(sec1);

    // Section 2: Baits & Boss Lures
    const sec2 = document.createElement('div');
    sec2.innerHTML = `<h3>🪱 ${t(engine.lang, '饵料与首领饵', 'Baits & Boss Lures')}</h3>`;
    const g2 = document.createElement('div');
    g2.className = 'grid-cards';
    for (const b of Object.values(BAITS)) {
      if (b.cost === 0) continue;
      const owned = engine.ownedBaits.includes(b.id);
      addCard(g2, t(engine.lang, b.zh, b.en), t(engine.lang, b.descZh, b.descEn), b.cost, owned, () =>
        buy(b.cost, () => {
          engine.ownedBaits.push(b.id);
          engine.activeBait = b.id;
          renderHud();
        })
      );
    }
    sec2.appendChild(g2);
    body.appendChild(sec2);

    // Section 3: Weapons
    const sec3 = document.createElement('div');
    sec3.innerHTML = `<h3>🔫 ${t(engine.lang, '武器军火库', 'Weapons Armory')}</h3>`;
    const g3 = document.createElement('div');
    g3.className = 'grid-cards';
    for (const w of Object.values(WEAPONS)) {
      const owned = engine.inventory.some((x) => x?.id === w.id) && w.kind !== 'explosive';
      addCard(
        g3,
        t(engine.lang, w.zh, w.en),
        t(engine.lang, `伤害 ${w.damage} · 弹匣 ${w.magSize || '近战'}`, `DMG ${w.damage} · Mag ${w.magSize || 'Melee'}`),
        w.cost,
        owned,
        () =>
          buy(w.cost, () => {
            const existingDyn = w.kind === 'explosive' ? engine.inventory.find((x) => x?.id === 'dynamite') : null;
            if (existingDyn) {
              existingDyn.ammo = (existingDyn.ammo ?? 0) + 3;
              existingDyn.maxAmmo = Math.max(existingDyn.maxAmmo ?? 3, existingDyn.ammo);
              renderHud();
              return;
            }
            engine.addInventoryItem({
              uid: `${w.id}_${Date.now()}`,
              kind: 'weapon',
              id: w.id,
              nameZh: w.zh,
              nameEn: w.en,
              ammo: w.magSize,
              maxAmmo: w.magSize,
            });
          })
      );
    }
    sec3.appendChild(g3);
    body.appendChild(sec3);
  });
}

function openNpcModal(islandId: number) {
  const isl = ISLANDS[islandId - 1];
  openModal(t(engine.lang, isl.npcNameZh, isl.npcNameEn), (body) => {
    const bubble = document.createElement('div');
    bubble.className = 'npc-bubble';
    const actionBtn = document.createElement('button');
    actionBtn.className = 'btn-primary';

    if (islandId === 1) {
      if (!engine.questProgress.i1BossDone) {
        bubble.innerHTML = t(
          engine.lang,
          '“唔，你好。你在这里撞船了吧？只要我一睡觉，那只<b>长腿蜘蛛蟹</b>就会偷喝我的啤酒！拿上<b>空酒罐</b>挂在钓竿上把它钓出来干掉，我就把我的<b>摩托艇钥匙</b>给你！”',
          '"Uh, hello. Did you just crash here? A <b>long-legged Spider Crab</b> has been stealing my beer! Take this <b>Empty Beer Can</b>, catch and defeat it, and I\'ll trade you my <b>Boat Keys</b>!"'
        );
        const hasCan = engine.ownedBaits.includes('empty_beer_can');
        actionBtn.textContent = hasCan
          ? t(engine.lang, '已领取空酒罐 (按 B 切换并面向大海甩竿)', 'Empty Beer Can received (Press B & Cast!)')
          : t(engine.lang, '领取免费【空酒罐】饵料', 'Claim Free [Empty Beer Can] Bait');
        actionBtn.disabled = hasCan;
        actionBtn.onclick = () => {
          engine.ownedBaits.push('empty_beer_can');
          engine.activeBait = 'empty_beer_can';
          engine.questProgress.i1BeerDone = true;
          renderHud();
          showToast(t(engine.lang, '获得任务饵料：空酒罐！面向大海甩竿召唤蜘蛛蟹！', 'Got Empty Beer Can! Cast into the ocean to summon Spider Crab!'));
          closeModal();
        };
      } else {
        bubble.innerHTML = t(engine.lang, '“干得漂亮！拿上船钥匙，看右下角雷达去 2 号森林岛吧！”', '"Awesome! Take the boat keys and follow your radar to Island 2!"');
        actionBtn.textContent = t(engine.lang, '好的！', 'Got it!');
        actionBtn.onclick = closeModal;
      }
    } else if (islandId === 2) {
      bubble.innerHTML = t(
        engine.lang,
        '“你好！我想给我爸爸准备一顿惊喜晚餐，你可以帮我用<b>蚂蟥饵</b>钓出<b>大食人鲳</b>吗？记得带一把枪，击败它我会把 3 号岛的坐标添加到你的雷达上！”',
        '"Hello! I want to surprise my dad with dinner. Use <b>Leech Bait</b> to catch the <b>Giant Piranha</b>! Bring a gun—defeating it unlocks Island 3 on your radar!"'
      );
      const hasBait = engine.ownedBaits.includes('leech_bait');
      actionBtn.textContent = hasBait
        ? t(engine.lang, '已拥有蚂蟥饵', 'Already have Leech Bait')
        : t(engine.lang, '领取【蚂蟥饵】', 'Claim [Leech Bait]');
      actionBtn.disabled = hasBait;
      actionBtn.onclick = () => {
        engine.ownedBaits.push('leech_bait');
        engine.activeBait = 'leech_bait';
        renderHud();
        closeModal();
      };
    } else if (islandId === 3) {
      bubble.innerHTML = t(
        engine.lang,
        '“朋友们马上就到，但烤架上空空如也！烤鱼可以卖 1.5 倍价钱！另外海里那只巨大的<b>河鲀首领</b>超爱吃<b>胡萝卜</b>，击败它就能前往 4 号悬崖岛！”',
        '"My grill makes fish sell for 1.5x! Also, the giant <b>Pufferfish Boss</b> loves <b>Carrots</b>—defeat it to unlock Island 4!"'
      );
      const hasBait = engine.ownedBaits.includes('carrot');
      actionBtn.textContent = hasBait ? t(engine.lang, '已拥有胡萝卜', 'Already have Carrot') : t(engine.lang, '领取【胡萝卜】首领饵', 'Claim [Carrot] Boss Bait');
      actionBtn.disabled = hasBait;
      actionBtn.onclick = () => {
        engine.ownedBaits.push('carrot');
        engine.activeBait = 'carrot';
        renderHud();
        closeModal();
      };
    } else if (islandId === 4) {
      bubble.innerHTML = t(
        engine.lang,
        '“欢迎来到悬崖岛！旁边的幸运老虎机可以投入 ✨极品(Drip) 动物抽取皮肤！买好狙击枪并用<b>专业首领饵</b>召唤天上的<b>信天翁</b>，拿到前往 5 号火山岛的坐标！”',
        '"Welcome to The Cliffs! Feed ✨Drip fish into the Slot Machine for skins, and use the <b>Professional Boss Lure</b> to summon the <b>Albatross</b> for Island 5 coordinates!"'
      );
      actionBtn.textContent = t(engine.lang, '明白！', 'Understood!');
      actionBtn.onclick = closeModal;
    } else {
      bubble.innerHTML = t(
        engine.lang,
        '“这里是最终的火山岛！用<b>科技首领饵</b>召唤传说中的<b>变异弓头鲸</b>，击败它之后在火山口祭坛即可通关返航！”',
        '"This is the Volcano Island! Summon the <b>Mutated Bowhead Whale</b> with the <b>Scientific Boss Lure</b>, defeat it, and interact with the Volcano Crater to win!"'
      );
      actionBtn.textContent = t(engine.lang, '准备决战！', 'Ready for Final Boss!');
      actionBtn.onclick = closeModal;
    }

    body.appendChild(bubble);
    body.appendChild(actionBtn);
  });
}

function openCasinoModal() {
  openModal(t(engine.lang, '🎰 荒岛轮盘赌 (Roulette)', '🎰 Island Roulette'), (body) => {
    const info = document.createElement('div');
    info.className = 'npc-bubble';
    info.textContent = t(engine.lang, `当前金钱: $${engine.money}。黑/红 2倍赔率，绿(0) 14倍赔率！`, `Current Money: $${engine.money}. Black/Red pays 2x, Green pays 14x!`);
    body.appendChild(info);

    const row = document.createElement('div');
    row.className = 'grid-cards';
    const bet = 50;
    const spin = (pick: 'black' | 'red' | 'green') => {
      if (engine.money < bet) {
        showToast(t(engine.lang, '至少需要 $50 才能下注！', 'Need at least $50 to bet!'));
        return;
      }
      engine.addMoney(-bet);
      const r = Math.random();
      const res = r < 0.07 ? 'green' : r < 0.535 ? 'red' : 'black';
      if (res === pick) {
        const win = pick === 'green' ? bet * 14 : bet * 2;
        engine.addMoney(win);
        engine.audio.playCash();
        showToast(t(engine.lang, `🎉 开出 ${res.toUpperCase()}！赢得 $${win}！`, `🎉 Landed ${res.toUpperCase()}! Won $${win}!`));
      } else {
        showToast(t(engine.lang, `💸 开出 ${res.toUpperCase()}，你输了 $${bet}`, `💸 Landed ${res.toUpperCase()}, you lost $${bet}`));
      }
      openCasinoModal();
    };

    for (const [color, label, mult] of [
      ['black', t(engine.lang, '押黑色 (2x)', 'Bet Black (2x)'), '#1f2937'],
      ['red', t(engine.lang, '押红色 (2x)', 'Bet Red (2x)'), '#c0392b'],
      ['green', t(engine.lang, '押绿色 (14x)', 'Bet Green (14x)'), '#1e8449'],
    ] as const) {
      const btn = document.createElement('button');
      btn.style.background = mult;
      btn.style.color = '#fff';
      btn.style.padding = '16px';
      btn.textContent = `${label} ($${bet})`;
      btn.onclick = () => spin(color);
      row.appendChild(btn);
    }
    body.appendChild(row);
  });
}

function openSlotMachineModal() {
  openModal(t(engine.lang, '✨ 幸运老虎机 (Reel of Fortune)', '✨ Reel of Fortune'), (body) => {
    const dripIdx = engine.inventory.findIndex((x) => x?.kind === 'creature' && x.isDrip);
    const info = document.createElement('div');
    info.className = 'npc-bubble';
    info.innerHTML = t(
      engine.lang,
      `投入一只 ✨<b>极品(Drip)</b> 动物即可摇奖赢取稀有武器/船只皮肤与巨额奖金！<br>已解锁皮肤：${engine.unlockedSkins.join(', ') || '无'}`,
      `Insert a ✨<b>Drip</b> creature to spin for rare Weapon/Boat Skins + Jackpot!<br>Unlocked Skins: ${engine.unlockedSkins.join(', ') || 'None'}`
    );
    body.appendChild(info);

    const btn = document.createElement('button');
    btn.className = dripIdx >= 0 ? 'btn-primary' : 'btn-secondary';
    btn.disabled = dripIdx < 0;
    btn.textContent = dripIdx >= 0
      ? t(engine.lang, `投入 ✨${engine.inventory[dripIdx]!.nameZh} 开始摇奖！`, `Insert ✨${engine.inventory[dripIdx]!.nameEn} & SPIN!`)
      : t(engine.lang, '背包中没有 ✨极品(Drip) 动物 (买许愿骨可提升几率)', 'No ✨Drip creature in inventory (Buy Wishbone to boost chance)');
    btn.onclick = () => {
      if (dripIdx < 0) return;
      engine.inventory[dripIdx] = null;
      const skins = ['Golden Rod', 'Neon Shark Pistol', 'Volcano Boat', 'Cyber Sniper', 'Rainbow Shotgun'];
      const won = skins[Math.floor(Math.random() * skins.length)];
      if (!engine.unlockedSkins.includes(won)) engine.unlockedSkins.push(won);
      engine.addMoney(250);
      engine.audio.playCash();
      showToast(t(engine.lang, `🎰 恭喜中奖！获得皮肤【${won}】+ $250！`, `🎰 JACKPOT! Unlocked Skin [${won}] + $250!`));
      renderHud();
      openSlotMachineModal();
    };
    body.appendChild(btn);
  });
}

function openJournalModal() {
  const all = Object.values(CREATURES);
  const caughtCount = all.filter((c) => engine.journal.get(c.id)?.caught).length;
  openModal(t(engine.lang, `📖 鱼类图鉴 (${caughtCount}/${all.length})`, `📖 Fishpedia (${caughtCount}/${all.length})`), (body) => {
    const grid = document.createElement('div');
    grid.className = 'journal-grid';
    for (const c of all) {
      const rec = engine.journal.get(c.id);
      const card = document.createElement('div');
      card.className = 'journal-entry' + (rec?.caught ? ' caught' : '') + (c.isBoss ? ' boss' : '');
      card.innerHTML = `
        <div style="font-weight:800;font-size:13px">${rec?.caught ? t(engine.lang, c.zh, c.en) : '???'}</div>
        <div style="color:#9ad8ff;margin-top:4px">${c.rarity} · $${c.worth}</div>
        <div style="color:#ffef4d;margin-top:2px">${rec?.caught ? `最大 ${rec.maxWeight}kg ${rec.drip ? '✨DRIP' : ''}` : t(engine.lang, '未捕获', 'Undiscovered')}</div>
      `;
      grid.appendChild(card);
    }
    body.appendChild(grid);
  });
}

// ---------------- MENU & STARTUP ----------------
const inputName = document.getElementById('input-name') as HTMLInputElement;
const inputHat = document.getElementById('input-hat-color') as HTMLInputElement;
const inputOutfit = document.getElementById('input-outfit-color') as HTMLInputElement;
const inputServer = document.getElementById('input-server') as HTMLInputElement;
const inputRoom = document.getElementById('input-room') as HTMLInputElement;

// Restore saved server URL if any
const savedServer = localStorage.getItem('htf_server_url');
if (savedServer) inputServer.value = savedServer;

document.getElementById('btn-gen-room')!.onclick = () => {
  inputRoom.value = 'FISH-' + Math.floor(1000 + Math.random() * 9000);
};

document.getElementById('btn-lang')!.onclick = () => {
  if (engine) {
    engine.lang = engine.lang === 'zh' ? 'en' : 'zh';
    renderHud();
  }
};

document.getElementById('btn-copy-room')!.onclick = () => {
  navigator.clipboard?.writeText(engine.net.roomCode);
  showToast(t(engine.lang, `已复制房间号：${engine.net.roomCode}`, `Copied Room ID: ${engine.net.roomCode}`));
};

async function startGame(multiplayer: boolean) {
  mainMenu.classList.add('hidden');
  hud.classList.remove('hidden');
  crosshair.classList.remove('hidden');

  if (!engine) {
    engine = new GameEngine(canvas, radarCanvas, {
      onHudUpdate: renderHud,
      onToast: showToast,
      onKillscore: showKillscore,
      onInteractPrompt: (txt) => {
        const el = document.getElementById('interact-prompt')!;
        if (txt) {
          el.textContent = txt;
          el.classList.remove('hidden');
        } else {
          el.classList.add('hidden');
        }
      },
      onFishingPrompt: (status, chargePct) => {
        const wrap = document.getElementById('fishing-prompt')!;
        const stEl = document.getElementById('fishing-status')!;
        const barWrap = document.getElementById('cast-bar-wrap')!;
        const barFill = document.getElementById('cast-bar-fill')!;
        if (!status) {
          wrap.classList.add('hidden');
          return;
        }
        wrap.classList.remove('hidden');
        stEl.textContent = status;
        if (chargePct !== undefined) {
          barWrap.classList.remove('hidden');
          barFill.style.width = `${chargePct}%`;
        } else {
          barWrap.classList.add('hidden');
        }
      },
      onOpenModal: (kind: InteractablePoint['kind'], islandId: number) => {
        if (kind === 'shop') openShopModal(islandId);
        else if (kind === 'npc') openNpcModal(islandId);
        else if (kind === 'casino') openCasinoModal();
        else if (kind === 'slot') openSlotMachineModal();
      },
      onChatMessage: addChat,
      onBossUpdate: (name, hpPct, timeSec) => {
        const bar = document.getElementById('boss-bar')!;
        if (!name) {
          bar.classList.add('hidden');
          return;
        }
        bar.classList.remove('hidden');
        document.getElementById('boss-name')!.textContent = `☠️ ${name}`;
        (document.getElementById('boss-hp-fill') as HTMLElement).style.width = `${Math.max(0, hpPct)}%`;
        const m = Math.floor(timeSec / 60);
        const s = Math.floor(timeSec % 60);
        document.getElementById('boss-timer')!.textContent = `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
      },
      onGameVictory: () => {
        openModal('🏆 HOW TO FISH · 通关成功！', (body) => {
          body.innerHTML = `<div class="npc-bubble">🎉 恭喜你击败了全部 5 座岛屿的首领与最终变异弓头鲸，成功学会了《如何钓鱼》并驾驶摩托艇逃离荒岛！<br><br>你也可以关闭窗口继续自由探索、收集全图鉴与 ✨极品皮肤！</div>`;
        });
      },
    });
    await engine.init();
  }

  renderHud();

  if (multiplayer) {
    const srv = inputServer.value.trim();
    const room = (inputRoom.value.trim() || 'FISH-1001').toUpperCase();
    if (srv) {
      localStorage.setItem('htf_server_url', srv);
      engine.net.connect(srv, room, inputName.value || 'BeanFisher', inputHat.value, inputOutfit.value);
      document.getElementById('room-badge')!.classList.remove('hidden');
      document.getElementById('room-code')!.textContent = room;
    } else {
      showToast('提示：请填写 Cloudflare Worker 地址即可开启多人联机，当前先进入本地模式');
    }
  }

  canvas.requestPointerLock?.();
  showToast('欢迎来到《How to Fish 渔力全开》！先与渔夫交谈(E)或面向大海长按左键甩竿！');
}

document.getElementById('btn-play-solo')!.onclick = () => startGame(false);
document.getElementById('btn-play-multi')!.onclick = () => startGame(true);

// Global shortcuts for Journal (Tab) & Chat (T)
window.addEventListener('keydown', (e) => {
  if (!engine || !engine.running) return;
  if (e.code === 'Tab') {
    e.preventDefault();
    if (engine.modalOpen) closeModal();
    else openJournalModal();
  } else if (e.code === 'KeyT' && !engine.modalOpen && document.activeElement !== chatInput) {
    e.preventDefault();
    document.exitPointerLock?.();
    chatInput.classList.remove('hidden');
    chatInput.focus();
  } else if (e.code === 'Escape' && engine.modalOpen) {
    closeModal();
  }
});

chatInput.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') {
    const txt = chatInput.value.trim();
    if (txt) {
      addChat(inputName.value || 'Me', txt);
      engine.net.send({ type: 'chat', text: txt });
    }
    chatInput.value = '';
    chatInput.classList.add('hidden');
    canvas.requestPointerLock?.();
  } else if (e.key === 'Escape') {
    chatInput.classList.add('hidden');
    canvas.requestPointerLock?.();
  }
});
