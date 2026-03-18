# mac-mouse

Reverse mouse wheel scroll direction on macOS while keeping trackpad scrolling unchanged.

macOS applies the "Natural scrolling" setting to both mouse and trackpad. This tool intercepts mouse wheel events and reverses the scroll direction, so your mouse scrolls like Windows while your trackpad stays natural.

## Requirements

- macOS 15+
- [Zig](https://ziglang.org/) 0.15+
- Accessibility permission

## Build

```bash
zig build -Doptimize=ReleaseSmall
```

Binary is at `zig-out/bin/mac-mouse`.

## Install

```bash
zig build -Doptimize=ReleaseSmall --prefix ~/.local
```

## Usage

```bash
mac-mouse
```

On first run, macOS will prompt for Accessibility permission. Grant it in **System Settings > Privacy & Security > Accessibility**.

Press `Ctrl+C` to stop.

## Configuration

Create a `config.toml` in one of these locations (checked in order, first found wins):

1. `./config.toml`
2. `$KPK_CONFIG_DIR/mac-mouse/config.toml`
3. `~/.config/mac-mouse/config.toml`

```toml
# Reverse mouse wheel scroll direction (default: true)
reverse_mouse_scroll = true
```

If no config file is found, scroll reversal is enabled by default.
