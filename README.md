# St (Suckless Terminal)

## Dependencies

```
# Void
xbps-install libXft-devel libX11-devel harfbuzz-devel libXext-devel libXrender-devel libXinerama-devel gd-devel

# Debian (and ubuntu probably)
apt install build-essential libxft-dev libharfbuzz-dev libgd-dev

# Nix
nix develop github:siduck/st

# Arch
pacman -S gd

# Fedora (or Red-Hat based)
dnf install gd-devel libXft-devel

# SUSE (or openSUSE)
zypper in -t pattern devel_basis
zypper in gd-devel libXft-devel harfbuzz-devel

# Install font-symbola and libXft-bgra
```

## Install

```
git clone https://github.com/siduck/st.git
cd st
(change the compiler if you cant use c99 to compile: sed -i 's/^#\ CC\ =\ c99/CC=gcc/' config.mk)
sudo make install
xrdb merge pathToXresourcesFile
```

(note : put the xrdb merge command in your wm's autostart or similar)

### Using Nix flakes

Add `st.url = "github:siduck/st";` to your inputs and install `inputs.st.packages."${system}".st-snazzy` package

### Declarative configuration (multi-fork: vanilla / snazzy / luke)

This fork ships three peer st packages, all schema-driven:

- **`pkgs.st`** — vanilla suckless st 0.9.3
- **`pkgs.st-snazzy`** — siduck/st (this repo)
- **`pkgs.st-luke`** — `LukeSmithxyz/st` (master-tracking, rev-pinned)

Each is exposed through the same overlay (`overlays.default`), each has its
own NixOS / home-manager module (`programs.st`, `programs.st-snazzy`,
`programs.st-luke`), and each carries a fork-tuned schema (the option
surface differs per fork — vanilla has `scroll` and `allowwindowops`,
snazzy has `su_timeout` and `ximspot_update_interval`, luke has
`alphaOffset` and `alphaUnfocus`). Every option carries the corresponding
suckless comment as its description.

```nix
# NixOS / home-manager
programs.st-snazzy = {
  enable = true;
  config = {
    font = "JetBrains Mono:pixelsize=14:antialias=true:autohint=true";
    borderpx = 6;
    alpha = 0.92;
    colors = {
      background = "#1d1f21";
      foreground = "#c5c8c6";
      ansi = { black = "#1d1f21"; red = "#cc6666"; /* ... */ };
    };
  };
};

# Plain nixpkgs (no module needed)
pkgs.st.override { config = { font = "Iosevka:pixelsize=14"; }; }
pkgs.st-luke.override { config = { alphaOffset = -0.1; }; }
```

**`extraConfig`** — the typed surface covers ~30-40 scalars per fork plus
the 260-entry color palette. The shortcut/key arrays (`shortcuts[]`,
`key[]`, `mshortcuts[]`, `mkeys[]`, `selmasks[]`) ship as a raw C string
in `config.extraConfig` because they reference X11 keysym macros and
function pointers to symbols defined in `st.c`/`x.c` — typing them would
couple the schema to one fork's symbol table. The default `extraConfig`
reproduces each fork's stock arrays verbatim so omitting the option
preserves upstream keybindings.

**Internals** — `nix/lib.nix` is the public boundary (`mkConfig`, `loadFork`,
`mkOptions`, `pickValues`). `nix/_schema-specs.nix` holds the shared spec
library; each fork picks specs by name in `nix/_schema-<fork>.nix`. The
generator (`nix/_mkConfigDefH.nix`) is fork-agnostic — a future
`nix-suckless` repo can lift it to wrap dwm, dmenu, surf, slstatus, etc.

**Tests** — `flake.checks.${system}.terminal-{vanilla,snazzy,luke}` are
VM-based render tests that boot an X11 NixOS VM, install the fork's
package, print a 256-color ANSI background, screendump, and verify the
exact RGB lands on actual pixels via imagemagick. `nix flake check` runs
all three. Each takes ~90s.

## Fonts

- Install JetbrainsMono Mono Nerd Font or any nerd font from [here](https://www.nerdfonts.com/font-downloads)

## Patches:

- Ligatures
- sixel (check sixel branch)
- scrollback
- Clipboard
- Alpha(Transparency)
- Boxdraw
- patch_column ( doesnt cut text while resizing)
- font2
- right click paste
- st desktop entry
- newterm
- anygeometry
- xresources
- sync patch ( Better draw timing to reduce flicker/tearing and improve animation smoothness )
- live reload ( change colors/fonts on the fly )
- st-swapmouse

## Xresources live-reload

```
# make an alias for this command

alias rel="xrdb merge pathToXresourcesFile && kill -USR1 $(pidof st)"
```

## Default Keybindings

<pre>
ctrl + shift + c        Copy
ctrl + shift + v        Paste
right click on the terminal ( will paste the copied thing )

(Zoom)
alt  + comma            Zoom in
alt  + .                Zoom out
alt  + g                Reset Zoom

(Transparency)
alt  + s                Increase Transparency
alt  + a                Decrease Transparency
alt  + m                Reset Transparency

alt + k                 scroll up
alt + j                 scroll down

mod + shift + enter    open a new terminal with same cwd ( current working directory )
</pre>

you can change all of these in config.h (or via `config.extraConfig` under the Nix modules)

## Themes/Fonts used

- ls-icons: https://github.com/Yash-Handa/logo-ls
- Xresources: onedark (just `xrdb merge xresourcesfile`, do this everytime you make any change to xresources file) from this repo itself.
- Font: JetbrainsMono Nerd Font + material design icon fonts

# Credits

- [live-reload](https://github.com/nimaipatel/st)
- [patch_column](https://github.com/nimaipatel/st/blob/all/patches/7672445bab01cb4e861651dc540566ac22e25812.diff)