# TODO

Resumed on 2026-11-27, with no Isomer dependency (Logan). Done so far: the
Swift 6 settings, `CommunicationCore` over `WebRTCHost` (signaling and data
channels), the Apple adapter, `LiveKitWebRTCHost`, tested over real WebRTC,
and the native route proved on Linux arm64. The plan and its reasons are in
`Docs/platforms.md`.

## Platforms

- **CWebRTC:** the C++ shim's C API for data channels (connections, offer
  and answer, descriptions, candidates, channels, events), compiled against
  LiveKit's prebuilt libwebrtc and merged into its `libwebrtc.a`.
- **The bundle:** a CI workflow that builds `CWebRTC.artifactbundle` from a
  pinned LiveKit release for every native triple (linux x64 and arm64,
  windows x64 and arm64, android arm, arm64 and x64), and attaches it to a
  release. `Package.swift` names it by URL and checksum.
- **`CommunicationNative`:** Swift over CWebRTC, conforming to `WebRTCHost`,
  with the core's real-WebRTC tests on Linux. Then prove Windows (its C
  runtime) and Android (a Swift SDK for Android).
- **The web test in CI:** `Tests/WebLoopback` in headless Chromium on a
  pull request (a workflow job: the wasm SDK, PackageToJS, Playwright).
- **Builds:** cross-compile for wasm and Android in CI, as well as Linux and
  macOS.

## Media

- Track primitives in `WebRTCHost` (add and remove tracks, transceivers,
  senders and receivers, remote tracks as events). Then `WebRTCConnector`
  shrinks to `LiveKitWebRTCHost`, and the per-file
  `#if canImport(LiveKitWebRTC)` guards go with it.
- Capture and rendering per platform, in the backends. Android's audio
  needs libwebrtc's JVM and context, which the app passes once.

## Consumers and release

- P2PRC moves onto Communication on the web and Android, and its own WebRTC
  glue (`ConvoHost`'s calls, `index.html`'s and `AppServices.kt`'s) goes.
- LiveKit's published xcframework again once a release includes
  webrtc-sdk/webrtc#318 (`Docs/README.md`, To do).
- The Apple backend's build and tests before a merge too: today they run in
  the release job (juicebox), Linux's on every pull request and push to main
  (.github/workflows/pr.yml, main.yml).
