// Focus fade shared in spirit with pixdecor-patch (which has its own copy):
// a 0 (unfocused) .. 1 (focused) value that eases over
// [round-corners] fade_duration whenever the view's activated state changes,
// redrawing the view every frame while it runs.
#pragma once

#include <algorithm>
#include <functional>
#include <wayfire/core.hpp>
#include <wayfire/output.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/config/config-manager.hpp>
#include <wayfire/config/option-wrapper.hpp>

namespace
{
inline std::shared_ptr<wf::config::option_t<wf::animation_description_t>> fade_duration_option()
{
    auto opt = wf::get_core().config->get_option<wf::animation_description_t>("round-corners/fade_duration");
    if (!opt)
    {
        opt = wf::create_option<wf::animation_description_t>(
            wf::animation_description_t{150, wf::animation::smoothing::linear, "linear"});
    }

    return opt;
}

struct focus_fade_t
{
    wf::animation::simple_animation_t anim{fade_duration_option()};
    std::function<void()> damage;

    focus_fade_t(bool active, std::function<void()> damage) : damage(std::move(damage))
    {
        anim.set(active ? 1 : 0, active ? 1 : 0);
    }

    // Starts the fade towards @active on @output (where the view is shown).
    void start(bool active, wf::output_t *output)
    {
        anim.animate(active ? 1 : 0);
        if (output && (hooked != output))
        {
            unhook();
            hooked = output;
            output->render->add_effect(&pre_hook, wf::OUTPUT_EFFECT_PRE);
        }

        damage();
    }

    double value() const
    {
        return std::clamp((double)anim, 0.0, 1.0);
    }

    ~focus_fade_t()
    {
        unhook();
    }

  private:
    wf::output_t *hooked = nullptr;
    wf::effect_hook_t pre_hook = [=] ()
    {
        damage();
        if (!anim.running())
        {
            unhook();
        }
    };

    void unhook()
    {
        if (hooked)
        {
            hooked->render->rem_effect(&pre_hook);
            hooked = nullptr;
        }
    }
};
}
