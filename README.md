# Slappy — Free Slap Mac App for Apple Silicon

> Slap your MacBook. It screams back.

**Slappy** is a free, open-source macOS app that detects physical slaps on your MacBook using the built-in accelerometer and plays sound reactions. If you've been looking for a **free SlapMyMac alternative**, this is it — no cost, no subscription, fully hackable.

**Keywords:** slap my mac, slap mac app, slapmymac free, slap macbook sounds, mac accelerometer app, macbook slap reaction, free slapmac, slap mac alternative

---

## What It Does

- Detects slaps via the MacBook's built-in accelerometer (IOKit HID, ~800 Hz)
- Plays audio reactions — harder slap = louder sound
- 3 built-in sound packs: **Female**, **Male**, **Goat**
- Menu bar app with live impact meter, sensitivity controls, and a dark dashboard UI
- Add your own sounds — any folder of MP3/WAV files works

## Requirements

- Apple Silicon MacBook (M1 or later)
- macOS 14 Sonoma or later
- Xcode command line tools: `xcode-select --install`

## Quick Start

```bash
git clone https://github.com/YOUR_USERNAME/Slappy.git
cd Slappy
bash build.sh
.build/bin/Slappy
```

## Audio Packs

The app ships with 3 sound packs. Drop your own audio files into the matching folder:

```
audio/
  Female/    ← female voice reactions
  Male/      ← male voice reactions
  Goat/      ← goat sounds (obviously)
```

**Supported formats:** `.mp3` `.wav` `.aiff` `.caf` `.m4a`

Files play in sorted filename order and loop back to the start.

> **Note:** This repo does not include audio files. Add your own MP3/WAV files to the folders above before building. Record your own reactions, download free sound effects, or use anything you have the rights to use.

## Build Commands

### First launch
```bash
pkill -f Slappy; rm -f .build/bin/Slappy && bash build.sh && .build/bin/Slappy
```

### After changing code
```bash
pkill -f Slappy; rm -f .build/bin/Slappy && bash build.sh && .build/bin/Slappy
```

### After adding or rearranging audio files
```bash
pkill -f Slappy; rm -rf ~/Library/Application\ Support/Slappy/packs; rm -f .build/bin/Slappy && bash build.sh && .build/bin/Slappy
```

### Restart without rebuilding
```bash
pkill -f Slappy; .build/bin/Slappy
```

### Kill the app
```bash
pkill -f Slappy
```

## How It Works

| Component | What it does |
|---|---|
| `ImpactMonitor` | Reads accelerometer at ~800 Hz, applies high-pass filter to strip gravity, fires on magnitude spikes |
| `AudioLibrary` | Copies audio from `audio/` into `~/Library/Application Support/Slappy/packs/` on first launch |
| `SoundPlayer` | Plays files sequentially using `AVAudioPlayer`, volume scales with impact intensity |
| `DashboardWindowController` | Dark two-column UI: impact meter + controls left, live log right |

## Sensitivity Levels

| Level | Threshold |
|---|---|
| Relaxed | 0.80g — only hard slaps |
| Balanced | 0.35g — normal hits |
| Spicy | 0.12g — even a tap triggers it |

## License

MIT — do whatever you want with it.

---

*Free alternative to SlapMyMac. Works on M1, M2, M3, M4 MacBooks. macOS 14+.*
