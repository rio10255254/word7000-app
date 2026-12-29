import Foundation

/// The colours words and small signs are written in, as 0xRRGGBB by day and
/// at night. The warm colours that fill buttons and draw the art are too
/// pale to read on paper at body size; these are the same hues, just dark
/// (or light) enough. Checked against every paper in TextToneTests.
public struct TextTone: Equatable, Sendable {
    public let light: UInt32
    public let dark: UInt32

    public static let clay = TextTone(light: 0xAC5031, dark: 0xDE876B)
    public static let sage = TextTone(light: 0x58724B, dark: 0x8FAE7E)
    public static let ochre = TextTone(light: 0x8F6221, dark: 0xDDA552)
    public static let brick = TextTone(light: 0xB4483A, dark: 0xDC8679)
    public static let slate = TextTone(light: 0x5B6B8C, dark: 0x93A3C6)
    /// Second-rank text.
    public static let soft = TextTone(light: 0x74695D, dark: 0xB3AA9C)
    public static let ink = TextTone(light: 0x2B2620, dark: 0xEDE6DA)
    public static let all = [clay, sage, ochre, brick, slate, soft, ink]

    /// What a key with words on it is filled with, and what is written on it:
    /// ivory on the deep tones by day, dark on the lighter ones at night.
    /// The plain fills (0xC98A2E and the like) left ivory at 2.8 to 3.7.
    public static let keyInk = TextTone(light: 0xFBF8F2, dark: 0x22201C)
    public static let clayKey = TextTone(light: 0xAC5031, dark: 0xD97757)
    public static let sageKey = TextTone(light: 0x58724B, dark: 0x8FAE7E)
    public static let ochreKey = TextTone(light: 0x8F6221, dark: 0xDDA552)
    public static let brickKey = TextTone(light: 0xB4483A, dark: 0xD46A5A)
    public static let slateKey = TextTone(light: 0x5B6B8C, dark: 0x93A3C6)
    public static let oliveKey = TextTone(light: 0x5E7040, dark: 0x93A86C)
    public static let keys = [clayKey, sageKey, ochreKey, brickKey, slateKey, oliveKey]

    /// A teacher's red pen: scores in large handwriting, on any of the papers,
    /// the mustard one included (the brick text was 2.7 on it).
    public static let redPen = TextTone(light: 0x8F2A20, dark: 0xF0A89C)

    /// The peach scrap the cat's tips are written on is deeper than the other
    /// papers, so it takes stronger tones of the same hues.
    public static let peach = TextTone(light: 0xF2CDB0, dark: 0x634231)
    public static let peachClay = TextTone(light: 0x8F3F24, dark: 0xF0AB95)
    public static let peachSage = TextTone(light: 0x47603B, dark: 0xA9C899)
    public static let peachOchre = TextTone(light: 0x744D14, dark: 0xEBBB72)
    public static let peachSlate = TextTone(light: 0x4B5A79, dark: 0xB2BFDC)
    public static let peachSoft = TextTone(light: 0x5F5449, dark: 0xCFC6B8)
    public static let onPeach = [peachClay, peachSage, peachOchre, peachSlate, peachSoft, ink]

    /// What text lies on: the page, a card, and squared paper.
    public static let papers = [TextTone(light: 0xF3EEE4, dark: 0x22201C), TextTone(light: 0xFBF8F2, dark: 0x37332C),
                                TextTone(light: 0xF2F4EC, dark: 0x31352E)]

    /// WCAG contrast between two colours, from 1 to 21; text wants 4.5.
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func luminance(_ value: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((value >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
