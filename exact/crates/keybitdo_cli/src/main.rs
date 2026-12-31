use keybitdo_engine::{KeybitdoEngine, KeymapConfig};
use std::env;
use std::process;
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Arc,
};
#[cfg(not(target_os = "macos"))]
use std::thread;
#[cfg(not(target_os = "macos"))]
use std::time::Duration;

const USAGE: &str = "\
usage: keybitdo-cli probe [--any]
       keybitdo-cli run [--config keymap.json] [--any]

  probe   print every virtual button press/release from connected controllers
  run     send configured keyboard shortcuts (via /dev/uinput on Ubuntu/Linux)

  --config  path to JSON keymap (default: keymap.json)
  --any     match any gamepad, not only 8BitDo / Bluetooth pads
";

fn main() {
    let mut args = env::args().skip(1);
    let Some(cmd) = args.next() else {
        eprintln!("{USAGE}");
        process::exit(1);
    };
    if matches!(cmd.as_str(), "-h" | "--help" | "help") {
        println!("{USAGE}");
        return;
    }

    let mut config_path = "keymap.json".to_string();
    let mut match_any = false;
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--any" => match_any = true,
            "--config" => {
                let Some(p) = args.next() else {
                    eprintln!("error: --config needs a path");
                    process::exit(1);
                };
                config_path = p;
            }
            other => {
                eprintln!("error: unknown argument '{other}'\n\n{USAGE}");
                process::exit(1);
            }
        }
    }

    let engine = KeybitdoEngine::new();
    let perm = engine.check_permissions();
    if !perm.ok {
        eprintln!("warning: {}", perm.detail);
    }

    match cmd.as_str() {
        "probe" => {
            let prev_pressed = std::sync::Mutex::new(Vec::<String>::new());
            let prev_devices = std::sync::Mutex::new(Vec::<String>::new());
            engine.subscribe(move |snap| {
                let mut last_dev = prev_devices.lock().unwrap();
                if snap.devices != *last_dev {
                    println!("connected devices: {:?}", snap.devices);
                    *last_dev = snap.devices.clone();
                }
                let mut last = prev_pressed.lock().unwrap();
                if snap.pressed != *last {
                    println!(
                        "pressed={:?} lt={:.2} rt={:.2} l=({:.2},{:.2}) r=({:.2},{:.2})",
                        snap.pressed,
                        snap.left_trigger,
                        snap.right_trigger,
                        snap.left_x,
                        snap.left_y,
                        snap.right_x,
                        snap.right_y
                    );
                    *last = snap.pressed;
                }
            });
            engine.ensure_started(match_any);
            println!("probing gamepads on {} (Ctrl-C to quit)…", KeybitdoEngine::platform_name());
        }
        "run" => {
            let cfg = match KeymapConfig::load(&config_path) {
                Ok(c) => c,
                Err(err) => {
                    eprintln!("error: {err}");
                    process::exit(1);
                }
            };
            if let Err(err) = engine.apply_keymap(cfg.effective_deadzone(), &cfg.map) {
                eprintln!("error: {err}");
                process::exit(1);
            }
            engine.set_active_mode(true);
            engine.ensure_started(match_any);
            println!(
                "loaded {} mappings from {} (deadzone {:.2}). Ctrl-C to quit.",
                cfg.map.len(),
                config_path,
                cfg.effective_deadzone()
            );
        }
        other => {
            eprintln!("error: unknown command '{other}'\n\n{USAGE}");
            process::exit(1);
        }
    }

    let running = Arc::new(AtomicBool::new(true));
    while running.load(Ordering::Relaxed) {
        #[cfg(target_os = "macos")]
        keybitdo_engine::pump_main_runloop(0.05);
        #[cfg(not(target_os = "macos"))]
        thread::sleep(Duration::from_millis(200));
    }
}
