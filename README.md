# OmniVoice Mac

Native macOS application for [OmniVoice](https://github.com/k2-fsa/OmniVoice) — zero-shot multilingual text-to-speech supporting 646 languages.

## Features

- **Voice Cloning** — clone any voice from a short audio sample
- **Voice Design** — describe a voice with attributes (gender, age, pitch, accent, style)
- **Auto Voice** — model automatically selects a voice
- Non-verbal tags: `[laughter]`, `[sigh]`, `[surprise-ah]`, etc.
- Inline audio player with export to WAV
- Generation history with persistence
- Voice profile presets (save/load)
- Full control over generation parameters (diffusion steps, guidance scale, speed, temperatures)

## Requirements

- macOS 14.0+
- Python 3.10+ (Homebrew recommended)
- ~2 GB disk space for the model (auto-downloaded on first run)

## Setup

### 1. Install Python backend

```bash
bash backend/setup.sh
```

This creates a virtual environment and installs OmniVoice + FastAPI.

### 2. Build the app

```bash
# Generate Xcode project (requires xcodegen)
xcodegen generate

# Build Release (Debug is broken in Xcode 16+)
xcodebuild -project OmniVoiceMac.xcodeproj -scheme OmniVoiceMac -configuration Release build
```

### 3. Run

```bash
open ~/Library/Developer/Xcode/DerivedData/OmniVoiceMac-*/Build/Products/Release/OmniVoice.app
```

The app automatically starts the Python backend server and loads the model on launch.

## Architecture

```
OmniVoiceMac/
├── OmniVoiceMac/          # SwiftUI frontend
│   ├── Models/            # AppState, data models
│   ├── Services/          # ProcessManager, BackendService, AudioManager
│   └── Views/             # All UI views
├── backend/               # Python FastAPI server
│   ├── server.py          # API endpoints
│   ├── setup.sh           # Auto-setup script
│   └── test_server.py     # Backend tests
├── Tests/                 # Swift unit tests
├── Package.swift          # SPM package
└── project.yml            # xcodegen config
```

## API Endpoints

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/health` | GET | Server status, model loaded state |
| `/generate/auto` | POST | Auto voice generation |
| `/generate/design` | POST | Voice design generation |
| `/generate/clone` | POST | Voice cloning (multipart) |

## Known Issues

- MPS (Apple Silicon GPU) produces corrupted audio — using CPU fallback ([k2-fsa/OmniVoice#31](https://github.com/k2-fsa/OmniVoice/issues/31))
- Generation takes ~17s on CPU with 16 steps, ~42s with 32 steps
- Xcode 16+ Debug builds use blank executor — must use Release configuration

## License

Apache 2.0 (same as OmniVoice)
