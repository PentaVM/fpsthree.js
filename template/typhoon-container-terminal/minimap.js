// The minimap: a round radar in the corner. The yard's walls come from the
// game's navigation grid (every stack, crane leg and building, as the soldiers
// themselves path round them), drawn once; each frame a disc of it round the
// player is cut out, turned with the view (or north up), and the soldiers are
// drawn on it: red when they have you in sight, orange when they hunt, fading
// grey as they fall. Those beyond its edge sit on the rim as small wedges.

const RANGE = 42; // metres from the centre to the rim

export function createMinimap(root, { nav }) {
  const wrap = document.createElement("div");
  wrap.className = "hud-minimap";
  const cv = document.createElement("canvas");
  wrap.append(cv);
  const label = document.createElement("b");
  label.className = "mm-n";
  label.textContent = "N";
  wrap.append(label);
  root.append(wrap);
  const ctx = cv.getContext("2d");

  // the walls, one pixel a grid cell
  const { blocked, NX, NZ, GRID } = nav;
  const base = document.createElement("canvas");
  base.width = NX;
  base.height = NZ;
  {
    const b = base.getContext("2d");
    const img = b.createImageData(NX, NZ);
    for (let j = 0; j < NZ; j++)
      for (let i = 0; i < NX; i++) {
        const k = (j * NX + i) * 4;
        if (blocked[j * NX + i]) {
          // edges brighter than the insides, so stacks read as blocks
          const edge = !blocked[j * NX + Math.max(0, i - 1)] || !blocked[j * NX + Math.min(NX - 1, i + 1)] || !blocked[Math.max(0, j - 1) * NX + i] || !blocked[Math.min(NZ - 1, j + 1) * NX + i];
          img.data[k] = edge ? 196 : 120;
          img.data[k + 1] = edge ? 204 : 128;
          img.data[k + 2] = edge ? 196 : 124;
          img.data[k + 3] = edge ? 235 : 150;
        } else img.data[k + 3] = 0;
      }
    b.putImageData(img, 0, 0);
  }

  let size = 0, dpr = 1, visible = true, rotate = true, scale = 1;
  const fit = () => {
    const css = Math.round(150 * scale * (innerWidth < 700 ? 0.82 : 1));
    dpr = Math.min(2, devicePixelRatio || 1);
    if (css === size && cv.width === Math.round(css * dpr)) return;
    size = css;
    wrap.style.width = wrap.style.height = css + "px";
    cv.width = cv.height = Math.round(css * dpr);
  };

  let pulse = 0, acc = 1;
  return {
    configure({ show = visible, size: s = scale, rotate: r = rotate } = {}) {
      visible = show;
      scale = s;
      rotate = r;
      wrap.hidden = !visible;
    },
    /** player: { x, z, yaw }, enemies: [{ x, z, alive, dying, sees, deadT }] */
    update(dt, player, enemies, hidden = false) {
      if (!visible) return;
      wrap.hidden = hidden;
      if (hidden) return;
      // thirty times a second is plenty for a radar (half the cost)
      pulse += dt;
      acc += dt;
      if (acc < 1 / 31) return;
      const step = acc;
      acc = 0;
      fit();
      const W = cv.width, R = W / 2, ppm = R / RANGE; // pixels a metre
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, W, W);
      ctx.save();
      ctx.beginPath();
      ctx.arc(R, R, R - 1, 0, Math.PI * 2);
      ctx.clip();
      // ground
      ctx.fillStyle = "rgba(14,18,20,0.62)";
      ctx.fillRect(0, 0, W, W);
      // the world, turned so the view points up (or north up)
      const turn = rotate ? player.yaw : 0;
      ctx.translate(R, R);
      ctx.rotate(turn);
      ctx.scale(ppm, ppm);
      ctx.translate(-player.x, -player.z);
      ctx.imageSmoothingEnabled = true;
      ctx.drawImage(base, GRID.x0, GRID.z0, NX * GRID.cell, NZ * GRID.cell);
      // range rings
      ctx.lineWidth = 1 / ppm;
      ctx.strokeStyle = "rgba(220,230,220,0.12)";
      for (const r of [14, 28]) {
        ctx.beginPath();
        ctx.arc(player.x, player.z, r, 0, Math.PI * 2);
        ctx.stroke();
      }
      ctx.restore();

      // the view's cone
      ctx.save();
      ctx.translate(R, R);
      ctx.rotate(rotate ? 0 : -player.yaw);
      const cone = ctx.createRadialGradient(0, 0, 0, 0, 0, R * 0.85);
      cone.addColorStop(0, "rgba(235,240,225,0.28)");
      cone.addColorStop(1, "rgba(235,240,225,0)");
      ctx.fillStyle = cone;
      ctx.beginPath();
      ctx.moveTo(0, 0);
      ctx.arc(0, 0, R * 0.85, -Math.PI / 2 - 0.6, -Math.PI / 2 + 0.6);
      ctx.closePath();
      ctx.fill();
      ctx.restore();

      // the soldiers
      const cs = Math.cos(turn), sn = Math.sin(turn);
      for (const e of enemies) {
        if (!e.alive && !e.dying) continue;
        const dx = e.x - player.x, dz = e.z - player.z;
        let x = (dx * cs - dz * sn) * ppm, y = (dx * sn + dz * cs) * ppm;
        const d = Math.hypot(x, y), edge = R - 7 * dpr;
        const out = d > edge;
        if (out) (x *= edge / d), (y *= edge / d);
        ctx.save();
        ctx.translate(R + x, R + y);
        if (!e.alive) {
          ctx.globalAlpha = Math.max(0, 1 - (e.deadT || 0) / 3) * 0.7;
          ctx.strokeStyle = "#9a9a92";
          ctx.lineWidth = 1.6 * dpr;
          const s = 3.2 * dpr;
          ctx.beginPath();
          ctx.moveTo(-s, -s), ctx.lineTo(s, s), ctx.moveTo(s, -s), ctx.lineTo(-s, s);
          ctx.stroke();
        } else {
          const hot = e.sees;
          // lit by a strike: a white ring going out from him
          if (e.flashT > 0) {
            e.flashT = Math.max(0, e.flashT - step * 0.8);
            ctx.globalAlpha = e.flashT * 0.9;
            ctx.strokeStyle = "#dfe8ff";
            ctx.lineWidth = 1.5 * dpr;
            ctx.beginPath();
            ctx.arc(0, 0, (5 + (1 - e.flashT) * 10) * dpr, 0, Math.PI * 2);
            ctx.stroke();
            ctx.globalAlpha = 1;
          }
          const col = hot ? "#ff4b33" : "#f0a43a";
          if (out) {
            // a wedge on the rim, pointing at him
            ctx.rotate(Math.atan2(y, x));
            ctx.fillStyle = col;
            ctx.globalAlpha = 0.85;
            ctx.beginPath();
            ctx.moveTo(5 * dpr, 0), ctx.lineTo(-3 * dpr, -4 * dpr), ctx.lineTo(-3 * dpr, 4 * dpr);
            ctx.closePath();
            ctx.fill();
          } else {
            if (hot) {
              ctx.globalAlpha = 0.35 + 0.3 * Math.sin(pulse * 9);
              ctx.fillStyle = col;
              ctx.beginPath();
              ctx.arc(0, 0, 7 * dpr, 0, Math.PI * 2);
              ctx.fill();
            }
            ctx.globalAlpha = 1;
            ctx.fillStyle = col;
            ctx.strokeStyle = "rgba(0,0,0,0.7)";
            ctx.lineWidth = 1.2 * dpr;
            ctx.beginPath();
            ctx.arc(0, 0, 3.6 * dpr, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
          }
        }
        ctx.restore();
      }

      // the player: an arrow at the centre
      ctx.save();
      ctx.translate(R, R);
      ctx.rotate(rotate ? 0 : -player.yaw);
      ctx.fillStyle = "#e9f2dc";
      ctx.strokeStyle = "rgba(0,0,0,0.75)";
      ctx.lineWidth = 1.4 * dpr;
      const a = 6.5 * dpr;
      ctx.beginPath();
      ctx.moveTo(0, -a), ctx.lineTo(a * 0.72, a * 0.8), ctx.lineTo(0, a * 0.38), ctx.lineTo(-a * 0.72, a * 0.8);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      ctx.restore();
      // the rim
      ctx.strokeStyle = "rgba(235,240,225,0.45)";
      ctx.lineWidth = 1.5 * dpr;
      ctx.beginPath();
      ctx.arc(R, R, R - 1, 0, Math.PI * 2);
      ctx.stroke();
      // north, on the rim
      const na = -Math.PI / 2 + turn;
      label.style.transform = `translate(${(Math.cos(na) * (size / 2 - 9)).toFixed(1)}px, ${(Math.sin(na) * (size / 2 - 9)).toFixed(1)}px)`;
    },
  };
}
