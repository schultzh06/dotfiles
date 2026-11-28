// round-corners: rounded window corners for Wayfire that keep the window's
// outline intact.
//
// Each toplevel that isn't fullscreen (or maximized, unless round_maximized)
// gets a transformer that draws the window through a shader: pixels outside
// a rounded rectangle (the view geometry, so decorations are included and
// client-side shadows are left alone) are cut away. When the window has a
// server-side border, the whole outline is drawn on top along the curve in
// border_color_active/inactive (width = the decoration's side border), so
// pixdecor's titlebar can keep its own, calmer colors. Windows without one
// (margins = 0, client-side decorations) are only rounded.
//
// Fullscreen windows get no transformer at all, so games keep direct
// scanout. Rendering plumbing follows layer-slide's genie.hpp (itself from
// Wayfire's MIT-licensed squeezimize).

#include <wayfire/core.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/output.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/scene-render.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/option-wrapper.hpp>

#include "fade.hpp"

namespace
{
static const std::string transformer_name = "round-corners";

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

// Output-local pixels, y down.
static const char *frag_source = R"(
#version 100
@builtin_ext@
@builtin@
precision highp float;

varying highp vec2 uv;
uniform vec4 bbox;     // texture/quad: x, y, w, h
uniform vec4 win;      // view geometry: left, top, right, bottom
uniform float radius;
uniform float border;  // decoration side border width (0 = none)
uniform vec4 border_color; // premultiplied

vec4 sample_at(vec2 p) {
    vec2 t = (p - bbox.xy) / bbox.zw;
    return get_pixel(vec2(t.x, 1.0 - t.y));
}

void main()
{
    vec2 p = vec2(bbox.x + uv.x * bbox.z, bbox.y + (1.0 - uv.y) * bbox.w);
    vec4 c = sample_at(p);

    // Outside the geometry (client-side shadows): untouched.
    if (p.x < win.x || p.x > win.z || p.y < win.y || p.y > win.w) {
        gl_FragColor = c;
        return;
    }

    // Signed distance to the rounded rectangle (< 0 inside).
    vec2 half_size = (win.zw - win.xy) * 0.5;
    vec2 q = abs(p - (win.xy + half_size)) - (half_size - radius);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;

    float alpha = clamp(0.5 - d, 0.0, 1.0);
    if (border > 0.0) {
        // The whole outline, over the decoration's own (square) border and
        // the titlebar's outer edge.
        c = mix(c, border_color, clamp(d + border + 0.5, 0.0, 1.0));
    }
    gl_FragColor = c * alpha;             // premultiplied
}
)";

class round_transformer : public wf::scene::transformer_base_node_t
{
  public:
    wayfire_toplevel_view view;
    OpenGL::program_t program;
    wf::option_wrapper_t<int> radius{"round-corners/radius"};
    wf::option_wrapper_t<wf::color_t> active_color{"round-corners/border_color_active"};
    wf::option_wrapper_t<wf::color_t> inactive_color{"round-corners/border_color_inactive"};
    std::shared_ptr<focus_fade_t> fade;

    class render_instance_t :
        public wf::scene::transformer_render_instance_t<round_transformer>
    {
      public:
        using transformer_render_instance_t::transformer_render_instance_t;

        void render(const wf::scene::render_instruction_t& data) override
        {
            auto bb = self->get_children_bounding_box();
            auto g  = self->view->get_geometry();
            auto m  = self->view->toplevel()->current().margins;
            float r = std::clamp<float>((int)self->radius, 0.0f,
                std::min(g.width, g.height) / 2.0f);

            static const float uv[] = {0, 0, 1, 0, 1, 1, 0, 1};
            const float pos[] = {
                (float)bb.x, (float)(bb.y + bb.height),
                (float)(bb.x + bb.width), (float)(bb.y + bb.height),
                (float)(bb.x + bb.width), (float)bb.y,
                (float)bb.x, (float)bb.y,
            };

            // Always via the offscreen buffer (not zero-copy client
            // textures), so the texture orientation is always the same.
            auto contents = self->get_updated_contents(bb, data.target.scale, children, _shown_on);
            auto tex = wf::gles_texture_t{contents};
            data.pass->custom_gles_subpass(data.target, [&]
            {
                auto& p = self->program;
                p.use(tex.type);
                p.uniformMatrix4f("matrix", wf::gles::render_target_orthographic_projection(data.target));
                p.attrib_pointer("position", 2, 0, pos);
                p.attrib_pointer("uv_in", 2, 0, uv);
                p.uniform4f("bbox", glm::vec4(bb.x, bb.y, bb.width, bb.height));
                p.uniform4f("win", glm::vec4(g.x, g.y, g.x + g.width, g.y + g.height));
                p.uniform1f("radius", r);
                // The side border: with a titlebar, the top margin is the titlebar.
                p.uniform1f("border", (float)m.left);
                // Fades between the two on focus changes (fade_duration).
                wf::color_t ia = self->inactive_color, ac = self->active_color;
                float t = self->fade->value();
                wf::color_t bc{ia.r + (ac.r - ia.r) * t, ia.g + (ac.g - ia.g) * t,
                    ia.b + (ac.b - ia.b) * t, ia.a + (ac.a - ia.a) * t};
                p.uniform4f("border_color", glm::vec4(bc.r * bc.a, bc.g * bc.a, bc.b * bc.a, bc.a));
                p.set_active_texture(tex);
                GL_CALL(glEnable(GL_BLEND));
                GL_CALL(glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA));
                wf::gles::for_each_scissor_rect(data.target, data.damage, [&]
                {
                    GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
                });
                p.deactivate();
            });
        }
    };

    round_transformer(wayfire_toplevel_view view, std::shared_ptr<focus_fade_t> fade) :
        transformer_base_node_t(false), view(view), fade(fade)
    {
        wf::gles::run_in_context_if_gles([&] { program.compile(vert_source, frag_source); });
    }

    std::string stringify() const override
    {
        return "round-corners";
    }

    void gen_render_instances(std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage, wf::output_t *shown_on) override
    {
        auto inst = std::make_unique<render_instance_t>(this, push_damage, shown_on);
        if (inst->has_instances())
        {
            instances.push_back(std::move(inst));
        }
    }

    ~round_transformer()
    {
        wf::gles::run_in_context_if_gles([&] { program.free_resources(); });
    }
};

// Per-view: watches the states that decide whether the view is rounded.
class view_tracker : public wf::custom_data_t
{
    wayfire_toplevel_view view;
    wf::option_wrapper_t<bool> round_maximized{"round-corners/round_maximized"};

    wf::signal::connection_t<wf::view_fullscreen_signal> on_fullscreen = [=] (auto) { update(); };
    wf::signal::connection_t<wf::view_tiled_signal> on_tiled = [=] (auto) { update(); };
    std::shared_ptr<focus_fade_t> fade;
    wf::signal::connection_t<wf::view_activated_state_signal> on_activated =
        [=] (auto) { fade->start(view->activated, view->get_output()); };

  public:
    view_tracker(wayfire_toplevel_view view) : view(view)
    {
        fade = std::make_shared<focus_fade_t>(view->activated, [view] { view->damage(); });
        view->connect(&on_fullscreen);
        view->connect(&on_tiled);
        view->connect(&on_activated);
        update();
    }

    void update()
    {
        auto tnode = view->get_transformed_node();
        bool want  = view->is_mapped() && !view->pending_fullscreen() &&
            (round_maximized || (view->pending_tiled_edges() != wf::TILED_EDGES_ALL));
        bool have = tnode->get_transformer<round_transformer>(transformer_name) != nullptr;
        if (want && !have)
        {
            // Below every other transformer: scale, wobbly, animations and
            // blur all see the already-rounded window.
            tnode->add_transformer(std::make_shared<round_transformer>(view, fade), 0, transformer_name);
        } else if (!want && have)
        {
            tnode->rem_transformer(transformer_name);
        }
    }

    ~view_tracker()
    {
        view->get_transformed_node()->rem_transformer(transformer_name);
    }
};

class wayfire_round_corners : public wf::plugin_interface_t
{
    wf::option_wrapper_t<int> radius{"round-corners/radius"};
    wf::option_wrapper_t<bool> round_maximized{"round-corners/round_maximized"};
    wf::option_wrapper_t<wf::color_t> active_color{"round-corners/border_color_active"};
    wf::option_wrapper_t<wf::color_t> inactive_color{"round-corners/border_color_inactive"};

    std::function<void()> damage_all = [=]
    {
        for_each_tracked([] (wayfire_toplevel_view view) { view->damage(); });
    };

    void track(wayfire_view v)
    {
        auto view = wf::toplevel_cast(v);
        if (view && (view->role == wf::VIEW_ROLE_TOPLEVEL) && view->is_mapped() &&
            !view->has_data<view_tracker>())
        {
            view->store_data(std::make_unique<view_tracker>(view));
        }
    }

    void for_each_tracked(std::function<void(wayfire_toplevel_view)> fn)
    {
        for (auto& v : wf::get_core().get_all_views())
        {
            auto view = wf::toplevel_cast(v);
            if (view && view->has_data<view_tracker>())
            {
                fn(view);
            }
        }
    }

    wf::signal::connection_t<wf::view_mapped_signal> on_mapped =
        [=] (wf::view_mapped_signal *ev) { track(ev->view); };
    wf::signal::connection_t<wf::view_unmapped_signal> on_unmapped =
        [=] (wf::view_unmapped_signal *ev) { ev->view->erase_data<view_tracker>(); };

  public:
    void init() override
    {
        wf::get_core().connect(&on_mapped);
        wf::get_core().connect(&on_unmapped);
        for (auto& v : wf::get_core().get_all_views())
        {
            track(v);
        }

        radius.set_callback(damage_all);
        active_color.set_callback(damage_all);
        inactive_color.set_callback(damage_all);
        round_maximized.set_callback([=]
        {
            for_each_tracked([] (wayfire_toplevel_view view) { view->get_data<view_tracker>()->update(); });
        });
    }

    void fini() override
    {
        for_each_tracked([] (wayfire_toplevel_view view) { view->erase_data<view_tracker>(); });
    }
};
}

DECLARE_WAYFIRE_PLUGIN(wayfire_round_corners);
