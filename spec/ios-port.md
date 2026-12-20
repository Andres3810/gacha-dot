# Gacha Dot: iOS arm64 port contract

## Release procedure

The macOS workflow builds an unsigned app. Section 3 describes how to add a
local data pack without replacing the main pack. Local export checks do not
verify Xcode linkage or installation on a device.

1. Review the iOS runtime, both manifests and lockfiles, icon, preset, descriptor,
   tests, [workflow](../.github/workflows/ios-build.yml),
   [macOS builder](../scripts/build_ios.py), [archive checks](../scripts/ios_archive.py)
   and [local assembler](../scripts/bundle_ios_ipa.py) together. The manual
   workflow must exist on the default branch of `Andres3810/gacha-dot` before
   GitHub will dispatch it. Select **Actions > iOS clean arm64 > Run workflow**
   and choose the reviewed ref containing the complete changes. Do not use
   [Re-run jobs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs)
   for a fix: it reuses the failed SHA. There are no workflow inputs, signing
   credentials, game data downloads or automatic releases. Only public source
   and the clean archive belong on GitHub.
2. Check the commit, macos-15 arm64, Xcode 26.3, iPhoneOS SDK, Rust 1.100.1,
   engine tests and both SHA-256 checks against the official
   [Godot release](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable).
   The editor must identify itself as `4.7.2.stable.official.ed1daf0bf`.
   The iOS [exporter default](https://github.com/godotengine/godot/blob/4.7.2-stable/platform/ios/export/export_plugin.h)
   and the [Xcode 26 device SDK](https://developer.apple.com/support/xcode/)
   give a common supported floor of 15.0. The official `ios.zip` (SHA-256
   `fd3280d10dc75356dded006f6f8813f40a5aebd32d128592b781256d8ffbdff4`)
   contains 2,355 arm64 Godot release objects and one MoltenVK object targeting
   iOS 14.0. That lower object minimum is not the supported Xcode 26 app floor.
   Godot was built against SDK 26.1. Keep the Compatibility renderer (native
   OpenGL ES 3), with no A12 requirement. The archive contains RasterizerGLES3
   and EAGL references. Confirm actual rendering on hardware.
3. The runner imports a disposable project without the native ignore marker.
   The debug macOS dylib is outside the viewer. The iOS selector points at a
   device-only static archive in `native/ios/Chara.xcframework`, with no public
   headers needed. The [Apple exporter](https://github.com/godotengine/godot/blob/4.7.2-stable/editor/export/editor_export_platform_apple_embedded.cpp)
   rejects an empty team even in project-only mode. `UNSIGNED` is a staging
   sentinel only, removed from the project before Xcode runs. The `.zip` output
   argument sets the stem; the exporter writes the Xcode project directly.
   The Files options populate existing plist keys; the template already sets
   full screen. Do not insert duplicate XML keys.
4. Inspect the Rust archive with `xcrun nm --no-llvm-bc -gU` to require a native
   `_gdext_rust_init` definition. [Rust's standard library](https://doc.rust-lang.org/rustc/codegen-options/index.html#embed-bitcode)
   embeds bitcode that can be newer than Xcode's LLVM reader. [This option](https://llvm.org/docs/CommandGuide/llvm-nm.html#cmdoption-llvm-nm-no-llvm-bc)
   affects only symbol inspection, not the archive, link or final export checks.
   Check the generated static callback in `dummy.cpp`, absence of Embed & Sign,
   link map, `_gdext_rust_init` definition and export, device dependencies,
   OpenGLES, deployment target, effective plist and clean PCK count. Godot's
   [extension exporter](https://github.com/godotengine/godot/blob/4.7.2-stable/editor/export/gdextension_export_plugin.h)
   registers the entry in the Apple symbol table. The app uses `RTLD_SELF`;
   it does not ship the XCFramework. Require the initializer with `-u` instead
   of allowing an undefined symbol with `-U`. Only the bridge uses one codegen
   unit to retain its class constructors with the entry.
5. Download the `gachadot-ios-clean` artifact, unpack its outer ZIP and compare
   `SHA256SUMS.txt` with the log from that exact trusted run. Expect only
   `gachadot-ios-clean.ipa` and the checksums. An upload is not evidence of
   successful runtime registration or compatibility with a particular signer.

## Pipeline audit — 2026-12-20, `aa687b3`

**What failed.** The supplied run passed 320 Rust tests, checked all three
Godot hashes, exported 301 main PCK entries and reported `BUILD SUCCEEDED`.
The static initializer, device architecture and dependency checks passed.
`verify()` then rejected a credential marker before the clean checksum or
upload. The old exception named neither the member nor the pattern. It does
not prove a secret was present or identify the exact bytes in that IPA.

**Reproduction.** The two [release asset digests](https://api.github.com/repos/godotengine/godot-builds/releases/tags/4.7.2-stable)
match the pins. In the SHA-256-verified `ios.zip` above, the old pattern
matched seven times in the release `ios-arm64/libgodot.a` and zero times in
its MoltenVK counterpart. All seven were C string literals from mbedTLS:
four [parser delimiters](https://github.com/godotengine/godot/blob/4.7.2-stable/thirdparty/mbedtls/library/pk_internal.h)
and three [writer delimiters with LF](https://github.com/godotengine/godot/blob/4.7.2-stable/thirdparty/mbedtls/library/pkwrite.c).
A [PEM boundary](https://www.rfc-editor.org/rfc/rfc7468#section-2) is not a key.
A non-runnable arm64 Mach-O fixture linked with LLD from those two objects
reproduced the seven hits and passed the corrected scanner. This was not an
Xcode app build. Apple commands and Unix metadata were simulated for the
Windows packaging rehearsal, with synthetic resources and sidecar only.

**Guardrails and remaining checks.**

- The sparse checkout includes [archive regression tests](../scripts/test_ios_ipa.py)
  and the assembler for synthetic fixtures only. Run them before Cargo and
  template downloads. Scan staged viewer inputs before script compilation and
  each clean ZIP member after decompression. Only accept the seven known
  NUL-terminated delimiter forms as entire strings inside the executable's
  bounded `__TEXT,__cstring` [Mach-O section](https://github.com/apple-oss-distributions/xnu/blob/main/EXTERNAL_HEADERS/mach-o/loader.h).
  Continue scanning after each one. Keys with bodies, unfamiliar markers,
  resource markers and GitHub token patterns still block publication. Report
  the member, category and offset, not the matched bytes or the full plist.
  This is a marker check, not a general secret detector.
- [GitHub's arm64 image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md)
  includes Xcode 26.3 (17C529), not necessarily as default. Its iOS 26.2 SDK
  and 15.0 target are consistent with [Apple's matrix](https://developer.apple.com/xcode/system-requirements).
  Requalify the runner before [macOS 15 retirement](https://github.com/actions/runner-images/issues/15456)
  (deprecation August 2, retirement November 29, 2027). Do not silently fall
  back to the default Xcode or a [Rust simulator target](https://doc.rust-lang.org/rustc/platform-support/apple-ios.html).
- The [iOS exporter](https://github.com/godotengine/godot/blob/4.7.2-stable/platform/ios/export/export_plugin.cpp)
  reads the obsolete splash `fullsize` setting in automatic mode. Explicit
  Center preserves the previous no-logo result. Strip only empty camera,
  microphone and photo usage descriptions from generated plist/strings; add
  meaningful descriptions before using those APIs. The generated `dummy.h`
  pragma, skipped AppIntents extraction and ignored duplicate `-lSystem` were
  nonfatal. Preserve [Rust's native library order](https://doc.rust-lang.org/rustc/command-line-arguments/print-options.html#native-static-libs).
- On a fresh dispatch require the post-ZIP `IPA members` and `Clean bytes`
  lines, a successful checksum recheck and exactly two uploaded files.
  [The pinned upload action](https://github.com/actions/upload-artifact/blob/cf430e030ddbb5b0abf93d22962f4752f3646cd9/src/upload/upload-artifact.ts)
  fails on **zero** matches, not one missing input. Only promote the candidate
  directory after verification and checksum creation. The outer artifact
  digest is not the IPA digest. Real upload, authorized HD assembly, signing
  and device startup still require separate verification.

## Scope and verification requirements

The release targets arm64 devices with at least 4 GB of RAM. It is not an
App Store build. GitHub Actions builds the public shell on macOS with a
statically linked Rust extension. The licensed HD 2x data and final repack
stay offline on Windows. Signing and installation are separate operations;
the build needs no personal Mac, signing service, certificate or provisioning
profile. Preserve Windows and Android behavior.

Source inspection, lockfiles and local pack measurements do not establish a
successful iOS build or device compatibility. Release acceptance requires:

- **macOS CI:** verify tool availability, preset serialization, feature tags,
  export, linking, pack location, effective plist and unsigned archive layout.
- **Physical iOS device:** verify loader execution, rendering, memory use,
  latency, input, storage mapping, interruptions and installer compatibility.

Treat unverified requirements as release criteria, not test results.

## 1. Native boundary

### What the source proves

[engine/Cargo.toml](../engine/Cargo.toml), the member manifests and
[engine/Cargo.lock](../engine/Cargo.lock) contain seven local packages only:
`chara-core`, `chara-anim`, `chara-compositor`, `chara-cli`, `chara-minigames`,
`chara-combat` and `chara-gacha`. Zero external engine dependencies. The CLI is
not in the bridge graph. Its filesystem, argument, timing and process-ID use in
[main.rs](../engine/crates/chara-cli/src/main.rs) is host-only. No Windows or
other target-OS conditional, platform-specific foreign call or incompatible OS
API was identified in the project Rust runtime sources. This is a source scan,
not a cross-build. [mascot_whack.rs](../gdext/src/mascot_whack.rs) uses
`SystemTime::now()` for a nonpositive seed, with an epoch-error fallback. Test
both seeded and unseeded starts. Do not build or launch the CLI on iOS.

[gdext/Cargo.toml](../gdext/Cargo.toml) declares both `cdylib` and `staticlib`.
The workflow selects `cdylib` for the host editor and `staticlib` for the
sideloaded app. The manifest retains five path dependencies and
`godot = "=0.5.6"`, `default-features = false`,
`features = ["api-4-7"]`. Animation is transitive. [gdext/Cargo.lock](../gdext/Cargo.lock)
locks the godot family at 0.5.6 and `gdextension-api` at 0.5.1; the bridge does
have registry dependencies. [lib.rs](../gdext/src/lib.rs) declares
`#[gdextension] unsafe impl ExtensionLibrary for CharaExtension` with no entry
override. Local Cargo source evidence, relative to each cached package:

- `godot-0.5.6/Cargo.toml` declares Rust 1.94 and forwards `api-4-7` through
  `godot-core` and `godot-ffi` to `godot-bindings`. No static-iOS feature was
  found. `godot-codegen-0.5.6/src/special_cases/special_cases.rs` excludes OpenXR
  for target OS `ios`; that is not an archive loader.
- `godot-macros-0.5.6/src/gdextension.rs::attribute_gdextension` defaults to
  `gdext_rust_init`, emits an unmangled C entry, checks the initialization
  function type and calls `__gdext_load_library`. Leave `GDRUST_MAIN_EXTENSION`
  unset: a mismatched implementor can suppress that output.
- `godot-ffi-0.5.6/src/shard_registry.rs::shard_execute_pre_main!` marks
  registration statics `#[used]` and uses `__DATA,__mod_init_func` under
  `target_os = "ios"`. Compiler retention does not prove extraction of every
  archive member or runtime symbol discovery. The macro's hot reload workaround
  is Linux-only. Do not spoof `--cfg target_os`, enable full codegen or invent
  an iOS Cargo feature.
- `read_file` in the bridge uses `GFile::open` and `read_to_end`, not
  `std::fs`. `godot-core-0.5.6/src/tools/gfile.rs::GFile::open` delegates to
  `FileAccess::open`. Both `CharaEngine::load_timelines` and
  [CharaEditorSession::load_timelines](../gdext/src/editor.rs) parse those
  bytes. A viewer comment about requiring physical paths is not proof of that
  restriction. Keep the verified metadata path until a direct-pack test passes.

### Native build inputs and link checks

An iOS registration section in a Rust object does not prove that Xcode links
its archive member or that Godot can find the initializer. Verify both in the
exported project and final executable on macOS. The workflow selects the crate
type with `cargo rustc --crate-type`, keeps both lockfiles intact and separates
host and device outputs. Windows and Android still use dynamic libraries.

[Release descriptor](../viewer/native/chara.gdextension):

```ini
[configuration]
entry_symbol = "gdext_rust_init"
compatibility_minimum = "4.7"

[libraries]
windows.debug.x86_64 = "res://../gdext/target/debug/chara_gdext.dll"
windows.release.x86_64 = "res://native/chara_gdext.dll"
android.release.arm64 = "res://native/libchara_gdext.so"
ios.release.arm64 = "res://native/ios/Chara.xcframework"
```

Use the release-qualified selector, not an overlapping `ios.arm64` catch-all.
No `[dependencies]` section: no additional distributable bridge files have
been identified. Do not list the archive again as a dependency. No Android
or iOS debug library is promised. Keep the tracked `viewer/native/.gdignore`
for normal checkouts; omit it in the disposable iOS export project, as
[stage_project](../scripts/export_android.py) does for Android. Index with a
matching editor-host debug `cdylib` in a separate host path, never an iOS
archive in the editor process. The builder adds
`macos.debug.arm64 = "res://../host/libchara_gdext.dylib"` to the disposable
descriptor only. Never ship the host binary.

1. Install `aarch64-apple-ios` for the pinned Rust toolchain. Use the device
   SDK and `IPHONEOS_DEPLOYMENT_TARGET=15.0`. Build the bridge with
   `cargo rustc --locked --release --manifest-path gdext/Cargo.toml --lib --crate-type staticlib --target aarch64-apple-ios -- -C codegen-units=1 --print native-static-libs`.
   Pass the reported system link flags to Xcode. Inspect architecture with
   `lipo`, constructors and deployment targets with `otool`, and native
   definitions with `xcrun nm --no-llvm-bc -gU`. Reject host or simulator slices.
2. Run `xcodebuild -create-xcframework -library <device>/libchara_gdext.a -output <project>/native/ios/Chara.xcframework`.
   Require one `ios-arm64` library and no platform variant. Godot 4.7.2 uses
   `BinaryPath` to identify static slices. The builder sets it to the archive
   name if absent and rejects a conflicting value. Link the archive once;
   do not embed, sign or copy it as an app resource.
3. Verify the generated callback and link map. `-Wl,-u,_gdext_rust_init`
   requires the initializer at link time. `-Wl,-exported_symbol,_gdext_rust_init`
   makes it visible to `RTLD_SELF` while allowing `-dead_strip` to discard
   unused functions. Do not use `-export_dynamic`: it retains `SDL_IsTV` and
   `SDL_IsTablet` in the Godot 4.7.2 arm64 archive, which references but does
   not define `SDL_IsAppleTV` and `SDL_IsIPad`. On the final executable,
   `xcrun nm -gU` must find exactly one `_gdext_rust_init` definition and
   `xcrun dyld_info -exports` must list it. The archive-only bitcode option
   does not apply here.
4. On iOS, [navigation.gd](../viewer/hub/navigation.gd) `load_native_if_present`
   relies on [Godot's static registration and RTLD_SELF lookup](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/apple_embedded/os_apple_embedded.mm). It neither probes the XCFramework as a file
   nor loads it dynamically. [title.gd](../viewer/title/title.gd) checks
   `native_ready()` at startup to distinguish missing classes from missing data.
5. Require `ClassDB.can_instantiate` and construction of all nine classes:
   `CharaEngine`, `CharaEditorSession`, `CombatSession`, `GachaSession`,
   `UnitsSession`, `MemoryMatchSession`, `MascotWhackSession`,
   `LemoYuniDanceSession`, `UsagiVsNekoSession`. Exercise synthetic timeline
   load, `compose_clip`, slot round trip and a second scene entry. A host
   smoke or simulator build is not proof of device linkage.

If static dispatch cannot be demonstrated, block that route. The only fallback
candidate is a device `cdylib` packaged as a loadable `Chara.framework` in a
separate dynamic XCFramework build, same selector and entry, no simultaneous
static link. Verify install name, executable-relative runpaths, actual embed
under `Frameworks`, dependency closure and nested re-signing. Keep this variant
separate and explicitly conditional; no silent switch or standalone loose
library. Static Rust does not imply there are no engine frameworks.
**Device verification required:** cold start, all nine registrations after
installation and, for any dynamic variant, nested framework compatibility.

## 2. Platform preset and public shell

[viewer/export_presets.cfg](../viewer/export_presets.cfg) has Windows Desktop
(x86_64, separate PCK) and Android (only arm64-v8a). Both use `all_resources`,
include `data/news.json,data/arcade_stage.json,data/combat_stage.json` and
exclude viewer tests, customizer tests and the export add-on. Android also
excludes DLLs. [viewer/project.godot](../viewer/project.godot) enables the
export plugin, starts `res://title/title.tscn`, uses a custom user directory
name, and sets orientation `4` and mouse-from-touch for Android and iOS.

### Effective iOS configuration

`[preset.2]` sets `name="iOS"`, `platform="iOS"`, `export_filter="all_resources"`,
the same three public includes and
`exclude_filter="tests/*,customizer/tests/*,addons/embedded_data/*,native/*.dll,native/*.so"`.
The preset uses the `gachadot_ios_sidecar_v1` feature and the dedicated
[iOS icon](../viewer/addons/embedded_data/ios_icon.svg). Keep the extension
descriptor discoverable, the plugin active during export and native inputs out
of the PCK. Target `arm64` only, Release, project-only export, external
unencrypted pack, no remote debug, no editor or simulator content.

Use `GachaDot` as the output stem and product name. Require both landscape
rotations, no portrait and full screen. Verify the project overrides
`display/window/handheld/orientation.ios=4` and
`input_devices/pointing/emulate_mouse_from_touch.ios=true` on the device.
On macOS check the generated project for ignored options and verify the final
build settings and decoded app plist against the following requirements.

| Effective field | Required value or policy |
| --- | --- |
| `CFBundleIdentifier` / `PRODUCT_BUNDLE_IDENTIFIER` | `com.gachadot.app` before user re-signing; no hard-coded team prefix |
| `CFBundleDisplayName`, `CFBundleExecutable`, `CFBundlePackageType` | `Gacha Dot`, `GachaDot`, `APPL`; executable must exist with execute bits |
| `CFBundleShortVersionString`, `CFBundleVersion` | initial `1.0`, `1`; increment build version for subsequent releases |
| `MinimumOSVersion`, `IPHONEOS_DEPLOYMENT_TARGET` | `15.0` for app and Rust; verify SDK, template and every linked image's minimum. If a dependency requires more, block and revise the floor together; never lower just the plist |
| `TARGETED_DEVICE_FAMILY`, `UIDeviceFamily` | iPhone and iPad (`1,2` and integer array `[1,2]`) |
| `UISupportedInterfaceOrientations` and `UISupportedInterfaceOrientations~ipad` | each exactly `UIInterfaceOrientationLandscapeLeft`, `UIInterfaceOrientationLandscapeRight` |
| `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace` | both boolean true; test actual exposure and file changes |
| Signing and capabilities | no supplied identities, profiles, private entitlements, App Groups, keychain sharing groups, push, iCloud, background audio, JIT or increased-memory entitlement; no extra app extensions |

### GitHub Actions on macOS

The workflow selects `macos-15` and Xcode 26.3, uses read-only repository
permissions and commit-pinned actions, and requires no signing secrets.
Record the commit, runner architecture,
SDK, Xcode, Rust, editor and template versions and SHA-256. Verify matching
Godot 4.7.2 stable editor and iOS template against trusted pinned checksums
before use. Inspect `ios.zip` before exporting; do not substitute another
engine revision. No Windows release container is a template.

- From a fresh public checkout stage only the Rust manifests, locks and source
  graph, viewer scripts, scenes, shaders, UIDs, project/preset, descriptor,
  plugin files, approved icon inputs and the three public JSONs. Reject links,
  unlisted files, credentials, generated caches and any staged game data.
  Use isolated editor settings/imports. Build only the host and target binaries
  needed by the export. Keep the complete working directory out of artifacts,
  logs and caches. Never upload a populated pack, user files or data manifest.
- Run headless import, then `godot --headless --path <project> --export-release "iOS" <out>/GachaDot.zip`
  with project-only export. Inspect the actual output tree, project/workspace,
  schemes, target build phases, resource file references, generated startup
  arguments, plist and embedded engine libraries. Discover rather than assume
  scheme and target names with `xcodebuild -list` and `-showBuildSettings`.
  Reject import/script/export errors even on zero exit. No signing team, login
  or paid provisioning may be necessary for this route; if mandatory, report a
  blocker rather than putting credentials in the workflow.
- Use the [builder's Xcode invocation](../scripts/build_ios.py) with the
  `GachaDot` scheme, `Release`, [explicit device destination](https://developer.apple.com/documentation/xcode/creating-a-multiplatform-binary-framework-bundle)
  `-destination generic/platform=iOS`, `ARCHS=arm64`, `ONLY_ACTIVE_ARCH=NO`,
  `DEAD_CODE_STRIPPING=YES`, `CODE_SIGNING_ALLOWED=NO` and
  `CODE_SIGNING_REQUIRED=NO`. Check the effective `iphoneos` platform and both
  initializer flags. Build the unsigned app directly rather than exporting a
  signed archive.

- Resolve `TARGET_BUILD_DIR` plus `WRAPPER_NAME`; require one `GachaDot.app`.
  Check the device executable, dependencies and per-binary minimum OS with
  `file`, `lipo`, `otool`, `plutil -lint` and the decoded `Info.plist` with
  Python `plistlib`. Verify
  the app contains neither development artifacts nor the static archive,
  XCFramework, host libraries or unnecessary frameworks. Remove stale signing
  directories and provisioning files in staging. Inspect all Mach-O signatures,
  including embedded frameworks; unsigned build flags alone are not proof.
  Remove any actual residual signatures with Apple tools on macOS, recheck
  load commands and hash final files. Never edit Mach-O bytes on Windows.
- Zip from the parent of `Payload` as `gachadot-ios-clean.ipa`, with one
  `Payload/GachaDot.app/` subtree and no extra enclosing folder. Preserve Unix
  permissions and all resource bytes. Reopen and check ZIP CRC, paths, modes,
  plist, pack, signatures and binary hashes. Publish only this clean archive
  and public verification metadata (including its SHA-256 and source commit).

### Main pack integrity

The required main pack is `Payload/GachaDot.app/GachaDot.pck`. The builder
checks its Xcode resource reference and compares the exported pack's SHA-256
with the copy in the app and the IPA. [Archive verification](../scripts/ios_archive.py)
checks the exact member path, pack header, project feature, extension descriptor
and public resources. The local assembler verifies the trusted clean IPA hash
and preserves the main pack. Verify on a physical device that the app resolves
the same main pack with and without the sidecar.

## 3. Local Windows packaging contract

### Evidence and isolation

[RawExport._export_begin and collect](../viewer/addons/embedded_data/plugin.gd)
return when `res://embedded_data` is absent, require `.gdignore` and
`bundle.json` when staged, reject links, unexpected extensions and empty reads,
skip the marker and call `add_file(path, bytes, false)`. The plugin does not
branch on features. Its allowlist is broader than the HD release allowlist.
[export_android.py](../scripts/export_android.py) `stage_project`, `main` and
`verify` demonstrate disposable import before staging, cleanup, exact inventory
and byte comparisons. APK `assets/`, signing, compression and alignment rules
are not iOS pack rules.

Read-only checks of existing 4.7.2 Windows main packs found `GDPC` format 4,
flags 2, data base 112, entry flags 0, 285 non-HD entries with identical paths
and SHA-256 in both variants, including three shaders, no `.godot/imported/`
entries, `project.binary`, `native/chara.gdextension`,
`.godot/extension_list.cfg` and the public JSONs. The bundled pack has 17,693
entries. All internal entry MD5 checks passed. The existing bundled Android APK
and Windows PCK agreed on all 17,408 relative HD paths and SHA-256 values;
there were no such entries in their clean counterparts. This proves data
portability between those artifacts, not identity of platform imports or
compatibility of a Windows Desktop PCK with iOS.

### Add a sidecar data pack without replacing the main pack

The clean app has `Payload/GachaDot.app/GachaDot.pck` next to `GachaDot`.
Godot locates the main pack by executable basename. The assembler checks the
`gachadot_ios_sidecar_v1` feature in `project.binary` to reject pre-sidecar
shells, in addition to the trusted IPA digest. The local ZIP adds exactly
one member, `Payload/GachaDot.app/embedded_data.pck`. This is a separate
Godot 4.7.2 v4 resource pack, not a concatenated pack, secondary ZIP or loose
directory. [Bundle.built_in](../viewer/common/bundle.gd) checks the executable
directory once on iOS and mounts it with `load_resource_pack(path, false)`.
The data namespace is `res://embedded_data/`. Existing public resources win.
No mount is attempted from Documents. Without the sidecar the Files setup
remains available. Explicit valid `GameData` preferences still take priority.

Do not re-export or rebuild the main PCK on Windows: this would put platform
imports, feature selection, compiled scripts and extension discovery at risk.
The assembler writes sorted raw entries with 16-byte alignment and relative
offsets. It verifies the source inventory against the approved aggregate
SHA-256 (ordinal relative UTF-8 path with `/`, NUL, binary file SHA-256), then
checks each PCK member and the SHA-256 of the final ZIP member. `ZIP_STORED`
avoids another compression pass over WebP and MP3. The installed pack is a
regular file; the signer sees one additional resource, not 17,408 files.

From the matching checkout with Python 3.12+ and at least 2 GiB free, set
`IOS_ARTIFACT` to the extracted artifact directory and `HD_ROOT` to the local
authorized lossless 2x bundle root. Verify the logged checksum independently first.
The assembler uses only the Python standard library; the test matrix also
needs the Windows editor and existing debug bridge.

```powershell
python -B .\scripts\test_ios_ipa.py
python -B .\viewer\tests\run_ios.py --godot $env:GODOT
$clean = Join-Path $env:IOS_ARTIFACT 'gachadot-ios-clean.ipa'
$sha = (Get-Content (Join-Path $env:IOS_ARTIFACT 'SHA256SUMS.txt') -Raw).Split(' ')[0]
python -B .\scripts\bundle_ios_ipa.py --clean $clean --clean-sha $sha --bundle $env:HD_ROOT
```

Output: `dist/ios-release-bundled/gachadot-ios-bundled.ipa` and a new
`SHA256SUMS.txt`. Keep the local output out of the repository and CI. The
assembler does not sign, install or upload. Distribute only authorized data.

The interchange format is an **unsigned** thin arm64 device executable and
one app, no nested executable, provisioning profile, ad-hoc resource seal or
`LC_CODE_SIGNATURE`. macOS removes any linker signature before hashing. The
assembler discards stale seal files but rejects signed code; it never patches
Mach-O bytes. Sign the complete final IPA in ESign with a valid identity, or
install it with TrollStore on a supported OS/device. Do not sign the clean
shell before adding data. An unsigned IPA cannot be installed directly on
stock iOS. Test each installer on eligible devices before public release;
TrollStore does not support every iOS version above the deployment floor.

### Release acceptance (including checks beyond the assembler)

The assembler checks the pinned inventory and byte integrity. This is not a
new independent media decode, reference audit or device test. Requalify any
changed dataset offline before changing the aggregate digest.

- Build a local, independent, approved inventory of normalized relative names,
  lengths and SHA-256. Reject links, junctions, non-files, traversal, absolute
  names, ambiguous separators, case/Unicode aliases, duplicates, empty data and
  extra files. Require source identity and scale 2 in the manifest and matching
  leaf indices. Compare to the approved baseline, not counts alone. No filenames
  or per-entry digests from this inventory belong in public CI.
- Expected measurement: **17,408/17,408** raw entries, **797,447,396 bytes**:
  17,099 `.webp`, 73 `.mp3`, 31 `.ttf`, 205 `.json`, including 188 schema v2
  timeline documents. Four leaf indices report scale 2. Validate every JSON
  and reference, audio/font hashes and decoding, RIFF size, `WEBPVP8L` header,
  full lossless decode and expected pixel dimensions for every leaf. Reject
  corruptions even if the copy matches corrupt input. No `.gdignore`, PNG,
  WAV, imported remap or hidden extras in `embedded_data/`.
- Parse the actual pack with bounded reads. The observed Windows layout was
  little-endian `4s,5*u32,2*u64` (magic, format, engine triplet, flags, base,
  directory offset), then a directory at that offset with a `u32` count and
  records of `u32` padded path length, path bytes, `u64` relative data offset,
  `u64` length, 16 digest bytes, `u32` flags. Confirm the iOS version before
  using this reader. Reject unknown flags, encrypted/embedded formats, invalid
  names, overlaps, out-of-bounds ranges and short reads. Check each internal
  digest and independently stream SHA-256. Verify the exact clean entry set
  plus exactly the HD delta, not a hard-coded Windows public count. Confirm
  `res://native/chara.gdextension` in the extension list and byte equality of
  the three public JSONs (allow checkout line-ending conversion). Mount and
  read back the synthetic IPA sidecar in isolation using Godot too.
- Rebuild the ZIP preserving case, directory structure, executable bits,
  external attributes and compression policy. Reject unsafe entries, aliases,
  symlinks, encryption and unexpected executables. Preserve `GachaDot.pck`, add
  only the sidecar; omit all `_CodeSignature` subtrees, `CodeResources` signing
  seals and `embedded.mobileprovision`. Reject any signed binary or mismatch
  with the trusted unsigned record. Do not strip legitimate resources. Require
  every other member's uncompressed bytes and mode to match the shell.
- Reopen the completed IPA independently. Verify CRCs, manifest, paths, PCK
  SHA-256 and all embedded sizes, hashes and decodes from that final member.
  Require zero missing, extra, changed, unreadable or duplicate entries. Test
  truncated ZIP/PCK, single-byte corruption, wrong revision, wrong feature set,
  missing extension, extra file and interrupted write. Publish by same-volume
  rename only on success as local `gachadot-ios-bundled.ipa`; report aggregate
  counts, sizes and SHA-256 locally. Never send it back to GitHub.

## 4. Runtime memory and asset access

[The iOS policy](../viewer/common/ios_policy.gd) uses `OS.has_feature("ios")`.
Off-platform tests override the policy in memory, not through user data.
In sections 4-7, unprefixed runtime paths are relative to [viewer](../viewer).
After `::`, a slash separates symbols in the same file.

### Access and actual resident owners

- [bundle.gd](../viewer/common/bundle.gd) `built_in`, `remember` and
  `recalled_folder` prefer a valid saved `user://GameData` selection on iOS.
  An absent or empty choice selects available built-in data. An invalid choice
  reports an error and falls back to built-in data. `read_modules`, `check_index`,
  `check_tree` and `clip_engine` retain `indices`, `trees`, extracted layouts,
  frame placements, selectors, engine objects and module data. The temporary
  JSON DOM is not a second permanent tree, but retained placements, native
  movies and transient parse buffers cost memory. Hub reuse is shallow.
  `units_session`, `preset_clubs` and the graphical `preset_compositor` can
  survive scene changes; the latter loads another actor timeline.
- `native_tree_path` copies only embedded trees to
  `user://embedded_meta/<manifest-sha256-first-16>/<tree-sha256>.json`, checks
  links and digests and uses a temporary rename. The iOS metadata budget is
  64 MiB. Observed v2 total: 41,740,714 bytes; largest: 12,371,145 bytes.
  Count these as disk, not RAM. Measure peak heap during parsing separately.
- `DrawData.apk_assets` in [draw_data.gd](../viewer/scripts/draw_data.gd)
  recognizes embedded roots on Android and normalized embedded paths on iOS.
  Use declared paths and `FileAccess`, not directory enumeration or link
  probes in the pack. Cover `check_file`, `Bundle.read_modules/check_index`,
  [editor_screen.gd](../viewer/common/editor_screen.gd) `select_folder`,
  [preset_card_batch.gd](../viewer/customizer/preset_card_batch.gd)
  `start_leaves/decode` and [preset_thumbnails.gd](../viewer/customizer/preset_thumbnails.gd)
  `start_page`. Retain component-by-component checks on writable/external
  files. `Bundle.check_module` binds card recipes to the validated tree;
  [memory_match_assets.gd](../viewer/minigames/memory_match_assets.gd)
  `load_clips` is a separate directory-based path, not the bundled loader.
- `DrawData.use_index` aliases `textures`, `missing` and asset dictionaries;
  `mod_textures` is copied for a prepared frame. `prepare_draw_list` collects
  both items and masks. On iOS, `load_leaf` uses `ios_leaf` to reserve scratch
  space and account for decoded textures before caching them.
  `Bundle.game_plate`, `scene_leaf`, `prepare_module` also serve consumers.
  `missing` is a negative cache, not an eviction list. `gdext/src/lib.rs`
  `draw_reply` parses serialized DrawLists into Variants, so measure temporary
  strings and command arrays as well as textures.
- [ui_clips.gd](../viewer/common/ui_clips.gd) `compose`, `view_for` and
  `paint_module` keep `engines`, `views`, `requests`, `scale_bindings` and
  `frames` keyed by module/role/frame/overrides. On iOS, the command cache
  limits clip frames to 16 and panel batches to four. `screen_layer` is not
  a per-tick DrawList cache. `panel_batch` copies items and shares masks.
  `release_view` is not a full `clear`. [editor_screen.gd](../viewer/common/editor_screen.gd)
  `open_editor` passes `bundle`, editor state and `incoming_layers` before
  `_exit_tree` clears the skin. Dropping outgoing references alone is not eviction.
- [stage.gd](../viewer/scripts/stage.gd) `resize_target`, `prepare_mask`,
  `sync_view`, `display_combat` and `clear_batch` manage `batch`, pooled sprites,
  materials, a physical-size SubViewport and `mask_views` (one per used group,
  not one per sampler). [draw_list_view.tscn](../viewer/scenes/draw_list_view.tscn)
  supplies the view. [editor_stage.gd](../viewer/common/editor_stage.gd)
  `views` holds background, actor and foreground. Include portraits
  (`common/player_portrait.gd::show_slot`, `common/player_profile_art.gd::view`),
  `common/stage_picker.gd::clips`, `customizer/gallery_surface.gd::picture`,
  `customizer/object_preview.gd::paint_modal`, and offscreen modal hosts.
- [direct_view.gd](../viewer/studio/direct_view.gd) `display_combat`, `bake`,
  `finish_bake` and `show_tile` use direct sprites, temporary 2x tile targets
  up to 2048 per edge, readbacks and mipmapped `tiles` (12 per view). `flat`
  retains textures and source sprites even when hidden. `generation` guards
  stale work. [stage_layer.gd](../viewer/studio/stage_layer.gd) `paint` chooses
  offscreen for masks; `covers` populates CPU `hit_images` keyed by textures.
  [region_layer.gd](../viewer/animator/region_layer.gd) `silhouette`, `coverage`,
  `hit` and `reset_surface` add `pieces`, `silhouettes` and inherited hit images.
  Explicitly clear hit images on reset as well as repaint. Count onion layers
  in `animator/actor_view.gd::pose`.
- [studio_stage.gd](../viewer/studio/studio_stage.gd) `setup/refresh` allocate
  rows for 10 actors, 20 pets and 30 objects, layers and `photo.texture`;
  hidden rows may retain views. Export builds another world with run caching
  disabled. `studio/stage_art.gd::layout/load_anchors` retain supplementary
  layouts and anchors. [stage_actor.gd](../viewer/studio/stage_actor.gd)
  `sync_fields` loads a native `playback` per present slot, `advance` caches
  `phases` by period and blink (`MAX_PERIOD=96`), `reset_clock` clears them.
  Do not reset the native clock to prune presentation data.
- [preset_thumbnails.gd](../viewer/customizer/preset_thumbnails.gd) `lookup`
  and `present` manage ten cells per page at physical resolution. On iOS the
  card pool allows at most 20 textures and 24 MiB. `backing`, `cards`, `staged`,
  `actors`, `leaf_pool`, `mod_pool`, `baker`, `loads.results`, `retired`,
  `writer` and `to_store` also retain data. `cancel_page` retires jobs;
  `_exit_tree` joins them. [preset_card_cache.gd](../viewer/customizer/preset_card_cache.gd)
  uses `user://cache/presets`, SHA-256, PNG header checks and an 8 MiB limit
  per PNG. The iOS disk cache uses a mutex and limits owned files to 32 MiB
  and 256 entries. `configure` disables persistent cards with active mods.
- Other DrawList and texture owners: `customizer/item_visuals.gd::thumbnail`
  (`cache`, 60), `customizer/panel_controls.gd::visuals/clear_thumbnails`,
  `units/card_cache.gd::paint` (`entries`, 40), `units/button_caption.gd::tile`,
  `common/extra_slots.gd::bar_items/bar_textures`, `minigames/memory_match_assets.gd::batch/frames/show_clip`,
  `minigames/arcade_plane.gd::usagi_leaves` (`usagi_frames`, `usagi_ink`,
  `usagi_pose` and reused sprites), `gacha/result_grid.gd::sprite/clear`
  (`artwork`, `covers`, mask uniforms). `common/mod_manager.gd::texture`
  stores 64 weak references, not a cap on live mod textures.
- Include direct consumers `title/title_art.gd::hosts`, `title/title_particles.gd::picture`,
  `combat/combat_plane.gd::layer`, `minigames/arcade_screen.gd::plate/plate_view`,
  `minigames/usagi_vs_neko.gd::marker_sprites`, `common/media_page.gd::plate/backdrop`,
  `customizer/object_adjust.gd::plate`, `home/options_art.gd::status_ink`,
  `home/news_art.gd::skin` and `common/pointer_overlay.gd::Flash.skin`.
  `common/gacha_dot_theme.gd::icon` creates theme textures. `common/audio_bank.gd::read_index`
  retains `streams`, `common/font_bank.gd::load_font/load_text_fonts` retains
  `fonts/by_id`, `common/text_bank.gd::entries` keeps text. Autoloads
  `common/audio_manager.gd::bind/clear` and `common/typography.gd::bind/clear`
  can outlive scenes. Count active custom streams, glyphs, custom image decode,
  PNG staging and readbacks; do not equate compressed sizes with footprint.

### Initial 4 GB budgets and eviction contract

The measured WebP inventory is 736,628,360 encoded bytes. Summing VP8L header
width times height times four gives 10,246,852,796 base RGBA8 bytes. Halving
each dimension with floor and a minimum of one through 1x1 gives 13,652,702,832
bytes with mipmaps; the largest chain is 18,640,148 bytes. This is a hypothetical
full decode, not measured RSS. One 2000x2000 RGBA8 export image alone costs
16,000,000 bytes before copies and the render target. Never preload the set.

**Device verification required.** These engineering budgets are in MiB
(1,048,576 bytes), not Jetsam thresholds. Charge shared objects once by
identity and distinct CPU/GPU allocations separately. Limits apply
across scenes, including simultaneous candidate loads and in-flight releases.

| Pool | Initial limit and action |
| --- | --- |
| Leaf, mod and custom background textures | 192 MiB including mip levels and pinned leaves; trim unpinned LRU toward 144 MiB before loading |
| Cards, baked tiles, CPU hit images and region masks | 64 MiB total; thumbnails <= 20 entries and 24 MiB, tiles <= 4 globally and 24 MiB, hit/region copies <= 16 MiB. Prefer direct drawing over baking |
| Live color and mask targets | 160 MiB estimated attachments including temporary views; measure true allocation, retire hidden targets first, no supersampling beyond requested extent |
| Decode, upload and export scratch | 96 MiB total; reserve before work, two leaf lanes at most, one thumbnail batch plus one draining batch, one readback/writer at a time; pause prefetch while exporting |
| Reusable commands | 32 MiB estimated, 4 panel batches, 16 other clip frames, 20 item and 20 unit cards, 8 phases per actor, 16 card/arcade frame entries per family. First limit wins; evict unused entries and recompose |
| Disk, separate from RAM | Presets <= 32 MiB and 256 files, 8 MiB each, keep integrity checks. Metadata <= 64 MiB including temporaries, one live version. Count actual lengths before writes and after prune |

- Centralize lookup and touch on every hit, including direct dictionary users.
  Key by bundle generation, index path, leaf ID, density and mod revision as
  applicable. Pin every visible or in-flight item, mask and borrowed batch
  until the last consumer releases it. Revalidate/reload cached commands before
  replay. Never erase live entries from a shared dictionary; evictions are
  misses, not `missing` faults. Invalidate dependent requests, hidden sprites,
  uniforms, frame caches and stale asynchronous completions. Do not downscale
  HD, discard mipmaps, change alpha or skip masks to satisfy a budget.
- On scene handoff transfer pins before release; clear unused views, batches,
  hit images, temporary nodes, jobs and obsolete engines. On
  `NOTIFICATION_APPLICATION_PAUSED` or `NOTIFICATION_OS_MEMORY_WARNING` (verify
  delivery on device), stop producers, invalidate stale jobs, release reconstructible
  caches and hidden targets, and restore visible resources lazily on resume.
  Never purge live application state, unsaved edits or active metadata paths.
  Prune only verified owned cache files, never user content. On low space skip
  optional caching. If metadata cannot be safely staged, use direct `GFile`
  only after parity tests or fail visibly without damaging saved data.
- If the visible set alone exceeds a ceiling, stop optional work, serialize
  preparation, reclaim inactive native movies and refuse the new operation
  with a recoverable error if still over budget. A required scene that cannot
  fit fails acceptance. Measure retained Rust movies and GDScript layouts;
  lazy reopen from a verified tree path instead of duplicating idle engines.
- Instrument bytes, counts, evictions, pins, queued work, decode peaks, native
  trees, frame time and process footprint. `common/render_profiler.gd::_ready`
  disables mobile input; `common/profiler_panel.gd::memory` reports engine
  monitors, not total device footprint. Use a test build and device memory
  traces. Initial gates: <= 768 MiB steady, <= 1024 MiB peak process footprint,
  <= 32 MiB post-trim growth between warm cycles 2 and 10, no monotonic leak,
  no Jetsam, no missing textures or stale masks. Record device, OS and peaks;
  reject on termination even below these engineering budgets.

## 5. Renderer, layout and interaction

### Renderer and regression coverage

`viewer/project.godot` sets `gl_compatibility` globally and for `.mobile`,
with a Windows device workaround list. On macOS, verify compiled drivers and
linked frameworks, including OpenGLES. On a physical iOS device, record the
actual backend, startup diagnostics and shader compile/link logs. A missing
renderer blocks acceptance; do not silently switch renderers.

All three `.gdshader` files are unshaded `canvas_item` shaders. Static review
found no obvious GLES3 blocker, compute stage, storage buffer or desktop-only
primitive. This is not a compiler result.

- [color_transform.gdshader](../viewer/shaders/color_transform.gdshader):
  unassociate RGB, multiply/add/clamp, geometry alpha, UV region mask, up to
  three `SCREEN_UV` coverage samplers. Check alpha zero, low alpha, mip filtering,
  nested alignment and sampler limits at high density.
- [text_color.gdshader](../viewer/shaders/text_color.gdshader): vertex color
  varying, glyph alpha and up to three screen masks. Check font edges and tint.
- [card_mask.gdshader](../viewer/gacha/card_mask.gdshader): sampler function,
  bounds checks, two UV stencils and 127.5 coverage factor. `gacha/result_grid.gd`
  `sprite` derives UV transforms instead of relying on batched vertex positions.
  Check 2/255 alpha, rotated/scaled cards and stencil edges on device.

For Windows regression testing, run graphical ANGLE/D3D11 checks and headless
logic tests in separate isolated copies. Under [viewer/tests](../viewer/tests),
`embedded_webp.gd` checks synthetic pack reopen, equivalent mip chains and a
card stencil; `hidpi.gd` checks physical targets, filtering, masks and tint;
`swf_texts_render_gdext.gd`, `gacha_plane_gdext.gd`, `studio_pixels_gdext.gd`
and `animator_density.gd` exercise rendering paths. `angle_budget.gd` requires
graphical HD input and samples Home, editor, Memory Match and Battle targets,
frames and orphans. `scene_lifecycle_check.gd` covers eight scenes, not every
route. Keep HD-dependent tests local. Headless and Windows ANGLE cannot prove
Metal translation, device memory or touch behavior.

### Safe landscape area

[safe_area.gd](../viewer/common/safe_area.gd) fits the scene root to the
visible safe rectangle on iOS. Centering the nominal 900x500 plane in the
full window alone would leave about 91.67 units on each side of a 19.5:9
screen at height 500, but no vertical margin for the home indicator.

| Path and symbols | Layout requirements |
| --- | --- |
| [home/home_plane.gd](../viewer/home/home_plane.gd) `fit`; [home/home.gd](../viewer/home/home.gd) `fit_plane`, `align_targets` | Move plane, slot rack, top bar, tray, scene panel and hit rectangles together. Fallback nav strip is `(0,435,900,65)` |
| [customizer/customizer.gd](../viewer/customizer/customizer.gd) `fit_stage`; [editor_plane.gd](../viewer/customizer/editor_plane.gd) `fit`; `common/editor_stage.gd::frame_nominal` | Keep full-rect preview, actor registration, foreground and tools aligned; only noninteractive background may bleed |
| [studio/studio.gd](../viewer/studio/studio.gd) `fit`; [studio_plane.gd](../viewer/studio/studio_plane.gd) `AREA`, `refresh`, `_gui_input` | Parent scales plane and Animator. Preserve nominal hit boxes, blockers, mirrored panels, clean-view restore and drag inversion |
| [combat/combat_plane.gd](../viewer/combat/combat_plane.gd) `fit`, `pointer`; [minigames/arcade_plane.gd](../viewer/minigames/arcade_plane.gd) `fit` | Both use viewport visible rect; Combat sets local position, Arcade global position. Convert coordinates once. Include `minigames/arcade_menu.gd::fit` |
| `title/title.gd::fit`, `show_welcome`, `update_status` | `$Plane` is scaled; constrain separate welcome/setup and fallback controls too |
| [home/options_art.gd](../viewer/home/options_art.gd) `_ready`, `add_hit`, `activate`, `show_status`; `home/home.gd::fit_options` | Fixed local art/hits, parent scales 900x500 or offsets 864x492 by (18,8). Include choice rows, status, Advanced, media and Mods |
| `gacha/gacha_plane.gd::fit`, `units/units_plane.gd::fit`, `common/player_profile.gd::fit`, `home/news_art.gd::fit`, `common/pointer_overlay.gd::fit` | Same safe transform for secondary planes, native fallbacks and flash placement. Keep `common/game_backdrop.gd::fit` decorative only |

**Device verification required.** Check the intersection of
`DisplayServer.get_display_safe_area()` with the window in screen pixels,
convert through the inverse screen/canvas transform to parent coordinates and
intersect with visible bounds. Use `k = min(safe.w/900, safe.h/500)` and
`origin = safe.position + (safe.size - (900,500)*k)/2`. Apply once per root,
not again to children. Recompute on initial valid layout, resize, rotation,
inset changes and resume. Keep the last valid rectangle during transient zero
sizes, retry before enabling edge controls. Leave export coordinates unchanged.
Test both landscape sides, synthetic asymmetric cutouts and bottom inset,
16:9, 19.5:9 and 4:3. Assert full tappable bounds inside safe area, visual/hit
registration within one device pixel, correct drag and no double dispatch.

### IME and touch exits

[inline_field.gd](../viewer/common/inline_field.gd) passes the LineEdit or
TextEdit to [ios_editor.gd](../viewer/common/ios_editor.gd) on iOS. The editor
uses a separate canvas layer to avoid ancestor clipping, enables the virtual
keyboard on focus and provides Move, Cancel and Done controls.

- Verify that the editing surface responds to changes in
  `DisplayServer.virtual_keyboard_get_height()` while editing and on rotation.
  Intersect the unobscured window with the safe rectangle in screen pixels;
  do not subtract the bottom inset twice. Scroll or pan the editing
  surface minimally, or present a safe scrollable editor above the keyboard
  when clipping prevents movement. Keep the caret, active line and explicit
  Done/Cancel visible. Provide a movable fallback when height is unknown or
  floating; zero with hardware keyboard must not shift the scene. Restore the
  original transform, focus and painted leaf on dismissal, detach or resume.
- Preserve multiline newlines and composing text. Route Done to `finish(true)`
  once and Cancel to `finish(false)` without a deferred duplicate commit. A
  rejected value stays editable; consume outside taps on failure. Do not
  treat an IME transition as a destructive discard. Avoid emitting both a touch
  and its emulated mouse event; `pointer_overlay.gd::_input` already filters
  emulated events, while several GUI handlers require a left mouse event.
- Cover `common/player_profile.gd::begin_edit`, `customizer/panel_controls.gd::edit_text/preset`,
  `customizer/profile_page.gd::edit_detail/edit_pet/edit_code`,
  `studio/studio_plane.gd::edit_offset/input_field`, `studio/studio.gd::start_typing`,
  `animator/plane.gd::edit_field`, `common/png_export_panel.gd::_gui_input`.
  Include non-inline `customizer/panel_picker.gd::text_input`, the fallback
  code TextEdit and `customizer/customizer.tscn` Search, TextValue, Number and
  ImportText. Hide diagnostic inputs or test the same policy on fallback forms.
  Keep clipboard operations user initiated and optional.

[android_back.gd](../viewer/common/android_back.gd) `back` commits inline,
pushes Escape, routes Home and may request exit confirmation. `common/i18n.gd::_enter_tree`
installs it only on Android. Do not install it on iOS or require
`NOTIFICATION_WM_GO_BACK_REQUEST`, keyboard shortcuts, outside taps or process
quit. Reuse existing callbacks; add a visible localized safe-area action for
any state lacking one, including unavailable art and error states. Close only
the top layer. Do not bypass `Navigation.begin`, validation or settlement.

| Flow | Touch contract and audit anchors under `viewer/` |
| --- | --- |
| Welcome, Title, Home, Hub | `title/title.gd::finish_welcome/start_home/show_welcome`; `home/home.gd::return_title/close_panel/set_clean`, Restore, InfoClose and slot close; `hub/hub.gd::_ready` offers Home but also Quit and Inspector. Hide Quit and the desktop inspector on iOS; disable `hub/navigation.gd::inspector_at_launch/open_inspector` routes. `scripts/main.gd::browse/compose` use filesystem dialogs and `OS.execute` |
| Options and overlays | `home/home.gd::back_to_advanced/back_to_options/close_panel`, `home/mods_page.gd` and `common/media_page.gd` Back/Close signals. Dismiss choice list first. `home/news_panel.gd::close`, `common/player_profile.gd::close`, `common/extra_slots.gd::close`, `common/stage_picker.gd::back/close`; require Cancel on confirmation dialogs |
| Customizer | `customizer/customizer.gd::close_advanced/plane_action`, `BackHome`, `customizer/editor_plane.gd::clean` restore, `customizer/panel_picker.gd::close`, `customizer/gallery_surface.gd::dismissed`, `customizer/profile_page.gd::close`. Ensure palette, gallery, code and object dialogs expose Back/Cancel even without skin |
| Studio, Animator, export | Mirror `studio/studio.gd::_unhandled_key_input` through `activate`, `open_panel`, `set_clean`, `leave`, `studio/studio_picker.gd::back`, `animator/plane.gd::command`, `animator/animator.gd::close_editor`, `common/png_export_panel.gd::dismiss`. Require a fallback if restore geometry is missing, Cancel during work and Close on success/error |
| Other modes | `gacha/gacha.gd::act/finish_results/leave` (rates, reveal, results), `units/units.gd::act/leave` (illustration then enhance), `combat/selectors.gd` back/close, `combat/battle_art.gd::_menu/_option/_result_buttons`, `combat/combat.gd::confirm_exit`, `combat/combat_plane.gd::leave`, `minigames/arcade_menu.gd::close_shop/close`, `minigames/arcade_plane.gd::intro/open_confirm/answer/results/leave`. Keep timed transitions bounded and offer a recovery path on failure |

On a physical device, test every row with touch alone in both languages,
with and without the sidecar. Include nested modals, duplicate taps,
interrupted composition, selection, hardware keyboard and denied paste.

## 6. Lifecycle and persistence

- [audio_manager.gd](../viewer/common/audio_manager.gd) forwards focus, pause,
  resume and memory notifications to [ios_lifecycle.gd](../viewer/common/ios_lifecycle.gd).
  `play_music`, `finish_music`, `studio_transport` and `_process` handle track
  changes, passes, hold and disappearing custom tracks. Verify that interruption
  handling is idempotent. On the first `NOTIFICATION_APPLICATION_FOCUS_OUT`
  or `NOTIFICATION_APPLICATION_PAUSED`,
  capture context, track/custom ID, position, playing state, passes and hold;
  stop effects, freeze transport/ticks and inhibit new starts. Do not replay
  effects or count an interruption as completion. On `NOTIFICATION_APPLICATION_RESUMED`
  and focus return, reconcile flags in either order. Restart once, only if
  previously playing, still valid, unmuted and not held. Restore position or
  Studio time, revalidate media, handle route loss and expose manual resume if
  audio is still interrupted. No background playback.
- [save_screen.gd](../viewer/common/save_screen.gd) `mark_slots_dirty` uses
  [LocalStore.SAVE_DELAY](../viewer/common/local_store.gd) = 0.9 s.
  `_notification` already calls `flush_pending_saves_sync` on pause, app and
  window focus loss. `finish_inline_fields` can veto; protection suppresses
  implicit replacement. `common/local_store.gd::save/write_text` compares payloads,
  writes a same-directory temporary, checks flush/error, closes and renames;
  no unlink-first fallback. `Navigation.begin` also gates on preferences.
  `common/i18n.gd::_notification/flush_pending` handles dirty preferences.
  Do not rely on quit or `_exit_tree` as the first save opportunity.
- `studio/studio.gd::save/flush_pending_saves_sync` coordinates slots, Studio
  checkpoint and nested Animator; `studio/studio_state.gd::flush/_persist`
  uses a separate checksum, lock and conflict guard. `animator/animator.gd::flush`
  uses `common/animation_store.gd::write_clip` and revision checks; standalone
  Animator is a Control, not a SaveScreen. `common/player_identity.gd::save`
  checks changes. `common/profile_economy.gd::persist` writes on transaction
  except in sandbox mode. Do not duplicate receipts on resume.
- Use one interruption generation to coordinate these callbacks.
  Block new edits, finish valid fields, retain invalid drafts, flush each dirty
  independent store promptly before trimming, including standalone Animator.
  Surface pending failures on resume, preserve dirty flags and protected files,
  retry explicitly, and revalidate disk revisions after Files edits. Never
  acknowledge a failed replacement. Cancel readbacks and quiesce workers
  without waiting for another rendered frame in a suspended app. Rebuild only
  the visible scene on return; do not replay elapsed background time.

On a physical device, test repeated focus loss and pause, resume and focus
return in either order, calls, audio route changes, locking, app switching,
forced termination after a reported save, full disk, stale locks, interrupted
renames, external edits and corrupt saves. Reopen and compare slots, identity,
Studio, clips, language, economy and media. Reject unintended overwrites or
duplicate audio.

## 7. Files and export controls

Treat `user://` as the app sandbox. Verify on a physical device that the
app's `Documents/` directory is visible in Files under
On My iPhone/iPad > Gacha Dot. Verify with a sentinel written by the installed
app, read and changed in Files, then reopened by the app. Plist booleans and
the custom directory setting alone do not prove the path. If mapping differs,
provide an explicit Documents exchange adapter and retest. Never store absolute
container paths as persistent identifiers or require unrestricted OS browsing.
Treat visible files, including saves and caches if exposed, as mutable input.

1. **Game data.** On iOS, use [the sandbox data path](../viewer/common/ios_files.gd)
   instead of the native folder dialogs in `title/title.tscn`, `home/home.tscn`
   and `customizer/customizer.tscn`. In the clean shell, show instructions to copy
   a complete validated folder to `user://GameData/` in Files, then tap Reload.
   Bundled: open built-in HD by default without a picker. Explicit Use local
   data validates a candidate before switching; Use built-in clears only the
   preference. Reject stale absolute paths and links. Missing/invalid data must
   leave a usable setup screen, previous valid selection and saves intact.
2. **Mods.** Keep `user://mods/<folder>/mod.json` and manifest-relative PNGs.
   On iOS, [mods_page.gd](../viewer/home/mods_page.gd) offers Show in Files
   instructions instead of calling `OS.shell_open`. Verify directory creation,
   reload, enable/disable and reordering in [the mod manager](../viewer/common/mod_manager.gd).
   Retain `_file`, `_scan`, `reload_mods`, `_apply`, duplicate-ID, link, path,
   dimension and catalog checks. Never execute mods. On change invalidate
   affected cards and texture generations. No automatic destructive rescan.
3. **Custom BGM and backgrounds.** [custom_media.gd](../viewer/common/custom_media.gd)
   `pick` uses `DisplayServer.file_dialog_show` and `import_file` needs readable
   bytes. `common/media_page.gd::choose/file_chosen` must offer Import from
   Files: copy into `user://Imports/`, refresh a sandbox list, select, validate,
   import or Cancel. A native provider shortcut is optional only after a proven
   copy into staging. Do not retain provider URLs. Keep MP3/OGG <= 32 MiB,
   PNG/JPG/JPEG/WebP <= 16 MiB, dimensions <= 4096 per edge and <= 8,388,608
   pixels. Use existing decode, SHA-256 naming, temporary rename and `commit`
   to `user://custom_media.json`. Managed paths are `user://custom_audio/` and
   **`user://custom_bgs/` (plural)**, not `custom_bg/`. Preserve context selection,
   fallback and deletion rollback. Recheck links, hashes and sizes on reuse;
   canceled, partial or unavailable imports must not replace the current item.
4. **PNG.** `customizer/customizer.gd::export_png` blends three 1000x1000
   layers. On iOS save a unique PNG under `user://exports/` using a temporary
   file and rename. [png_export_panel.gd](../viewer/common/png_export_panel.gd)
   uses a fixed Files destination instead of a directory picker on iOS and
   displays the relative result path. Keep
   [png_sequence_exporter.gd](../viewer/common/png_sequence_exporter.gd)
   `begin/schedule_frame/read_frame/write_frame/_process/release`: unique folder,
   900x500 Studio or 1000x1000 actor, factor 1 or 2, 24/30/60 fps, at most
   600 seconds, one worker frame at a time, straight-alpha PNG and manifest
   last. Show frame count, estimate space from dimensions and duration plus
   encoding overhead and reserve, check free space before and during export,
   and fail safely on short write. Cancel on suspension, disconnect readback,
   finish the current writer safely and clean only job-owned incomplete files.
   Distinguish incomplete jobs on restart. No Photos permission required by
   this design. Keep desktop and Android pickers intact.

## 8. Release acceptance checklist

- **Windows regression tests:** use isolated copies with the iOS policy off
  and with it enabled for simulation. Cover the following cases:
  synthetic pack and invalid inputs, tiny-budget forced eviction/reload with
  pinned masks, rapid page churn, safe rectangle/hit tests and modal/IME
  callbacks. Include `viewer/tests/embedded_webp.gd`, `preset_card_cache_checks.gd`,
  `preset_thumbnails_gdext.gd`, `android_back.gd`, `editor_autosave_gdext.gd`,
  `window_close_gdext.gd`, `navigation_burst_gdext.gd`, `custom_media_gdext.gd`,
  `mods_gdext.gd`, `audio_playback_gdext.gd` and `studio_anim_export_gdext.gd`
  from the same tests directory. Recheck original Windows and Android selectors,
  exports and restart behavior. Do not claim simulated tests as device results.
- **macOS CI and local packaging:** from a clean public revision, record
  matching tools, generated preset keys, resolved pack
  path, binary architecture, extension linkage/exports, framework list, plist,
  permissions, clean-room inventory and unsigned IPA hash. Test a synthetic
  repack before local HD injection. Require the local independent 17,408-entry
  report and zero integrity failures. Neither artifact may contain a signer.
- **Physical iOS devices:** test ESign,
  AltStore, SideStore, Sideloadly and TrollStore separately on eligible devices.
  Record tool version, OS/build, device RAM, signing/installation method,
  effective identifier, nested code handling, first and second launch, upgrades,
  Files visibility, offline HD and native class checks for each. Mark untested
  or ineligible combinations explicitly; no universal compatibility claim.
  On a real 4 GB device run ten warm navigation cycles and a 30-minute soak
  with cold/warm presets, populated Studio, Animator, games, interruption and
  2x PNG export/cancel. Repeat layout on a cutout phone and iPad. Record peak
  and settled footprint, cache/disk counts, frame timing, screenshots of
  synthetic fixtures and failure reasons without uploading user content.
