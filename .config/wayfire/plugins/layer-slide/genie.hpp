/*
 * "genie": a macOS-style magic-lamp minimize for Wayfire's animate plugin.
 *
 * Rendering plumbing (transformer node, render instance, GL program setup)
 * adapted from Wayfire's squeezimize animation:
 *   Copyright (c) 2024 Scott Moreau <oreaus@gmail.com>, MIT License
 *   (plugins/animate/squeezimize.hpp in the Wayfire source)
 * The shader is new: instead of squeezimize's sigmoid side-shift (which
 * jerks sideways in the first quarter), the window's sides bend along one
 * smooth curve toward the target while the contents slide down through it.
 *
 * Two overlapping phases over the (linear) animation time t in [0, 1]:
 *   bend:  0 .. bend_end      -- sides curve in toward the target's width
 *   slide: slide_start .. 1   -- contents travel down into the target
 * Each phase is eased (smoothstep), so there's no velocity jump anywhere.
 */
#pragma once

#include <wayfire/core.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/output.hpp>
#include <wayfire/scene-render.hpp>
#include <wayfire/toplevel-view.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/option-wrapper.hpp>
#include <wayfire/plugins/animate/animate.hpp>

// Anonymous: internal linkage, see layer-slide.cpp.
namespace
{
namespace genie
{
static const char *vert_source = R"(
#version 100
attribute highp vec2 position;
attribute highp vec2 uv_in;
uniform mat4 matrix;
varying highp vec2 uv;
void main() {
    uv = uv_in;
    gl_Position = matrix * vec4(position, 0.0, 1.0);
}
)";

// Works in output-local pixels, y down. Everything is mirrored (dir = -1)
// when the target is above the window, so the math is always "downward".
static const char *frag_source = R"(
#version 100
@builtin_ext@
@builtin@
precision highp float;

varying highp vec2 uv;
uniform vec4 geom;     // quad: x, y, w, h
uniform vec4 win;      // window: left, top, right, bottom
uniform vec4 target;   // target: left, top, right, bottom
uniform float t;       // linear progress, 0 = window, 1 = minimized
uniform float bend_end;
uniform float slide_start;
uniform float curve;   // >1: sides stay straight longer, then bend late
uniform float dir;     // 1 = target below, -1 = target above

void main()
{
    // Pixel position; uv.y = 0 is the quad's bottom edge.
    vec2 p = vec2(geom.x + uv.x * geom.z, geom.y + (1.0 - uv.y) * geom.w);

    float bend  = smoothstep(0.0, bend_end, t);
    float slide = smoothstep(slide_start, 1.0, t);

    // Mirrored ("downward") coordinates.
    float y   = dir * p.y;
    float wt  = dir > 0.0 ? win.y : -win.w;
    float wb  = dir > 0.0 ? win.w : -win.y;
    float tt  = dir > 0.0 ? target.y : -target.w;
    float tb  = dir > 0.0 ? target.w : -target.y;

    // Contents move down until the window's top reaches the target's far
    // edge; anything past that edge has been poured in.
    float shift = slide * (tb - wt);
    if (y > tb) discard;
    float src_y = y - shift;
    if (src_y < wt || src_y > wb) discard;

    // Sides: one smooth curve from full width at the window's top row to
    // the target's width at the target's near edge.
    float s = smoothstep(wt, tt, y);
    s = pow(s, curve) * bend;
    float left  = mix(win.x, target.x, s);
    float right = mix(win.z, target.z, s);
    float u = (p.x - left) / max(right - left, 0.0001);
    if (u < 0.0 || u > 1.0) discard;

    float v = (src_y - wt) / (wb - wt);          // 0 = top, mirrored space
    if (dir < 0.0) v = 1.0 - v;                  // back to the real top
    gl_FragColor = get_pixel(vec2(u, 1.0 - v));  // texture v = 0 is bottom
}
)";

static const std::string transformer_name = "animation-genie";

struct params_t
{
    float bend_end    = 0.45f;
    float slide_start = 0.25f;
    float curve = 1.0f;
};

class genie_transformer : public wf::scene::view_2d_transformer_t
{
  public:
    OpenGL::program_t program;
    wf::geometry_t target;
    wf::geometry_t quad;
    wf::animation::simple_animation_t progression;
    params_t params;

    // Covers both the window and the target, so the whole path is drawn.
    void update_quad()
    {
        auto w = get_children_bounding_box();
        double x1 = std::min(w.x, target.x), y1 = std::min(w.y, target.y);
        double x2 = std::max(w.x + w.width, target.x + target.width);
        double y2 = std::max(w.y + w.height, target.y + target.height);
        quad   = {x1, y1, x2 - x1, y2 - y1};
    }

    class render_instance_t :
        public wf::scene::transformer_render_instance_t<genie_transformer>
    {
        wf::signal::connection_t<wf::scene::node_damage_signal> on_node_damaged =
            [=] (wf::scene::node_damage_signal *ev) { push_to_parent(ev->region); };
        wf::scene::damage_callback push_to_parent;

      public:
        render_instance_t(genie_transformer *self, wf::scene::damage_callback push_damage,
            wf::output_t *output) :
            transformer_render_instance_t<genie_transformer>(self, push_damage, output)
        {
            push_to_parent = push_damage;
            self->connect(&on_node_damaged);
        }

        void schedule_instructions(std::vector<wf::scene::render_instruction_t>& instructions,
            const wf::render_target_t& target, wf::regionf_t& damage) override
        {
            instructions.push_back(wf::scene::render_instruction_t{
                .instance = this,
                .target   = target,
                .damage   = damage & self->get_bounding_box(),
            });
        }

        void transform_damage_region(wf::regionf_t& damage) override
        {
            damage |= self->quad;
        }

        void render(const wf::scene::render_instruction_t& data) override
        {
            self->update_quad();
            auto w = self->get_children_bounding_box();
            auto q = self->quad;
            auto g = self->target;
            static const float uv[] = {0, 0, 1, 0, 1, 1, 0, 1};
            const float pos[] = {
                (float)q.x, (float)(q.y + q.height),
                (float)(q.x + q.width), (float)(q.y + q.height),
                (float)(q.x + q.width), (float)q.y,
                (float)q.x, (float)q.y,
            };
            const float dir = (g.y + g.height / 2.0) >= (w.y + w.height / 2.0) ? 1.0f : -1.0f;

            // Redraw the whole offscreen copy every frame: Wayfire only
            // repaints its damaged parts, and a fresh copy can start out
            // partly empty (transparent). Render it at the output's scale so
            // the window isn't blurry mid-animation.
            self->cached_damage |= self->get_children_bounding_box();
            auto tex = wf::gles_texture_t{this->get_texture(data.target.scale)};
            data.pass->custom_gles_subpass(data.target, [&]
            {
                auto& p = self->program;
                p.use(wf::TEXTURE_TYPE_RGBA);
                p.uniformMatrix4f("matrix", wf::gles::render_target_orthographic_projection(data.target));
                p.attrib_pointer("position", 2, 0, pos);
                p.attrib_pointer("uv_in", 2, 0, uv);
                p.uniform4f("geom", glm::vec4(q.x, q.y, q.width, q.height));
                p.uniform4f("win", glm::vec4(w.x, w.y, w.x + w.width, w.y + w.height));
                p.uniform4f("target", glm::vec4(g.x, g.y, g.x + g.width, g.y + g.height));
                p.uniform1f("t", (double)self->progression);
                p.uniform1f("bend_end", self->params.bend_end);
                p.uniform1f("slide_start", self->params.slide_start);
                p.uniform1f("curve", self->params.curve);
                p.uniform1f("dir", dir);
                p.set_active_texture(tex);
                wf::gles::for_each_scissor_rect(data.target, data.damage, [&]
                {
                    GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
                });
            });
        }
    };

    genie_transformer(wayfire_view view, wf::animation_description_t duration,
        wf::geometry_t target, params_t params) :
        wf::scene::view_2d_transformer_t(view), params(params)
    {
        progression  = wf::animation::simple_animation_t(wf::create_option<>(duration));
        this->target = target;
        update_quad();
        wf::gles::run_in_context_if_gles([&] { program.compile(vert_source, frag_source); });
    }

    // Computed live, not cached: the transformer has no children yet when
    // it's constructed, and the window can move or resize mid-animation
    // (e.g. alt-tab's switcher). A stale box made Wayfire clip the effect
    // and its blur to the wrong area -- see-through patches on the first
    // frame of a minimize, or a missing corner for a whole restore.
    wf::geometry_t get_bounding_box() override
    {
        update_quad();
        return quad;
    }

    void gen_render_instances(std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage, wf::output_t *shown_on) override
    {
        instances.push_back(std::make_unique<render_instance_t>(this, push_damage, shown_on));
    }

    ~genie_transformer()
    {
        wf::gles::run_in_context_if_gles([&] { program.free_resources(); });
    }
};

// Target when the shell hasn't set a minimize hint for the window: the
// middle of the bottom edge (where the taskbar is centred).
inline wf::geometry_t default_target(wayfire_view view, int width, int height)
{
    auto og = view->get_output() ? view->get_output()->get_relative_geometry()
                                 : wf::geometry_t{0, 0, 1920, 1080};
    return {og.width / 2.0 - width / 2.0, og.height - (double)height, (double)width, (double)height};
}

class genie_animation : public wf::animate::animation_base_t
{
    wayfire_view view;
    // Read at the start of each animation, so changes apply to the next one.
    wf::option_wrapper_t<double> bend_end{"layer-slide/genie_bend_end"};
    wf::option_wrapper_t<double> slide_start{"layer-slide/genie_slide_start"};
    wf::option_wrapper_t<double> curve{"layer-slide/genie_curve"};
    wf::option_wrapper_t<int> target_width{"layer-slide/genie_target_width"};
    wf::option_wrapper_t<int> target_height{"layer-slide/genie_target_height"};

    genie_transformer *get()
    {
        return view->get_transformed_node()->get_transformer<genie_transformer>(transformer_name).get();
    }

  public:
    void init(wayfire_view view, wf::animation_description_t dur,
        wf::animate::animation_type type) override
    {
        this->view = view;
        view->get_transformed_node()->rem_transformer(transformer_name);

        auto target = default_target(view, target_width, target_height);
        if (auto toplevel = wf::toplevel_cast(view))
        {
            auto hint = toplevel->get_minimize_hint();
            if ((hint.width > 0) && (hint.height > 0))
            {
                target = {(double)hint.x, (double)hint.y, (double)hint.width, (double)hint.height};
            }
        }

        params_t p;
        p.bend_end    = std::clamp((double)bend_end, 0.05, 1.0);
        p.slide_start = std::clamp((double)slide_start, 0.0, 0.95);
        p.curve = std::clamp((double)curve, 0.2, 5.0);

        auto node = std::make_shared<genie_transformer>(view, dur, target, p);
        view->get_transformed_node()->add_transformer(node,
            wf::TRANSFORMER_HIGHLEVEL + 1, transformer_name);
        // 0 = window, 1 = minimized; restoring plays it backwards.
        if (type & WF_ANIMATE_HIDING_ANIMATION)
        {
            node->progression.animate(0, 1);
        } else
        {
            node->progression.animate(1, 0);
        }
    }

    bool step() override
    {
        auto tr = get();
        return tr && tr->progression.running();
    }

    void reverse() override
    {
        if (auto tr = get())
        {
            tr->progression.reverse();
        }
    }

    ~genie_animation()
    {
        view->get_transformed_node()->rem_transformer(transformer_name);
    }
};
}
}
