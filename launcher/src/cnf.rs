//! X2Win (NVIDIA): X2Win's fork of CNF/LarpCity in engines\cnf (branch `x2win`),
//! the main NVIDIA engine since 2026-12-08. Its larp.exe is started from here:
//!
//! `larp.exe run "<game exe>" --execute --console <series-s|series-x>`
//!
//! with `LARP_*` variables made from the launcher's choices ([`env`]). Its saves are
//! X2Win's own (`data_dir`, %LOCALAPPDATA%\x2win\data): larp reads and writes them in the
//! same format as Darner and X2Win (AMD) (VIctory's: `Name~hash\vN` with a manifest,
//! a new version staged and renamed into place), and the launcher copies them aside
//! (`engine::back_up_saves`) before X2Win (NVIDIA) first plays them.
//!
//! What only the game's F10 menu changes once the engine has run (resolution,
//! frame-rate cap, texture detail, sharpening, ray tracing) is put into its
//! settings.ini once, before its first start, from the player's X2Win settings
//! ([`seed_settings`]); the keys are its `controls.ini`, written from the player's
//! X2Win controls ([`write_controls`]).

use crate::engine::{self, Engine};
use crate::settings::{Settings, root};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// The game's title id: its folder under the saves' folder.
const TITLE: &str = "7952987A";

pub fn dir() -> PathBuf {
    root().join("engines").join("cnf")
}

/// Its program, when built (`cargo build --release -p larp`).
#[allow(dead_code)]
pub fn exe() -> Option<PathBuf> {
    exe_of(crate::engine::Engine::Cnf)
}

/// A larp engine's folder: CNF's, vodka's (X2Win's changes on vodka), LarpCity (AMD)'s or
/// Vodka RDNA's.
pub fn dir_of(e: crate::engine::Engine) -> PathBuf {
    use crate::engine::Engine;
    match e {
        Engine::Vodka | Engine::LarpAmd | Engine::VodkaRdna | Engine::LarpNvidia => crate::engine::nvidia_dir(e),
        _ => dir(),
    }
}

/// A larp engine's program, when built: larp.exe, the vodkas' vodka.exe.
pub fn exe_of(e: crate::engine::Engine) -> Option<PathBuf> {
    use crate::engine::Engine;
    let name = if matches!(e, Engine::Vodka | Engine::VodkaRdna) { "vodka.exe" } else { "larp.exe" };
    let p = dir_of(e).join("target").join("release").join(name);
    p.is_file().then_some(p)
}

/// Where its menu (F10) keeps its settings: beside the saves.
pub fn settings_file() -> PathBuf {
    crate::settings::saves_dir(crate::engine::Engine::Cnf.saves_key()).join(TITLE).join("settings.ini")
}

/// X2Win (NVIDIA)'s own files: %LOCALAPPDATA%\x2win\cnf.
fn home() -> PathBuf {
    PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("x2win").join("cnf")
}

/// Its keys (`LARP_CONTROLS_INI`): the F10 menu's CONTROLS saves here too.
pub fn controls_file() -> PathBuf {
    home().join("controls.ini")
}

/// Its shader and pipeline cache (`LARP_CACHE_DIR`): %LOCALAPPDATA%\x2win\cnf\cache, or
/// the one X2Win's CNF tests already filled (%LOCALAPPDATA%\larp-bench\cache) while there
/// is no cache of its own, so the first start does not translate every shader again.
pub fn cache_dir() -> PathBuf {
    let own = home().join("cache");
    let bench = PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("larp-bench").join("cache");
    if !own.exists() && bench.is_dir() { bench } else { own }
}

/// `KEY=value` lines (Darner's darner-settings.txt), the last of a key winning; an empty
/// value is left out.
fn key_values(text: &str) -> BTreeMap<String, String> {
    let mut m = BTreeMap::new();
    for line in text.lines() {
        let line = line.trim().trim_start_matches('\u{feff}');
        if line.starts_with('#') {
            continue;
        }
        if let Some((k, v)) = line.split_once('=') {
            let (k, v) = (k.trim(), v.trim());
            if !k.is_empty() && !v.is_empty() {
                m.insert(k.to_owned(), v.to_owned());
            }
        }
    }
    m
}

/// What Darner's F1 menu saved: the player's play settings until X2Win (NVIDIA).
pub fn darner_menu() -> BTreeMap<String, String> {
    key_values(&std::fs::read_to_string(engine::menu_file(Engine::Nvidia)).unwrap_or_default())
}

/// The console the title is told it runs on: the launcher's (Custom), else the one
/// detected for this PC, else Darner's F1 choice, else Series S.
pub fn console(s: &Settings, menu: &BTreeMap<String, String>) -> &'static str {
    let custom = s.custom() && !s.get("Console").is_empty() && s.get("Console") != "auto";
    let pick = if custom { s.get("Console") } else { s.get("AutoConsole") };
    let pick = if pick.is_empty() { menu.get("DARNER_MENU_CONSOLE").map(String::as_str).unwrap_or("") } else { pick };
    if pick == "series-x" { "series-x" } else { "series-s" }
}

/// The `LARP_*` variables for the launcher's choices, the ones the launcher's Settings
/// page has rows for (the game's F10 menu shows them as set by the launcher):
///
/// - DLSS (NvDlss): `LARP_UPSCALER` dlss and `LARP_UPSCALER_SCALE`, or off;
/// - frame generation (NvFrameGen): `LARP_FRAME_GENERATION` 2x to 4x (it turns DLSS on);
/// - mouse and keyboard: `LARP_CONTROLS=mnk` and the keys' file;
/// - Darner's skipping of the intro movies (`DARNER_SKIP_BINK`): `LARP_SKIP_INTRO` (the intro alone:
///   `LARP_SKIP_BINK=1` skips every movie that does not loop, the TVs' shows too, which stay green);
/// - where the saves, the cache and NVIDIA's files are.
pub fn env(s: &Settings, menu: &BTreeMap<String, String>, dlss_dir: &Path) -> Vec<(&'static str, String)> {
    let mut v: Vec<(&'static str, String)> = vec![
        ("LARP_DATA_DIR", crate::settings::saves_dir_for(s, crate::engine::Engine::Cnf.saves_key()).to_string_lossy().to_string()),
        ("LARP_CACHE_DIR", cache_dir().to_string_lossy().to_string()),
        ("LARP_CONTROLS", "mnk".to_owned()),
        // The smoothness line a second and the frame times every 5 s: hitches in play are found
        // afterwards (a few log lines; nothing on the picture).
        ("LARP_SMOOTHNESS", "1".to_owned()),
        ("LARP_FRAME_TIMES", "1".to_owned()),
        ("LARP_CONTROLS_INI", controls_file().to_string_lossy().to_string()),
    ];
    if dlss_dir.is_dir() {
        v.push(("LARP_DLSS_PATH", dlss_dir.to_string_lossy().to_string()));
    }
    // The upscaler, its mode and frame generation are the F10 menu's (settings.ini, seeded
    // from NvDlss and NvFrameGen by `seed_settings`, [`menu_values`]): an environment
    // value would fix them there, unchangeable in play.
    if menu.get("DARNER_SKIP_BINK").is_some_and(|b| b == "1") || s.get("SkipIntro") == "1" {
        v.push(("LARP_SKIP_INTRO", "1".to_owned()));
    }
    // Light without the title's ray tracing (only while ray tracing is off), as X2Win's Darner
    // plays it: the stand-in at the launcher's strength (VICTORY_AMBIENT, else 0.8) and the air
    // held to it; no reflection stand-in (it took garbage colours in Darner, 2026-11-28).
    let ambient = s.get("VICTORY_AMBIENT").parse::<f32>().ok().filter(|a| a.is_finite() && *a >= 0.0).unwrap_or(0.8);
    v.push(("LARP_AMBIENT", format!("{ambient}")));
    v.push(("LARP_AMBIENT_AIR", "1".to_owned()));
    v
}

/// The settings.ini put in place before X2Win (NVIDIA)'s first start, from the player's
/// X2Win play settings: Darner's F1 menu's where it saved one, else the launcher's.
/// From then on the game's F10 menu changes them (and writes its other options here).
pub fn settings_text(s: &Settings, menu: &BTreeMap<String, String>) -> String {
    let get = |k: &str| menu.get(k).map(String::as_str).unwrap_or("");
    // Darner's RESOLUTION: 1080to1440 is a 1080p scene (X2Win's CNF tests: 1080p).
    let resolution = match get("DARNER_MENU_RES") {
        "4k" => "3840x2160",
        "1440" => "2560x1440",
        "1080to1440" => "1920x1080",
        _ => match s.get("VICTORY_OUTPUT") {
            o @ ("1920x1080" | "2560x1440") if s.custom() => o,
            _ => "default",
        },
    };
    let fps = match get("DARNER_MENU_FPS") {
        f @ ("30" | "40" | "60") => f,
        _ if s.custom() && !s.get("VICTORY_FRAME_INTERVAL_MS").is_empty() => "60",
        _ => "default",
    };
    let textures = match get("DARNER_TEXTURE_QUALITY") {
        "low" => "2 levels down",
        "medium" => "1 level down",
        "high" | "ultra" => "full",
        _ => "default",
    };
    let sharpening = match get("DARNER_SHARPEN") {
        "0" => "off",
        _ => "default",
    };
    // Always on for now: the engine's ray tracing off switch (rayswitch.rs) makes every ray
    // miss, and the title then lights rooms almost black with blue speckle (bench r2-cnf2,
    // 2026-12-08). Seed `off` again once that path renders as Darner's does.
    let _ = (get("DARNER_MENU_RT"), s.get("RayTracing"));
    let rays = "on";
    format!(
        "; Written by the X2Win launcher before X2Win (NVIDIA)'s first start, from your X2Win play settings\n\
         ; (Darner's F1 menu, else the launcher's). The game's F10 menu changes them from now on.\n\
         ; `default` leaves the title's own value.\n\
         [picture]\n\
         resolution = {resolution}\n\
         frame_rate = {fps}\n\
         texture_detail = {textures}\n\
         upscaler_sharpening = {sharpening}\n\
         ray_tracing = {rays}\n\
         {owned}",
        owned = menu_values(s).iter().map(|(k, v)| format!("{k} = {v}\n")).collect::<String>(),
    )
}

/// settings.ini's `frame_generation` from the launcher's NvFrameGen (2 to 6 times).
fn frame_generation_value(s: &Settings) -> String {
    match s.get("NvFrameGen").parse::<u32>().ok().filter(|n| (2..=6).contains(n)) {
        Some(n) => format!("{n}x"),
        None => "off".to_owned(),
    }
}

/// The launcher's choices the F10 menu owns, as settings.ini lines: `upscaler` and
/// `upscaler_mode` from NvDlss (frame generation needs an upscaler of ours: quality when
/// NvDlss is off), and `frame_generation` from NvFrameGen.
pub fn menu_values(s: &Settings) -> Vec<(&'static str, String)> {
    let fg = frame_generation_value(s);
    let dlss = match s.get("NvDlss") {
        d @ ("dlaa" | "quality" | "balanced" | "performance") => d,
        _ if fg != "off" => "quality",
        _ => "off",
    };
    let mut v = Vec::new();
    if dlss == "off" {
        v.push(("upscaler", "off".to_owned()));
    } else {
        v.push(("upscaler", "dlss".to_owned()));
        v.push(("upscaler_mode", if dlss == "dlaa" { "native".to_owned() } else { dlss.to_owned() }));
    }
    v.push(("frame_generation", fg));
    v
}

/// Writes [`settings_text`] where the F10 menu keeps its settings, unless that file is
/// there already (it is the menu's from then on). True when it was written.
pub fn seed_settings(s: &Settings) -> std::io::Result<bool> {
    let file = settings_file();
    if file.exists() {
        // Written before these were the menu's: put the launcher's choices in once.
        let text = std::fs::read_to_string(&file)?;
        let has = |key: &str| text.lines().any(|l| l.split('=').next().is_some_and(|k| k.trim() == key));
        let missing: String =
            menu_values(s).iter().filter(|(k, _)| !has(k)).map(|(k, v)| format!("{k} = {v}\n")).collect();
        if !missing.is_empty() {
            let sep = if text.is_empty() || text.ends_with('\n') { "" } else { "\n" };
            std::fs::write(&file, format!("{text}{sep}{missing}"))?;
        }
        return Ok(false);
    }
    if let Some(d) = file.parent() {
        std::fs::create_dir_all(d)?;
    }
    std::fs::write(&file, settings_text(s, &darner_menu()))?;
    Ok(true)
}

/// Darner's bindings.ini mouse look over 8 ms (stick per pixel x 0.008 / seconds) as
/// larp's `sensitivity` (x 0.00125 / seconds): the same speed.
/// Measured in play, not only worked out: at 0.008 / 0.00125 (6.4) the player found CNF's
/// look about four times slower than Darner's and set 0.39 for Darner's 0.015 (2026-12-08).
const SENSITIVITY_FROM_DARNER: f32 = 26.0;

/// larp's `controls-driving.ini` (the driver's seat's whole key set) from Darner's
/// `bindings-driving.ini`: its keys as they are, every larp default it does not name unbound.
pub fn driving_seat_text(driving: &str) -> String {
    let mut out = String::from("; Written by the X2Win launcher from your X2Win driving controls (Darner's
; bindings-driving.ini): in the driver's seat these are all the keys.
");
    for line in controls_text(driving, None).lines() {
        let key = line.split('=').next().unwrap_or("").trim();
        if line.starts_with(';') || ["profile", "sensitivity", "keyboard_driving", "vehicle_auto_center"].contains(&key) {
            continue;
        }
        out.push_str(line);
        out.push('\n');
    }
    out
}

/// larp's `controls.ini` from Darner's `bindings.ini` (`walking`) and
/// `bindings-driving.ini` (`driving`, when there is one): the player's X2Win controls.
///
/// larp takes Darner's names for the pad's buttons (`A`, `LB`, `DpadUp`, `MoveUp`, ...)
/// and its key names, and (on X2Win's branch) `Turbo` and the look keys. Every larp key
/// that is bound by default but not in Darner's file is unbound, so no key does more
/// than it did in Darner; the mouse buttons stay the triggers. In a car larp's own
/// keyboard driving takes Darner's driving keys' place (W and S gas and brake, A and D
/// steer, Space the handbrake); the horn, radio and headlights keys come from the
/// driving file.
pub fn controls_text(walking: &str, driving: Option<&str>) -> String {
    let parse = |text: &str| -> Vec<(String, String)> {
        let mut out: Vec<(String, String)> = Vec::new();
        for line in text.lines() {
            let line = line.split('#').next().unwrap_or("").trim().trim_start_matches('\u{feff}');
            let Some((k, v)) = line.split_once('=') else { continue };
            let (k, v) = (k.trim().to_owned(), v.trim().to_owned());
            if k.is_empty() || v.is_empty() {
                continue;
            }
            out.retain(|(o, _)| !o.eq_ignore_ascii_case(&k));
            out.push((k, v));
        }
        out
    };
    let walk = parse(walking);
    let find = |set: &[(String, String)], key: &str| {
        set.iter().find(|(k, _)| k.eq_ignore_ascii_case(key)).map(|(_, v)| v.clone())
    };
    let keys = |v: &str| v.split(',').map(|k| k.trim().to_owned()).filter(|k| !k.is_empty()).collect::<Vec<_>>();
    let mut out = String::from(
        "; Written by the X2Win launcher from your X2Win controls (Darner's bindings.ini and\n\
         ; bindings-driving.ini), for X2Win (NVIDIA). The game's F10 menu (CONTROLS) changes it; the\n\
         ; launcher writes it again only when your X2Win controls change after it.\n\
         profile = custom\n",
    );
    let sens = find(&walk, "Sensitivity").and_then(|s| s.parse::<f32>().ok()).filter(|s| s.is_finite() && *s > 0.0).unwrap_or(0.045);
    out.push_str(&format!("sensitivity = {:.3}\n", (sens * SENSITIVITY_FROM_DARNER).max(0.01)));
    out.push_str(&format!("keyboard_driving = {}\n", if driving.is_some() { 1 } else { 0 }));
    out.push_str("vehicle_auto_center = 1\n");
    // The pad's buttons, sticks and look keys, by Darner's names (larp reads them).
    const PASSED: [&str; 22] = [
        "MoveUp", "MoveDown", "MoveLeft", "MoveRight", "A", "B", "X", "Y", "LB", "RB", "LS", "RS", "Menu", "View",
        "DpadUp", "DpadDown", "DpadLeft", "DpadRight", "LookLeft", "LookRight", "LookUp", "LookDown",
    ];
    for name in PASSED {
        out.push_str(&format!("{name} = {}\n", find(&walk, name).unwrap_or_else(|| "none".to_owned())));
    }
    // The triggers: the mouse buttons are LMB/RMB in larp already; another key is its own.
    for (name, larp, mouse) in [("RT", "shoot_key", "Mouse1"), ("LT", "aim_key", "Mouse2")] {
        let other = find(&walk, name).map(|v| keys(&v)).unwrap_or_default().into_iter().find(|k| !k.eq_ignore_ascii_case(mouse));
        out.push_str(&format!("{larp} = {}\n", other.unwrap_or_else(|| "none".to_owned())));
    }
    if let Some(t) = find(&walk, "Turbo") {
        out.push_str(&format!("turbo = {t}\n"));
    }
    // larp's own keys that Darner did not have: off, so no key does something new.
    for name in ["confirm", "cancel", "pause", "map", "interact", "melee", "walk"] {
        out.push_str(&format!("{name} = none\n"));
    }
    // But Focus (both sticks at once, GTA VI's slow-motion aim) on CapsLock, larp's own key
    // for it, when Darner's files leave CapsLock free: clicking both sticks from the keyboard
    // (Shift + the middle mouse button) does not work.
    let caps_taken = |text: &str| parse(text).iter().any(|(_, v)| keys(v).iter().any(|k| k.eq_ignore_ascii_case("CapsLock")));
    let caps_free = !caps_taken(walking) && !driving.is_some_and(caps_taken);
    out.push_str(&format!("focus = {}\n", if caps_free { "CapsLock" } else { "none" }));
    // In a car: Darner's driving keys for the horn (LS), the radio (D-pad left) and the
    // headlights (D-pad right), where they differ from the walking keys.
    let drive = driving.map(parse).unwrap_or_default();
    for (name, larp) in [("LS", "horn"), ("DpadLeft", "radio_wheel"), ("DpadRight", "headlights")] {
        let on_foot = find(&walk, name).map(|v| keys(&v)).unwrap_or_default();
        let only: Vec<String> = find(&drive, name)
            .map(|v| keys(&v))
            .unwrap_or_default()
            .into_iter()
            .filter(|k| !on_foot.iter().any(|f| f.eq_ignore_ascii_case(k)))
            .collect();
        out.push_str(&format!("{larp} = {}\n", if only.is_empty() { "none".to_owned() } else { only.join(", ") }));
    }
    out.push_str(&format!(
        "handbrake = {}\n",
        find(&drive, "RB").map(|v| keys(&v).into_iter().next().unwrap_or_default()).filter(|k| !k.is_empty()).unwrap_or_else(|| "Space".to_owned())
    ));
    // larp's additions, on keys Darner's files leave free: the mouse's side buttons place a
    // stick for puzzles (hotwiring, dials), and the pilot seat's keys.
    out.push_str(
        "left_stick_drag = MOUSE4\n\
         right_stick_drag = MOUSE5\n\
         flight_throttle_up = NUMADD\n\
         flight_throttle_down = NUMSUBTRACT\n\
         flight_yaw_left = Q, NUM7\n\
         flight_yaw_right = E, NUM9\n\
         flight_pitch_down = W, NUM8\n\
         flight_pitch_up = S, NUM5\n\
         flight_roll_left = A, NUM4\n\
         flight_roll_right = D, NUM6\n\
         flight_fire = SPACE, NUM0\n\
         flight_gear = G\n",
    );
    out
}

fn modified(p: &Path) -> Option<std::time::SystemTime> {
    std::fs::metadata(p).and_then(|m| m.modified()).ok()
}

/// Writes [`controls_text`] to [`controls_file`] when it is not there, or when the
/// player's X2Win controls (Darner's bindings.ini, which the launcher's Controls page
/// writes) changed after it; otherwise it is left as the F10 menu last saved it. The file
/// it replaces is kept as controls.ini.bak. Returns whether it was written.
pub fn write_controls() -> std::io::Result<bool> {
    let file = controls_file();
    let darner = crate::controls::darner_path();
    let walking_file = darner.clone().filter(|p| p.is_file());
    let driving_file = darner.map(|p| p.with_file_name("bindings-driving.ini")).filter(|p| p.is_file());
    let source_time = [walking_file.as_deref(), driving_file.as_deref()].into_iter().flatten().filter_map(modified).max();
    // The driver's seat's own keys (larp's controls-driving.ini, X2Win's branch): Darner's
    // bindings-driving.ini as it is, every key in a car as in Darner.
    let wheel = file.with_file_name("controls-driving.ini");
    if let Some(src) = driving_file.as_deref()
        && (!wheel.is_file() || modified(&wheel) < modified(src))
        && let Ok(text) = std::fs::read_to_string(src)
    {
        if let Some(d) = wheel.parent() {
            std::fs::create_dir_all(d)?;
        }
        std::fs::write(&wheel, driving_seat_text(&text))?;
    }
    if file.is_file() && (source_time.is_none() || modified(&file) >= source_time) {
        return Ok(false);
    }
    let controls = crate::controls::Controls::load();
    let walking = walking_file
        .and_then(|p| std::fs::read_to_string(p).ok())
        .unwrap_or_else(|| controls.darner_text(&format!("{:.3}", crate::controls::darner_sensitivity())));
    let driving = driving_file.and_then(|p| std::fs::read_to_string(p).ok()).unwrap_or_else(|| controls.darner_driving_text());
    if let Some(d) = file.parent() {
        std::fs::create_dir_all(d)?;
    }
    if file.is_file() {
        std::fs::copy(&file, file.with_extension("ini.bak"))?;
    }
    std::fs::write(&file, controls_text(&walking, Some(&driving)))?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    const WALKING: &str = "Sensitivity = 0.015\nMoveUp = W\nRT = Mouse1\nLT = Mouse2\nA = Space, Enter\nB = Ctrl, Backspace\n\
                           X = R\nLS = Shift\nView = M\nDpadLeft = Left\nDpadRight = Right\nLookLeft = J, 0x64\n";
    const DRIVING: &str = "MoveUp = Ctrl\nRT = W\nLT = S\nRB = Space\nLS = E\nDpadLeft = Q, Left\nDpadRight = H, Right\n";

    fn line<'a>(text: &'a str, key: &str) -> Option<&'a str> {
        text.lines().find_map(|l| l.split_once(" = ").filter(|(k, _)| *k == key).map(|(_, v)| v))
    }

    #[test]
    fn the_players_darner_keys_become_larps() {
        let t = controls_text(WALKING, Some(DRIVING));
        assert_eq!(line(&t, "profile"), Some("custom"), "a custom file: larp's profile must not replace the keys");
        assert_eq!(line(&t, "sensitivity"), Some("0.390"), "0.015 in Darner is the speed the player chose in CNF");
        assert_eq!(line(&t, "A"), Some("Space, Enter"));
        assert_eq!(line(&t, "X"), Some("R"));
        assert_eq!(line(&t, "View"), Some("M"));
        assert_eq!(line(&t, "map"), Some("none"), "M stays View only, as in Darner");
        assert_eq!(line(&t, "Y"), Some("none"), "a button Darner left unbound stays unbound");
        assert_eq!(line(&t, "LookLeft"), Some("J, 0x64"));
        assert_eq!(line(&t, "shoot_key"), Some("none"), "the left mouse button is the trigger already");
        assert_eq!(line(&t, "keyboard_driving"), Some("1"));
        assert_eq!(line(&t, "horn"), Some("E"));
        assert_eq!(line(&t, "radio_wheel"), Some("Q"), "Left is the D-pad on foot as well");
        assert_eq!(line(&t, "headlights"), Some("H"));
        assert_eq!(line(&t, "handbrake"), Some("Space"));
        assert_eq!(line(&t, "right_stick_drag"), Some("MOUSE5"), "R is the player's X: larp's default R is left out");
        assert!(line(&t, "turbo").is_none());
        let t = controls_text("Turbo = LS\nLT = Mouse2, Z\n", None);
        assert_eq!(line(&t, "turbo"), Some("LS"));
        assert_eq!(line(&t, "aim_key"), Some("Z"));
        assert_eq!(line(&t, "keyboard_driving"), Some("0"));
    }

    #[test]
    fn launcher_choices_become_larp_variables() {
        let mut s = Settings::default();
        s.set("NvDlss", "performance");
        s.set("NvFrameGen", "4");
        let mut menu = BTreeMap::new();
        menu.insert("DARNER_SKIP_BINK".to_owned(), "1".to_owned());
        let v = env(&s, &menu, Path::new(r"Z:\no such folder"));
        let get = |k: &str| v.iter().find(|(n, _)| *n == k).map(|(_, x)| x.as_str());
        assert_eq!(get("LARP_UPSCALER"), None, "the F10 menu's, not fixed");
        let m = menu_values(&s);
        let mv = |k: &str| m.iter().find(|(n, _)| *n == k).map(|(_, x)| x.as_str());
        assert_eq!((mv("upscaler"), mv("upscaler_mode"), mv("frame_generation")), (Some("dlss"), Some("performance"), Some("4x")));
        assert_eq!(get("LARP_FRAME_GENERATION"), None, "the F10 menu's, not fixed");
        assert_eq!(get("LARP_CONTROLS"), Some("mnk"));
        assert_eq!(get("LARP_SKIP_INTRO"), Some("1"));
        assert_eq!(get("LARP_SKIP_BINK"), None, "the TVs' shows play");
        assert_eq!(get("LARP_DLSS_PATH"), None, "a folder that is not there is not passed");
        assert_eq!(get("LARP_DATA_DIR").map(PathBuf::from), Some(crate::settings::data_dir()), "X2Win's own saves");

        let mut s = Settings::default();
        s.set("NvFrameGen", "2");
        let v = env(&s, &BTreeMap::new(), Path::new(r"Z:\no"));
        let get = |k: &str| v.iter().find(|(n, _)| *n == k).map(|(_, x)| x.as_str());
        assert!(menu_values(&s).contains(&("upscaler_mode", "quality".to_owned())), "frame generation turns DLSS on");
        assert_eq!(get("LARP_SKIP_INTRO"), None);
        let v = env(&Settings::default(), &BTreeMap::new(), Path::new(r"Z:\no"));
        assert!(!v.iter().any(|(k, _)| k.starts_with("LARP_UPSCALER")));
        assert!(menu_values(&Settings::default()).contains(&("upscaler", "off".to_owned())));
    }

    #[test]
    fn the_players_darner_picture_seeds_the_menu_file() {
        let menu = key_values(
            "DARNER_MENU_RES=1080to1440\nDARNER_MENU_FPS=60\nDARNER_TEXTURE_QUALITY=low\nDARNER_SHARPEN=0\nDARNER_MENU_RT=off\nDARNER_AMBIENT=\n",
        );
        let t = settings_text(&Settings::default(), &menu);
        assert_eq!(line(&t, "resolution"), Some("1920x1080"));
        assert_eq!(line(&t, "frame_rate"), Some("60"));
        assert_eq!(line(&t, "texture_detail"), Some("2 levels down"));
        assert_eq!(line(&t, "upscaler_sharpening"), Some("off"));
        assert_eq!(line(&t, "ray_tracing"), Some("on"), "the off switch renders rooms black for now");
        assert!(t.contains("[picture]"));
        let t = settings_text(&Settings::default(), &BTreeMap::new());
        assert_eq!(line(&t, "resolution"), Some("default"));
        assert_eq!(line(&t, "ray_tracing"), Some("on"));
    }

    #[test]
    fn the_console_follows_the_launcher() {
        let mut s = Settings::default();
        s.set("AutoConsole", "series-x");
        assert_eq!(console(&s, &BTreeMap::new()), "series-x");
        s.set("Mode", "custom");
        s.set("Console", "series-s");
        assert_eq!(console(&s, &BTreeMap::new()), "series-s");
        assert_eq!(console(&Settings::default(), &BTreeMap::new()), "series-s");
    }

    #[test]
    fn the_driving_seat_takes_darners_driving_keys_whole() {
        let d = "MoveUp = Ctrl
LT = S
RT = W
A = Mouse1, Enter
RB = Space
LS = E
DpadLeft = Q, Left
";
        let t = driving_seat_text(d);
        eprintln!("{t}");
        assert!(t.lines().any(|l| l.trim() == "shoot_key = W"), "{t}");
        assert!(t.lines().any(|l| l.trim() == "A = Mouse1, Enter"), "{t}");
        assert!(!t.lines().any(|l| l.starts_with("sensitivity")), "{t}");
    }
}
