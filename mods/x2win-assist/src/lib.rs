//! Optional vehicle assistance. Policy is independent of game memory and the hook.

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct Entity(pub u64, pub u64);

impl Entity {
    pub fn valid(self) -> bool {
        self != Self::default()
    }
}

#[derive(Clone, Copy, Debug, Default)]
pub struct VehicleState {
    pub player: Entity,
    pub vehicle: Entity,
    pub driver: Entity,
    pub playing: bool,
    pub seated: bool,
    pub entering: bool,
    pub dead: bool,
    pub stolen: bool,
    pub speed: f32,
    pub engine_health: f32,
}

/// One attempt per continuous driver occupancy. Never repeatedly force the
/// engine on, accelerate, repair a wreck, modify saves, or alter other drivers.
#[derive(Default)]
pub struct Assist {
    occupant: Option<(Entity, Entity)>,
    stable_since: u64,
    attempted: bool,
}

impl Assist {
    pub fn tick(&mut self, now_ms: u64, enabled: bool, state: VehicleState) -> Option<Entity> {
        let driving = enabled
            && state.playing
            && state.player.valid()
            && state.vehicle.valid()
            && state.driver == state.player
            && state.seated
            && !state.entering
            && !state.dead;
        if !driving {
            *self = Self::default();
            return None;
        }
        let occupant = (state.player, state.vehicle);
        if self.occupant != Some(occupant) {
            self.occupant = Some(occupant);
            self.stable_since = now_ms;
            self.attempted = false;
        }
        if self.attempted
            || !state.stolen
            || !state.speed.is_finite()
            || state.speed.abs() > 0.5
            || !state.engine_health.is_finite()
            || state.engine_health <= 0.0
            || now_ms.saturating_sub(self.stable_since) < 750
        {
            return None;
        }
        self.attempted = true;
        Some(state.vehicle)
    }
}

#[cfg(all(feature = "plugin", windows))]
mod plugin;

#[cfg(test)]
mod tests {
    use super::*;
    fn ready() -> VehicleState {
        VehicleState {
            player: Entity(1, 2),
            vehicle: Entity(3, 4),
            driver: Entity(1, 2),
            playing: true,
            seated: true,
            stolen: true,
            engine_health: 800.0,
            ..Default::default()
        }
    }
    #[test]
    fn waits_for_seating_then_only_attempts_once() {
        let mut assist = Assist::default();
        let s = ready();
        assert_eq!(assist.tick(100, true, s), None);
        assert_eq!(assist.tick(849, true, s), None);
        assert_eq!(assist.tick(850, true, s), Some(s.vehicle));
        assert_eq!(assist.tick(9000, true, s), None);
    }
    #[test]
    fn never_touches_passengers_dead_or_unready_players() {
        for bad in [
            VehicleState {
                driver: Entity(9, 9),
                ..ready()
            },
            VehicleState {
                dead: true,
                ..ready()
            },
            VehicleState {
                playing: false,
                ..ready()
            },
            VehicleState {
                entering: true,
                ..ready()
            },
            VehicleState {
                seated: false,
                ..ready()
            },
            VehicleState {
                player: Entity::default(),
                driver: Entity::default(),
                ..ready()
            },
            VehicleState {
                vehicle: Entity::default(),
                ..ready()
            },
        ] {
            let mut a = Assist::default();
            assert_eq!(a.tick(0, true, bad), None);
            assert_eq!(a.tick(2000, true, bad), None);
        }
    }
    #[test]
    fn moving_wrecked_owned_and_nonfinite_states_are_untouched() {
        for bad in [
            VehicleState {
                stolen: false,
                ..ready()
            },
            VehicleState {
                speed: 8.0,
                ..ready()
            },
            VehicleState {
                speed: f32::NAN,
                ..ready()
            },
            VehicleState {
                engine_health: 0.0,
                ..ready()
            },
            VehicleState {
                engine_health: f32::INFINITY,
                ..ready()
            },
        ] {
            let mut a = Assist::default();
            a.tick(0, true, bad);
            assert_eq!(a.tick(2000, true, bad), None);
            assert_eq!(a.tick(2100, true, ready()), Some(ready().vehicle));
        }
    }
    #[test]
    fn leaving_or_switching_characters_requires_another_stable_seating() {
        let mut a = Assist::default();
        a.tick(0, true, ready());
        a.tick(800, true, ready());
        assert_eq!(a.tick(1000, true, VehicleState::default()), None);
        assert_eq!(a.tick(2000, true, ready()), None);
        assert_eq!(a.tick(2800, true, ready()), Some(ready().vehicle));
        let changed = VehicleState {
            player: Entity(8, 9),
            driver: Entity(8, 9),
            ..ready()
        };
        assert_eq!(a.tick(3000, true, changed), None);
        assert_eq!(a.tick(3800, true, changed), Some(changed.vehicle));
    }
    #[test]
    fn disabled_mode_resets_and_never_requests_an_engine_write() {
        let mut a = Assist::default();
        assert_eq!(a.tick(0, false, ready()), None);
        assert_eq!(a.tick(5000, false, ready()), None);
        assert_eq!(a.tick(6000, true, ready()), None);
        assert_eq!(a.tick(6750, true, ready()), Some(ready().vehicle));
    }
}
