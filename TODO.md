# Radio TODO

## Casting
- [ ] Audio-only casting to Chromecast devices (JBL soundbar, etc.) — YouTube channels and audio streams should cast audio without requiring video support
- [ ] Chromecast-only devices not available via AirPlay — need a cast-audio path that extracts audio from HLS and sends to Cast receiver

## Browser Extension
- [ ] `location.href = "radio://..."` unreliable for triggering URL scheme — consider `chrome.tabs.create` + auto-close, or native messaging
- [ ] Stream detection not reliable — some pages don't expose stream URLs in XHR/fetch interception or DOM scanning (dynamically loaded players, Web Audio API, MSE blobs)
- [ ] antena3.ro/live — local playback works, casting fails (finds 2 streams, neither casts)

## Testing and CI
- [ ] Test target imports only `RadioCore`; the AppKit-facing shipped surface (`StreamProbe`, `CastProxy`, `HeaderProxy`, the app's `StreamStore`) is still un-importable — pull more logic into `RadioCore` (the pattern used by `StreamSafety`, `PortAllocator`, `ToolLocator`) until it is
- [ ] `QRExportTests` re-implements the `radio://add` query parser to check round-tripping; move that parse into `RadioCore` so the test drives production code instead of a copy
- [ ] No CI: a workflow needs a macOS runner, which is an owner decision (cost). Locally: `make test`
