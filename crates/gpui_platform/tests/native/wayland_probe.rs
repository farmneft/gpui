use std::{cell::Cell, rc::Rc, time::Instant};

use crate::{desktop::window_options, test};
use futures::channel::oneshot;
use gpui::{AsyncApp, Bounds, Context, Render, Window, WindowBounds, div, point, prelude::*, px, rgb, size};

#[derive(Default)]
struct Scene {
    frame: Rc<Cell<usize>>,
}

impl Render for Scene {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        let marker = self.frame.get() % 600;
        div()
            .relative()
            .size_full()
            .overflow_hidden()
            .bg(rgb(0x152036))
            .children((0..23).map(|row| {
                div()
                    .flex()
                    .items_center()
                    .h(px(23.))
                    .gap_2()
                    .px_3()
                    .text_color(rgb(0xdcdef0))
                    .bg(rgb(if row % 2 == 0 { 0x182338 } else { 0x1d2b45 }))
                    .child(div().size(px(15.)).rounded_full().bg(rgb(0x3e68b0)))
                    .child(format!("Project update {row} · build finished · review ready"))
            }))
            .child(div().absolute().left(px(120. + marker as f32)).top(px(515.))
                .w(px(150.)).h(px(9.)).rounded_full().bg(rgb(0x67a2fa)))
    }
}

fn collect(
    window: &mut Window,
    frame: Rc<Cell<usize>>,
    mut times: Vec<Instant>,
    send: oneshot::Sender<Vec<Instant>>,
) {
    window.on_next_frame(move |window, _| {
        let index = frame.get();
        if index >= 30 { times.push(Instant::now()); }
        if times.len() == 241 {
            let _ = send.send(times);
        } else {
            frame.set(index + 1);
            window.refresh();
            collect(window, frame, times, send);
        }
    });
}

#[test]
async fn wayland_renderer_probe(cx: &mut AsyncApp) {
    assert_eq!(cx.update(|cx| cx.compositor_name()), "Wayland");
    let options = gpui::WindowOptions {
        window_bounds: Some(WindowBounds::Windowed(Bounds::new(point(px(0.), px(0.)), size(px(1440.), px(900.))))),
        ..window_options()
    };
    let handle = cx.open_window(options, |_, cx| cx.new(|_| Scene::default())).await.unwrap();
    let (send, received) = oneshot::channel();
    handle.update(cx, |scene, window, _| {
        let specs = window.gpu_specs().expect("renderer information");
        let expected_cpu = std::env::var("GPUI_RENDERER").as_deref() == Ok("cpu");
        assert_eq!(specs.driver_name == "gpui_renderer_cpu", expected_cpu);
        println!("probe driver={}", specs.driver_name);
        window.refresh();
        collect(window, scene.frame.clone(), Vec::with_capacity(241), send);
    }).unwrap();
    let times = received.await.unwrap();
    let mut intervals: Vec<_> = times.windows(2).map(|pair| (pair[1] - pair[0]).as_secs_f64() * 1_000.).collect();
    intervals.sort_by(f64::total_cmp);
    println!("probe frames={} frame_p50_ms={:.3} frame_p95_ms={:.3} frame_p99_ms={:.3}",
        intervals.len(), intervals[119], intervals[227], intervals[237]);
}
