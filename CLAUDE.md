# OmniVoice Mac — Project Rules

## Architecture
- **SwiftUI** native macOS app (min macOS 14.0) + **Python FastAPI** backend server
- Backend runs OmniVoice TTS model (k2-fsa/OmniVoice) locally
- Communication via HTTP REST on localhost:8765 with Bearer token auth

## Build
- Use **xcodegen** to regenerate .xcodeproj from `project.yml`: `xcodegen generate`
- **Release build only** — Debug builds broken in Xcode 16+ (blank executor bug)
- Build: `xcodebuild -project OmniVoiceMac.xcodeproj -scheme OmniVoiceMac -configuration Release build`
- Swift tests: `swift test`
- Python tests: `cd backend && pytest test_server.py -v`

## Key Decisions
- **CPU-only inference** — MPS (Apple Silicon GPU) produces corrupted audio (see k2-fsa/OmniVoice#31)
- **float16 dtype** — required by OmniVoice on all devices
- **No CORS** — removed for security; Swift URLSession doesn't need it
- **Auth token** — generated per session, passed via OMNIVOICE_TOKEN env var
- **No app sandboxing** — Process API needed for Python subprocess

## Documentation Rules
- All changes must be documented in the Notion Changelog subpage
- Follow the changelog format: date, status, what was done, files, commit/PR link
- Update Notion project tracker status when project state changes
- README.md must stay in sync with actual setup instructions

## Code Style
- Swift: @MainActor on all ObservableObject classes
- Python: sync `def` handlers (not `async def`) for generation endpoints — lets FastAPI auto-offload to thread pool
- model.generate() returns list[Tensor] — always index [0]

## Git: .git вне синка Яндекс.Диска (с 11.07.2026)

Яндекс.Диск повреждал `.git` (терял объекты, плодил конфликтные копии ref'ов), поэтому git-dir вынесен из синка: он лежит в `~/.git-store/OmniVoiceMac.git`, а `.git` в корне проекта — однострочный файл-указатель `gitdir: ../../../.git-store/OmniVoiceMac.git`. НЕ заменять этот файл папкой и НЕ переписывать путь на абсолютный (относительный путь одинаков на всех машинах с папкой в `~/Yandex.Disk.localized/`).

Настройка git на новой машине (файлы проекта уже приходят через Диск вместе с указателем):

```bash
git clone --no-checkout --separate-git-dir="$HOME/.git-store/OmniVoiceMac.git" \
  https://github.com/vladimiraldushin/OmniVoiceMac.git "${TMPDIR:-/tmp}/tmp-clone"
rm -rf "${TMPDIR:-/tmp}/tmp-clone"   # временный worktree не нужен — файлы уже в папке
cd "$HOME/Yandex.Disk.localized/VoicesInMyHead/OmniVoiceMac"
git config core.worktree "$PWD"
git reset   # заполнить индекс из HEAD; git status должен стать чистым
```
