//! X2Win launcher: a GTA VI themed menu (play, settings, add to Steam,
//! setup and update, logs) for the X2Win emulator.
//!
//! The same program, named "Play GTA VI.exe" (or started with --direct),
//! starts the game straight away with the saved settings and no menu.

#![windows_subsystem = "windows"]

// The bindings file and its defaults, shared with the engines' F1 menus.
#[allow(dead_code)]
#[path = "../../crates/victory-gpu/src/controls.rs"]
mod controls;
mod cnf;
mod detect;
mod engine;
mod extras;
mod game;
mod intro;
mod pin;
mod settings;
mod share;
mod splash;
mod steam;
mod ui;
mod update;

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

/// The small loading window (splash.rs) until the game's window is up or it
/// ends. True when the game's window came up.
fn run_splash(ended: Arc<AtomicBool>, shot: Option<std::path::PathBuf>) -> bool {
    let icon = std::fs::read(settings::art("icon_256.png"))
        .ok()
        .and_then(|b| eframe::icon_data::from_png_bytes(&b).ok());
    let mut viewport = eframe::egui::ViewportBuilder::default()
        .with_title("Play GTA VI")
        .with_inner_size(splash::SIZE)
        .with_resizable(false)
        .with_decorations(false)
        .with_transparent(true)
        .with_always_on_top();
    if let Some(icon) = icon {
        viewport = viewport.with_icon(Arc::new(icon));
    }
    let shown = Arc::new(AtomicBool::new(false));
    let seen = shown.clone();
    let options = eframe::NativeOptions { viewport, centered: true, ..Default::default() };
    let _ = eframe::run_native(
        "Play GTA VI",
        options,
        Box::new(move |cc| Ok(Box::new(splash::Alone::new(cc, ended, shot, seen)))),
    );
    shown.load(Ordering::SeqCst)
}

/// Waits until the process `pid` ends (at once if it cannot be opened).
fn wait_for_process(pid: u32) {
    type Handle = *mut core::ffi::c_void;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn OpenProcess(access: u32, inherit: i32, pid: u32) -> Handle;
        fn WaitForSingleObject(h: Handle, ms: u32) -> u32;
        fn CloseHandle(h: Handle) -> i32;
    }
    const SYNCHRONIZE: u32 = 0x0010_0000;
    // SAFETY: a handle we open, wait on and close.
    unsafe {
        let h = OpenProcess(SYNCHRONIZE, 0, pid);
        if !h.is_null() {
            WaitForSingleObject(h, u32::MAX);
            CloseHandle(h);
        }
    }
}

fn direct_mode() -> bool {
    let name = std::env::current_exe()
        .ok()
        .and_then(|p| p.file_stem().map(|s| s.to_string_lossy().to_lowercase()))
        .unwrap_or_default();
    name.starts_with("play") || std::env::args().any(|a| a == "--direct")
}

/// A Windows message box of `kind` (MB_* flags); returns the button pressed.
fn show_box(text: &str, title: &str, kind: u32) -> i32 {
    fn wide(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(std::iter::once(0)).collect()
    }
    unsafe extern "system" {
        fn MessageBoxW(hwnd: *mut core::ffi::c_void, text: *const u16, caption: *const u16, kind: u32) -> i32;
    }
    let (t, c) = (wide(text), wide(title));
    // SAFETY: two NUL-terminated UTF-16 strings that live across the call.
    unsafe { MessageBoxW(std::ptr::null_mut(), t.as_ptr(), c.as_ptr(), kind) }
}

fn message_box(text: &str, title: &str) {
    show_box(text, title, 0x10);
}

/// Yes / No with a warning sign; true for Yes.
fn ask_yes_no(text: &str, title: &str) -> bool {
    const MB_YESNO: u32 = 0x4;
    const MB_ICONWARNING: u32 = 0x30;
    const IDYES: i32 = 6;
    show_box(text, title, MB_YESNO | MB_ICONWARNING) == IDYES
}

fn main() {
    pin::set_process_app_id();
    if std::env::args().any(|a| a == "--pin-taskbar") {
        std::process::exit(pin::taskbar_child());
    }
    if std::env::args().any(|a| a == "--make-shortcuts") {
        // Setup: both programs in the Start menu, the launcher on the Desktop.
        pin::start_shortcuts();
        if let Ok(desktop) = pin::desktop_dir() {
            let _ = pin::shortcut(pin::Which::Launcher, &desktop);
        }
        return;
    }
    let args: Vec<String> = std::env::args().collect();
    let after = |flag: &str| args.iter().position(|a| a == flag).and_then(|i| args.get(i + 1)).cloned();
    // --splash <pid>: the launcher's loading window for a game it started.
    if let Some(pid) = after("--splash").and_then(|p| p.parse::<u32>().ok()) {
        let ended = Arc::new(AtomicBool::new(false));
        let flag = ended.clone();
        std::thread::spawn(move || {
            wait_for_process(pid);
            flag.store(true, Ordering::SeqCst);
        });
        run_splash(ended, None);
        return;
    }
    // --export-settings <file> / --import-settings <file>: SETTINGS > SHARE SETTINGS without
    // the menu (share.rs). Exit code 0 when done; what went wrong on stderr.
    if let Some(file) = after("--export-settings") {
        let s = settings::Settings::load();
        match share::export_file(&s, std::path::Path::new(&file)) {
            Ok(()) => println!("Settings exported to {file}"),
            Err(e) => {
                eprintln!("{e}");
                std::process::exit(1);
            }
        }
        return;
    }
    if let Some(file) = after("--import-settings") {
        match share::import_file(std::path::Path::new(&file), &settings::Settings::load()) {
            Ok((_, done)) => println!("Imported: {}", done.join(", ")),
            Err(e) => {
                eprintln!("{e}");
                std::process::exit(1);
            }
        }
        return;
    }
    // --splash-shot <file>: a picture of the loading window, for checking it.
    if let Some(file) = after("--splash-shot") {
        run_splash(Arc::new(AtomicBool::new(false)), Some(file.into()));
        return;
    }
    if direct_mode() {
        if let Some(w) = game::memory_warning(engine::resolve(&settings::Settings::load()).0) {
            if !ask_yes_no(&format!("{w}

Play anyway?"), "Play GTA VI") {
                return;
            }
        }
        let mut s = settings::Settings::load();
        match game::start(&mut s) {
            Ok((mut child, _)) => {
                let began = std::time::Instant::now();
                let ended = Arc::new(AtomicBool::new(false));
                let flag = ended.clone();
                let waiter = std::thread::spawn(move || {
                    let code = child.wait().ok();
                    flag.store(true, Ordering::SeqCst);
                    code
                });
                let window_up = run_splash(ended, None);
                // The loading window closes when the game's is up; this program
                // stays until the game ends, as before.
                let code = waiter.join().ok().flatten();
                let early = !window_up && began.elapsed().as_secs() < 60 && !code.is_some_and(|c| c.success());
                if early {
                    message_box(
                        &format!("GTA VI stopped while starting. The logs are in {}", game::logs().display()),
                        "Play GTA VI",
                    );
                }
            }
            Err(e) => message_box(&e, "Play GTA VI"),
        }
        return;
    }
    let icon = std::fs::read(settings::art("icon_256.png"))
        .ok()
        .and_then(|b| eframe::icon_data::from_png_bytes(&b).ok());
    let mut viewport = eframe::egui::ViewportBuilder::default()
        .with_title("X2Win Launcher")
        .with_inner_size([1180.0, 720.0])
        .with_min_inner_size([980.0, 620.0])
        .with_decorations(false)
        .with_transparent(true);
    if let Some(icon) = icon {
        viewport = viewport.with_icon(std::sync::Arc::new(icon));
    }
    // --screenshots <folder>: the README's pictures, drawn off the screen.
    let shots = args.iter().position(|a| a == "--screenshots").and_then(|i| args.get(i + 1)).map(std::path::PathBuf::from);
    if shots.is_some() {
        viewport = viewport.with_position([-4000.0, 0.0]).with_taskbar(false);
    }
    let options = eframe::NativeOptions { viewport, centered: shots.is_none(), ..Default::default() };
    if let Err(e) = eframe::run_native("X2Win Launcher", options, Box::new(move |cc| Ok(Box::new(ui::App::new(cc, shots))))) {
        message_box(&format!("The launcher could not open its window: {e}"), "X2Win Launcher");
    }
}
