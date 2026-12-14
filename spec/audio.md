# Audio assets, playback events and interchange format

**Scope.** Static inspection of SWF SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. The [inventory by CharacterID](audio-inventory.tsv) contains interoperability data, not recordings. A class name, the construction of an instance and a playback call are three distinct pieces of evidence. Roles are keys defined by the port, not game filenames.

## Complete inventory

The stage and the 11.892 sprites, including their nested controls, were toured. The definitions were crossed with the 27 tags `SymbolClass` and, in a second independent reading, with the decompressed binary tag directory.

| Tag | Count | Meaning |
|---|---:|---|
| `DefineSound` | 73 | **21 IDs to 93**, all with an exported `Sound` class. |
| `StartSound`, `StartSound2`, `DefineButtonSound` | 0 of each | No ID with declarative timeline or button shot. A frame method can ask for the sound by code. |
| `SoundStreamHead` / `SoundStreamHead2` / `SoundStreamBlock` | 0 / 11.893 / 0 | One header of type 2 on the stage and one header per sprite; all equal, with zero stream samples per block. **No** are 11.893 tracks, nor audible flow. |

For **each** row of inventory: **2 source codec (MP3)**, `SoundSize` **16 bits**, no timeline reference. The sample size is that declared by SWF, **no** the bitrate of the MP3. There are 65 stereo to 44.100 Hz, two monkey to 44.100 Hz and six monkey to 22.050 Hz. `sample_count` is per channel; `seconds` is that count divided by `sample_rate`, rounded to the millisecond (0,287 to 112,536 s). It does not include repetitions or suppose that the MPEG padding should be heard.

`instance=1`: Explicit construction in `MainTimeline.frame1` (69). `instance=0`: this construction was not accredited (4). A row with `-` indicates **UNVERIFIED** for category and shooting. Result: **8 BGM, 42 SFX and 23 without** accredited role. Classification requires class -> instance correspondence -> direct call, or dynamic domain selector limited -> instance -> called.

## When background music is requested

`MainTimeline.musicplayer` handles pending change (`musicplay` in 2) if music is enabled. It stops the previous music channel, selects `musicpick`, requests start in 0 with **999** repeat parameter and disarms the change. An infinite loop is not affirmed or the position is retained when restarted.

| Selector | ID / symbol | Accredited request |
|---:|---|---|
| 1 | 30 `titlemusic` | `main` input (6 frame). `exittitle` passes to Home without rebooting. Home (11) and its Customizer panels do not choose a BGM of their own: in this route they retain the channel. There is also explicit return to 1 from gacha, arcade results and combat exit branches. |
| 2 | 65 `gachamusic` | Pull that continues to `pull` in `gachabt1x`, `gachabt2x` or `gachabt3x`; not the mere fact of displaying the selector. |
| 3 | 91 `battlemusic` | Usagi vs Neko (`ladogame`, 74); base selection of History/Torre. |
| 4 | 90 `battlemusic2` | Lemo & Yuni Dance (70), Mascot Whack (72) and basic training selection. |
| 5 | 85 `bossmusic` | Specific branches of History/Torre in `enemysetup` and base selection of Shadows. Not every enemy called boss implies this clue. |
| 6 | 84 `bossmusic2` | Shadows, selections 1, 22 and 23; secret encounter, selection 1. |
| 7 | 77 `cutscenemusic` | Memory Match (76) and kinematics (78) for odd selections 1 to 17. |
| 8 | 76 `cutscenemusic2` | Remaining branch of the kinematics selector in 78. |

In combat, `enemysetup` call the player on the **first wave**: choosing a value does not mean playing on each wave. In `gammeover_11648` arcade you can see the return to Home/Games (1) from retrying (no restart request). In defeat the music stops and a short conditioned effect is demanded **by music**, not for SFX. In `handleDeactivate` the music channel is stopped if it is enabled and all three referenced effects channels are stopped. `handleActivate` assembles a change and calls back to the selector.

## Sound effects by event

The following references are public names and **physical frames of** clips, not text positions. Observed orders use 0 startup and **1** repeat parameter, other than 999 BGM. An exact audible duration is not inferred from these arguments.

| Event and point of evidence | CharacterID requested |
|---|---|
| UI action accepted, e.g. `adddetails_11256.colorbtx`, `colorwheelbox_11297.mainbtx`; `closebtx`/`closebtxa` closure of those classes | **80** `clickxx`; **29** `clickclose` closure. It doesn't generalize to all buttons. |
| Memory Match: `cardchoicego`, valid choice; `checkcards`, pair solved | Turn **82**; pair **81**. No other specific effect of a failed partner was accredited. |
| Dance: `updateleftdance` / `updaterightdance`; `danceloop` | Correct note **71** (no 53); error or timeout **54**; round completed **53**. |
| Whack: `whackloop`, target touch | Status 1 **89**, another non duck target **28**; duck **41 on both branches** of the variant draw. Do not assign **40** by name. |
| Usagi: `ladoshoot`, `ladoreload`, `ladocomeshoot_11696.frame37`, `ladoorunnin_11672.frame6` | Shooting **55**, charging **56**; the two clips require **55** and **71**, respectively. Do not assign **57** to boost by similarity. |
| End arcade `gammeover_11648.frame3`; victory / defeat `battlecomplete` | Result arcade or win **64**; defeat **72** in the music channel, without the BGM loop. **64** also in `watchadz_11321.revealprize`. |
| `fightstarttran_11787`: Input and Wave Advance | 1/2/3 wave: **26/25/24** wave. In the initial 1 wave input, the other branch of `bosson` 1 chooses **24**. **25** is reused in `watchadz_11321.spinbtx`. |
| `playhitsound`, `playcritsound`, `summonsfx` | Impact, variants 1/2/3 -> **62/61/60**; critical, 1/2 -> **79/78**; invocation, 1/2/3 -> **35/34/33**. The variant is drawn before the SFX gate. |
| `playsfx`, armed request and selector `sfxchoice` from 1 to 12, in order | **63, 92, 32, 21, 69, 50, 39, 74, 86, 48, 31, 58**. `dodmg` also requests **63** in the curing branch. |
| `summoneffects_11726`, frame callbacks | 200 -> **49**; 201/205/210 -> **39**; 257 -> **67**; 260/271 -> **69**; 264/365/427 -> **68**; 390 -> **31**; 391/393/395 -> **58**. They're not `StartSound` tags. |
| `dropsfxcheck` boot (gate at once), `resultsupdate` level rise, `enhancescreen_11446` upgrades (`skillbtx`, `enhancego`, `awakengo`) | **71**, **52**, **51**, respectively. |

## Options and saved settings

`mutesfx` and `mutemusic` are independent: **1 enabled, 2 silenced**, initially 1. `MainTimeline` and `optionns_11796` buttons change RAM. Silence BGM stops the channel; reactivate requests it directly **30**. Silence SFX prevents new conditional orders, does not amount to a global command to stop all sounds. When reactivating SFX, `MainTimeline.sfxbtx` asks for the click; in the panel's homonymous method the internal click condition is not met in that branch.

`savex` serializes SFX and music in `gachaclub_save`, `data.mainstring`, tokens **10 and 11** (zero base); `frame5` restores both. It is **logic** persistence of flags, not evidence that each touch immediately writes to disk. `myTransform` declares volume **0,7** and `playcritsound` assigns it to the critical channel. It is not master volume, nor a slider or a spatial attenuation. See [save contract](save-format.md).

## Files, validation and fallback behavior

The [bundle v1](bundle-format.md) declare `modules.audio.index`; the [v1 index](audio-manifest.schema.json) list **all** the definitions in `sounds`even those not classified or exportable. `source_swf_sha256` identifies the SWF Original. `tag_counts` Count all seven guys even if they're worth zero. `timeline_ref` indicates declarative reference (`StartSound`, `StartSound2` or button), not that the appeal has been heard. `category` y `role` are null without attribution; only assigned to the audited hash. A role identifies the resource, does not limit to a single event its possible uses.

- FFDec 26.6.0 nightly 3758, `SoundExporter` in `MP3_WAV` mode, no player. 2 Codec -> **MP3 direct**, without the initial SWF prefix; the 73 files matched byte-byte with the original MPEG load, including 57 final ID3v1. PCM (0/3) and ADPCM (1) -> **RIFF/WAVE PCM**, no PCM raw with another extension. No OGG request or external transcoding.
- `file` is **relative to the** index and must be exactly the ID decimal followed by `.mp3` or `.wav`. The header and hash SHA-256 describe the exported bytes. The reader checks version, SWF hash between documents, ID uniqueness, existence and containment of routes, hash and effective format. No media file is part of this specification.
- For another codec, the tag metadata is retained with `diagnostic: unsupported_codec`, without fictitious file or hash. `stream_status` distinguishes `absent`, `headers_only` and `unsupported_blocks`: Counted blocks are not exported as if they were event sounds. A bug reading a sound that should be exported, a non-existent `StartSound` destination or a declared corrupt **file is** error, not a silent degradation.
- No module: silent game, without blocking UI, logic, RNG or progress. Without a role or explicit diagnosis: omit only that request, without replacing it with another ID. Do not try to guess a track from its duration, name or screen.
- Godot **4.7.2**: Local check with `AudioStreamMP3.load_from_file` / `AudioStreamWAV.load_from_file` and headless sample reading, without editor import: **73/73** actual MP3 and the three supported synthetic test resources (MP3, PCM and ADPCM converted). This validates the exchange format, not the mix of the original.

## Unverified behavior

- Playback event of the **23** non-rolling inventory IDs; 19 are built and for `preview1`, `preview2`, `preview3`, `buffx` is not credited directly. Absence of accredited call does not mean that a resource should be deleted.
- BGM exclusive to the Customizer, an effect for all button, association of all animation to a specific skill or undocumented shots in tables.
- Exact mix of Flash/AIR, simultaneity, priority, clipping, physical panning/attenuation, latency, audible position when suspending, continuity without gaps and repetitions really heard. No speaker output or physical writing of the save was measured. No game code was executed for this audit.
