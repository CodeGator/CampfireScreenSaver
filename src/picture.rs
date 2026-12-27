//! Draws the fire without a window and saves it, to look at a change:
//! `cargo test --release -- --ignored`. The pictures are target/picture-*.png.

use crate::gpu::Gpu;
use crate::options::{EMBERS, Options};
use crate::scene::{Place, Scene};

const WIDTH: u32 = 1720;
const HEIGHT: u32 = 720;
/// Something is walking past in the background at this moment.
const SECONDS: f32 = 11.0;

fn picture(gpu: &Gpu, options: &Options, place: Place) -> Vec<u8> {
    let format = wgpu::TextureFormat::Rgba8Unorm;
    let scene = Scene::new(gpu, options, format, 7, place);
    let size = wgpu::Extent3d {
        width: WIDTH,
        height: HEIGHT,
        depth_or_array_layers: 1,
    };
    let target = gpu.device.create_texture(&wgpu::TextureDescriptor {
        label: None,
        size,
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC,
        view_formats: &[],
        texture_binding_view_dimension: None,
    });
    let view = target.create_view(&Default::default());
    scene.draw(gpu, &view, (WIDTH, HEIGHT), SECONDS, 1.0);

    let row = (WIDTH * 4).next_multiple_of(wgpu::COPY_BYTES_PER_ROW_ALIGNMENT);
    let buffer = gpu.device.create_buffer(&wgpu::BufferDescriptor {
        label: None,
        size: u64::from(row * HEIGHT),
        usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    });
    let mut encoder = gpu.device.create_command_encoder(&Default::default());
    encoder.copy_texture_to_buffer(
        target.as_image_copy(),
        wgpu::TexelCopyBufferInfo {
            buffer: &buffer,
            layout: wgpu::TexelCopyBufferLayout {
                offset: 0,
                bytes_per_row: Some(row),
                rows_per_image: None,
            },
        },
        size,
    );
    gpu.queue.submit([encoder.finish()]);
    buffer
        .slice(..)
        .map_async(wgpu::MapMode::Read, |r| r.unwrap());
    gpu.device
        .poll(wgpu::PollType::wait_indefinitely())
        .unwrap();
    let data = buffer.slice(..).get_mapped_range().expect("readback");
    data.chunks(row as usize)
        .flat_map(|line| &line[..(WIDTH * 4) as usize])
        .copied()
        .collect()
}

fn save(name: &str, pixels: &[u8]) {
    let path = format!(
        "{}/target/picture-{}.png",
        env!("CARGO_MANIFEST_DIR"),
        name.to_lowercase().replace(' ', "-")
    );
    let file = std::io::BufWriter::new(std::fs::File::create(path).unwrap());
    let mut png = png::Encoder::new(file, WIDTH, HEIGHT);
    png.set_color(png::ColorType::Rgba);
    png.set_depth(png::BitDepth::Eight);
    png.write_header()
        .unwrap()
        .write_image_data(pixels)
        .unwrap();
}

#[test]
#[ignore = "needs a graphics card, and is for looking at"]
fn every_ember_setting_draws_a_fire() {
    let gpu = Gpu::new().unwrap();
    let above = Place {
        offset: [0.0, 1.0],
        scale: 1.0,
    };
    for (name, _) in EMBERS {
        let options = Options {
            embers: name.to_string(),
            ..Options::default()
        };
        let pixels = picture(&gpu, &options, Place::MAIN);
        gpu.check().unwrap();
        // The night alone is dark.
        let lit = pixels.chunks(4).filter(|p| p[0] > 120).count();
        assert!(lit > 500, "{name} lit {lit}");
        save(name, &pixels);
    }
    // What a monitor stacked above would show.
    save("above", &picture(&gpu, &Options::default(), above));
}

/// Times frames at a big monitor's size: `cargo test --release -- --ignored --nocapture frame_time`.
#[test]
#[ignore = "needs a graphics card, and is for measuring"]
fn frame_time() {
    let gpu = Gpu::new().unwrap();
    let format = wgpu::TextureFormat::Rgba8Unorm;
    let (width, height) = (3440, 1440);
    let target = gpu.device.create_texture(&wgpu::TextureDescriptor {
        label: None,
        size: wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
        view_formats: &[],
        texture_binding_view_dimension: None,
    });
    let view = target.create_view(&Default::default());
    let wait = || {
        gpu.device
            .poll(wgpu::PollType::wait_indefinitely())
            .unwrap();
    };
    // At moments when the walker is out and when it is not.
    for start in [11.0, 25.0, 60.0, 100.0] {
        let options = Options::default();
        let scene = Scene::new(&gpu, &options, format, 7, Place::MAIN);
        for _ in 0..5 {
            scene.draw(&gpu, &view, (width, height), start, 1.0);
        }
        wait();
        let began = std::time::Instant::now();
        for i in 0..40 {
            scene.draw(&gpu, &view, (width, height), start + i as f32 / 60.0, 1.0);
        }
        wait();
        println!(
            "at {start}s: {:.2} ms a frame",
            began.elapsed().as_secs_f64() * 1000.0 / 40.0
        );
    }
}
