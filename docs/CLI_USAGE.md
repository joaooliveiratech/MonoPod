# MonoPod Command Line Interface and Automation

MonoPod installs command-line shortcuts into `~/.local/bin` during `make install` so the app can be started from the terminal.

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

Launches the installed application from the terminal. It takes no options; synchronization, diagnostics and maintenance run from the app window.

```bash
monopod
```

`MonoPod` is an equivalent shortcut to the same executable.

---

## 3. Makefile Targets

The included `Makefile` provides standardized targets for development, packaging, and clean deployment:

```bash
# Compile release build
make build

# Run all 166 unit and integration tests
make test

# Capture the demo video, GIF and screenshots (requires ffmpeg and uv)
make tour

# Generate Dark & Light twin app icons and .icns assets
make icon

# Compile release build, bundle into MonoPod.app, and sign with entitlements
make app

# Clean previous installations, install to /Applications, update LaunchServices
make install

# Clean build artifacts and temporary files
make clean
```
