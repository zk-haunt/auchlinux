#!/usr/bin/env sh

# Qt: Wayland first, its theme from qt6ct (with Kvantum)
QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland;xcb}"                               # Qt: Use wayland if available, fall back to x11 if not.
QT_AUTO_SCREEN_SCALE_FACTOR="${QT_AUTO_SCREEN_SCALE_FACTOR:-1}"                 # Enables automatic scaling, based on the monitor’s pixel density
QT_WAYLAND_DISABLE_WINDOWDECORATION="${QT_WAYLAND_DISABLE_WINDOWDECORATION:-1}" # Disables window decorations on Qt applications
QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-qt6ct}"                           # Tells Qt based applications to pick your theme from qt5ct, use with Kvantum.

# Wayland for Firefox and Electron
MOZ_ENABLE_WAYLAND="${MOZ_ENABLE_WAYLAND:-1}"                        # Enable Wayland for Firefox
GDK_SCALE="${GDK_SCALE:-1}"                                          # Set GDK scale to 1, for Xwayland on HiDPI displays
ELECTRON_OZONE_PLATFORM_HINT="${ELECTRON_OZONE_PLATFORM_HINT:-auto}" # Set Electron Ozone Platform Hint to auto, for Electron apps on Wayland

# Hyprland's own
HYPRLAND_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
HYPRLAND_NO_SD_NOTIFY=1 # If systemd, disables the sd_notify calls.
HYPRLAND_NO_SD_VARS=1   # Disables management of variables in systemd and dbus activation environments.

export ELECTRON_OZONE_PLATFORM_HINT GDK_SCALE MOZ_ENABLE_WAYLAND QT_QPA_PLATFORMTHEME \
    QT_WAYLAND_DISABLE_WINDOWDECORATION QT_QPA_PLATFORM QT_AUTO_SCREEN_SCALE_FACTOR \
    HYPRLAND_NO_SD_NOTIFY HYPRLAND_NO_SD_VARS HYPRLAND_CONFIG

# If a toolkit misbehaves, set its backend in another env-hyprland.d/*.sh:
# GDK_BACKEND=wayland,x11,*  SDL_VIDEODRIVER=wayland  CLUTTER_BACKEND=wayland
