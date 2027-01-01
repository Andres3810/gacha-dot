# Gacha Dot

Gacha Dot is an unofficial port of Gacha Club to Godot 4.7.2 and Rust. It runs natively on Windows x64 and Android `arm64-v8a`, with an experimental iOS build. The repository contains no game content: you extract the assets locally from your own copy of the official Android app.

Gacha Dot is not affiliated with, endorsed by or supported by Lunime.

## Project purpose

Gacha Club ships as an Adobe AIR application: a SWF movie inside the APK, executed by the AIR runtime. Gacha Dot reimplements its character, editor and game logic as native code so it can be studied, tested and extended without that runtime. The project addresses these problems:

- **Runtime dependency.** The port does not need Flash Player or AIR. Rules run in a Rust engine, and Godot draws the result.
- **Resolution.** The extractor can rasterize vector art at 2x, so the interface and characters stay sharp on high-density screens. Bitmaps keep their native size.
- **Undocumented formats.** The local save format, offline character codes, layer tree, color transforms and game rules are written down as schemas and specifications in [spec/](spec/).
- **Save and code defects.** The original loader loses the customizations of reserves 6 and 60–69, writes field 20 to a different target when importing a code, and can save a temporary map pose. The engine's `Legacy` mode reproduces this behavior for compatibility. `Strict` mode fixes it and rejects data it cannot represent without altering the original. See [save-format.md](spec/save-format.md) and [code-format.md](spec/code-format.md).
- **Extensibility.** Gacha Dot adds folder-based mods, imported music and backgrounds, PNG sequence export and an optional OC Animator.

Home, Character Customizer and Studio share ten character slots. Gacha draws feed the collection used by Units and Battle, and the four Mini Games share rewards with the profile. All of this runs locally. Gacha Dot does not connect to the original game's services.

## Technical architecture

```mermaid
flowchart LR
  APK[Your official APK] --> X[extractor]
  X --> B[Local bundle<br/>trees, images, audio, fonts, data]
  B --> V[viewer<br/>Godot scenes]
  V <--> G[gdext bridge]
  G <--> E[engine<br/>Rust crates]
  E -->|DrawList| V
```

The extractor turns your APK into a local bundle once. At runtime the viewer loads that bundle, sends state and input to the engine through the bridge, and draws the DrawList the engine returns.

| Component | Responsibility |
|---|---|
| [engine/](engine/) | Rust workspace with no external dependencies. It has no filesystem access, clock or renderer; the host supplies data, input and random draws. |
| `chara-core` | Character state for the ten slots and 90 reserves, the 445 character fields, local save and offline code codecs, `Strict`/`Legacy` policies and the mod catalog. |
| `chara-compositor` | Evaluates layer trees and placement history into a flat, Z-ordered DrawList with world matrices, RGBA transforms and mask groups. |
| `chara-anim` | OC animation clips measured in seconds. |
| `chara-combat` | Deterministic battle rules: formation, stats, waves, effects, modes, campaign and profile writes. |
| `chara-gacha` | Bundle-driven draw resolution. All changes are staged before the first reveal. |
| `chara-minigames` | Rules, scoring and reward settlement for the four Mini Games. |
| `chara-cli` | Host-side tool to validate layer trees and export DrawLists as JSON. It is not part of the app. |
| [gdext/](gdext/) | Native Godot bridge built with the `godot` Rust crate. It registers nine classes: `CharaEngine`, `CharaEditorSession`, `CombatSession`, `GachaSession`, `UnitsSession` and one session per Mini Game. |
| [viewer/](viewer/) | Godot project: scenes, input, rendering, bundle loading, local storage, English and Spanish UI, and export presets. |
| [extractor/](extractor/) | Python tool that reads an AIR APK with FFDec and writes the local bundle. It checks the source hash and does not need network access. |
| [spec/](spec/) | JSON schemas, data tables and technical specifications for every format the components exchange. |
| [scripts/](scripts/) | Android and iOS packaging, archive checks and the pre-commit hook. |
| [.github/workflows/](.github/workflows/) | Manual macOS workflow that builds and audits the unsigned iOS archive. |

## Building from source

### Prerequisites

Install stable Rust with Cargo and a linker for your target, Godot 4.7.2 with its matching export templates, Python 3.11 or later, FFDec 26.6 and a Java 8 JDK with `jjs`. The extractor needs `jsonschema` and Pillow. Android export also needs OpenJDK 17, the Android SDK with platform 36 and build-tools 36.0.0, NDK r27d and your own release keystore. Keep Java 8 for extraction separate from the JDK used for Android export.

### Windows x64

Run these PowerShell commands from the repository root with a native x64 Rust toolchain. Cargo downloads the locked dependencies of the bridge on the first build. The editor loads the debug bridge; the Windows export uses the release DLL.

```powershell
cargo build --locked --manifest-path .\engine\Cargo.toml --workspace
cargo build --locked --manifest-path .\gdext\Cargo.toml
cargo build --locked --release --manifest-path .\engine\Cargo.toml --workspace
cargo build --locked --release --manifest-path .\gdext\Cargo.toml
Copy-Item .\gdext\target\release\chara_gdext.dll .\viewer\native\
```

### Android arm64-v8a

Use a Linux x64 shell with `ANDROID_NDK_HOME` set to NDK r27d. These commands build the engine and link the bridge against Android API 24 with 16 KiB page alignment. If building on another machine, copy only the resulting shared library to `viewer/native/` in the export checkout.

```bash
rustup target add aarch64-linux-android
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android24-clang"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS='-C link-arg=-Wl,-z,max-page-size=16384'
cargo build --locked --manifest-path engine/Cargo.toml --workspace --release --target aarch64-linux-android
cargo build --locked --manifest-path gdext/Cargo.toml --release --target aarch64-linux-android
cp gdext/target/aarch64-linux-android/release/libchara_gdext.so viewer/native/
```

### iOS arm64

The iOS archive is built on GitHub Actions, not locally. Run **Actions > iOS clean arm64 > Run workflow** on a reviewed commit. It produces an unsigned `gachadot-ios-clean.ipa` and its `SHA256SUMS.txt`. See the [iOS port contract](spec/ios-port.md) for the checks, the optional local data pack and signing.

### Extract your asset bundle

Use your own official Gacha Club AIR APK. The extractor checks the source hash and refuses to overwrite an existing bundle. From the repository root, run `--help` to find the private extraction directory listed under `--isolated`. Create each bundle in a new subfolder there.

```powershell
python -m pip install jsonschema Pillow
$env:FFDEC_HOME = Read-Host 'Folder containing ffdec.jar'
$env:JJS = Read-Host 'Full path to Java 8 jjs.exe'
$apk = Read-Host 'Full path to your official APK'
python -B .\extractor\extract.py --help
$out = Join-Path (Read-Host 'Private extraction directory shown in help') 'hd-bundle'
python -B .\extractor\extract.py export-bundle --apk "$apk" --out "$out" --modules all --scale 2
if ($LASTEXITCODE -ne 0) { throw 'Extraction failed' }
$out
```

### Run and export

On Windows, set `$godot` to the Godot 4.7.2 executable. Import the project, then run it and select the folder containing the extracted `bundle.json` when prompted. Keep the entire bundle together.

```powershell
$godot = Read-Host 'Full path to Godot 4.7.2'
& $godot --headless --path .\viewer --import
& $godot --path .\viewer
```

To export the Windows standalone, leave external assets out of the project. Keep the executable, PCK and native DLL together when moving it.

```powershell
New-Item -ItemType Directory -Force .\dist\windows-release | Out-Null
& $godot --headless --path .\viewer --export-release 'Windows Desktop' ..\dist\windows-release\gachadot.exe
```

For Android, configure the JDK 17 and SDK paths in Godot's Editor Settings. Open Project > Export > Android, set the release keystore, alias and password locally, and leave only `arm64-v8a` enabled. Export the APK with debug disabled. Use the same signing key for updates, increase the version code, and keep keystore credentials out of source control. The clean APK needs a separate bundle in a folder the app can read.

## Testing and reliability

All tests in the repository use synthetic fixtures. They need no APK, extracted bundle or network access, so they can run in public CI. Tests that need real game data are run locally against a private bundle and are not part of the repository.

| Suite | What it covers | Command |
|---|---|---|
| Engine | Character state, codecs, composition, animation, combat, gacha and Mini Game rules, plus CLI smoke tests | `cargo test --locked --manifest-path engine/Cargo.toml --workspace` |
| Lints | Engine and bridge, warnings treated as errors | `cargo clippy --locked --manifest-path engine/Cargo.toml --workspace --all-targets -- -D warnings`, then the same with `gdext/Cargo.toml` |
| Extractor | Bundle layout, timelines, leaves, audio, fonts, texts and data tables, built from synthetic SWF fixtures | `python -B -m unittest discover -s extractor -p "test_*.py"` with `FFDEC_HOME` and `JJS` set |
| Bridge FFI | Units, reserves and mods through the debug DLL in an isolated Godot project | `.\gdext\tests\run_ffi.ps1 -Godot $godot -Suite units` (also `reserves`, `mods`) |
| Viewer | Scene lifecycle, navigation, persistence, rendering, FFI hardening, Mini Games and Battle | `& $godot --headless --path .\viewer --script res://tests/<name>.gd` |
| iOS archive | IPA layout, credential-marker scan and the local data pack round trip | `python -B .\scripts\test_ios_ipa.py` |

Viewer tests whose names end in `_gdext` need the debug bridge built first. Headless runs do not measure pixels. Add `--rendering-method gl_compatibility` instead of `--headless` to run the pixel checks on a real OpenGL framebuffer. Each test exits with code 0 on success.

Reliability safeguards:

- The engine has no external dependencies, and every build uses `--locked`.
- Scene tests check with weak references that each scene and native session is freed when you leave it.
- Saves are written to a temporary file and then renamed. A corrupt slot file is kept until you save manually.
- The iOS workflow pins actions by commit, verifies the Godot editor and template SHA-256 and uses read-only repository permissions.
- The [pre-commit hook](scripts/pre-commit) blocks game assets, binaries, keystores and credential patterns from being committed.

## Distribution

Official Gacha Dot builds are published only on the [Releases page](https://github.com/Andres3810/gacha-dot/releases) of [Andres3810/gacha-dot](https://github.com/Andres3810/gacha-dot). Each release lists a SHA-256 checksum for every file. Verify the checksum before running a build.

Official builds contain only Gacha Dot code and the Godot runtime. They never include Gacha Club art, audio, fonts, text or data. Any build that bundles game assets, or that is offered elsewhere, is not an official release. Do not redistribute your extracted bundle or a build that contains it.

| Platform | Official artifact |
|---|---|
| Windows x64 | Executable, PCK and `chara_gdext.dll`, kept in one folder |
| Android `arm64-v8a` | Signed APK. Updates are signed with the same key. |
| iOS arm64 | Unsigned IPA produced by the iOS workflow. You sign it yourself. |

## Known limitations

### Platform differences

| | Windows x64 | Android `arm64-v8a` | iOS arm64 |
|---|---|---|---|
| Status | Main target | Supported | Experimental |
| Rendering | Compatibility renderer over ANGLE/Direct3D 11 | OpenGL ES 3 | OpenGL ES 3 |
| Bundle location | Any folder you select | A folder the app can read | Files app or an optional local data pack |
| Frame rate unlock and Render Profiler | Available | Not available | Not available |
| PNG sequence export | Any folder | Default folder or an accessible folder only | Not verified on devices |
| Installation | Unzip and run | Install the APK | Sign the IPA yourself; not an App Store build |

- Only `arm64-v8a` is built for Android. 32-bit and x86 devices are not supported.
- iOS requires iOS 15.0 or later and a device with at least 4 GB of RAM. Installation with ESign or TrollStore depends on the device and iOS version. Rendering, memory use and lifecycle still need to be verified on physical devices.
- No Linux or macOS desktop export preset exists.
- On Android, uninstalling or clearing app data can erase the profile.

### Experimental features

These features are off by default and are not required for normal play. Enable them in Options > Advanced.

- **Sandbox** gives a separate in-memory economy for testing. Only the on/off preference is saved; Sandbox progress is not.
- **OC Animator** edits and plays character animation clips in Studio.

### Differences from the original game

- Gacha Dot is a reimplementation, not an emulator. Drawing is not pixel-identical, and frame timing, input order and random draws do not match the original.
- Online features, online character codes and the original game's services are not implemented.
- Some modes and items depend on the data present in your extracted bundle.
- The interface is available in English and Spanish.

## Modding & user data

On Windows, Godot maps `user://` to `%APPDATA%\gachadot`. On Android it uses the app's private storage. Each mod lives in `mods/<folder>/` under that root and contains `mod.json` and your own PNG files. For example, put `paper.png` next to this manifest, then reload and enable the mod in Options > Advanced > Mods:

```json
{
  "schema_version": 1, "id": "paper", "name": "Paper Hat", "author": "Example", "version": "1",
  "entries": [{"entry_id": "hat", "category": "hat", "mode": "add", "image": "paper.png", "tintable": false}]
}
```

Use `add` for a new item or `override` with a `target_id` to replace one. Keep mod and entry IDs stable so saves resolve the same items. See the [manifest schema](spec/mod-format.schema.json) for categories and tintable layers. Options > Advanced imports MP3 or Ogg Vorbis music into `custom_audio/`. Studio imports PNG, JPEG or WebP backgrounds into `custom_bgs/`.

To back up or migrate a Windows profile, close the app and copy the whole `gachadot` folder, not just a character code. It includes slots, reserves, economy, Studio scenes, settings, mods and custom media. Back up any existing destination profile before restoring the copy. Keep the external bundle separately and select its new location in Options. The app does not search older profile folders automatically. On Android, use a signed in-place update instead of reinstalling.

## Contributing

Contributions are welcome for Gacha Dot's own code: the engine, bridge, viewer, extractor, specifications, tests and scripts.

1. Open an issue before large changes so the scope can be agreed first.
2. Install the pre-commit hook: `Copy-Item .\scripts\pre-commit .\.git\hooks\pre-commit`. Git for Windows runs it with its bundled Bash.
3. Keep the engine free of external dependencies. Add crates only to the bridge, and commit the updated lockfile.
4. Before opening a pull request, run the engine tests, both Clippy commands and the tests for the areas you changed. Add tests with synthetic data for new behavior.
5. Write documentation and code comments in plain technical English. Describe the current behavior of the code, not its development history.

Do not submit:

- APKs, SWF or ABC files, decompiled code or excerpts of it.
- Art, audio, fonts, text, screenshots or extracted data from Gacha Club.
- Save files or logs that contain game data, personal paths or credentials.

When documenting original behavior in `spec/`, describe it in your own words and refer to symbols by name. By submitting a contribution you confirm you have the right to license it under MPL-2.0.

## License and attribution

| Material | Owner | Terms |
|---|---|---|
| Gacha Dot source code, specifications, tests and scripts | Gacha Dot contributors | [Mozilla Public License 2.0](LICENSE) |
| Gacha Club, including its characters, art, audio, text, names and logos | Lunime | Not licensed by this project and not included in this repository or its releases |
| Your extracted bundle | Derived from your copy of Gacha Club; Lunime's rights apply | For your own use only. Do not redistribute it. |
| Godot Engine, included in exported builds | Godot Engine contributors | MIT License, plus the licenses of its third-party components |
| `godot` Rust crate and the bridge's other dependencies | Their respective authors | The licenses listed for each package in [gdext/Cargo.lock](gdext/Cargo.lock) |
| FFDec (JPEXS Free Flash Decompiler) | JPEXS contributors | Its own license. Not included; you install it separately for extraction. |
| Mods and custom media | Their authors | Chosen by each author |

"Gacha Club" and "Lunime" are used only to identify the game this project is compatible with. The MPL-2.0 license covers only Gacha Dot's own code and documentation. It grants no rights to Lunime's intellectual property. Use only material you are authorized to use.
