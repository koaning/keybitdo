use super::api::{
    CheckPermissionArgs, Context, ControllerSnapshot, EventsArgs, KeymapPayload, LoadDefaultArgs,
    LoadFileArgs, MappingEntry, Operations, SaveFileArgs, Sender, SetModeArgs, SyncConfigArgs,
};
use keybitdo_engine::{EngineSnapshot, KeybitdoEngine};
use std::collections::BTreeMap;
use std::sync::{mpsc, Arc};
use std::thread;

#[derive(Default)]
pub struct Provider {
    engine: Arc<KeybitdoEngine>,
}

fn to_api_snapshot(snap: EngineSnapshot) -> ControllerSnapshot {
    ControllerSnapshot {
        seq: snap.seq as f64,
        platform: snap.platform,
        devices: snap.devices,
        pressed: snap.pressed,
        last: snap.last_pressed,
        last_seq: snap.last_press_seq as f64,
        lx: snap.left_x,
        ly: snap.left_y,
        rx: snap.right_x,
        ry: snap.right_y,
        lt: snap.left_trigger,
        rt: snap.right_trigger,
        trusted: snap.permission_ok,
        notice: snap.permission_detail,
    }
}

fn parse_pairs(pairs: &str) -> BTreeMap<String, String> {
    let mut map = BTreeMap::new();
    for line in pairs.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        if let Some((control, shortcut)) = trimmed.split_once('=') {
            let c = control.trim();
            let s = shortcut.trim();
            if !c.is_empty() && !s.is_empty() {
                map.insert(c.to_string(), s.to_string());
            }
        }
    }
    map
}

fn to_mapping_entries(map: &BTreeMap<String, String>) -> Vec<MappingEntry> {
    map.iter()
        .map(|(control, shortcut)| MappingEntry {
            control: control.clone(),
            shortcut: shortcut.clone(),
        })
        .collect()
}

impl Operations for Provider {
    fn events(
        &mut self,
        _: &Context,
        args: EventsArgs,
        sender: Sender<ControllerSnapshot>,
    ) -> Result<(), String> {
        self.engine.ensure_started(args.all);
        let (tx, rx) = mpsc::channel::<Option<EngineSnapshot>>();
        let tx_sub = tx.clone();
        let initial = self.engine.subscribe(move |snap| {
            let _ = tx_sub.send(Some(snap));
        });
        let tx_close = tx;
        sender.on_close(move || {
            let _ = tx_close.send(None);
        });

        thread::spawn(move || {
            if sender.send(to_api_snapshot(initial)).is_err() {
                return;
            }
            while let Ok(Some(snap)) = rx.recv() {
                if sender.send(to_api_snapshot(snap)).is_err() {
                    break;
                }
            }
        });
        Ok(())
    }

    fn load_default(&mut self, _: &Context, _: LoadDefaultArgs) -> Result<KeymapPayload, String> {
        let (path, cfg, from_example) = self.engine.load_default_keymap();
        let path_str = path.to_string_lossy().to_string();
        let status = if from_example {
            format!("Loaded starter mappings (save to {path_str})")
        } else {
            format!("Loaded {path_str}")
        };
        Ok(KeymapPayload {
            path: path_str,
            deadzone: cfg.effective_deadzone(),
            mappings: to_mapping_entries(&cfg.map),
            unsaved: from_example,
            status,
        })
    }

    fn set_mode(&mut self, _: &Context, args: SetModeArgs) -> Result<bool, String> {
        self.engine.set_active_mode(args.active);
        Ok(args.active)
    }

    fn sync_config(&mut self, _: &Context, args: SyncConfigArgs) -> Result<bool, String> {
        let map = parse_pairs(&args.pairs);
        self.engine.apply_keymap(args.deadzone, &map)?;
        Ok(true)
    }

    fn load_file(&mut self, _: &Context, args: LoadFileArgs) -> Result<KeymapPayload, String> {
        let path = args.path.trim().to_string();
        let cfg = self.engine.load_keymap_file(&path)?;
        Ok(KeymapPayload {
            path: path.clone(),
            deadzone: cfg.effective_deadzone(),
            mappings: to_mapping_entries(&cfg.map),
            unsaved: false,
            status: format!("Loaded {path}"),
        })
    }

    fn save_file(&mut self, _: &Context, args: SaveFileArgs) -> Result<KeymapPayload, String> {
        let path = args.path.trim().to_string();
        let map = parse_pairs(&args.pairs);
        self.engine.save_keymap_file(&path, args.deadzone, map.clone())?;
        Ok(KeymapPayload {
            path: path.clone(),
            deadzone: (args.deadzone * 20.0).round() / 20.0,
            mappings: to_mapping_entries(&map),
            unsaved: false,
            status: format!("Saved {path}"),
        })
    }

    fn check_permission(
        &mut self,
        _: &Context,
        _: CheckPermissionArgs,
    ) -> Result<ControllerSnapshot, String> {
        let perm = self.engine.request_permissions();
        let mut snap = self.engine.current_snapshot();
        snap.permission_ok = perm.ok;
        snap.permission_detail = perm.detail;
        Ok(to_api_snapshot(snap))
    }
}
