# Development

## Build

Requires Xcode with the macOS 26 SDK or later.

```sh
./build.sh                              # build.noindex/WordLens.app, for this Mac's processor
./package.sh                            # build.noindex/WordLens.dmg, for Apple silicon and Intel
./test.sh                               # unit tests and translation checks
./test.sh --integration --online        # also text recognition, the dictionary and online voices
```

The app is signed ad hoc by default, so macOS may ask for the permission again after each build. Set `SIGN_IDENTITY` to a local signing identity to avoid this. `./test-screen.sh` tests a real capture and needs that identity and the permission.

## How it works

A timer samples the modifier keys and the [Quartz event counters](https://developer.apple.com/documentation/coregraphics/cgeventsource/counterforeventtype%28_%3Aeventtype%3A%29). After the hold, [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager) captures the area, Vision recognizes the text and NaturalLanguage splits it into words. [NSView.showDefinition](https://developer.apple.com/documentation/appkit/nsview/showdefinition%28for%3Aat%3A%29) then shows the dictionary panel from a transparent window.

## Voices

| Voice | Recordings | Words are sent to |
|---|---|---|
| Oxford (default) | Oxford Dictionaries, human | Google |
| Wiktionary | Wikimedia Commons, human | Wikimedia |
| Youdao | Youdao Dictionary | Youdao |
| Google | Google Translate, synthetic | Google |
| macOS (offline) | macOS voice, synthetic | Nobody |

The macOS voice takes over when a source has no recording, or does not deliver one within 1.5 seconds. The Oxford, Youdao and Google addresses are not documented by their owners and may stop working. Their recordings belong to their owners and are not part of this project.
