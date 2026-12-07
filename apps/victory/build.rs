//! victory.exe's icon (X2Win's logo, launcher\logo\symbol-*.png) and its name as Windows shows
//! it (Task Manager, the file's Properties: "X2Win (AMD)"), as a compiled resource file
//! written here, so no resource compiler is needed. The window takes the icon from it
//! (victory-gpu's host.rs loads icon 1).
fn main() {
    if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() != Ok("msvc") {
        return;
    }
    let dir = std::path::PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").expect("cargo sets CARGO_MANIFEST_DIR"));
    let logo = dir.join("..").join("..").join("launcher").join("logo");
    let mut res = Vec::new();
    entry(&mut res, 0, 0, &[]);
    // RT_GROUP_ICON: a header, then one 14-byte line per picture.
    let mut group = vec![0, 0, 1, 0, 0, 0];
    let mut count = 0u16;
    for size in [32u32, 64, 128, 256] {
        let file = logo.join(format!("symbol-{size}.png"));
        println!("cargo:rerun-if-changed={}", file.display());
        let Ok(png) = std::fs::read(&file) else { continue };
        // A PNG's own size, from its header: Windows takes PNG pictures in icons as they are.
        if png.len() < 24 || &png[1..4] != b"PNG" {
            continue;
        }
        let w = u32::from_be_bytes([png[16], png[17], png[18], png[19]]);
        let h = u32::from_be_bytes([png[20], png[21], png[22], png[23]]);
        count += 1;
        entry(&mut res, 3, count, &png);
        group.extend([(w % 256) as u8, (h % 256) as u8, 0, 0]);
        group.extend(1u16.to_le_bytes());
        group.extend(32u16.to_le_bytes());
        group.extend((png.len() as u32).to_le_bytes());
        group.extend(count.to_le_bytes());
    }
    if count > 0 {
        group[4..6].copy_from_slice(&count.to_le_bytes());
        entry(&mut res, 14, 1, &group);
    }
    entry(&mut res, 16, 1, &version_info("X2Win (AMD)"));
    let out = std::path::Path::new(&std::env::var("OUT_DIR").expect("cargo sets OUT_DIR")).join("victory-icon.res");
    std::fs::write(&out, res).expect("the .res is written into OUT_DIR");
    println!("cargo:rustc-link-arg-bins={}", out.display());
}

/// One resource of a .res file: its size, header size, type and id (numbers), then the data.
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

/// A VS_VERSIONINFO resource naming the program `name`.
fn version_info(name: &str) -> Vec<u8> {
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
        text("FileDescription", name),
        text("ProductName", name),
        text("FileVersion", &version),
        text("ProductVersion", &version),
        text("InternalName", "victory"),
        text("OriginalFilename", "victory.exe"),
    ];
    let table = node("040904b0", 1, &[], 0, &strings);
    let string_info = node("StringFileInfo", 1, &[], 0, &[table]);
    let translation = node("Translation", 0, &0x04b0_0409u32.to_le_bytes(), 4, &[]);
    let var_info = node("VarFileInfo", 1, &[], 0, &[translation]);
    node("VS_VERSION_INFO", 0, &fixed, fixed.len() as u16, &[string_info, var_info])
}
