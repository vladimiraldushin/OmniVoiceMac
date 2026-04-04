<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0+-blue?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.9-orange?logo=swift&logoColor=white" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/Python-3.10+-3776AB?logo=python&logoColor=white" alt="Python 3.10+">
  <img src="https://img.shields.io/badge/OmniVoice-646_languages-green" alt="646 languages">
  <img src="https://img.shields.io/badge/License-Apache_2.0-red" alt="Apache 2.0">
</p>

# OmniVoice Mac

**Native macOS-приложение для генерации речи** на базе [OmniVoice](https://github.com/k2-fsa/OmniVoice) — zero-shot мультиязычной TTS-модели с поддержкой **646 языков**.

> *[English version below](#english)*

---

## Возможности

| Режим | Описание |
|-------|----------|
| **Voice Cloning** | Клонирование голоса по короткому аудио-образцу |
| **Voice Design** | Описание голоса атрибутами: пол, возраст, тембр, акцент, стиль |
| **Auto Voice** | Модель сама выбирает подходящий голос |

**Дополнительно:**
- Невербальные теги: `[laughter]`, `[sigh]`, `[surprise-ah]` и др.
- Встроенный аудиоплеер с экспортом в WAV
- История генераций с сохранением на диск
- Профили голосов (сохранение/загрузка пресетов)
- Полный контроль параметров генерации (шаги диффузии, guidance scale, скорость, температуры)

## Требования

| Требование | Минимум |
|-----------|---------|
| macOS | 14.0 (Sonoma) |
| Python | 3.10+ (рекомендуется Homebrew) |
| Диск | ~2 ГБ для модели (скачается автоматически) |
| xcodegen | для генерации Xcode-проекта |

## Установка и запуск

### 1. Установка Python-бэкенда

```bash
bash backend/setup.sh
```

Скрипт создаёт виртуальное окружение и устанавливает OmniVoice + FastAPI.

### 2. Сборка приложения

```bash
# Генерация Xcode-проекта
xcodegen generate

# Сборка (только Release — Debug сломан в Xcode 16+)
xcodebuild -project OmniVoiceMac.xcodeproj -scheme OmniVoiceMac -configuration Release build
```

### 3. Запуск

```bash
open ~/Library/Developer/Xcode/DerivedData/OmniVoiceMac-*/Build/Products/Release/OmniVoice.app
```

Приложение автоматически запускает Python-сервер и загружает модель при старте.

## Архитектура

```
OmniVoiceMac/
├── OmniVoiceMac/              # SwiftUI-фронтенд
│   ├── Models/                # Состояние приложения, модели данных
│   ├── Services/              # ProcessManager, BackendService, AudioManager
│   └── Views/                 # Все UI-экраны
├── backend/                   # Python FastAPI-сервер
│   ├── server.py              # API-эндпоинты
│   ├── setup.sh               # Скрипт автоустановки
│   └── test_server.py         # Тесты бэкенда
├── Tests/                     # Swift unit-тесты
├── Package.swift              # SPM-пакет
└── project.yml                # Конфигурация xcodegen
```

### Взаимодействие компонентов

```
┌─────────────────────┐     HTTP/REST      ┌──────────────────────┐
│   SwiftUI App       │ ◄──────────────── │   FastAPI Server      │
│   (macOS 14+)       │   localhost:8765   │   (Python + PyTorch)  │
│                     │   Bearer Token     │                      │
│  - Auto Voice       │ ──────────────► │  - OmniVoice Model   │
│  - Voice Design     │                    │  - 24kHz, float16    │
│  - Voice Cloning    │   WAV audio back   │  - CPU inference     │
│  - Audio Player     │ ◄──────────────── │                      │
└─────────────────────┘                    └──────────────────────┘
```

## API

| Эндпоинт | Метод | Описание |
|----------|-------|----------|
| `/health` | GET | Статус сервера, загружена ли модель |
| `/generate/auto` | POST | Генерация с автоматическим голосом |
| `/generate/design` | POST | Генерация с описанием голоса |
| `/generate/clone` | POST | Клонирование голоса (multipart) |

## Известные ограничения

| Проблема | Статус | Workaround |
|----------|--------|------------|
| MPS (Apple Silicon GPU) даёт corrupted аудио | Баг в OmniVoice ([#31](https://github.com/k2-fsa/OmniVoice/issues/31)) | Используем CPU |
| Генерация ~17с (16 шагов) / ~42с (32 шага) | Ограничение CPU | Уменьшить `num_step` |
| Xcode 16+ Debug build не работает | Баг blank executor | Только Release-сборка |

## Тесты

```bash
# Swift unit-тесты (17 тестов)
swift test

# Python-тесты бэкенда
cd backend && pytest test_server.py -v
```

## Лицензия

Apache 2.0 (аналогично OmniVoice)

---

<a name="english"></a>

## English

Native macOS application for [OmniVoice](https://github.com/k2-fsa/OmniVoice) — zero-shot multilingual text-to-speech supporting 646 languages.

**Features:** Voice Cloning, Voice Design, Auto Voice, non-verbal tags, audio player, generation history, voice profiles.

**Quick start:**
```bash
bash backend/setup.sh
xcodegen generate
xcodebuild -project OmniVoiceMac.xcodeproj -scheme OmniVoiceMac -configuration Release build
open ~/Library/Developer/Xcode/DerivedData/OmniVoiceMac-*/Build/Products/Release/OmniVoice.app
```

**Known issues:** MPS produces corrupted audio (CPU fallback used), generation takes ~17s on CPU with 16 steps.

See the Russian section above for full documentation.
