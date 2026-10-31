#!/usr/bin/env bash
# Packages needed by ~/.config/niri (darkshell) and
# ~/.config/quickshell (darkshell/niri).
# Every package name verified with `paru -Ss`.
set -euo pipefail

paru -S --needed \
  niri quickshell qml-niri xwayland-satellite \
  awww shikane swayidle cliphist wl-clipboard brightnessctl \
  power-profiles-daemon networkmanager \
  wireplumber pipewire pipewire-audio pipewire-pulse \
  bluez bluez-utils upower \
  qt6-5compat qt6-imageformats qt6-declarative qt6-svg \
  ghostty kitty \
  fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool python-dbus python-gobject \
  gnome-keyring libsecret \
  matugen imagemagick libnotify glib2 xdg-utils \
  ttf-jetbrains-mono ttf-material-symbols-variable nerd-fonts-inter

sudo systemctl enable --now power-profiles-daemon bluetooth NetworkManager
