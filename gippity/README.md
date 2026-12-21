# Gippity

Gippity is a Lua chat app for CC: App and CC:Tweaked. The CC: App mod runs
inference locally through Java and Rust JNI. It uses the Allison MTLM Q8
checkpoint for chat and Burn to run the LightArt DiT for transparent
16×16 pixel-art sprites.

## Open Gippity

Gippity is installed like any other companion app, not force-seeded by the
mod. Pick one:

- **App store** (https://cc-app-store.web.app) → Gippity → Install.
- **Sync script**: `.dev/install-app.sh "$HOME/Documents/curseforge/minecraft/Instances/CraftOS"`
- **Folder drop**: copy this folder to `<profile>/cc-apps/apps/gippity/`.

The mod provides the inference bridge and the asset downloader; the ~17 MB of
inference assets (models plus the native library for your OS/architecture)
download on first use and are cached in `cc-apps/.gippity/` under the
profile, verified by SHA-256 before they load. Opening Gippity starts the
download; the chat shows progress if you message before it finishes. After
the first download the app also works offline. The Lua app uses the CC: App
client bridge and needs no service process, HTTP port, or server
configuration change.

Open a powered-on computer at the CraftOS shell, press **F8**, then choose
**Gippity** from the home screen or **App Store → Gippity → Open**.
Type a message or enter
`/draw red potion bottle` to see a sprite in the chat. Enter `now blue`
to redraw the last subject with the same seed and a new color. Use `/save`
to export the original PNG to `/gippity/sprites/` on the computer. The
inline preview uses the computer's palette. Scroll with the mouse wheel or
Page Up and Page Down. Use `/clear` to reset and `/quit` to return to the
shell.

## Build

From `mod/cc-app` in the workspace, use Java 21 and Rust 1.89 or newer.

```sh
./gradlew build
```

The inference assets are in `mod/cc-app/gippity/models/`. They include the
two trained checkpoints, tokenizers, DiT configuration, checksums, and the
llama2.c notice. The tensor implementation was adapted from
`aimakermod/native`. The chat model uses the template and persona of the
Allison checkpoint.

The downloadable bundle (models + per-platform natives + SHA-256 manifest)
is assembled with `mod/cc-app/gippity/publish-assets.sh` into this repo's
`gippity-assets/` folder (served by raw.githubusercontent.com, tag-pinned).
Prebuilt native libraries live in `mod/cc-app/gippity/natives-dist/` (one
directory per `<platform>-<arch>`); see its README for rebuild instructions.
The jar itself never contains them again — that is the point of the
on-demand download.
