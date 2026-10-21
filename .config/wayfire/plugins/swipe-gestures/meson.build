project('swipe-gestures', 'cpp', version: '0.1', default_options: ['cpp_std=c++17'])
wayfire = dependency('wayfire')
add_project_arguments(['-DWLR_USE_UNSTABLE', '-DWAYFIRE_PLUGIN'], language: 'cpp')
shared_module('swipe-gestures', 'swipe-gestures.cpp', dependencies: wayfire)
