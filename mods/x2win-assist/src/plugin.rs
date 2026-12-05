//! Uses the pinned ViceHook C ABI, never guessed Xbox addresses.
use super::{Assist, Entity, VehicleState};
use std::{
    ffi::c_void,
    sync::atomic::{AtomicBool, Ordering::Relaxed},
};

mod natives {
    include!(concat!(env!("OUT_DIR"), "/natives.rs"));
}
use natives::*;

unsafe extern "C" {
    fn scriptRegister(module: *mut c_void, main: extern "C" fn());
    fn scriptUnregister(module: *mut c_void);
    fn scriptWait(ms: u32);
    fn nativeInit(id: u64);
    fn nativePush64(cell: u64);
    fn nativeCall() -> *const u64;
    fn nativeExists(id: u64) -> i32;
    fn getGameVersion() -> u32;
    fn logLine(text: *const i8);
    fn showNotification(text: *const i8);
    fn keyboardHandlerRegister(handler: extern "C" fn(u32, u16, u8, i32, i32, i32, i32));
    fn keyboardHandlerUnregister(handler: extern "C" fn(u32, u16, u8, i32, i32, i32, i32));
}
#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetTickCount64() -> u64;
}

static TOGGLE: AtomicBool = AtomicBool::new(false);
extern "C" fn key(vk: u32, _: u16, _: u8, _: i32, _: i32, was_down: i32, is_up: i32) {
    // The hook delivers transitions only while the game is focused.
    if vk == 0x79 && was_down == 0 && is_up == 0 {
        TOGGLE.store(true, Relaxed);
    }
}

/// All callers run on ViceHook's script fiber. Copy results before another
/// call can reuse its return buffer. Entities occupy two cells, unlike GTA V.
unsafe fn invoke(id: u64, args: &[u64]) -> [u64; 2] {
    unsafe {
        nativeInit(id);
        for &arg in args {
            nativePush64(arg);
        }
        let result = nativeCall();
        if result.is_null() {
            return [0, 0];
        }
        [result.read_unaligned(), result.add(1).read_unaligned()]
    }
}
unsafe fn entity(id: u64, args: &[u64]) -> Entity {
    let [a, b] = unsafe { invoke(id, args) };
    Entity(a, b)
}
unsafe fn boolean(id: u64, args: &[u64]) -> bool {
    unsafe { invoke(id, args)[0] as u32 != 0 }
}
unsafe fn number(id: u64, args: &[u64]) -> f32 {
    f32::from_bits(unsafe { invoke(id, args)[0] as u32 })
}

extern "C" fn script() {
    // Native names/signatures refer only to this checked title build. Refuse
    // unsupported builds or an incomplete scan rather than guessing offsets.
    unsafe {
        if getGameVersion() != 1_794_606_036 || REQUIRED.iter().any(|&id| nativeExists(id) == 0) {
            logLine(
                c"X2Win Assist disabled: unsupported title build or missing vehicle natives"
                    .as_ptr(),
            );
            return;
        }
        logLine(c"X2Win Assist ready; experimental engine assist, F10 toggles; no hotwire completion claim".as_ptr());
    }
    let mut enabled = std::env::var("X2WIN_AUTO_ENGINE").is_ok_and(|v| v == "1");
    let mut assist = Assist::default();
    loop {
        if TOGGLE.swap(false, Relaxed) {
            enabled = !enabled;
            unsafe {
                showNotification(
                    if enabled {
                        c"X2Win engine assist ON (experimental)"
                    } else {
                        c"X2Win engine assist OFF; manual controls retained"
                    }
                    .as_ptr(),
                );
            }
        }
        if enabled {
            unsafe {
                let player_index = invoke(GET_PLAYER_INDEX, &[])[0];
                let player = entity(PLAYER_PED_ID, &[]);
                let vehicle = if player.valid() {
                    entity(GET_VEHICLE_PED_IS_USING, &[player.0, player.1, 0])
                } else {
                    Entity::default()
                };
                let mut state = VehicleState {
                    player,
                    vehicle,
                    ..Default::default()
                };
                if player.valid() && vehicle.valid() {
                    state.playing = boolean(IS_PLAYER_PLAYING, &[player_index]);
                    state.driver = entity(GET_DRIVER_OF_VEHICLE, &[vehicle.0, vehicle.1]);
                    state.seated = boolean(
                        IS_PED_SITTING_IN_VEHICLE,
                        &[player.0, player.1, vehicle.0, vehicle.1],
                    );
                    state.entering = boolean(IS_PED_GETTING_INTO_A_VEHICLE, &[player.0, player.1]);
                    state.dead = boolean(IS_ENTITY_DEAD, &[player.0, player.1]);
                    state.stolen = boolean(IS_VEHICLE_STOLEN, &[vehicle.0, vehicle.1]);
                    state.speed = number(GET_ENTITY_SPEED, &[vehicle.0, vehicle.1]);
                    state.engine_health =
                        number(GET_VEHICLE_ENGINE_HEALTH, &[vehicle.0, vehicle.1]);
                }
                if let Some(v) = assist.tick(GetTickCount64(), enabled, state) {
                    invoke(SET_VEHICLE_ENGINE_ON, &[v.0, v.1, 1, 1, 0]);
                    logLine(c"X2Win Assist: requested engine start for stationary stolen vehicle's local driver".as_ptr());
                }
            }
        } else {
            assist.tick(0, false, VehicleState::default());
        }
        unsafe {
            scriptWait(100);
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "system" fn DllMain(module: *mut c_void, reason: u32, _: *mut c_void) -> i32 {
    unsafe {
        if reason == 1 {
            scriptRegister(module, script);
            keyboardHandlerRegister(key);
        }
        if reason == 0 {
            scriptUnregister(module);
            keyboardHandlerUnregister(key);
        }
    }
    1
}
