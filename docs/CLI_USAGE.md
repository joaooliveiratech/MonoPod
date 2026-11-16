# MonoPod Command Line Interface and Automation

MonoPod installs command-line shortcuts into `~/.local/bin` during `make install` to facilitate scriptable iPod management, diagnostic workflows, and automated library synchronization.

---

## 1. Installation

Build and install MonoPod to `/Applications/MonoPod.app` and register CLI shortcuts:

```bash
cd MonoPod
make install
```

Ensure `~/.local/bin` is in your shell `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

---

## 2. CLI Commands

### `monopod`

Launches the primary graphical application or passes options:

```bash
# Launch the macOS application
monopod

# Inspect device diagnostics
monopod --status

# Inspect hardware database
monopod --hardware-list
```

### `monopod-sync`

Triggers immediate synchronization of all mounted iPod devices:

```bash
monopod-sync
```

This command runs the library synchronization pass, computes missing RGB565 artwork thumbnails in `ArtworkDB`, and regenerates the `Hash58` cryptographic signature.

---

## 3. Makefile Targets

The included `Makefile` provides standardized targets for development, packaging, and clean deployment:

```bash
# Compile debug build
make build

# Run all 103 unit and integration tests
make test

# Generate Dark & Light twin app icons and .icns assets
make icon

# Compile release build, bundle into MonoPod.app, and sign with entitlements
make bundle

# Clean previous installations, install to /Applications, update LaunchServices
make install

# Clean build artifacts and temporary files
make clean
```
