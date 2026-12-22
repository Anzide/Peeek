import AVFoundation
import Cocoa
import CoreServices

func check(_ yes: Bool, _ label: String) {
    print(yes ? "PASS" : "FAIL", label)
    if !yes { exit(1) }
}
var h = Hold()
func sample(_ now: Double, _ flags: CGEventFlags = .maskCommand, action: Bool = false, serial: UInt32 = 1) -> Bool {
    h.update(flags: flags, target: .command, now: now, delay: 0.4, changes: serial, interrupted: action)
}
check(!sample(0) && !sample(0.3) && !sample(0.35, []), "short tap")
check(!sample(1) && sample(1.41) && !sample(2) && !sample(2.1, []), "hold fires once")
check(!sample(3) && !sample(3.2, action: true) && !sample(4) && !sample(4.1, []), "key, click or scroll cancels hold")
check(!sample(5, [.maskShift, .maskCommand]) && !sample(6) && !sample(7) && !sample(7.1, []), "chord cannot re-arm")
check(!sample(8) && !sample(8.5, serial: 3) && !sample(9, []), "modifier change between samples")
check(!sample(10, [.maskAlphaShift, .maskCommand]) && sample(10.5, [.maskAlphaShift, .maskCommand]), "Caps Lock")
func sided(_ now: Double, _ side: Side, _ pressed: Set<Side>) -> Bool {
    h.update(flags: pressed.isEmpty ? [] : .maskCommand, target: .command, now: now, delay: 0.4, changes: 1,
             interrupted: false, side: side, pressed: pressed)
}
_ = sample(11, [])
for (side, other, t) in [(Side.left, Side.right, 20.0), (.right, .left, 30.0)] {
    check(!sided(t, side, [side]) && sided(t + 0.5, side, [side]) && !sided(t + 1, side, []), "\(side) key fires")
    check(!sided(t + 2, side, [other]) && !sided(t + 3, side, [other]), "\(other) key ignored when \(side) is chosen")
    check(!sided(t + 4, side, [side]) && !sided(t + 5, side, [side]) && !sided(t + 6, side, []), "\(side) blocked until release")
    check(!sided(t + 7, side, [.left, .right]) && !sided(t + 8, side, [side]) && !sided(t + 9, side, []), "both keys cancel, \(side)")
}
let r = Region(point: CGPoint(x: -1, y: 1198), screen: CGRect(x: -1800, y: 200, width: 1800, height: 1000), primaryHeight: 900)
check(r.capture == CGRect(x: -540, y: -300, width: 540, height: 150) && r.cursor == CGPoint(x: 539, y: 148), "secondary display corner")
let testText = "Hello, don't panic!"
check(Recognition.words(in: testText).map {String(testText[$0])} == ["Hello", "don't", "panic"], "token boundaries")
func file(_ word: String, _ accent: Accent = .american) -> String? {
    VoiceSource.oxford.url(for: word, accent: accent)?.lastPathComponent
}
check(file("Control") == "xcontrol--_us_1.mp3" && file("Company", .british) == "company--_gb_1.mp3" && file("don't") == nil, "Oxford address")
check(VoiceSource.allCases.allSatisfy { $0.url(for: "苹果", accent: .american) == nil && $0.url(for: "a&b/../x", accent: .american) == nil }
    && VoiceSource.youdao.url(for: "Don’t", accent: .british)?.absoluteString.hasSuffix("audio=don't&type=1") == true, "only plain words go online")
check(["苹果": "zh-CN", "りんご": "ja-JP", "사과": "ko-KR", "яблоко": "ru-RU", "apple": "en-GB"]
    .allSatisfy { Speaker.language(of: $0.key, accent: .british) == $0.value }, "voice language")
if CommandLine.arguments.contains("--online") {
    for source in VoiceSource.allCases where source != .system {
        for accent in Accent.allCases {
            var request = URLRequest(url: source.url(for: "water", accent: accent)!)
            request.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: request)
            let player = try? AVAudioPlayer(data: data)
            let seconds = player?.duration ?? 0
            check(player?.prepareToPlay() == true && seconds > 0.2 && seconds < 5, "\(source) \(accent) \(String(format: "%.2f", seconds)) s")
        }
    }
}
if CommandLine.arguments.contains("--integration") {
    let src = CGEventSourceStateID.combinedSessionState
    for t: CGEventType in [.flagsChanged,.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown,.scrollWheel] {
        print(t.rawValue,CGEventSource.counterForEventType(src, eventType:t),CGEventSource.secondsSinceLastEventType(src,eventType:t))
    }
    let s = "screen" as CFString
    check(DCSCopyTextDefinition(nil, s, CFRange(location:0,length:6))?.takeRetainedValue() != nil, "macOS Dictionary")
    let size = CGSize(width:540,height:150)
    for (text, word, fontSize, dark) in [("Read this sentence carefully.", "sentence", 14, false),
        ("Read this sentence carefully.", "carefully", 20, true), ("打开苹果词典查单词", "苹果", 22, false)] {
        let ctx = CGContext(data:nil,width:1080,height:300,bitsPerComponent:8,bytesPerRow:0,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: 2, y: 2)
        ctx.setFillColor((dark ? NSColor.black : .white).cgColor)
        ctx.fill(CGRect(origin:.zero,size:size))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:CGFloat(fontSize)),.foregroundColor:dark ? NSColor.white : NSColor.black]
        (text as NSString).draw(at: CGPoint(x:60,y:60),withAttributes:attrs)
        NSGraphicsContext.restoreGraphicsState()
        let prefix = String(text[..<text.range(of:word)!.lowerBound])
        let x = 60 + (prefix as NSString).size(withAttributes:attrs).width + (word as NSString).size(withAttributes:attrs).width * 0.5
        let image = ctx.makeImage()!
        let hit = try Recognition.find(in:image,size:size,at:CGPoint(x:x,y:60+CGFloat(fontSize)/2))
        print(word, hit as Any)
        check(hit?.word == word, "Vision at \(fontSize)pt")
        check(try Recognition.find(in:image,size:size,at:CGPoint(x:10,y:120)) == nil,"ignore empty space")
    }
}
