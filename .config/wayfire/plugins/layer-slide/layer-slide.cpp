// layer-slide: slide + fade open/close animations for layer-shell surfaces
// (notification daemons, launchers, shell popouts), picked per namespace.
//
// It doesn't drive any animation itself: it registers a "layer-slide"
// effect with the animate plugin's shared effects registry, and tags
// matching layer-shell views with animate's per-view override properties
// (open-/close-animation-type, -duration), which take priority over
// animate's own *_enabled_for rules. So `animate` must be loaded too.
//
// The view is tagged on app_id_changed, which layer-shell views emit (on
// core) immediately before every map -- earlier than the output-level
// view_mapped signal animate reacts to.
//
// Also: the `layer-slide/set-minimize-hint` IPC method, so a shell that
// talks to Wayfire over IPC (not foreign-toplevel) can still tell animate's
// squeezimize where a window's taskbar icon is. Without a hint it squeezes
// into the corner of the screen.
//   {"view-id": N, "x", "y", "width", "height"}  -- logical px, relative to
//   the view's output
//
// And `layer-slide/unlock-options {"options": ["section/name", ...]}`:
// Wayfire's own wayfire/set-config-options locks every option it sets, so
// later edits to wayfire.ini are silently ignored until Wayfire restarts.
// This unlocks them and re-reads the config file.

#include <wayfire/core.hpp>
#include <wayfire/output.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/view.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/option-wrapper.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/plugins/common/shared-core-data.hpp>
#include <wayfire/plugins/animate/animate.hpp>
#include <wayfire/plugins/ipc/ipc-helpers.hpp>
#include <wayfire/plugins/ipc/ipc-method-repository.hpp>
#include <wayfire/config-backend.hpp>
#include <wayfire/config/config-manager.hpp>
#include <wayfire/toplevel-view.hpp>

#include <sstream>

#include "genie.hpp"

// Everything but the two extern "C" entry points has internal linkage: Wayfire
// dlopen()s plugins RTLD_GLOBAL, so a rebuilt copy hot-loaded under a new
// file name would otherwise bind to the first copy's identically named
// symbols and silently keep running the old code.
namespace
{
const std::string EFFECT    = "layer-slide";
const std::string DIR_PROP  = "layer-slide-direction";
const std::string DIST_PROP = "layer-slide-distance";

class slide_animation : public wf::animate::animation_base_t
{
    wayfire_view view;
    wf::animation::simple_animation_t progress;
    float dx = 0, dy = 0;
    bool have_offset = false;
    std::string name;

  public:
    void init(wayfire_view view, wf::animation_description_t dur,
        wf::animate::animation_type type) override
    {
        this->view = view;
        progress   = wf::animation::simple_animation_t(
            wf::create_option<wf::animation_description_t>(dur));
        progress.animate(0, 1);
        if (type & WF_ANIMATE_HIDING_ANIMATION)
        {
            progress.flip();
        }

        compute_offset();

        name = "layer-slide-" + std::to_string(type);
        view->get_transformed_node()->add_transformer(
            std::make_shared<wf::scene::view_2d_transformer_t>(view),
            wf::TRANSFORMER_HIGHLEVEL, name);
    }

    // Offset at progress 0: either a fixed distance, or (0) just far enough
    // that the surface starts fully past that output edge. A layer surface
    // can map before it has a size, so until it does this keeps retrying
    // from step() (otherwise the open animation would only fade).
    void compute_offset()
    {
        auto box = view->get_surface_root_node()->get_bounding_box();
        if ((box.width <= 0) || (box.height <= 0))
        {
            return;
        }

        auto dir  = view->get_property<std::string>(DIR_PROP).value_or("bottom");
        int dist  = view->get_property<int>(DIST_PROP).value_or(0);
        auto out  = view->get_output() ? view->get_output()->get_relative_geometry() : box;
        auto edge = [&] (int to_edge) { return (float)(dist > 0 ? dist : std::max(to_edge, 0)); };
        if (dir == "left")
        {
            dx = -edge(box.x + box.width);
        } else if (dir == "right")
        {
            dx = edge(out.width - box.x);
        } else if (dir == "top")
        {
            dy = -edge(box.y + box.height);
        } else
        {
            dy = edge(out.height - box.y);
        }

        have_offset = true;
    }

    bool step() override
    {
        if (!have_offset)
        {
            compute_offset();
        }

        auto tr = view->get_transformed_node()
            ->get_transformer<wf::scene::view_2d_transformer_t>(name);
        double p = progress;
        tr->alpha = p;
        tr->translation_x = dx * (1 - p);
        tr->translation_y = dy * (1 - p);
        return progress.running();
    }

    void reverse() override
    {
        progress.reverse();
    }

    ~slide_animation()
    {
        view->get_transformed_node()->rem_transformer(name);
    }
};

class wayfire_layer_slide : public wf::plugin_interface_t
{
    wf::option_wrapper_t<std::string> from_left{"layer-slide/from_left"};
    wf::option_wrapper_t<std::string> from_right{"layer-slide/from_right"};
    wf::option_wrapper_t<std::string> from_top{"layer-slide/from_top"};
    wf::option_wrapper_t<std::string> from_bottom{"layer-slide/from_bottom"};
    wf::option_wrapper_t<wf::animation_description_t> duration{"layer-slide/duration"};
    wf::option_wrapper_t<wf::animation_description_t> genie_duration{"layer-slide/genie_duration"};

    wf::shared_data::ref_ptr_t<wf::animate::animate_effects_registry_t> effects;
    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    wf::ipc::method_callback set_minimize_hint = [=] (wf::json_t data)
    {
        auto view     = wf::ipc::json_find_view_or_throw(data);
        auto toplevel = wf::toplevel_cast(view);
        auto box      = wf::ipc::geometry_from_json(data);
        if (!toplevel || !box)
        {
            return wf::ipc::json_error("need a toplevel view-id and x/y/width/height");
        }

        // Output-local is what squeezimize compares against (the view's own
        // geometry space) -- unlike foreign-toplevel's surface-relative hints.
        toplevel->set_minimize_hint(wlr_box{(int)box->x, (int)box->y, (int)box->width, (int)box->height});
        return wf::ipc::json_ok();
    };

    // "app-id" or "app-id:distance" entries, space separated.
    static bool find_rule(const std::string& rules, const std::string& app_id, int& dist)
    {
        std::istringstream ss(rules);
        std::string tok;
        while (ss >> tok)
        {
            auto colon = tok.find(':');
            if (tok.substr(0, colon) != app_id)
            {
                continue;
            }

            dist = 0;
            if (colon != std::string::npos)
            {
                try { dist = std::stoi(tok.substr(colon + 1)); } catch (...) {}
            }

            return true;
        }

        return false;
    }

    wf::signal::connection_t<wf::view_app_id_changed_signal> on_app_id =
        [=] (wf::view_app_id_changed_signal *ev)
    {
        auto view = ev->view;
        if (view->role != wf::VIEW_ROLE_DESKTOP_ENVIRONMENT)
        {
            return;
        }

        const auto app_id = view->get_app_id();
        const std::pair<std::string, std::string> rules[] = {
            {"left", from_left}, {"right", from_right}, {"top", from_top}, {"bottom", from_bottom},
        };
        for (auto& [dir, list] : rules)
        {
            int dist;
            if (find_rule(list, app_id, dist))
            {
                auto dur = wf::option_type::to_string<wf::animation_description_t>(duration);
                view->set_property<std::string>("open-animation-type", EFFECT);
                view->set_property<std::string>("close-animation-type", EFFECT);
                view->set_property<std::string>("open-animation-duration", dur);
                view->set_property<std::string>("close-animation-duration", dur);
                view->set_property<std::string>(DIR_PROP, dir);
                view->set_property<int>(DIST_PROP, dist);
                return;
            }
        }

        // Rules changed since the last map: drop stale tags.
        if (view->has_property(DIR_PROP))
        {
            for (auto p : {"open-animation-type", "close-animation-type",
                "open-animation-duration", "close-animation-duration"})
            {
                view->erase_property(p);
            }

            view->erase_property(DIR_PROP);
            view->erase_property(DIST_PROP);
        }
    };

    wf::ipc::method_callback unlock_options = [=] (wf::json_t data)
    {
        if (!data.has_member("options") || !data["options"].is_array())
        {
            return wf::ipc::json_error("need an \"options\" array");
        }

        auto& core = wf::get_core();
        for (size_t i = 0; i < data["options"].size(); i++)
        {
            // Locks are reference-counted: one per set-config-options call.
            if (auto opt = core.config->get_option(data["options"][i].as_string()))
            {
                for (int n = 0; n < 1000 && opt->is_locked(); n++)
                {
                    opt->set_locked(false);
                }
            }
        }

        core.config_backend->reload_config(*core.config);
        wf::reload_config_signal ev;
        core.emit(&ev);
        return wf::ipc::json_ok();
    };

  public:
    void init() override
    {
        effects->register_effect(EFFECT, wf::animate::effect_description_t{
            .generator = [] { return std::make_unique<slide_animation>(); },
            .default_duration = [=] { return std::optional{duration.value()}; },
        });
        // Minimize effect: use with `minimize_animation = genie` in [animate].
        if (wf::get_core().is_gles2())
        {
            effects->register_effect("genie", wf::animate::effect_description_t{
                .generator = [] { return std::make_unique<genie::genie_animation>(); },
                .default_duration = [=] { return std::optional{genie_duration.value()}; },
            });
        }

        wf::get_core().connect(&on_app_id);
        ipc_repo->register_method("layer-slide/set-minimize-hint", set_minimize_hint);
        ipc_repo->register_method("layer-slide/unlock-options", unlock_options);
    }

    void fini() override
    {
        on_app_id.disconnect();
        ipc_repo->unregister_method("layer-slide/set-minimize-hint");
        ipc_repo->unregister_method("layer-slide/unlock-options");
        effects->unregister_effect(EFFECT);
        effects->unregister_effect("genie");
    }
};
}

DECLARE_WAYFIRE_PLUGIN(wayfire_layer_slide);
