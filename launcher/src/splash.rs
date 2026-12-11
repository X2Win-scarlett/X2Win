//! The small loading window shown while the game starts: the logo held still,
//! a spinning circle and a progress bar. It closes once the game's own window
//! is up (or the game stops), and is used by both the launcher (PLAY) and
//! "Play GTA VI.exe".

use crate::intro;
use eframe::egui::{self, Color32, FontId, Mesh, Pos2, Rect, Stroke, pos2, vec2};
use std::time::Instant;

pub const SIZE: [f32; 2] = [440.0, 300.0];

const PINK: Color32 = Color32::from_rgb(255, 46, 147);
const ORANGE: Color32 = Color32::from_rgb(255, 140, 66);
const CYAN: Color32 = Color32::from_rgb(56, 220, 255);
const DIM: Color32 = Color32::from_rgb(170, 158, 196);

/// Gives up waiting for the game's window after this long (it may be named
/// differently); the game keeps running.
const LONGEST: f32 = 240.0;

pub struct Splash {
    began: Instant,
    checked: Instant,
    /// When the game's window came up.
    shown: Option<Instant>,
    /// The game stopped before its window came up.
    pub failed: bool,
    /// When the window began fading away.
    ending: Option<Instant>,
}

/// Fading in and out, seconds.
const FADE_IN: f32 = 0.35;
const FADE_OUT: f32 = 0.35;

impl Splash {
    pub fn new() -> Splash {
        Splash { began: Instant::now(), checked: Instant::now(), shown: None, failed: false, ending: None }
    }

    /// Looks for the game's window now and then; `running` is false once the
    /// game's process has ended.
    pub fn update(&mut self, running: bool) {
        if self.ending.is_none() && (self.failed || self.shown.is_some_and(|s| s.elapsed().as_secs_f32() > 0.65)) {
            self.ending = Some(Instant::now());
        }
        if self.shown.is_some() || self.failed {
            return;
        }
        if !running {
            self.failed = true;
            return;
        }
        let waited = self.began.elapsed().as_secs_f32();
        if self.checked.elapsed().as_millis() >= 300 {
            self.checked = Instant::now();
            if game_window_shown() || waited > LONGEST {
                self.shown = Some(Instant::now());
            }
        }
    }

    /// The bar filled, held a moment and the window faded away: time to close.
    pub fn done(&self) -> bool {
        self.ending.is_some_and(|e| e.elapsed().as_secs_f32() >= FADE_OUT)
    }

    /// The game's window came up.
    pub fn shown(&self) -> bool {
        self.shown.is_some()
    }

    /// How much of the window shows: fades in when it opens and out at the end.
    fn opacity(&self) -> f32 {
        let x = (self.began.elapsed().as_secs_f32() / FADE_IN).min(1.0);
        let fade_in = 1.0 - (1.0 - x).powi(3);
        let fade_out = self.ending.map_or(1.0, |e| 1.0 - (e.elapsed().as_secs_f32() / FADE_OUT).min(1.0));
        fade_in * fade_out * fade_out
    }

    /// 0..1. Until the game's window is up the real progress is unknown, so it
    /// creeps towards 92% (quickly at first), then fills smoothly.
    fn progress(&self) -> f32 {
        let creep = |t: f32| 0.92 * (1.0 - (-t / 22.0).exp());
        match self.shown {
            None => creep(self.began.elapsed().as_secs_f32()),
            Some(at) => {
                let from = creep(at.duration_since(self.began).as_secs_f32());
                let x = (at.elapsed().as_secs_f32() / 0.45).min(1.0);
                from + (1.0 - from) * (1.0 - (1.0 - x).powi(3))
            }
        }
    }

    pub fn paint(&self, painter: &egui::Painter, rect: Rect, layers: &intro::Layers, font: FontId) {
        let t = self.began.elapsed().as_secs_f32();
        let mut painter = painter.clone();
        painter.multiply_opacity(self.opacity());
        let painter = &painter;
        // A rounded card (the window itself is see-through), rising a little as it fades in.
        let rise = 8.0 * (1.0 - (t / FADE_IN).min(1.0)).powi(2);
        let rect = rect.translate(vec2(0.0, rise));
        painter.rect_filled(rect, 16.0, Color32::from_rgb(9, 7, 14));
        painter.rect_stroke(rect, 16.0, Stroke::new(1.0, Color32::from_rgb(60, 40, 90)), egui::StrokeKind::Inside);
        // The logo, still (the animation's last frame).
        let logo = Rect::from_min_size(rect.min + vec2(14.0, 10.0), vec2(rect.width() - 28.0, rect.height() * 0.80));
        intro::paint_at(painter, logo, layers, 3.0);

        // The spinner and what is happening.
        let row = rect.top() + rect.height() * 0.80;
        let text = match (self.shown, t) {
            (Some(_), _) => "Here we go",
            (None, t) if t > 20.0 => "Loading the shaders (about a minute; the first start takes longer)",
            _ => "Starting GTA VI",
        };
        let galley = painter.layout_no_wrap(text.to_owned(), font, DIM);
        let spinner_r = 8.0;
        let width = spinner_r * 2.0 + 10.0 + galley.size().x;
        let left = rect.center().x - width / 2.0;
        spinner(painter, pos2(left + spinner_r, row), spinner_r, t);
        painter.galley(pos2(left + spinner_r * 2.0 + 10.0, row - galley.size().y / 2.0), galley, DIM);

        // The bar along the bottom.
        let track = Rect::from_min_max(
            pos2(rect.left() + 28.0, rect.bottom() - 26.0),
            pos2(rect.right() - 28.0, rect.bottom() - 20.0),
        );
        painter.rect_filled(track, 3.0, Color32::from_white_alpha(18));
        let fill = Rect::from_min_max(track.min, pos2(track.left() + track.width() * self.progress(), track.bottom()));
        if fill.width() > 1.0 {
            gradient(painter, fill, PINK, ORANGE);
            // A soft light running along the filled part.
            let x = fill.left() + (t * 0.6).fract() * fill.width();
            let glint = Rect::from_center_size(pos2(x, fill.center().y), vec2(40.0_f32.min(fill.width()), fill.height()))
                .intersect(fill);
            painter.rect_filled(glint, 3.0, Color32::from_rgba_premultiplied(60, 60, 60, 0));
        }
    }
}

/// A turning arc that grows and shrinks as it goes, pink into cyan.
fn spinner(painter: &egui::Painter, c: Pos2, r: f32, t: f32) {
    painter.circle_stroke(c, r, Stroke::new(2.5, Color32::from_white_alpha(20)));
    let start = t * 5.2;
    let sweep = 1.4 + 2.2 * (0.5 + 0.5 * (t * 2.6).sin());
    let n = 28;
    let points: Vec<Pos2> = (0..=n)
        .map(|i| {
            let a = start + sweep * i as f32 / n as f32;
            c + vec2(a.cos(), a.sin()) * r
        })
        .collect();
    for i in 0..n {
        let x = i as f32 / n as f32;
        let colour = lerp_colour(PINK, CYAN, x);
        painter.line_segment([points[i], points[i + 1]], Stroke::new(2.5, colour));
    }
}

fn lerp_colour(a: Color32, b: Color32, x: f32) -> Color32 {
    let m = |p: u8, q: u8| (p as f32 + (q as f32 - p as f32) * x) as u8;
    Color32::from_rgb(m(a.r(), b.r()), m(a.g(), b.g()), m(a.b(), b.b()))
}

fn gradient(painter: &egui::Painter, rect: Rect, left: Color32, right: Color32) {
    let mut mesh = Mesh::default();
    mesh.colored_vertex(rect.left_top(), left);
    mesh.colored_vertex(rect.left_bottom(), left);
    mesh.colored_vertex(rect.right_top(), right);
    mesh.colored_vertex(rect.right_bottom(), right);
    mesh.add_triangle(0, 1, 2);
    mesh.add_triangle(1, 2, 3);
    painter.add(egui::Shape::mesh(mesh));
}

/// Is a window of the game (victory.exe or darner.exe) on screen?
pub fn game_window_shown() -> bool {
    type Hwnd = *mut core::ffi::c_void;
    #[link(name = "user32")]
    unsafe extern "system" {
        fn EnumWindows(f: unsafe extern "system" fn(Hwnd, isize) -> i32, l: isize) -> i32;
        fn IsWindowVisible(h: Hwnd) -> i32;
        fn GetWindowThreadProcessId(h: Hwnd, pid: *mut u32) -> u32;
    }
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn OpenProcess(access: u32, inherit: i32, pid: u32) -> Hwnd;
        fn QueryFullProcessImageNameW(p: Hwnd, flags: u32, name: *mut u16, len: *mut u32) -> i32;
        fn CloseHandle(h: Hwnd) -> i32;
    }
    const PROCESS_QUERY_LIMITED_INFORMATION: u32 = 0x1000;

    unsafe extern "system" fn each(h: Hwnd, found: isize) -> i32 {
        // SAFETY: plain Win32 calls on a window handle Windows just gave us;
        // `found` points at the bool below, alive for the whole EnumWindows.
        unsafe {
            if IsWindowVisible(h) == 0 {
                return 1;
            }
            let mut pid = 0u32;
            GetWindowThreadProcessId(h, &mut pid);
            let p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
            if p.is_null() {
                return 1;
            }
            let mut buf = [0u16; 520];
            let mut len = buf.len() as u32;
            let ok = QueryFullProcessImageNameW(p, 0, buf.as_mut_ptr(), &mut len) != 0;
            CloseHandle(p);
            if ok {
                let path = String::from_utf16_lossy(&buf[..len as usize]).to_lowercase();
                let name = path.rsplit('\\').next().unwrap_or("");
                if matches!(name, "victory.exe" | "darner.exe" | "larp.exe" | "vodka.exe") {
                    *(found as *mut bool) = true;
                    return 0;
                }
            }
            1
        }
    }
    let mut found = false;
    // SAFETY: the callback only writes `found`, which outlives the call.
    unsafe { EnumWindows(each, &mut found as *mut bool as isize) };
    found
}

/// "Play GTA VI.exe": the loading window on its own, closed when the game is up.
pub struct Alone {
    splash: Splash,
    layers: Option<intro::Layers>,
    /// Set by the thread that waits on the game.
    ended: std::sync::Arc<std::sync::atomic::AtomicBool>,
    /// `--splash-shot <file>`: a picture of the window, then it closes.
    shot: Option<(std::path::PathBuf, bool)>,
    /// Set once the game's window is up.
    seen: std::sync::Arc<std::sync::atomic::AtomicBool>,
}

impl Alone {
    pub fn new(
        cc: &eframe::CreationContext<'_>,
        ended: std::sync::Arc<std::sync::atomic::AtomicBool>,
        shot: Option<std::path::PathBuf>,
        seen: std::sync::Arc<std::sync::atomic::AtomicBool>,
    ) -> Alone {
        crate::ui::style(&cc.egui_ctx);
        Alone { splash: Splash::new(), layers: intro::Layers::load(&cc.egui_ctx), ended, shot: shot.map(|p| (p, false)), seen }
    }
}

impl eframe::App for Alone {
    fn clear_color(&self, _: &egui::Visuals) -> [f32; 4] {
        [0.0; 4]
    }

    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let ctx = ui.ctx().clone();
        let rect = ui.max_rect();
        let drag = ui.interact(rect, egui::Id::unique("splash-drag"), egui::Sense::click_and_drag());
        if drag.drag_started() {
            ctx.send_viewport_cmd(egui::ViewportCommand::StartDrag);
        }
        if self.shot.is_none() {
            self.splash.update(!self.ended.load(std::sync::atomic::Ordering::SeqCst));
            if self.splash.shown() {
                self.seen.store(true, std::sync::atomic::Ordering::SeqCst);
            }
        }
        if let Some(layers) = &self.layers {
            self.splash.paint(ui.painter(), rect, layers, crate::ui::semi(13.0));
        }
        if let Some((path, asked)) = &mut self.shot {
            if !*asked && self.splash.began.elapsed().as_secs_f32() > 1.5 {
                *asked = true;
                let path = path.clone();
                let close = ctx.clone();
                ctx.request_screenshot(move |image| {
                    let [w, h] = image.size;
                    let bytes: Vec<u8> = image.pixels.iter().flat_map(|c| c.to_srgba_unmultiplied()).collect();
                    let _ = image::save_buffer(&path, &bytes, w as u32, h as u32, image::ExtendedColorType::Rgba8);
                    close.send_viewport_cmd(egui::ViewportCommand::Close);
                });
            }
        } else if self.splash.done() {
            ctx.send_viewport_cmd(egui::ViewportCommand::Close);
        }
        ctx.request_repaint();
    }
}
