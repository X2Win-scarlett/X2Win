use std::{env, fs, path::PathBuf};

fn main() {
    println!("cargo:rerun-if-env-changed=VICEHOOK_SDK_DIR");
    println!("cargo:rerun-if-env-changed=VICEHOOK_LIB_DIR");
    if env::var_os("CARGO_FEATURE_PLUGIN").is_none() {
        return;
    }
    assert!(
        env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows"),
        "The plugin requires Windows"
    );
    let sdk = PathBuf::from(
        env::var_os("VICEHOOK_SDK_DIR").expect("Build with scripts/build-assist.ps1"),
    );
    let lib = PathBuf::from(
        env::var_os("VICEHOOK_LIB_DIR").expect("Build with scripts/build-assist.ps1"),
    );
    let header = sdk.join("natives.h");
    println!("cargo:rerun-if-changed={}", header.display());
    let source = fs::read_to_string(header).expect("Read the pinned ViceHook SDK");
    let names = [
        "PLAYER_PED_ID",
        "GET_PLAYER_INDEX",
        "IS_PLAYER_PLAYING",
        "IS_ENTITY_DEAD",
        "GET_VEHICLE_PED_IS_USING",
        "GET_DRIVER_OF_VEHICLE",
        "GET_ENTITY_SPEED",
        "GET_VEHICLE_ENGINE_HEALTH",
        "IS_VEHICLE_STOLEN",
        "SET_VEHICLE_ENGINE_ON",
        "IS_PED_SITTING_IN_VEHICLE",
        "IS_PED_GETTING_INTO_A_VEHICLE",
    ];
    let mut generated = String::new();
    for name in names {
        let marker = format!(" {name}(");
        let tail = source
            .split_once(&marker)
            .unwrap_or_else(|| panic!("Missing native {name}"))
            .1;
        let body = tail.split_once('}').expect("Native wrapper body").0;
        let id = body
            .split_once("0x")
            .expect("Native identifier")
            .1
            .split_once("ull")
            .expect("u64 identifier")
            .0;
        assert!(!id.is_empty() && id.chars().all(|c| c.is_ascii_hexdigit()));
        generated.push_str(&format!("pub const {name}: u64 = 0x{id};\n"));
    }
    generated.push_str("pub const REQUIRED: &[u64] = &[\n");
    for name in names {
        generated.push_str(&format!("{name},\n"));
    }
    generated.push_str("];\n");
    fs::write(
        PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("natives.rs"),
        generated,
    )
    .unwrap();
    assert!(
        lib.join("ViceHook.lib").is_file(),
        "ViceHook import library missing"
    );
    println!("cargo:rustc-link-search=native={}", lib.display());
    println!("cargo:rustc-link-lib=dylib=ViceHook");
}
