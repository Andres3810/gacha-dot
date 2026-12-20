# Custom media

Custom media is a viewer feature. Game plates, typefaces and backgrounds come only from the local bundle extracted from an authorized arm64-v8a APK (SWF `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`). No APK content, AS3 code or test media is included. Importing media does not modify the bundle.

**Navigation.** Options > Advanced selects music by context. Studio > Custom BG opens the background library. Canceling the file dialog writes nothing.

**Identity and storage.** A local ID is the SHA-256 of the file bytes followed by its lowercase extension. A path cannot stand in for an ID. `user://custom_media.json` (version 1) stores `tracks` by context (`id`, `name`) and `backgrounds` by ID and name. Only import requires access to the source file. Reopening the copy requires neither a temporary permission nor a provider path. Data and settings are written to temporary files in the destination directory, then renamed. These settings are separate from editor saves, Studio, the economy, language and volume. Opening unreadable settings does not overwrite them.

**Audio.** Accept MP3 Layer III or Ogg Vorbis up to 32 MiB. Before enabling a track, check frame or page boundaries, duration and decoded samples. Play copies from `user://custom_audio/`. A context assignment overrides Global; removing it restores Global. If an assigned track disappears during playback, the mixer falls back to the original bundle role. The defeat sound still plays once. The same volume and mute settings apply before and after a track change.

**Studio.** Accept PNG, JPEG or static WebP up to 16 MiB, 4096 pixels per side and 8,388,608 pixels in total. Read the encoded dimensions before allocating the image; decoded dimensions must match. `user://custom_bgs/` holds independent copies. A sprite crops the source to cover the stage from the center without stretching, behind the entities and 25649. It does not add a viewport or change update modes. The original selector still uses 25165.

**Persistence.** Without a custom background, the scene keeps its existing format: 403 tokens for the live scene, 1163 per memory and 15 memories. The document may include `custom_bg` for the live scene. Only a memory with an image appends an ID token. The checksum covers the reference. Reject a malformed ID. A valid ID with a missing file is not corruption: use background 1. Pausing and closing use the same synchronous Studio flush. The library does not duplicate scenes or characters.
