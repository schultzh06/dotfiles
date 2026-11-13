// swipe-gestures: touchpad swipe actions Wayfire has no built-in way to bind.
// Wayfire's "swipe left 3" activator syntax only fires for touchscreen
// gestures, so this listens for the raw pointer swipe events itself (like
// vswipe does):
//
// - `fingers` (3), horizontal: rotates the cube plugin between workspaces.
//   Drives it through its cube_control_signal -- the same private signal the
//   idle plugin's cube screensaver uses. While the fingers are down the cube's
//   angle follows them; on release it eases to the nearest face (or the next
//   one, past the threshold or on a flick), then sends last_frame, at which
//   point the cube switches to whichever workspace that face is.
// - `fingers`, vertical: calls `up_method` / `down_method` over Wayfire's IPC
//   method repository (expo/toggle, scale/toggle), once per swipe.
// - `volume_fingers` (4), vertical: runs `volume_up` / `volume_down` once
//   per `volume_step_distance` of travel.
// - `volume_fingers`, horizontal: runs `media_next` (right) / `media_prev`
//   (left) once per swipe. vswipe must not use that finger count horizontally
//   (vswipe/enable_horizontal = false).

#include <wayfire/core.hpp>
#include <wayfire/output.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/per-output-plugin.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/workspace-set.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/option-wrapper.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/nonstd/wlroots-full.hpp>
#include <wayfire/plugins/common/shared-core-data.hpp>
#include <wayfire/plugins/ipc/ipc-method-repository.hpp>

#include <cmath>

// Must match plugins/cube/cube-control-signal.hpp (not installed with the
// headers) and stay outside the anonymous namespace below: signals are matched
// by type name, so the cube only sees it under exactly this name.
struct cube_control_signal
{
    double angle; // cube rotation in radians
    double zoom; // 1.0 means 100%; increase value to zoom
    double ease; // for cube deformation; range 0.0-1.0
    bool last_frame; // ends cube animation if true
    bool carried_out; // false if cube is disabled
};

// Internal linkage for everything else, as in layer-slide: Wayfire dlopen()s
// plugins RTLD_GLOBAL, so a rebuild hot-loaded under a new file name would
// otherwise bind to the first copy's identically named symbols.
namespace
{
// Swipe travel before deciding horizontal vs vertical.
constexpr double DIRECTION_LOCK = 10.0;

class swipe_gestures : public wf::per_output_plugin_instance_t
{
    wf::option_wrapper_t<int> fingers{"swipe-gestures/fingers"};
    wf::option_wrapper_t<double> distance{"swipe-gestures/distance"};
    wf::option_wrapper_t<double> threshold{"swipe-gestures/threshold"};
    wf::option_wrapper_t<double> flick_speed{"swipe-gestures/flick_speed"};
    wf::option_wrapper_t<wf::animation_description_t> duration{"swipe-gestures/duration"};
    wf::option_wrapper_t<std::string> up_method{"swipe-gestures/up_method"};
    wf::option_wrapper_t<std::string> down_method{"swipe-gestures/down_method"};
    wf::option_wrapper_t<double> trigger_distance{"swipe-gestures/trigger_distance"};
    wf::option_wrapper_t<int> volume_fingers{"swipe-gestures/volume_fingers"};
    wf::option_wrapper_t<double> volume_step_distance{"swipe-gestures/volume_step_distance"};
    wf::option_wrapper_t<std::string> volume_up{"swipe-gestures/volume_up"};
    wf::option_wrapper_t<std::string> volume_down{"swipe-gestures/volume_down"};
    wf::option_wrapper_t<std::string> media_next{"swipe-gestures/media_next"};
    wf::option_wrapper_t<std::string> media_prev{"swipe-gestures/media_prev"};

    enum class state_t { IDLE, DECIDING, ROTATING, SNAPPING, VERTICAL, VOLUME, MEDIA };
    state_t state = state_t::IDLE;
    bool volume_swipe = false; // this swipe uses volume_fingers

    double side_angle = 0;  // one face, in radians
    double sum_dx = 0, sum_dy = 0;
    double last_dx = 0;
    double angle = 0;
    wf::animation::simple_animation_t snap{duration};

    bool method_called = false; // VERTICAL/MEDIA: action already fired
    int volume_steps   = 0;     // VOLUME: net steps run so far (+ = up)

    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc;

    template<class wlr_event> using event = wf::input_event_signal<wlr_event>;

  public:
    void init() override
    {
        wf::get_core().connect(&on_swipe_begin);
        wf::get_core().connect(&on_swipe_update);
        wf::get_core().connect(&on_swipe_end);
    }

    void fini() override
    {
        if ((state == state_t::ROTATING) || (state == state_t::SNAPPING))
        {
            finish(std::round(angle / side_angle) * side_angle);
        }
    }

  private:
    // Returns false when the cube didn't take it (not loaded, or it couldn't
    // activate because another plugin holds the output).
    bool send(double a, bool last_frame)
    {
        cube_control_signal data;
        data.angle = a;
        data.zoom  = 1.0;
        data.ease  = 0.0;
        data.last_frame  = last_frame;
        data.carried_out = false;
        output->emit(&data);
        return data.carried_out && (last_frame || output->is_plugin_active("cube"));
    }

    void finish(double target)
    {
        output->render->rem_effect(&frame);
        send(target, false);
        send(target, true);
        state = state_t::IDLE;
    }

    void call_method(const std::string& method)
    {
        if (method.empty())
        {
            return;
        }

        wf::json_t data;
        data["output_id"] = (int64_t)output->get_id();
        auto result = ipc->call_method(method, std::move(data));
        if (result.has_member("error"))
        {
            LOGE("swipe-gestures: ", method, ": ", result["error"].as_string());
        }
    }

    void start_rotating()
    {
        int faces = output->wset()->get_workspace_grid_size().width;
        // Leave a cube the user is already dragging with the mouse alone.
        if ((faces < 2) || output->is_plugin_active("cube"))
        {
            state = state_t::IDLE;
            return;
        }

        side_angle = 2 * M_PI / faces;
        state = state_t::ROTATING;
        update_angle();
        if (!send(angle, false))
        {
            state = state_t::IDLE;
            return;
        }

        output->render->add_effect(&frame, wf::OUTPUT_EFFECT_PRE);
    }

    void update_angle()
    {
        // Swiping left turns towards the workspace on the left: the cube
        // treats positive rotation as moving left (see its move_vp()).
        angle = -sum_dx / (double)distance * side_angle;
    }

    wf::signal::connection_t<event<wlr_pointer_swipe_begin_event>> on_swipe_begin =
        [=] (event<wlr_pointer_swipe_begin_event> *ev)
    {
        int n = ev->event->fingers;
        if ((state != state_t::IDLE) || ((n != fingers) && (n != volume_fingers)))
        {
            return;
        }

        // Swipes are global, plugin instances per output: only the output
        // under the cursor handles it.
        if (!(output->get_relative_geometry() & output->get_cursor_position()))
        {
            return;
        }

        volume_swipe = (n == volume_fingers);
        sum_dx = sum_dy = last_dx = 0;
        angle  = 0;
        method_called = false;
        volume_steps  = 0;
        state = state_t::DECIDING;
    };

    wf::signal::connection_t<event<wlr_pointer_swipe_update_event>> on_swipe_update =
        [=] (event<wlr_pointer_swipe_update_event> *ev)
    {
        if ((state == state_t::IDLE) || (state == state_t::SNAPPING))
        {
            return;
        }

        sum_dx += ev->event->dx;
        sum_dy += ev->event->dy;
        last_dx = ev->event->dx;

        switch (state)
        {
          case state_t::DECIDING:
            if (std::max(std::abs(sum_dx), std::abs(sum_dy)) < DIRECTION_LOCK)
            {
                return;
            }

            if (std::abs(sum_dy) > std::abs(sum_dx))
            {
                state = volume_swipe ? state_t::VOLUME : state_t::VERTICAL;
            } else if (volume_swipe)
            {
                state = state_t::MEDIA;
            } else
            {
                start_rotating();
            }

            return;

          case state_t::ROTATING:
            update_angle();
            output->render->schedule_redraw();
            return;

          case state_t::VERTICAL:
            // Swiping up is negative dy.
            if (!method_called && (std::abs(sum_dy) >= trigger_distance))
            {
                method_called = true;
                call_method(sum_dy < 0 ? up_method : down_method);
            }

            return;

          case state_t::MEDIA:
            if (!method_called && (std::abs(sum_dx) >= trigger_distance))
            {
                method_called = true;
                std::string cmd = sum_dx > 0 ? media_next : media_prev;
                if (!cmd.empty())
                {
                    wf::get_core().run(cmd);
                }
            }

            return;

          case state_t::VOLUME:
          {
            int target = std::trunc(-sum_dy / (double)volume_step_distance);
            for (; volume_steps < target; volume_steps++)
            {
                wf::get_core().run(volume_up);
            }

            for (; volume_steps > target; volume_steps--)
            {
                wf::get_core().run(volume_down);
            }

            return;
          }

          default:
            return;
        }
    };

    wf::signal::connection_t<event<wlr_pointer_swipe_end_event>> on_swipe_end =
        [=] (event<wlr_pointer_swipe_end_event> *ev)
    {
        if (state != state_t::ROTATING)
        {
            if (state != state_t::SNAPPING)
            {
                state = state_t::IDLE;
            }

            return;
        }

        // Whole faces already turned, plus one more past the threshold or on
        // a flick in the same direction; a cancelled swipe snaps back.
        double faces  = angle / side_angle;
        double whole  = std::trunc(faces);
        double dir    = (faces > 0) - (faces < 0);
        bool flick    = std::abs(last_dx) >= (double)flick_speed && (-last_dx * dir) > 0;
        bool past     = std::abs(faces - whole) > (double)threshold;
        double target = ev->event->cancelled ? 0 : (whole + ((past || flick) ? dir : 0));

        state = state_t::SNAPPING;
        snap.animate(angle, target * side_angle);
        output->render->schedule_redraw();
    };

    // Re-sends the angle every frame, not only on swipe updates: once the
    // cube's in_exit flag is set (any keyboard rotation leaves it set), its
    // own pre-hook deactivates it -- switching workspace mid-swipe -- as soon
    // as its short internal transition finishes, e.g. while the fingers pause.
    // Each send restarts that transition.
    wf::effect_hook_t frame = [=] ()
    {
        if (state == state_t::SNAPPING)
        {
            if (!snap.running())
            {
                finish(snap.end);
                return;
            }

            angle = snap;
        }

        send(angle, false);
        output->render->schedule_redraw();
    };
};
}

DECLARE_WAYFIRE_PLUGIN(wf::per_output_plugin_t<swipe_gestures>);
