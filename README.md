# Gacha Dot

Gacha Dot is an independent reimplementation of Gacha Club that runs on a local asset bundle extracted from your own APK.

## TL;DR

- Godot 4.7.2 runs the interface. The Rust game engine has no external dependencies.
- Extract the assets locally from an official APK you own. No game assets are included here.
- The native release targets are Windows x64 and Android `arm64-v8a`.
- Install JSON mods and custom media in the `gachadot` user data folder.
- The source code is licensed under MPL-2.0.

## Overview

Home, Character Customizer and Studio share the same character slots. Gacha draws feed the collection used by Units and Battle. Mini Games share rewards with the profile, and Options controls display, audio and input preferences. These are local implementations of the original workflows, not connections to the original game's services.

At 2x density, the extractor renders vector shapes at twice their original resolution and keeps bitmaps at their native size. On PC you can unlock the frame rate and use the Render Profiler to inspect frame times. Options > Advanced lets you enable Sandbox or experimental tools such as the OC Animator. Neither is required for normal play.

## Architecture

- [engine](engine/): Rust crates for character state, composition, animation, combat, draws and mini games, plus a command line tool.
- [gdext](gdext/): the native Godot bridge. Unlike the engine, it uses the `godot` Rust crate and its dependencies.
- [viewer](viewer/): Godot project, scenes, input, storage, asset loading and export presets.
- [extractor](extractor/): reads an AIR APK with FFDec and writes the local bundle used by the viewer.
- [scripts](scripts/): packaging and repository checks.
- [spec](spec/): file format schemas, control tables and technical specifications.

## Requirements & Building from Source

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

## Modding & User Data

On Windows, Godot maps `user://` to `%APPDATA%\gachadot`. On Android it uses the app's private storage. Each mod lives in `mods/<folder>/` under that root and contains `mod.json` and your own PNG files. For example, put `paper.png` next to this manifest, then reload and enable the mod in Options > Advanced > Mods:

```json
{
  "schema_version": 1, "id": "paper", "name": "Paper Hat", "author": "Example", "version": "1",
  "entries": [{"entry_id": "hat", "category": "hat", "mode": "add", "image": "paper.png", "tintable": false}]
}
```

Use `add` for a new item or `override` with a `target_id` to replace one. Keep mod and entry IDs stable so saves resolve the same items. See the [manifest schema](spec/mod-format.schema.json) for categories and tintable layers. Options > Advanced imports MP3 or Ogg Vorbis music into `custom_audio/`. Studio imports PNG, JPEG or WebP backgrounds into `custom_bgs/`.

To back up or migrate a Windows profile, close the app and copy the whole `gachadot` folder, not just a character code. It includes slots, reserves, economy, Studio scenes, settings, mods and custom media. Back up any existing destination profile before restoring the copy. Keep the external bundle separately and select its new location in Options. The app does not search older profile folders automatically. On Android, uninstalling or clearing app data can erase the profile; use a signed in-place update instead.

## License & Disclaimer

The source code is licensed under the [Mozilla Public License 2.0](LICENSE). This is a clean-room project. It does not distribute assets, audio, fonts or proprietary code from the original game. Extract only material you are authorized to use, and do not redistribute the extracted bundle. Gacha Dot is not affiliated with or endorsed by Lunime.
