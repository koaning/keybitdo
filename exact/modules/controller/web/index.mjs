const STORAGE_KEY = "keybitdo.keymap.v1";

const DEFAULT_MAPPINGS = [
  { control: "axis_x_neg", shortcut: "left" },
  { control: "axis_x_pos", shortcut: "right" },
  { control: "east", shortcut: "return" },
  { control: "hat_down", shortcut: "down" },
  { control: "hat_left", shortcut: "ctrl+left" },
  { control: "hat_right", shortcut: "ctrl+right" },
  { control: "hat_up", shortcut: "up" },
  { control: "lb", shortcut: "cmd+tab" },
  { control: "rt", shortcut: "shift" },
  { control: "south", shortcut: "space" },
  { control: "start", shortcut: "cmd+shift+4" },
];

// W3C Standard Gamepad button index -> keybitdo semantic control name.
const STANDARD_BUTTONS = [
  "south",
  "east",
  "west",
  "north",
  "lb",
  "rb",
  "lt",
  "rt",
  "select",
  "start",
  "ls",
  "rs",
  "hat_up",
  "hat_down",
  "hat_left",
  "hat_right",
  "home",
  "share",
];

function parsePairs(pairs) {
  const entries = [];
  for (const rawLine of String(pairs || "").split("\n")) {
    const line = rawLine.trim();
    if (!line) continue;
    const eq = line.indexOf("=");
    if (eq <= 0) continue;
    const control = line.slice(0, eq).trim();
    const shortcut = line.slice(eq + 1).trim();
    if (control && shortcut) entries.push({ control, shortcut });
  }
  entries.sort((a, b) => a.control.localeCompare(b.control));
  return entries;
}

export function implementation() {
  let deadzone = 0.5;
  let seq = 0;
  let lastPressed = "";
  let lastPressSeq = 0;
  let prevPressed = new Set();

  function sampleGamepads() {
    const pads =
      typeof navigator !== "undefined" && typeof navigator.getGamepads === "function"
        ? Array.from(navigator.getGamepads() || []).filter(Boolean)
        : [];
    const devices = pads.map((p) => p.id || "Gamepad");
    const pressedSet = new Set();
    let lx = 0;
    let ly = 0;
    let rx = 0;
    let ry = 0;
    let lt = 0;
    let rt = 0;

    for (const pad of pads) {
      pad.buttons.forEach((btn, idx) => {
        const name = STANDARD_BUTTONS[idx] || `button_${idx + 1}`;
        if (name === "lt") lt = Math.max(lt, btn.value ?? (btn.pressed ? 1 : 0));
        if (name === "rt") rt = Math.max(rt, btn.value ?? (btn.pressed ? 1 : 0));
        const active = name === "lt" || name === "rt" ? (btn.value ?? 0) > deadzone || btn.pressed : btn.pressed;
        if (active) pressedSet.add(name);
      });
      if (pad.axes.length >= 2) {
        lx = pad.axes[0] || 0;
        ly = pad.axes[1] || 0;
        if (lx > deadzone) pressedSet.add("axis_x_pos");
        if (lx < -deadzone) pressedSet.add("axis_x_neg");
        if (ly > deadzone) pressedSet.add("axis_y_pos");
        if (ly < -deadzone) pressedSet.add("axis_y_neg");
      }
      if (pad.axes.length >= 4) {
        rx = pad.axes[2] || 0;
        ry = pad.axes[3] || 0;
        if (rx > deadzone) pressedSet.add("axis_rx_pos");
        if (rx < -deadzone) pressedSet.add("axis_rx_neg");
        if (ry > deadzone) pressedSet.add("axis_ry_pos");
        if (ry < -deadzone) pressedSet.add("axis_ry_neg");
      }
    }

    for (const name of pressedSet) {
      if (!prevPressed.has(name)) {
        lastPressed = name;
        lastPressSeq += 1;
      }
    }
    prevPressed = pressedSet;
    seq += 1;

    return {
      seq,
      platform: "web",
      devices,
      pressed: Array.from(pressedSet).sort(),
      last: lastPressed,
      lastSeq: lastPressSeq,
      lx,
      ly,
      rx,
      ry,
      lt,
      rt,
      trusted: true,
      notice: "",
    };
  }

  return {
    async *events(_args, { signal }) {
      let lastKey = "";
      while (!signal.aborted) {
        const snap = sampleGamepads();
        const key = JSON.stringify({
          devices: snap.devices,
          pressed: snap.pressed,
          last: snap.last,
          lastSeq: snap.lastSeq,
          lx: Math.round(snap.lx * 20),
          ly: Math.round(snap.ly * 20),
          rx: Math.round(snap.rx * 20),
          ry: Math.round(snap.ry * 20),
          lt: Math.round(snap.lt * 20),
          rt: Math.round(snap.rt * 20),
        });
        if (key !== lastKey || seq === 1) {
          lastKey = key;
          yield snap;
        }
        await new Promise((resolve) => {
          const id = setTimeout(resolve, 40);
          signal.addEventListener("abort", () => {
            clearTimeout(id);
            resolve();
          }, { once: true });
        });
      }
    },

    async loadDefault() {
      try {
        const raw = typeof localStorage !== "undefined" ? localStorage.getItem(STORAGE_KEY) : null;
        if (raw) {
          const parsed = JSON.parse(raw);
          const entries = Object.entries(parsed.map || {})
            .map(([control, shortcut]) => ({ control, shortcut: String(shortcut) }))
            .sort((a, b) => a.control.localeCompare(b.control));
          deadzone = typeof parsed.deadzone === "number" ? parsed.deadzone : 0.5;
          return {
            path: "keymap.json",
            deadzone,
            mappings: entries,
            unsaved: false,
            status: "Loaded saved keymap from browser storage",
          };
        }
      } catch {
        // Ignore corrupt storage and fall back to starter template.
      }
      return {
        path: "keymap.json",
        deadzone: 0.5,
        mappings: DEFAULT_MAPPINGS,
        unsaved: true,
        status: "Loaded starter mappings (keymap.example.json)",
      };
    },

    async setMode({ active }) {
      return Boolean(active);
    },

    async syncConfig({ deadzone: dz }) {
      deadzone = Number(dz) || 0.5;
      return true;
    },

    async loadFile({ path }) {
      return this.loadDefault().then((data) => ({
        ...data,
        path: path || "keymap.json",
      }));
    },

    async saveFile({ path, deadzone: dz, pairs }) {
      const entries = parsePairs(pairs);
      deadzone = Number(dz) || 0.5;
      const map = Object.fromEntries(entries.map((e) => [e.control, e.shortcut]));
      const payload = { deadzone, map };
      try {
        if (typeof localStorage !== "undefined") {
          localStorage.setItem(STORAGE_KEY, JSON.stringify(payload, null, 2));
        }
      } catch {
        // Storage unavailable
      }
      return {
        path: path || "keymap.json",
        deadzone,
        mappings: entries,
        unsaved: false,
        status: `Saved ${path || "keymap.json"}`,
      };
    },

    async checkPermission() {
      return sampleGamepads();
    },
  };
}
