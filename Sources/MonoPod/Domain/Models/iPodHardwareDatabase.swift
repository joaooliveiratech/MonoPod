import Foundation

public enum AudioCodecType: String, Sendable, CaseIterable {
    case alac
    case aac
    case mp3
    case wav
    case aiff

    public var fileExtension: String {
        switch self {
        case .alac, .aac: return "m4a"
        case .mp3: return "mp3"
        case .wav: return "wav"
        case .aiff: return "aiff"
        }
    }

    public var isLossless: Bool {
        switch self {
        case .alac, .wav, .aiff: return true
        case .aac, .mp3: return false
        }
    }
}

public struct AudioProfile: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let subtitleEN: String
    public let codec: AudioCodecType
    public let sampleRate: Int
    public let bitDepth: Int
    public let bitrateKbps: Int

    public init(
        id: String,
        name: String,
        subtitle: String,
        subtitleEN: String = "",
        codec: AudioCodecType,
        sampleRate: Int = 44100,
        bitDepth: Int = 16,
        bitrateKbps: Int = 0
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.subtitleEN = subtitleEN.isEmpty ? subtitle : subtitleEN
        self.codec = codec
        self.sampleRate = sampleRate
        self.bitDepth = bitDepth
        self.bitrateKbps = bitrateKbps
    }

    public func localizedSubtitle(isPortuguese: Bool) -> String {
        isPortuguese ? subtitle : subtitleEN
    }

    public var formattedSampleRate: String {
        Self.formatSampleRate(sampleRate)
    }

    public static func formatSampleRate(_ hz: Int) -> String {
        if hz % 1000 == 0 {
            return "\(hz / 1000) kHz"
        }
        return String(format: "%.1f kHz", Double(hz) / 1000.0)
    }

    public static let alac16_441 = AudioProfile(
        id: "alac_16_44100",
        name: "ALAC Lossless (44.1 kHz)",
        subtitle: "Qualidade de CD 16-bit / 44.1 kHz sem perdas",
        subtitleEN: "Lossless 16-bit / 44.1 kHz CD quality",
        codec: .alac,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 850
    )

    public static let alac16_480 = AudioProfile(
        id: "alac_16_48000",
        name: "ALAC Lossless (48.0 kHz)",
        subtitle: "Qualidade Studio 16-bit / 48.0 kHz sem perdas",
        subtitleEN: "Lossless 16-bit / 48.0 kHz studio quality",
        codec: .alac,
        sampleRate: 48000,
        bitDepth: 16,
        bitrateKbps: 920
    )

    public static let aac320 = AudioProfile(
        id: "aac_320",
        name: "AAC 320 kbps",
        subtitle: "Máxima fidelidade perceptível com tamanho compacto",
        subtitleEN: "Maximum perceptual fidelity with compact size",
        codec: .aac,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 320
    )

    public static let aac256 = AudioProfile(
        id: "aac_256",
        name: "AAC 256 kbps (iTunes Plus)",
        subtitle: "Padrão de alta qualidade Apple, equilíbrio ideal",
        subtitleEN: "Apple high-quality standard, ideal balance",
        codec: .aac,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 256
    )

    public static let aac192 = AudioProfile(
        id: "aac_192",
        name: "AAC 192 kbps",
        subtitle: "Excelente qualidade para bibliotecas grandes",
        subtitleEN: "Excellent quality for large libraries",
        codec: .aac,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 192
    )

    public static let aac128 = AudioProfile(
        id: "aac_128",
        name: "AAC 128 kbps",
        subtitle: "Econômico, ideal para iPods de 1GB ou 2GB",
        subtitleEN: "Space-saving, ideal for 1GB or 2GB iPods",
        codec: .aac,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 128
    )

    public static let mp3_320 = AudioProfile(
        id: "mp3_320",
        name: "MP3 320 kbps",
        subtitle: "Fidelidade máxima MP3 e compatibilidade universal",
        subtitleEN: "Maximum MP3 fidelity and universal compatibility",
        codec: .mp3,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 320
    )

    public static let mp3_256 = AudioProfile(
        id: "mp3_256",
        name: "MP3 256 kbps",
        subtitle: "Excelente fidelidade e compatibilidade",
        subtitleEN: "Great fidelity and universal compatibility",
        codec: .mp3,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 256
    )

    public static let wav16_441 = AudioProfile(
        id: "wav_16_44100",
        name: "WAV PCM (16-bit / 44.1 kHz)",
        subtitle: "Áudio sem compressão (arquivos grandes)",
        subtitleEN: "Uncompressed PCM audio (large files)",
        codec: .wav,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 1411
    )

    public static let aiff16_441 = AudioProfile(
        id: "aiff_16_44100",
        name: "AIFF PCM (16-bit / 44.1 kHz)",
        subtitle: "Formato Apple sem compressão (arquivos grandes)",
        subtitleEN: "Uncompressed Apple PCM format (large files)",
        codec: .aiff,
        sampleRate: 44100,
        bitDepth: 16,
        bitrateKbps: 1411
    )
}

public struct VideoResolution: Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let fps: Int

    public init(width: Int, height: Int, fps: Int = 30) {
        self.width = width
        self.height = height
        self.fps = fps
    }

    public static let standard640x480 = VideoResolution(width: 640, height: 480, fps: 30)
    public static let nano320x240 = VideoResolution(width: 320, height: 240, fps: 30)
}

public struct iPodHardwareProfile: Identifiable, Sendable {
    public let id: String
    public let modelName: String
    public let generation: String
    public let releaseYear: Int
    public let dacInfo: String
    public let supportsALAC: Bool
    public let supportsAAC: Bool
    public let supportsMP3: Bool
    public let supportsWAV: Bool
    public let supportsAIFF: Bool
    public let maxSampleRate: Int
    public let maxBitDepth: Int
    public let supportsVideo: Bool
    public let maxVideoResolution: VideoResolution?
    public let supportedProfiles: [AudioProfile]
    public let recommendedProfile: AudioProfile

    public init(
        id: String,
        modelName: String,
        generation: String,
        releaseYear: Int,
        dacInfo: String,
        supportsALAC: Bool,
        supportsAAC: Bool = true,
        supportsMP3: Bool = true,
        supportsWAV: Bool = true,
        supportsAIFF: Bool = true,
        maxSampleRate: Int = 48000,
        maxBitDepth: Int = 16,
        supportsVideo: Bool = false,
        maxVideoResolution: VideoResolution? = nil,
        supportedProfiles: [AudioProfile],
        recommendedProfile: AudioProfile
    ) {
        self.id = id
        self.modelName = modelName
        self.generation = generation
        self.releaseYear = releaseYear
        self.dacInfo = dacInfo
        self.supportsALAC = supportsALAC
        self.supportsAAC = supportsAAC
        self.supportsMP3 = supportsMP3
        self.supportsWAV = supportsWAV
        self.supportsAIFF = supportsAIFF
        self.maxSampleRate = maxSampleRate
        self.maxBitDepth = maxBitDepth
        self.supportsVideo = supportsVideo
        self.maxVideoResolution = maxVideoResolution
        self.supportedProfiles = supportedProfiles
        self.recommendedProfile = recommendedProfile
    }
    public var formattedMaxSampleRate: String {
        AudioProfile.formatSampleRate(maxSampleRate)
    }

    public func audioRecommendationReason(isPortuguese: Bool) -> String {
        if !supportsAAC {
            return isPortuguese
                ? "O \(modelName) suporta apenas MP3/WAV/AIFF (sem AAC/ALAC). MP3 320 kbps garante máxima qualidade e compatibilidade."
                : "\(modelName) only supports MP3/WAV/AIFF (no AAC/ALAC). MP3 320 kbps delivers maximum fidelity and compatibility."
        }
        if !supportsALAC {
            return isPortuguese
                ? "O \(modelName) não decodifica ALAC nativamente. AAC 256 kbps VBR (CoreAudio) oferece transparência de estúdio sem engasgos."
                : "\(modelName) does not decode ALAC natively. CoreAudio AAC 256 kbps VBR delivers studio transparency with zero stutters."
        }
        if recommendedProfile.codec == .aac {
            return isPortuguese
                ? "Embora suporte ALAC, o \(modelName) possui armazenamento flash compacto. AAC 256 kbps VBR (CoreAudio) maximiza espaço e bateria."
                : "Although ALAC is supported, \(modelName) has compact flash storage. CoreAudio AAC 256 kbps VBR maximizes capacity and battery."
        }
        return isPortuguese
            ? "ALAC 16-bit / \(recommendedProfile.formattedSampleRate) preserva qualidade de CD bit-perfect sem forçar reamostragem no DAC \(dacInfo)."
            : "16-bit / \(recommendedProfile.formattedSampleRate) ALAC preserves bit-perfect CD quality without forcing resampling on the \(dacInfo)."
    }
}

public enum iPodHardwareDatabase {

    private static let standardClassicProfiles: [AudioProfile] = [
        .alac16_441,
        .alac16_480,
        .aac320,
        .aac256,
        .aac192,
        .aac128,
        .mp3_320,
        .mp3_256,
        .wav16_441,
        .aiff16_441
    ]

    private static let classic441Profiles: [AudioProfile] = [
        .alac16_441,
        .aac320,
        .aac256,
        .aac192,
        .aac128,
        .mp3_320,
        .mp3_256,
        .wav16_441,
        .aiff16_441
    ]

    private static let shuffleLosslessCapableProfiles: [AudioProfile] = [
        .aac256,
        .aac320,
        .aac192,
        .aac128,
        .alac16_441,
        .mp3_320,
        .mp3_256,
        .wav16_441,
        .aiff16_441
    ]

    private static let noALACProfiles: [AudioProfile] = [
        .aac256,
        .aac320,
        .aac192,
        .aac128,
        .mp3_320,
        .mp3_256,
        .wav16_441,
        .aiff16_441
    ]

    private static let legacyMP3Profiles: [AudioProfile] = [
        .mp3_320,
        .mp3_256,
        .wav16_441,
        .aiff16_441
    ]

    public static func profile(for device: iPodDevice) -> iPodHardwareProfile {
        return profile(
            modelNumStr: device.modelNumber.uppercased(),
            generation: device.generation.lowercased(),
            modelName: device.modelName.lowercased(),
            serialNumber: device.serialNumber,
            usbProductID: device.usbProductID
        )
    }

    public static func profile(
        modelNumStr: String,
        generation: String = "",
        modelName: String = "",
        serialNumber: String = "",
        usbProductID: Int? = nil
    ) -> iPodHardwareProfile {
        var effectiveModelNum = modelNumStr
        var effectiveGen = generation.lowercased()
        var effectiveName = modelName.lowercased()

        if effectiveModelNum.isEmpty, let fromSerial = SysInfoParser.resolveModelFromSerialNumber(serialNumber) {
            effectiveModelNum = fromSerial.modelNum
            effectiveName = fromSerial.modelName.lowercased()
            effectiveGen = fromSerial.generation.lowercased()
        }

        if effectiveModelNum.isEmpty, let pid = usbProductID, let fromUSB = SysInfoParser.resolveModelFromUSBProductID(pid) {
            effectiveName = fromUSB.modelName.lowercased()
            effectiveGen = fromUSB.generation.lowercased()
        }

        var prefix = String(effectiveModelNum.prefix(5)).uppercased()
        if prefix.hasPrefix("X") || prefix.hasPrefix("P") {
            prefix = "M" + prefix.dropFirst()
        }

        // 1. iPod Shuffle (1G/2G: no ALAC; 3G/4G: supports ALAC officially, AAC 256k VBR recommended for 2-4GB flash)
        if prefix.hasPrefix("M972") || // Shuffle 1G
           prefix.hasPrefix("MA56") || prefix.hasPrefix("MA94") || prefix.hasPrefix("MA95") || prefix.hasPrefix("MB22") || prefix.hasPrefix("MB23") || prefix.hasPrefix("MB51") || prefix.hasPrefix("MB52") || // Shuffle 2G
           prefix.hasPrefix("MB86") || prefix.hasPrefix("MC16") || prefix.hasPrefix("MC30") || prefix.hasPrefix("MC32") || prefix.hasPrefix("MC33") || prefix.hasPrefix("MC38") || // Shuffle 3G
           prefix.hasPrefix("MC58") || prefix.hasPrefix("MC74") || prefix.hasPrefix("MC75") || prefix.hasPrefix("MD77") || prefix.hasPrefix("MD78") || prefix.hasPrefix("MKM") || // Shuffle 4G
           effectiveGen.contains("shuffle") || effectiveName.contains("shuffle") {

            let shuffleGen: String
            let year: Int
            let dac: String
            let supportsALAC: Bool
            if prefix.hasPrefix("M972") || effectiveGen.contains("1st") {
                shuffleGen = "1st Generation"
                year = 2005
                dac = "SigmaTel STMP3550 DSP"
                supportsALAC = false
            } else if prefix.hasPrefix("MA") || prefix.hasPrefix("MB22") || prefix.hasPrefix("MB23") || prefix.hasPrefix("MB51") || prefix.hasPrefix("MB52") || effectiveGen.contains("2nd") {
                shuffleGen = "2nd Generation"
                year = 2006
                dac = "SigmaTel STMP3600 DSP"
                supportsALAC = false
            } else if prefix.hasPrefix("MB86") || prefix.hasPrefix("MC16") || prefix.hasPrefix("MC3") || effectiveGen.contains("3rd") {
                shuffleGen = "3rd Generation"
                year = 2009
                dac = "Cirrus Logic DSP"
                supportsALAC = true
            } else {
                shuffleGen = "4th Generation"
                year = 2010
                dac = "Cirrus Logic DSP"
                supportsALAC = true
            }

            let shuffleSlug = shuffleGen.prefix(3).lowercased()
            return iPodHardwareProfile(
                id: "ipod_shuffle_\(shuffleSlug)",
                modelName: "iPod Shuffle (\(shuffleGen))",
                generation: "Shuffle \(shuffleGen)",
                releaseYear: year,
                dacInfo: dac,
                supportsALAC: supportsALAC,
                supportsAAC: true,
                maxSampleRate: 44100,
                maxBitDepth: 16,
                supportedProfiles: supportsALAC ? shuffleLosslessCapableProfiles : noALACProfiles,
                recommendedProfile: .aac256
            )
        }

        // 2. iPod 1st Gen & 2nd Gen (Scroll / Touch Wheel) - No AAC, No ALAC
        if prefix.hasPrefix("M854") || prefix.hasPrefix("M869") || prefix.hasPrefix("M870") || prefix.hasPrefix("M873") || prefix.hasPrefix("M874") ||
           (effectiveGen.contains("1st gen") && !effectiveGen.contains("nano") && !effectiveGen.contains("mini")) ||
           (effectiveGen.contains("2nd gen") && !effectiveGen.contains("nano") && !effectiveGen.contains("mini")) {
            return iPodHardwareProfile(
                id: "ipod_1g_2g",
                modelName: "iPod (1st/2nd Gen)",
                generation: "1st/2nd Generation (2001-2002)",
                releaseYear: 2001,
                dacInfo: "Wolfson WM8721 DAC",
                supportsALAC: false,
                supportsAAC: false,
                maxSampleRate: 44100,
                maxBitDepth: 16,
                supportedProfiles: legacyMP3Profiles,
                recommendedProfile: .mp3_320
            )
        }

        // 3. iPod 3rd Gen (2003) - Supports AAC & MP3, no official ALAC support
        if prefix.hasPrefix("M897") || prefix.hasPrefix("M894") || prefix.hasPrefix("M924") || prefix.hasPrefix("M946") ||
           (effectiveGen.contains("3rd gen") && !effectiveGen.contains("nano") && !effectiveGen.contains("shuffle")) {
            return iPodHardwareProfile(
                id: "ipod_3g",
                modelName: "iPod (3rd Gen)",
                generation: "3rd Generation (2003)",
                releaseYear: 2003,
                dacInfo: "Wolfson WM8731 DAC",
                supportsALAC: false,
                supportsAAC: true,
                maxSampleRate: 44100,
                maxBitDepth: 16,
                supportedProfiles: noALACProfiles,
                recommendedProfile: .aac256
            )
        }

        // 4. iPod 4th Gen & iPod Photo / Color (2004-2005)
        if prefix.hasPrefix("M928") || prefix.hasPrefix("M926") || prefix.hasPrefix("M958") || prefix.hasPrefix("M982") || prefix.hasPrefix("M983") || prefix.hasPrefix("MA07") || prefix.hasPrefix("MA12") ||
           (effectiveGen.contains("4th gen") && !effectiveGen.contains("nano") && !effectiveGen.contains("shuffle")) ||
           effectiveGen.contains("photo") || effectiveName.contains("photo") {
            return iPodHardwareProfile(
                id: "ipod_4g",
                modelName: "iPod (4th Gen / Photo)",
                generation: "4th Generation (2004-2005)",
                releaseYear: 2004,
                dacInfo: "Wolfson WM8975 DAC",
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // 5. iPod Classic 6.5th Gen (120GB Late 2008 - MB562, MB564, MB565)
        if prefix.hasPrefix("MB56") || prefix == "MB565" || prefix == "MB562" || prefix == "MB564" ||
           effectiveGen.contains("6.5") || (prefix.isEmpty && effectiveName.contains("120")) {
            return iPodHardwareProfile(
                id: "ipod_classic_6_5g",
                modelName: "iPod Classic (120GB)",
                generation: "6.5th Generation (Late 2008)",
                releaseYear: 2008,
                dacInfo: "Cirrus Logic CS42L55 DAC",
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportsVideo: true,
                maxVideoResolution: .standard640x480,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // 6. iPod Classic 7th Gen (160GB Late 2009 - MC293, MC297)
        if prefix.hasPrefix("MC29") || prefix == "MC293" || prefix == "MC297" ||
           (effectiveGen.contains("7th") && !effectiveGen.contains("nano")) || (prefix.isEmpty && effectiveName.contains("160")) {
            return iPodHardwareProfile(
                id: "ipod_classic_7g",
                modelName: "iPod Classic (160GB)",
                generation: "7th Generation (Late 2009)",
                releaseYear: 2009,
                dacInfo: "Cirrus Logic CS42L55 DAC",
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportsVideo: true,
                maxVideoResolution: .standard640x480,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // 7. iPod Classic 6th Gen (80GB/160GB 2007 - MB029, MB147, MB145, MB150)
        if prefix == "MB029" || prefix == "MB147" || prefix == "MB145" || prefix == "MB150" ||
           prefix.hasPrefix("MB02") || prefix.hasPrefix("MB14") || prefix.hasPrefix("MB15") ||
           (prefix.isEmpty && effectiveGen.contains("6th") && !effectiveGen.contains("nano") && !effectiveGen.contains("6.5")) ||
           (prefix.isEmpty && effectiveName.contains("classic") && !effectiveName.contains("120") && !effectiveName.contains("160")) {
            return iPodHardwareProfile(
                id: "ipod_classic_6g",
                modelName: "iPod Classic (6th Gen)",
                generation: "6th Generation (2007)",
                releaseYear: 2007,
                dacInfo: "Cirrus Logic CS42L55 DAC",
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportsVideo: true,
                maxVideoResolution: .standard640x480,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // 8. iPod 5th Gen (Video 2005) & 5.5th Gen (2006)
        if prefix == "MA002" || prefix == "MA146" || prefix == "MA003" || prefix == "MA147" ||
           prefix == "MA444" || prefix == "MA446" || prefix == "MA448" || prefix == "MA450" || prefix == "MA452" ||
           prefix.hasPrefix("MA44") || prefix.hasPrefix("MA45") ||
           ((effectiveGen.contains("5th") || effectiveGen.contains("5.5")) && !effectiveGen.contains("6") && !effectiveGen.contains("nano")) ||
           effectiveName.contains("video") {
            let isEnhanced = prefix.hasPrefix("MA44") || prefix.hasPrefix("MA45") || effectiveGen.contains("5.5")
            return iPodHardwareProfile(
                id: isEnhanced ? "ipod_video_5_5g" : "ipod_video_5g",
                modelName: isEnhanced ? "iPod Video (5.5th Gen)" : "iPod Video (5th Gen)",
                generation: isEnhanced ? "5.5th Generation (Late 2006)" : "5th Generation (2005)",
                releaseYear: isEnhanced ? 2006 : 2005,
                dacInfo: "Wolfson WM8758 DAC (Audiophile Grade)",
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportsVideo: true,
                maxVideoResolution: .standard640x480,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // 9. iPod Mini (1st Gen: no ALAC; 2nd Gen: ALAC supported at 44.1 kHz)
        if prefix.hasPrefix("M916") || prefix.hasPrefix("M943") || prefix.hasPrefix("M980") ||
           effectiveGen.contains("mini") || effectiveName.contains("mini") {
            let isMini2 = prefix.hasPrefix("M980") || effectiveGen.contains("2nd") || effectiveGen.contains("2g")
            return iPodHardwareProfile(
                id: isMini2 ? "ipod_mini_2g" : "ipod_mini_1g",
                modelName: isMini2 ? "iPod Mini (2nd Gen)" : "iPod Mini (1st Gen)",
                generation: isMini2 ? "Mini 2G (2005)" : "Mini 1G (2004)",
                releaseYear: isMini2 ? 2005 : 2004,
                dacInfo: "Wolfson WM8731 DAC",
                supportsALAC: isMini2,
                supportsAAC: true,
                maxSampleRate: 44100,
                maxBitDepth: 16,
                supportedProfiles: isMini2 ? classic441Profiles : noALACProfiles,
                recommendedProfile: isMini2 ? .alac16_441 : .aac256
            )
        }

        // 10. iPod Nano (1st to 7th Gen)
        if prefix == "MA004" || prefix == "MA005" || prefix.hasPrefix("MA09") || prefix.hasPrefix("MA10") || prefix.hasPrefix("MA35") ||
           prefix.hasPrefix("MA42") || prefix.hasPrefix("MA47") || prefix.hasPrefix("MA48") || prefix.hasPrefix("MA49") ||
           prefix.hasPrefix("MB24") || prefix.hasPrefix("MB25") || prefix.hasPrefix("MB26") || prefix.hasPrefix("MB34") ||
           prefix.hasPrefix("MB59") || prefix.hasPrefix("MB60") || prefix.hasPrefix("MB73") || prefix.hasPrefix("MB74") || prefix.hasPrefix("MB75") || prefix.hasPrefix("MB90") || prefix.hasPrefix("MB91") ||
           prefix.hasPrefix("MC02") || prefix.hasPrefix("MC03") || prefix.hasPrefix("MC04") || prefix.hasPrefix("MC05") || prefix.hasPrefix("MC06") || prefix.hasPrefix("MC07") ||
           prefix.hasPrefix("MC52") || prefix.hasPrefix("MC68") || prefix.hasPrefix("MC69") ||
           prefix.hasPrefix("MD48") || prefix.hasPrefix("MD47") || prefix.hasPrefix("ME97") || prefix.hasPrefix("MKN") ||
           effectiveGen.contains("nano") || effectiveName.contains("nano") {

            let nanoGen: String
            let year: Int
            let dac: String
            if prefix.hasPrefix("MA35") || prefix == "MA004" || prefix == "MA005" || prefix.hasPrefix("MA09") || prefix.hasPrefix("MA10") || effectiveGen.contains("1st") || effectiveGen.contains("1g") {
                nanoGen = "1st Generation"
                year = 2005
                dac = "Wolfson WM8975 DAC"
            } else if prefix.hasPrefix("MA42") || prefix.hasPrefix("MA47") || prefix.hasPrefix("MA48") || prefix.hasPrefix("MA49") || effectiveGen.contains("2nd") || effectiveGen.contains("2g") {
                nanoGen = "2nd Generation"
                year = 2006
                dac = "Wolfson WM8975 DAC"
            } else if prefix.hasPrefix("MB24") || prefix.hasPrefix("MB25") || prefix.hasPrefix("MB26") || prefix.hasPrefix("MB34") || effectiveGen.contains("3rd") || effectiveGen.contains("3g") {
                nanoGen = "3rd Generation"
                year = 2007
                dac = "Cirrus Logic CS42L55 DAC"
            } else if prefix.hasPrefix("MB59") || prefix.hasPrefix("MB60") || prefix.hasPrefix("MB73") || prefix.hasPrefix("MB74") || prefix.hasPrefix("MB75") || prefix.hasPrefix("MB90") || prefix.hasPrefix("MB91") || effectiveGen.contains("4th") || effectiveGen.contains("4g") {
                nanoGen = "4th Generation"
                year = 2008
                dac = "Cirrus Logic CS42L58 DAC"
            } else if prefix.hasPrefix("MC02") || prefix.hasPrefix("MC03") || prefix.hasPrefix("MC04") || prefix.hasPrefix("MC05") || prefix.hasPrefix("MC06") || prefix.hasPrefix("MC07") || effectiveGen.contains("5th") || effectiveGen.contains("5g") {
                nanoGen = "5th Generation"
                year = 2009
                dac = "Cirrus Logic CS42L58 DAC"
            } else if prefix.hasPrefix("MC52") || prefix.hasPrefix("MC68") || prefix.hasPrefix("MC69") || effectiveGen.contains("6th") || effectiveGen.contains("6g") {
                nanoGen = "6th Generation"
                year = 2010
                dac = "Cirrus Logic CS42L58 DAC"
            } else {
                nanoGen = "7th Generation"
                year = 2012
                dac = "Cirrus Logic CS42L63 DAC"
            }

            let nanoSupportsVideo = (nanoGen == "3rd Generation" || nanoGen == "4th Generation" || nanoGen == "5th Generation")

            return iPodHardwareProfile(
                id: "ipod_nano_\(nanoGen.lowercased().replacingOccurrences(of: " ", with: "_"))",
                modelName: "iPod Nano (\(nanoGen))",
                generation: "Nano \(nanoGen) (\(year))",
                releaseYear: year,
                dacInfo: dac,
                supportsALAC: true,
                supportsAAC: true,
                maxSampleRate: 48000,
                maxBitDepth: 16,
                supportsVideo: nanoSupportsVideo,
                maxVideoResolution: nanoSupportsVideo ? .nano320x240 : nil,
                supportedProfiles: standardClassicProfiles,
                recommendedProfile: .alac16_441
            )
        }

        // Default Fallback: Classic iPod architecture
        let fallbackName = modelName.isEmpty ? "iPod Classic" : modelName
        let fallbackGen = generation.isEmpty ? "Classic Family" : generation
        return iPodHardwareProfile(
            id: "ipod_classic_generic",
            modelName: fallbackName,
            generation: fallbackGen,
            releaseYear: 2007,
            dacInfo: "High Definition Audio DAC",
            supportsALAC: true,
            supportsAAC: true,
            maxSampleRate: 48000,
            maxBitDepth: 16,
            supportsVideo: true,
            maxVideoResolution: .standard640x480,
            supportedProfiles: standardClassicProfiles,
            recommendedProfile: .alac16_441
        )
    }

    /// Full registry of iconic iPod hardware models for reference and manual selection
    public static let allKnownProfiles: [iPodHardwareProfile] = [
        profile(modelNumStr: "MC297"), // Classic 7G 160GB
        profile(modelNumStr: "MB565"), // Classic 6.5G 120GB
        profile(modelNumStr: "MB029"), // Classic 6G 80GB
        profile(modelNumStr: "MA446"), // Video 5.5G 80GB
        profile(modelNumStr: "MA002"), // Video 5G 30GB
        profile(modelNumStr: "M9282"), // 4G Click Wheel
        profile(modelNumStr: "M8976"), // 3G Touch
        profile(modelNumStr: "M8541"), // 1G Scroll
        profile(modelNumStr: "M9160"), // Mini 1G
        profile(modelNumStr: "M9800"), // Mini 2G
        profile(modelNumStr: "MA350"), // Nano 1G
        profile(modelNumStr: "MB249"), // Nano 3G
        profile(modelNumStr: "MC027"), // Nano 5G
        profile(modelNumStr: "MD481"), // Nano 7G
        profile(modelNumStr: "M9724"), // Shuffle 1G
        profile(modelNumStr: "MA564"), // Shuffle 2G
        profile(modelNumStr: "MB867"), // Shuffle 3G
        profile(modelNumStr: "MC584"), // Shuffle 4G
    ]
}
