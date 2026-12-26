import AppKit
import ImageIO
import UniformTypeIdentifiers

let canvas = CGRect(x: 0, y: 0, width: 1320, height: 2868)
let fonts: [(locale: String, name: String, size: CGFloat, tracking: CGFloat)] = [
    ("ko", "AppleSDGothicNeo-ExtraBold", 116, -3.8),
    ("en", "SFProDisplay-Bold", 110, -2),
    ("ja", "HiraginoSans-W7", 100, -3),
    ("zh-Hans", "PingFangSC-Semibold", 112, -2),
    ("zh-Hant", "PingFangTC-Semibold", 112, -2),
]

typealias Style = (top: Int, bottom: Int, ink: Int, accent: Int, emphasis: String, scale: CGFloat, degrees: CGFloat)
let styles: [Style] = [
    (0xEBE7FF, 0xAD9EFF, 0x171331, 0x6041DE, "스와이프", 0.748, 3),
    (0xFFEDEE, 0xFFB099, 0x30171E, 0xD33545, "비슷한 사진", 0.782, 0),
    (0x14162B, 0x425498, 0xFFFFFF, 0x97CFFF, "용량순", 0.805, 0),
    (0xFFF2CF, 0xFFCE77, 0x33220D, 0xBB5300, "테마별", 0.797, 0),
    (0xDCF7FF, 0x82CAFA, 0x0C2034, 0x0064B9, "장소별", 0.754, -2.5),
    (0x133637, 0x25877D, 0xFFFFFF, 0x78F5C8, "위젯", 0.751, 0),
]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha
    )
}

struct Label {
    let line: CTLine
    let position: CGPoint

    init(
        _ text: String, font: NSFont, tracking: CGFloat, style: Style? = nil,
        y: CGFloat, width: CGFloat, id: String
    ) {
        guard !text.contains(where: \.isNewline) else { fail("\(id): 제목은 줄바꿈 없이 한 줄로 쓰세요.") }
        guard text == text.trimmingCharacters(in: .whitespaces) else { fail("\(id): 제목 앞뒤 공백을 지우세요.") }
        let label = NSMutableAttributedString(string: text, attributes: [
            .font: font, .kern: tracking, .foregroundColor: NSColor(cgColor: rgb(style?.ink ?? 0xFFFFFF))!,
        ])
        if let style, let range = text.range(of: style.emphasis) {
            let accent = NSColor(cgColor: rgb(style.accent))!
            label.addAttribute(.foregroundColor, value: accent, range: NSRange(range, in: text))
        }
        line = CTLineCreateWithAttributedString(label)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !bounds.isEmpty else { fail("\(id): 제목에 보이는 글자가 없습니다.") }
        guard bounds.width <= width, bounds.height < 190 else {
            fail("\(id): 제목이 너무 큽니다. 너비 \(Int(width))px 이하, 높이 190px 미만으로 줄이세요.")
        }
        position = CGPoint(x: (canvas.midX - bounds.midX).rounded(), y: (y - bounds.midY).rounded())
    }

    func draw(in context: CGContext) {
        context.saveGState()
        context.textPosition = position
        CTLineDraw(line, context)
        context.restoreGState()
    }
}

let sizeLabel = Label(
    "580 MB", font: .systemFont(ofSize: 95, weight: .bold), tracking: -3, y: 499, width: 430, id: "3번 용량"
)

struct Slide {
    let number: Int
    let path: String
    let style: Style
    let title: Label
    let screen: CGRect
    let body: CGRect
    let rotation: CGAffineTransform

    init(locale: String, index: Int, text: String, font: NSFont, tracking: CGFloat) {
        number = index + 1
        let id = "\(locale)/\(number)"
        path = "\(id).png"
        style = styles[index]
        title = Label(text, font: font, tracking: tracking, style: style, y: 2650, width: 1190, id: id)

        let width = canvas.width * style.scale
        screen = CGRect(
            x: canvas.midX - width / 2, y: 125 + (0.805 - style.scale) * 1150,
            width: width, height: canvas.height * style.scale
        )
        body = screen.insetBy(dx: -25, dy: -25)
        rotation = CGAffineTransform(translationX: body.midX, y: body.midY)
            .rotated(by: style.degrees * .pi / 180)
            .translatedBy(x: -body.midX, y: -body.midY)
        let box = body.applying(rotation)
        guard box.minY > 70, box.minX > 40, box.maxX < canvas.width - 40, box.maxY < 2500 else {
            fail("\(id): 회전한 기기 테두리가 여백이나 제목 영역을 침범합니다.")
        }
    }

    func draw(in c: CGContext, shot: CGImage) {
        let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [rgb(style.top), rgb(style.bottom)] as CFArray, locations: [0, 1]
        )!
        c.drawLinearGradient(
            gradient, start: CGPoint(x: 240, y: canvas.height), end: CGPoint(x: 1030, y: 0),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        title.draw(in: c)
        c.saveGState()
        c.concatenate(rotation)
        floating(c, body, 171, rgb(0x111117))
        for (inset, tone): (CGFloat, CGFloat) in [(2, 0.58), (5, 0.27), (8, 0.035)] {
            c.addPath(frame(body.insetBy(dx: inset, dy: inset), 171 - inset))
            c.setFillColor(CGColor(gray: tone, alpha: 1))
            c.fillPath()
        }
        c.addPath(frame(screen, 146))
        c.clip()
        c.draw(shot, in: screen)
        c.restoreGState()

        switch number {
        case 1:
            badge(c, CGPoint(x: 241, y: 1227), keep: false)
            badge(c, CGPoint(x: 1105, y: 930), keep: true)
        case 2:
            detail(c, shot, CGRect(x: 0, y: 338, width: 81, height: 80), CGPoint(x: 276, y: 1100), 404, 49, 10, 12)
            detail(c, shot, CGRect(x: 166, y: 338, width: 80, height: 80), CGPoint(x: 1037, y: 1110), 408, 49, -10, 12)
            detail(c, shot, CGRect(x: 83, y: 338, width: 81, height: 80), CGPoint(x: 655, y: 1050), 453, 52, 0, 12)
        case 3:
            detail(c, shot, CGRect(x: 0, y: 88, width: 164, height: 196), CGPoint(x: 365, y: 625), 568, 47, 5, 8)
            detail(c, shot, CGRect(x: 0, y: 287, width: 164, height: 195), CGPoint(x: 948, y: 596), 562, 47, -4, 8)
            floating(c, CGRect(x: 422, y: 421, width: 476, height: 156), 78, rgb(0x135CE3), depth: 0.7)
            sizeLabel.draw(in: c)
        case 4:
            detail(c, shot, CGRect(x: 14, y: 92, width: 257, height: 118), CGPoint(x: 660, y: 1910), 1118, 74, 0, 6)
        case 5:
            detail(c, shot, CGRect(x: 15, y: 181, width: 115, height: 113), CGPoint(x: 365, y: 1690), 536, 24, 5, 19)
            detail(c, shot, CGRect(x: 203, y: 181, width: 114, height: 113), CGPoint(x: 938, y: 1645), 535, 24, -5, 19)
        default:
            detail(c, shot, CGRect(x: 24, y: 72, width: 282, height: 293), CGPoint(x: 660, y: 1808), 1174, 92, 0, 0)
        }
    }
}

func frame(_ area: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: area, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func floating(_ c: CGContext, _ r: CGRect, _ radius: CGFloat, _ fill: CGColor, depth: CGFloat = 1) {
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -24 * depth), blur: 55 * depth, color: rgb(0x161224, 0.34))
    c.setFillColor(fill)
    c.addPath(frame(r, radius))
    c.fillPath()
    c.restoreGState()
}

func detail(
    _ c: CGContext, _ shot: CGImage, _ src: CGRect, _ center: CGPoint, _ width: CGFloat, _ radius: CGFloat,
    _ angle: CGFloat, _ border: CGFloat
) {
    c.saveGState()
    c.translateBy(x: center.x, y: center.y)
    c.rotate(by: angle * .pi / 180)
    let h = width * src.height / src.width
    let dest = CGRect(x: -width / 2, y: -h / 2, width: width, height: h)
    floating(c, dest.insetBy(dx: -border, dy: -border), radius + border, rgb(0xFFFFFF))
    c.addPath(frame(dest, radius))
    c.clip()
    let crop = src.applying(CGAffineTransform(scaleX: 4, y: 4))
    c.draw(shot.cropping(to: crop)!, in: dest)
    c.restoreGState()
}

func badge(_ c: CGContext, _ center: CGPoint, keep: Bool) {
    c.saveGState()
    c.translateBy(x: center.x, y: center.y)
    c.rotate(by: (keep ? -12.0 : 12.0) * .pi / 180)
    floating(c, CGRect(x: -117, y: -117, width: 234, height: 234), 117, rgb(0xFFFFFF), depth: 0.68)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(18)
    c.setStrokeColor(rgb(keep ? 0x0BB881 : 0xFE455A))
    if keep {
        c.move(to: CGPoint(x: -49, y: 0))
        c.addLine(to: CGPoint(x: -14, y: -37))
        c.addLine(to: CGPoint(x: 51, y: 39))
        c.strokePath()
    } else {
        c.setLineWidth(12)
        c.strokeLineSegments(between: [
            CGPoint(x: -50, y: 37), CGPoint(x: 50, y: 37), CGPoint(x: -15, y: 56), CGPoint(x: 15, y: 56),
        ])
        c.move(to: CGPoint(x: -38, y: 34))
        c.addLine(to: CGPoint(x: -32, y: -42))
        c.addQuadCurve(to: CGPoint(x: -21, y: -52), control: CGPoint(x: -32, y: -52))
        c.addLine(to: CGPoint(x: 21, y: -52))
        c.addQuadCurve(to: CGPoint(x: 32, y: -42), control: CGPoint(x: 32, y: -52))
        c.addLine(to: CGPoint(x: 38, y: 34))
        c.strokePath()
        for x in [-11, 11] {
            c.move(to: CGPoint(x: x, y: 10))
            c.addLine(to: CGPoint(x: x, y: -24))
            c.strokePath()
        }
    }
    c.restoreGState()
}

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fail("캡처를 읽을 수 없습니다. \(url.path)")
    }
    guard image.width == Int(canvas.width), image.height == Int(canvas.height) else {
        fail("1320×2868 캡처가 필요합니다. \(url.path)")
    }
    return image
}

func render(_ url: URL, size: CGSize = canvas.size, paint: (CGContext) -> Void) {
    guard let context = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { fail("이미지를 만들 수 없습니다. \(url.path)") }
    context.interpolationQuality = .high
    paint(context)
    guard let image = context.makeImage(),
          let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fail("이미지를 만들 수 없습니다. \(url.path)") }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { fail("PNG를 저장할 수 없습니다. \(url.path)") }
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.isEmpty || args.count == 2 else {
    fail("사용법: python3 scripts/check_store.py [--render 캡처_폴더 새_출력_폴더]")
}
let input = FileHandle.standardInput.readDataToEndOfFile()
guard let titles = try? JSONDecoder().decode([String: [String]].self, from: input) else {
    fail("언어별 제목 목록을 JSON으로 입력하세요.")
}
if let extra = Set(titles.keys).subtracting(fonts.map(\.locale)).sorted().first {
    fail("\(extra): 지원하지 않는 언어입니다.")
}
let editions = fonts.map { locale, name, size, tracking in
    guard let texts = titles[locale], texts.count == styles.count else {
        fail("\(locale): 제목 \(styles.count)개가 필요합니다.")
    }
    let font = NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: .bold)
    let slides = texts.enumerated().map { index, text in
        guard texts.firstIndex(of: text) == index else { fail("\(locale)/\(index + 1): 제목이 중복됩니다.") }
        return Slide(locale: locale, index: index, text: text, font: font, tracking: tracking)
    }
    return (locale, slides)
}

if args.count == 2 {
    let raw = URL(fileURLWithPath: args[0])
    let output = URL(fileURLWithPath: args[1])
    let files = FileManager.default
    if files.fileExists(atPath: output.path), (try? files.contentsOfDirectory(atPath: output.path)) != [] {
        fail("출력 폴더가 비어 있어야 합니다. \(output.path)")
    }
    for (locale, slides) in editions {
        let directory = output.appendingPathComponent(locale)
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            fail("폴더를 만들 수 없습니다. \(directory.path)")
        }
        for slide in slides {
            let shot = load(raw.appendingPathComponent(slide.path))
            render(output.appendingPathComponent(slide.path)) { slide.draw(in: $0, shot: shot) }
        }
        let size = CGSize(width: 2020, height: 717)
        render(output.appendingPathComponent("sheet-\(locale).png"), size: size) { context in
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(origin: .zero, size: size))
            for (index, slide) in slides.enumerated() {
                let page = load(output.appendingPathComponent(slide.path))
                context.draw(page, in: CGRect(x: index * 338, y: 0, width: 330, height: 717))
            }
        }
    }
}
