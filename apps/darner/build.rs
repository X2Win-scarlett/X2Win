//! darner.exe exports `D3D12SDKVersion` and `D3D12SDKPath` (main.rs): Windows'
//! Direct3D 12 reads them from the process's executable to load Microsoft's
//! newer runtime from `D3D12\` beside it. An executable exports nothing by
//! itself, so the linker is told to.
//!
//! Direct3D 12 reads `D3D12SDKVersion` when `d3d12.dll` is loaded. Imported the
//! usual way, it is loaded before `main` runs, so the version `main` sets from
//! the `D3D12` folder (or Windows' own, without one) came too late and every
//! start asked for 614. Loaded on its first use instead, it reads that version.
//!
//! `/EXPORT:` and `/DELAYLOAD:` are MSVC's. A GNU linker takes the same two
//! names from a module definition file, and exporting them there also keeps
//! them from `--gc-sections`; without it the executable's export directory is
//! empty, Windows never sees a version, and every start asks its own Direct3D
//! 12 for shader model 6.6 — which Windows 10's stops at 6.5, so the game is
//! refused before a frame is drawn. `d3d12.dll` is imported the usual way
//! there: loaded before `main`, it reads the 614 the static starts with, which
//! is the version the `D3D12` folder holds.
//!
//! The program's icon (`darner.ico` beside this file, or the file `DARNER_ICON` names, when there is one) goes in as a compiled
//! resource file written here, so no resource compiler is needed. It is the icon of the file
//! in Explorer and on the taskbar; a launcher that starts darner.exe shows its own.
fn main() {
    match std::env::var("CARGO_CFG_TARGET_ENV").as_deref() {
        Ok("msvc") => {
            icon();
            println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKVersion,DATA");
            println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKPath,DATA");
            println!("cargo:rustc-link-arg-bins=/DELAYLOAD:d3d12.dll");
            println!("cargo:rustc-link-arg-bins=delayimp.lib");
        }
        _ => {
            let out = std::env::var("OUT_DIR").expect("cargo sets OUT_DIR");
            let def = std::path::Path::new(&out).join("darner-exports.def");
            std::fs::write(&def, "EXPORTS\nD3D12SDKVersion DATA\nD3D12SDKPath DATA\n")
                .expect("the .def is written into OUT_DIR");
            println!("cargo:rustc-link-arg-bins={}", def.display());
        }
    }
}
/// Writes `darner.ico` as a `.res` (an empty first entry, each picture as RT_ICON, then the
/// RT_GROUP_ICON that lists them) and hands it to the linker.
fn icon() {
    let dir = std::env::var("CARGO_MANIFEST_DIR").expect("cargo sets CARGO_MANIFEST_DIR");
    // `DARNER_ICON`: another icon file in its place (X2Win's setup passes the one it makes from
    // its own logo).
    println!("cargo:rerun-if-env-changed=DARNER_ICON");
    let file = std::env::var_os("DARNER_ICON")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| std::path::Path::new(&dir).join("darner.ico"));
    println!("cargo:rerun-if-changed={}", file.display());
    let Ok(ico) = std::fs::read(&file) else { return };
    let word = |at: usize| u16::from_le_bytes([ico[at], ico[at + 1]]) as usize;
    let long = |at: usize| u32::from_le_bytes([ico[at], ico[at + 1], ico[at + 2], ico[at + 3]]) as usize;
    if ico.len() < 6 || word(0) != 0 || word(2) != 1 || ico.len() < 6 + 16 * word(4) {
        println!("cargo:warning=darner.ico is not an icon file: no icon");
        return;
    }
    fn entry(out: &mut Vec<u8>, kind: u16, id: u16, data: &[u8]) {
        out.extend((data.len() as u32).to_le_bytes());
        out.extend(32u32.to_le_bytes());
        for n in [0xFFFF, kind, 0xFFFF, id] {
            out.extend(n.to_le_bytes());
        }
        out.extend(0u32.to_le_bytes()); // data version
        out.extend(0x1030u16.to_le_bytes()); // moveable, pure, discardable
        out.extend(0x0409u16.to_le_bytes()); // language
        out.extend([0u8; 8]); // version, characteristics
        out.extend(data);
        while !out.len().is_multiple_of(4) {
            out.push(0);
        }
    }
    let mut res = Vec::new();
    entry(&mut res, 0, 0, &[]);
    let count = word(4);
    let mut group = ico[..6].to_vec();
    for i in 0..count {
        let at = 6 + 16 * i;
        let (size, offset) = (long(at + 8), long(at + 12));
        let Some(picture) = ico.get(offset..offset + size) else {
            println!("cargo:warning=darner.ico is cut short: no icon");
            return;
        };
        entry(&mut res, 3, i as u16 + 1, picture);
        group.extend(&ico[at..at + 12]);
        group.extend((i as u16 + 1).to_le_bytes());
    }
    entry(&mut res, 14, 1, &group);
    entry(&mut res, 16, 1, &version_info());
    let out = std::path::Path::new(&std::env::var("OUT_DIR").expect("cargo sets OUT_DIR")).join("darner-icon.res");
    std::fs::write(&out, res).expect("the .res is written into OUT_DIR");
    println!("cargo:rustc-link-arg-bins={}", out.display());
}

/// The program's name and version as Windows shows them (Task Manager, the file's
/// Properties): a VS_VERSIONINFO resource. `DARNER_PRODUCT_NAME` names it (X2Win's setup
/// passes "X2Win (NVIDIA)"); without it, "Darner".
fn version_info() -> Vec<u8> {
    println!("cargo:rerun-if-env-changed=DARNER_PRODUCT_NAME");
    let name = std::env::var("DARNER_PRODUCT_NAME").ok().filter(|n| !n.trim().is_empty()).unwrap_or_else(|| "Darner".to_owned());
    let version = std::env::var("CARGO_PKG_VERSION").unwrap_or_default();
    let mut parts = version.split(['.', '-']).map(|p| p.parse::<u16>().unwrap_or(0));
    let (a, b, c) = (parts.next().unwrap_or(0), parts.next().unwrap_or(0), parts.next().unwrap_or(0));
    let ms = (u32::from(a) << 16) | u32::from(b);
    let ls = u32::from(c) << 16;
    fn pad(v: &mut Vec<u8>) {
        while !v.len().is_multiple_of(4) {
            v.push(0);
        }
    }
    fn wide(s: &str) -> Vec<u8> {
        s.encode_utf16().chain([0]).flat_map(u16::to_le_bytes).collect()
    }
    // One block: length, value length, type (1: text), key, then its value and children,
    // each on a 4-byte boundary.
    fn node(key: &str, kind: u16, value: &[u8], value_len: u16, children: &[Vec<u8>]) -> Vec<u8> {
        let mut v = vec![0, 0];
        v.extend(value_len.to_le_bytes());
        v.extend(kind.to_le_bytes());
        v.extend(wide(key));
        pad(&mut v);
        v.extend(value);
        for child in children {
            pad(&mut v);
            v.extend(child);
        }
        let len = v.len() as u16;
        v[..2].copy_from_slice(&len.to_le_bytes());
        v
    }
    let text = |key: &str, value: &str| {
        let w = wide(value);
        node(key, 1, &w, (w.len() / 2) as u16, &[])
    };
    let mut fixed = Vec::new();
    for n in [0xFEEF_04BDu32, 0x0001_0000, ms, ls, ms, ls, 0x3F, 0, 0x0004_0004, 1, 0, 0, 0] {
        fixed.extend(n.to_le_bytes());
    }
    let strings = [
        text("FileDescription", &name),
        text("ProductName", &name),
        text("FileVersion", &version),
        text("ProductVersion", &version),
        text("InternalName", "darner"),
        text("OriginalFilename", "darner.exe"),
    ];
    let table = node("040904b0", 1, &[], 0, &strings);
    let string_info = node("StringFileInfo", 1, &[], 0, &[table]);
    let translation = node("Translation", 0, &0x04b0_0409u32.to_le_bytes(), 4, &[]);
    let var_info = node("VarFileInfo", 1, &[], 0, &[translation]);
    node("VS_VERSION_INFO", 0, &fixed, fixed.len() as u16, &[string_info, var_info])
}
