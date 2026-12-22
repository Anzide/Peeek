# WordLens

[简体中文](README.zh-CN.md)

A menu bar dictionary for macOS 26 and later. Point at a word anywhere on screen and hold ⌘ to see its definition in the macOS dictionary panel. There is nothing to select or copy, so it also works on images, PDFs and video subtitles. Protected video, very small text and low-contrast text may not be recognized.

## Use

- **Trigger**: hold Command, Option, Control or Shift for 200–1200 ms, or record a global shortcut. **Side** limits the held key to the left or right one. Pressing another key, clicking or scrolling cancels the lookup.
- **Pronunciation**: click the speaker button beside the highlighted word, or turn on **Auto-play pronunciation**. American and British accents are available.
- **Dictionaries**: choose them in the settings of the macOS Dictionary app.
- **Language**: the interface is in English, Simplified and Traditional Chinese, Japanese, Korean, French, German, Spanish, Brazilian Portuguese, Italian and Russian. It follows macOS, and can be set per app in System Settings → General → Language & Region.

| Voice | Recordings | Words are sent to |
|---|---|---|
| Oxford (default) | Oxford Dictionaries, human | Google |
| Wiktionary | Wikimedia Commons, human | Wikimedia |
| Youdao | Youdao Dictionary | Youdao |
| Google | Google Translate, synthetic | Google |
| macOS (offline) | macOS voice, synthetic | Nobody |

The macOS voice takes over when a source has no recording, or does not deliver one within 1.5 seconds. It uses an enhanced or premium voice if one is installed. The Oxford, Youdao and Google addresses are not documented by their owners and may stop working. Their recordings belong to their owners and are not part of this project.

## Privacy

WordLens needs the Screen Recording permission. It reads up to 540 × 150 points around the pointer during a lookup, only in memory. It does not store looked-up words, record audio, read typed text or use the clipboard. Its only network requests are for recordings from the selected online voice. The macOS dictionary panel may load online content of its own.

## Build

Requires Xcode with the macOS 26 SDK or later.

```sh
./build.sh                              # build/WordLens.app
./test.sh                               # unit tests and translation checks
./test.sh --integration --online        # also text recognition, the dictionary and online voices
```

The app is signed ad hoc by default, so macOS may ask for the permission again after each build. Set `SIGN_IDENTITY` to a local signing identity to avoid this. `./test-screen.sh` tests a real capture and needs that identity and the permission.

## How it works

A timer samples the modifier keys and the [Quartz event counters](https://developer.apple.com/documentation/coregraphics/cgeventsource/counterforeventtype%28_%3Aeventtype%3A%29). After the hold, [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager) captures the area, Vision recognizes the text and NaturalLanguage splits it into words. [NSView.showDefinition](https://developer.apple.com/documentation/appkit/nsview/showdefinition%28for%3Aat%3A%29) then shows the dictionary panel from a transparent window.

## License

[MIT](LICENSE)
