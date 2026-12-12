//! EXTRAS: other people's mods (extras\extras.json), each built here from source by
//! scripts\extras.ps1 and switched on and off from the launcher. Menus that are their
//! own programs (ViceX, Z-ROX) are started beside the game at PLAY while they are on.

use crate::detect::NO_WINDOW;
use crate::engine::Engine;
use crate::settings::root;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Group {
    Menu,
    Tool,
    Adult,
}

#[derive(Clone, Debug)]
pub struct Extra {
    pub id: String,
    pub name: String,
    pub group: Group,
    /// "injector", "dxgi", "patcher" or "page".
    pub kind: String,
    /// "amd" (X2Win (AMD)), "nvidia" (X2Win CNF, engines/cnf), "darner" (X2Win (NVIDIA), Darner, and
    /// VIctory-NVIDIA).
    pub engines: Vec<String>,
    pub about: String,
    pub page: String,
    pub needs: Vec<String>,
}

impl Extra {
    pub fn is_page(&self) -> bool {
        self.kind == "page"
    }

    /// Which engines it works with, as shown on its row.
    pub fn engines_text(&self) -> String {
        let has = |k: &str| self.engines.iter().any(|e| e == k);
        let names: Vec<&str> = [("amd", "X2WIN (AMD)"), ("darner", "X2WIN (NVIDIA)"), ("nvidia", "X2WIN CNF")]
            .iter()
            .filter(|(k, _)| has(k))
            .map(|(_, n)| *n)
            .collect();
        match names.len() {
            0 => String::new(),
            3 => "EVERY ENGINE".to_owned(),
            1 => format!("{} ONLY", names[0]),
            _ => names.join(" + "),
        }
    }

    pub fn works_with(&self, e: Engine) -> bool {
        let key = match e {
            Engine::X2Win => "amd",
            Engine::Cnf | Engine::Vodka | Engine::LarpAmd | Engine::VodkaRdna | Engine::LarpNvidia => "nvidia",
            Engine::Nvidia | Engine::Legacy => "darner",
        };
        self.engines.iter().any(|x| x == key)
    }
}

/// Where an extra is, as extras.ps1 status says.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum State {
    /// Not checked yet.
    Unknown,
    /// Not built.
    None,
    Off,
    On,
    /// Needs the game folder (patchers), which is not known.
    NoGame,
    Page,
}

impl State {
    pub fn parse(s: &str) -> State {
        match s.trim() {
            "none" => State::None,
            "off" => State::Off,
            "on" => State::On,
            "nogame" => State::NoGame,
            "page" => State::Page,
            _ => State::Unknown,
        }
    }
}

fn strings(v: &serde_json::Value) -> Vec<String> {
    v.as_array().map(|a| a.iter().filter_map(|s| s.as_str().map(str::to_owned)).collect()).unwrap_or_default()
}

pub fn parse(text: &str) -> Vec<Extra> {
    let Ok(json) = serde_json::from_str::<serde_json::Value>(text) else { return Vec::new() };
    let Some(list) = json["extras"].as_array() else { return Vec::new() };
    list.iter()
        .filter_map(|x| {
            Some(Extra {
                id: x["id"].as_str()?.to_owned(),
                name: x["name"].as_str()?.to_owned(),
                group: match x["group"].as_str()? {
                    "menu" => Group::Menu,
                    "tool" => Group::Tool,
                    "adult" => Group::Adult,
                    _ => return None,
                },
                kind: x["kind"].as_str()?.to_owned(),
                engines: strings(&x["engines"]),
                about: x["about"].as_str().unwrap_or_default().to_owned(),
                page: x["page"].as_str().or(x["source"].as_str()).unwrap_or_default().trim_end_matches(".git").to_owned(),
                needs: strings(&x["needs"]),
            })
        })
        .collect()
}

pub fn load() -> Vec<Extra> {
    parse(&std::fs::read_to_string(root().join("extras").join("extras.json")).unwrap_or_default())
}

/// Where extras.ps1 builds them (on C:, with the kept sources).
fn folder(id: &str) -> PathBuf {
    let local = std::env::var_os("LOCALAPPDATA").map(PathBuf::from).unwrap_or_default();
    local.join("x2win").join("extras").join(id)
}

/// Starts, beside the game, each menu that is its own program, is switched on and works with
/// `engine`. They wait for the game by themselves. Returns their names.
pub fn start_with_game(engine: Engine) -> Vec<String> {
    let mut started = Vec::new();
    for x in load().into_iter().filter(|x| x.kind == "injector" && x.works_with(engine)) {
        let dir = folder(&x.id);
        if !dir.join("on.txt").is_file() {
            continue;
        }
        let Ok(program) = std::fs::read_to_string(dir.join("program.txt")) else { continue };
        let program = PathBuf::from(program.trim());
        if !program.is_file() {
            continue;
        }
        let logs = crate::game::logs();
        let _ = std::fs::create_dir_all(&logs);
        let log = std::fs::File::create(logs.join(format!("extra-{}.log", x.id))).ok();
        let mut cmd = Command::new(&program);
        cmd.current_dir(program.parent().unwrap_or(&dir)).stdin(Stdio::null());
        // Z-ROX is a console program: hidden, its words in the log. ViceX shows its own small window.
        if x.id.starts_with("zrox") {
            cmd.creation_flags(NO_WINDOW);
            if let Some(f) = log {
                if let Ok(f2) = f.try_clone() {
                    cmd.stdout(f).stderr(f2);
                }
            }
        }
        if cmd.spawn().is_ok() {
            started.push(x.name);
        }
    }
    started
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_list() {
        let list = parse(&std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../extras/extras.json")).unwrap());
        assert!(list.len() >= 9);
        let z = list.iter().find(|x| x.id == "zrox").unwrap();
        assert_eq!(z.group, Group::Menu);
        assert!(z.works_with(Engine::X2Win) && !z.works_with(Engine::Nvidia) && !z.works_with(Engine::Cnf));
        let v = list.iter().find(|x| x.id == "vicex").unwrap();
        assert!(v.works_with(Engine::Nvidia) && !v.works_with(Engine::Cnf), "ViceX needs Darner's mod loader");
        let m = list.iter().find(|x| x.id == "menyoo").unwrap();
        assert!(m.works_with(Engine::Cnf) && m.works_with(Engine::Nvidia) && m.works_with(Engine::X2Win));
        assert_eq!(m.engines_text(), "EVERY ENGINE");
        assert_eq!(z.page, "https://git.gtahub.st/recklessfish/Z-ROX--mod-menu");
        assert!(list.iter().any(|x| x.group == Group::Adult));
        assert!(list.iter().filter(|x| x.is_page()).all(|x| x.engines_text().is_empty()));
        assert_eq!(State::parse("on\r"), State::On);
    }
}
