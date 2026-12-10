import SwiftUI

enum WeatherTheme {
    static let ink = Color("WeatherInk")
    static let muted = Color("WeatherMuted")
    static let scene = Color("WeatherScene")
    static let selection = Color("WeatherSelection")
    static let track = Color("WeatherTrack")
    static let horizontalInset: CGFloat = 20
}

struct DesignIcon: View {
    let name: String
    var body: some View {
        Image(name)
            .renderingMode(.original)
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}

struct WeatherCharacter: View {
    var body: some View {
        Image("PlatypusIdle")
            .resizable()
            .interpolation(.none)
            #if canImport(UIKit)
            .overlay {
                StreetWardrobeOverlay(bodyAsset: "PlatypusIdle",
                                     items: [WardrobeItem(slot: .raincoat, index: 0),
                                             WardrobeItem(slot: .held, index: 30)],
                                     front: true, walkFrame: nil, handLift: 0, gesture: "rest")
            }
            #endif
            .frame(width: 172, height: 172)
            .frame(width: 284, height: 242, alignment: .bottom)
            .accessibilityLabel("우산을 든 보라색 오리")
    }
}

// Shared pixel styling. Typography roles are centralized in WeatherhoodTypography.
enum PixelPalette {
    static let gold = Color(red: 0.99, green: 0.80, blue: 0.39)
    static let ink = Color(red: 48 / 255, green: 33 / 255, blue: 57 / 255)
    static let cream = Color(red: 1, green: 0.96, blue: 0.86)
    static let lavender = Color(red: 0.78, green: 0.65, blue: 0.81)
    static let violet = Color(red: 0.45, green: 0.31, blue: 0.50)
}

struct PixelPanel: Shape {
    var step: CGFloat = 4
    func path(in rect: CGRect) -> Path {
        let s = min(step, min(rect.width, rect.height) / 4)
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let points: [CGPoint] = [
            .init(x:x+2*s,y:y), .init(x:x+w-2*s,y:y), .init(x:x+w-2*s,y:y+s),
            .init(x:x+w-s,y:y+s), .init(x:x+w-s,y:y+2*s), .init(x:x+w,y:y+2*s),
            .init(x:x+w,y:y+h-2*s), .init(x:x+w-s,y:y+h-2*s), .init(x:x+w-s,y:y+h-s),
            .init(x:x+w-2*s,y:y+h-s), .init(x:x+w-2*s,y:y+h), .init(x:x+2*s,y:y+h),
            .init(x:x+2*s,y:y+h-s), .init(x:x+s,y:y+h-s), .init(x:x+s,y:y+h-2*s),
            .init(x:x,y:y+h-2*s), .init(x:x,y:y+2*s), .init(x:x+s,y:y+2*s),
            .init(x:x+s,y:y+s), .init(x:x+2*s,y:y+s)
        ]
        var p = Path(); p.addLines(points); p.closeSubpath(); return p
    }
}

extension View {
    func pixelPanel(fill: Color = PixelPalette.cream) -> some View {
        background {
            PixelPanel().fill(fill)
                .overlay { PixelPanel().stroke(PixelPalette.ink, lineWidth: 2) }
                .shadow(color: PixelPalette.ink.opacity(0.25), radius: 0, x: 0, y: 3)
        }
    }
}

/// Pixel masks use vector rectangles so icons remain crisp at every display scale.
struct PixelIcon: View {
    let name: String
    var size: CGFloat = 24
    private var rows: [String] {
        if name == "bolt.fill" {
            return ["00001110","00011100","00111000","01111111","00011110","00011100","00110000","01100000"]
        }
        if name == "ellipsis.circle" {
            return ["001111100","010000010","100000001","100000001","101010101","100000001","100000001","010000010","001111100"]
        }
        if name == "slider.horizontal.3" {
            return ["001000000","111111111","001000000","000000100","111111111","000000100","000010000","111111111","000010000"]
        }
        if name == "magnifyingglass" {
            return ["001110000","011011000","110001100","100000100","110001100",
                    "011011000","001111100","000000110","000000011"]
        }
        if name == "checkmark" {
            return ["00000011", "00000110", "10001100", "11011000", "01110000", "00100000"]
        }
        if name == "xmark" {
            return ["110000011", "111000111", "011101110", "001111100", "000111000",
                    "001111100", "011101110", "111000111", "110000011"]
        }
        if name.contains("chevron.up") { return ["000010000","000111000","001101100","011000110","110000011"] }
        if name.contains("chevron.down") { return ["110000011","011000110","001101100","000111000","000010000"] }
        if name.contains("chevron.right") { return ["0010000","0001000","0000100","0000010","0000100","0001000","0010000"] }
        if name.contains("person") {return ["000111000","001111100","001111100","000111000","000000000","001111100","011111110","011111110","000000000"]}
        if name.contains("snow") || name.contains("sleet") {return ["010010010","001010100","000111000","111111111","000111000","001010100","010010010"]}
        if name.contains("rain") || name.contains("drizzle") {return ["000110000","001111000","011111110","111111111","111111111","000000000","010010010","100100100","000000000"]}
        if name.contains("cloud") {return ["000110000","001111000","011111110","111111111","111111111","011111110"]}
        if name.contains("sun") || name.contains("star") {return ["000010000","010010010","001111100","001111100","111111111","001111100","001111100","010010010","000010000"]}
        if name.contains("moon") {return ["000111000","001110000","011100000","111100000","111100000","111110001","011111111","001111110","000111100"]}
        if name.contains("location") || name.contains("mappin") {return ["001111100","011111110","011000110","011000110","011111110","001111100","000111000","000010000"]}
        if name == "minus" {return ["0000000","0000000","1111111","0000000","0000000"]}
        if name.contains("bell") {return ["0001000","0011100","0111110","0111110","0111110","1111111","0001000"]}
        return ["011111110","010000010","010111010","010000010","010111010","010000010","011111110"]
    }
    var body: some View {
        Canvas { context, bounds in
            let unit = floor(min(bounds.width / CGFloat(rows[0].count), bounds.height / CGFloat(rows.count)))
            let dx = (bounds.width - unit * CGFloat(rows[0].count)) / 2
            let dy = (bounds.height - unit * CGFloat(rows.count)) / 2
            var path = Path()
            for (y,row) in rows.enumerated() {for (x,cell) in row.enumerated() where cell == "1" {
                path.addRect(CGRect(x:dx+CGFloat(x)*unit,y:dy+CGFloat(y)*unit,width:unit,height:unit))
            }}
            context.fill(path, with: .foreground, style: FillStyle(antialiased: false))
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct PixelTemperatureDigits: View {
    let text: String
    let height: CGFloat
    let color: Color
    private let glyphs: [Character: [String]] = [
        "0":["01110","11011","11011","11011","11011","11011","01110"],
        "1":["00110","01110","00110","00110","00110","00110","01111"],
        "2":["01110","11011","00011","00110","01100","11000","11111"],
        "3":["11110","00011","00011","01110","00011","00011","11110"],
        "4":["11011","11011","11011","11111","00011","00011","00011"],
        "5":["11111","11000","11000","11110","00011","00011","11110"],
        "6":["01110","11000","11000","11110","11011","11011","01110"],
        "7":["11111","00011","00110","00110","01100","01100","01100"],
        "8":["01110","11011","11011","01110","11011","11011","01110"],
        "9":["01110","11011","11011","01111","00011","00011","01110"],
        ".":["0","0","0","0","0","0","1"],
        ",":["00","00","00","00","00","01","10"],
        "°":["111","101","111","000","000","000","000"],
        "−":["000","000","000","111","000","000","000"],
        "-":["000","000","000","111","000","000","000"],
        "—":["00000","00000","00000","11111","00000","00000","00000"]
    ]
    private var columns: Int {text.reduce(0) { $0 + (glyphs[$1]?.first?.count ?? 5) + 1 } - 1}
    var body: some View {
        let unit = max(1, floor(height / 9))
        // Keep the centered outline and offset shadow inside the canvas on every edge.
        let inset: CGFloat = 3
        Canvas { context, _ in
            context.translateBy(x: inset, y: inset)
            var path = Path(); var offset = 0
            for character in text {
                let rows = glyphs[character] ?? glyphs["—"]!
                for (y,row) in rows.enumerated() {for (x,cell) in row.enumerated() where cell == "1" {
                    path.addRect(CGRect(x:CGFloat(offset+x)*unit,y:CGFloat(y)*unit,width:unit,height:unit))
                }}
                offset += rows[0].count + 1
            }
            var shadow = context; shadow.translateBy(x:2,y:3)
            shadow.fill(path, with: .color(PixelPalette.ink), style: FillStyle(antialiased:false))
            context.stroke(path, with: .color(PixelPalette.ink), lineWidth: 2)
            context.fill(path, with: .color(color), style: FillStyle(antialiased:false))
        }.frame(width:CGFloat(max(1,columns))*unit + inset * 2 + 2,
                height:unit * 7 + inset * 2 + 3)
    }
}
