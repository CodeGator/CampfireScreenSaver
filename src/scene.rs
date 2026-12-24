//! The campfire as one window draws it. Everything is worked out in the shader.

use crate::gpu::Gpu;
use crate::options::Options;
use bytemuck::{Pod, Zeroable};

/// The time between frames, in seconds.
pub const STEP: f32 = 1.0 / 60.0;
/// How long the picture takes to fade once its time is up.
const FADE_OUT: f32 = 20.0;

#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct Uniforms {
    res: [f32; 2],
    time: f32,
    world: f32,
    fade: f32,
    pace: f32,
    offset: [f32; 2],
    scale: f32,
    embers: f32,
    eyes_every: f32,
    smoke: f32,
}

/// Where a screen sits in the night that all of them show.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    /// Its centre from the main screen's, in main screen heights, y up.
    pub offset: [f32; 2],
    /// Its height relative to the main screen's.
    pub scale: f32,
}

impl Place {
    pub const MAIN: Self = Self {
        offset: [0.0, 0.0],
        scale: 1.0,
    };

    /// From the desktop rectangles of the main screen and this one: left, top, right, bottom.
    pub fn of(main: [i32; 4], here: [i32; 4]) -> Self {
        let centre = |r: [i32; 4]| ((r[0] + r[2]) as f32 / 2.0, (r[1] + r[3]) as f32 / 2.0);
        let (a, b) = (centre(main), centre(here));
        let height = (main[3] - main[1]).max(1) as f32;
        Self {
            offset: [(b.0 - a.0) / height, (a.1 - b.1) / height],
            scale: (here[3] - here[1]) as f32 / height,
        }
    }
}

/// 1 while the picture shows, falling to 0 once it has had `dark_after` seconds, so that nothing
/// burns into the display. None means that it never goes dark.
pub fn brightness(seconds: f32, dark_after: Option<f32>) -> f32 {
    dark_after.map_or(1.0, |end| ((end - seconds) / FADE_OUT).clamp(0.0, 1.0))
}

pub struct Scene {
    pipeline: wgpu::RenderPipeline,
    uniforms: wgpu::Buffer,
    group: wgpu::BindGroup,
    world: f32,
    place: Place,
    pace: f32,
    embers: f32,
    eyes_every: f32,
    smoke: f32,
}

impl Scene {
    pub fn new(
        gpu: &Gpu,
        options: &Options,
        format: wgpu::TextureFormat,
        world: u64,
        place: Place,
    ) -> Self {
        let device = &gpu.device;
        let shader = device.create_shader_module(wgpu::include_wgsl!("campfire.wgsl"));
        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("campfire"),
            layout: None,
            vertex: wgpu::VertexState {
                module: &shader,
                entry_point: Some("vs"),
                compilation_options: Default::default(),
                buffers: &[],
            },
            primitive: Default::default(),
            depth_stencil: None,
            multisample: Default::default(),
            fragment: Some(wgpu::FragmentState {
                module: &shader,
                entry_point: Some("fs"),
                compilation_options: Default::default(),
                targets: &[Some(format.into())],
            }),
            multiview_mask: None,
            cache: None,
        });
        let uniforms = device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("uniforms"),
            size: size_of::<Uniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let group = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: None,
            layout: &pipeline.get_bind_group_layout(0),
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: uniforms.as_entire_binding(),
            }],
        });
        Self {
            pipeline,
            uniforms,
            group,
            world: (world % 997) as f32,
            place,
            pace: options.pace(),
            embers: options.embers(),
            eyes_every: options.eyes_period(),
            smoke: options.smoke(),
        }
    }

    /// Draws the moment `time` seconds in, at a brightness from 0 to 1.
    pub fn draw(
        &self,
        gpu: &Gpu,
        target: &wgpu::TextureView,
        (width, height): (u32, u32),
        time: f32,
        brightness: f32,
    ) {
        let uniforms = Uniforms {
            res: [width as f32, height as f32],
            time,
            world: self.world,
            fade: brightness,
            pace: self.pace,
            offset: self.place.offset,
            scale: self.place.scale,
            embers: self.embers,
            eyes_every: self.eyes_every,
            smoke: self.smoke,
        };
        gpu.queue
            .write_buffer(&self.uniforms, 0, bytemuck::bytes_of(&uniforms));
        let mut encoder = gpu.device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: None,
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: target,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            pass.set_pipeline(&self.pipeline);
            pass.set_bind_group(0, &self.group, &[]);
            // Once dark, the cleared black frame is all that is needed.
            if brightness > 0.0 {
                pass.draw(0..3, 0..1);
            }
        }
        gpu.queue.submit([encoder.finish()]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_monitor_stacked_above_is_one_screen_up() {
        let main = [0, 0, 3440, 1440];
        assert_eq!(Place::of(main, main), Place::MAIN);
        let above = Place::of(main, [0, -1440, 3440, 0]);
        assert_eq!((above.offset, above.scale), ([0.0, 1.0], 1.0));
    }

    #[test]
    fn goes_dark_only_when_asked() {
        assert_eq!(brightness(0.0, Some(900.0)), 1.0);
        assert_eq!(brightness(890.0, Some(900.0)), 0.5);
        assert_eq!(brightness(1000.0, Some(900.0)), 0.0);
        assert_eq!(brightness(1e6, None), 1.0);
    }
}
